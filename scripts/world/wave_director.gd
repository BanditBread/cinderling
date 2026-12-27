class_name WaveDirector
extends Node
## Decides who marches in, when, and how strong they are. One wave is one dragon level.
## Each wave has a budget. Soldiers cost points, and new types unlock as you go.

const COST := {&"footman": 1.0, &"archer": 1.7, &"knight": 3.0, &"mage": 3.2, &"ranger": 3.0, &"cleric": 3.4} ## How many points each soldier costs.
const UNLOCK := {&"footman": 1, &"archer": 2, &"knight": 3, &"mage": 4, &"ranger": 11, &"cleric": 13} ## The wave each soldier type first appears in.
const ELITE_COST := 2.6 ## an elite costs this many times more
## The scene for each soldier type.
const SCENES := {
	&"footman": preload("res://scenes/enemies/footman.tscn"),
	&"archer": preload("res://scenes/enemies/archer.tscn"),
	&"knight": preload("res://scenes/enemies/knight.tscn"),
	&"mage": preload("res://scenes/enemies/mage.tscn"),
	&"ranger": preload("res://scenes/enemies/ranger.tscn"),
	&"cleric": preload("res://scenes/enemies/cleric.tscn"),
}
## Banner title and hint for special waves.
const INTROS := {
	1: ["The First Patrol", "Foot soldiers. Quick, but lightly armoured."],
	2: ["Arrows from the Stones", "Archers shoot on the move. Swat arrows with your claws."],
	3: ["The Iron Vow", "Knights shrug off claws. Fire cooks them in their armour."],
	4: ["The Violet Order", "Mages have three spells, and wards against fire."],
	5: ["The Captain", "An elite knight charges in a line. Let him hit a wall."],
	8: ["Names Worth Knowing", "Elites now march with every wave."],
	11: ["Eyes in the Grass", "Rangers dash away and shoot fast. Bait the dash, then strike."],
	13: ["Small Mercies", "Clerics heal, bless and throw light. Reach them first."],
	20: ["The Queen's Own", ""],
	30: ["Ten Thousand Boots", "The floor has split. Throw them into the lava."],
	40: ["Every Banner in the Realm", ""],
	50: ["The Last Army", "There is nobody left to send after this."],
}
## Titles for every other wave.
const TITLES: Array[String] = ["No Quarter", "The Banners Return", "Torches at the Gate", "The Long Siege", "Steel and Smoke", "The King's Answer", "They Keep Coming", "A Debt of Ash", "Drums at Dusk", "The Oathbound", "Nothing Left to Burn"]

@export var base_budget := 6.0 ## points in wave 1
@export var budget_per_wave := 2.7 ## up to wave 12
@export var late_budget_per_wave := 2.0 ## after wave 12
@export var health_growth := 0.085 ## extra enemy health per wave
@export var damage_growth := 0.036 ## extra enemy damage per wave
@export var gentle_start := 0.72 ## share of normal damage in wave 1, rising to all of it by wave 10
@export var max_alive_base := 9 ## most soldiers in the arena at once
@export var max_alive_per_wave := 0.55 ## added to that each wave

var wave := 0 ## current wave
var active := false ## true while a wave is running

var _queue: Array[Dictionary] = [] ## soldiers waiting to come in
var _spawn_t := 0.0 ## time until the next squad
var _total := 0 ## soldiers in this wave
var _clear_t := 0.0 ## seconds since the last one fell


## Plans a wave and announces it.
func start_wave(number: int) -> void:
	wave = number
	Game.wave = number
	_queue = compose(number)
	_total = _queue.size()
	_spawn_t = 1.6
	_clear_t = 0.0
	active = true
	var intro: Array = INTROS.get(number, [])
	if intro.is_empty():
		intro = [TITLES[(number * 3) % TITLES.size()], ""]
	Game.wave_started.emit(number, intro[0], intro[1])


## Soldiers left to beat.
func remaining() -> int:
	return _queue.size() + Game.world.living_enemies().size()


## Soldiers the wave began with.
func total() -> int:
	return _total


## Points to spend in a wave.
func budget_for(number: int) -> float:
	return base_budget + budget_per_wave * mini(number - 1, 11) + late_budget_per_wave * maxi(number - 12, 0)


## Elites in a wave: none before 5, extra on every fifth.
func elites_for(number: int) -> int:
	if number < 5:
		return 0
	if number % 5 == 0:
		return mini(1 + number / 10, 6)
	return 0 if number < 8 else mini(1 + (number - 8) / 8, 5)


## Builds the marching order for a wave.
func compose(number: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var budget := budget_for(number)
	# Types unlocked so far
	var open: Array[StringName] = []
	for kind: StringName in UNLOCK:
		if UNLOCK[kind] <= number:
			open.append(kind)
	var counts := {}
	var last := &""
	# Elites first, never the same type twice in a row
	for i in elites_for(number):
		var kind: StringName = &"knight" if number == 5 else last
		while kind == last:
			kind = open.pick_random()
			if number == 5:
				kind = &"knight"
				break
			if kind == &"cleric" and int(counts.get(&"cleric", 0)) > 0:
				kind = last # One prelate is plenty
		last = kind
		counts[kind] = int(counts.get(kind, 0)) + 1
		out.append({"kind": kind, "elite": true})
		budget -= COST[kind] * ELITE_COST
	# A newly unlocked type always shows up on its first wave.
	for kind: StringName in UNLOCK:
		if UNLOCK[kind] == number and number > 1:
			var n := 1 if kind == &"mage" or kind == &"knight" or kind == &"cleric" else 2
			for i in n:
				out.append({"kind": kind, "elite": false})
				counts[kind] = int(counts.get(kind, 0)) + 1
				budget -= COST[kind]
	# How common each type is
	var weights := {
		&"footman": 5.0,
		&"archer": 1.6 + minf(number * 0.05, 1.0),
		&"knight": 0.9 + minf(number * 0.12, 2.6),
		&"mage": 0.6 + minf(number * 0.08, 1.8),
		&"ranger": 1.0 + minf(number * 0.03, 1.0),
		&"cleric": 0.9,
	}
	# Spend the rest on ordinary soldiers
	while budget >= 1.0:
		var pool := {}
		var sum := 0.0
		for kind in open:
			if COST[kind] > budget:
				continue
			# Keep ranged pressure readable: never too many of one kind.
			var cap := 999
			match kind:
				&"archer", &"mage", &"ranger": cap = 2 + number / 5
				&"knight": cap = 2 + number / 3
				&"cleric": cap = 1 + number / 18
			if int(counts.get(kind, 0)) < cap:
				pool[kind] = weights[kind]
				sum += weights[kind]
		# Pick one by weighted luck
		var roll := randf() * sum
		for kind: StringName in pool:
			roll -= pool[kind]
			if roll <= 0.0:
				out.append({"kind": kind, "elite": false})
				counts[kind] = int(counts.get(kind, 0)) + 1
				budget -= COST[kind]
				break
	# Footmen lead, clerics never come first.
	out.shuffle()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _order(a) < _order(b))
	return out


## When a soldier comes in. Lower is sooner.
func _order(entry: Dictionary) -> float:
	if not entry.has("order"):
		var r := randf()
		if entry["kind"] == &"footman" and not entry["elite"]:
			r -= 0.25
		if entry["kind"] == &"cleric":
			r = randf_range(0.3, 0.8)
		if entry["elite"]:
			r = randf_range(0.25, 0.9)
		entry["order"] = r
	return entry["order"]


## Sends squads in, and ends the wave when everyone is down.
func _physics_process(delta: float) -> void:
	if not active or not Game.player.alive:
		return
	# Nobody left to send: wait for the last one to fall
	if _queue.is_empty():
		if Game.world.living_enemies().is_empty():
			_clear_t += delta
			if _clear_t > 0.9:
				active = false
				Game.wave_cleared.emit(wave)
		return
	_spawn_t -= delta
	var alive := Game.world.living_enemies().size()
	# Arena empty: don't keep the player waiting
	if alive == 0:
		_spawn_t = minf(_spawn_t, 0.4)
	if _spawn_t > 0.0 or alive >= max_alive_base + int(wave * max_alive_per_wave):
		return
	# Squads walk in through the gates. Later on, through several at once.
	var doors := 1 + (1 if wave >= 9 and randf() < 0.6 else 0) + (1 if wave >= 24 and randf() < 0.6 else 0)
	var order := [0, 1, 2, 3]
	order.shuffle()
	var sent := 0
	for d in doors:
		var squad := mini(_queue.size(), randi_range(2, 3 + mini(wave / 6, 3)))
		for i in squad:
			_spawn(_queue.pop_front(), order[d], i, squad)
		sent += squad
	# Shorter pauses in later waves
	_spawn_t = maxf(4.2 - wave * 0.10, 1.8) + sent * 0.35


## Places one soldier outside a gate, with this wave's health and damage.
func _spawn(entry: Dictionary, gate: int, index: int, squad: int) -> void:
	var e: Enemy = SCENES[entry["kind"]].instantiate()
	var hurt := (1.0 + damage_growth * (wave - 1)) * lerpf(gentle_start, 1.0, clampf((wave - 1) / 9.0, 0.0, 1.0))
	e.empower(1.0 + health_growth * (wave - 1), hurt, entry["elite"])
	var g: Dictionary = Arena.gates[gate]
	var out_dir: Vector3 = g["out"]
	var across := out_dir.cross(Vector3.UP)
	var lane := clampf((index - (squad - 1) * 0.5) * 0.95, -1.4, 1.4)
	var at: Vector3 = g["at"] + out_dir * (2.6 + index * 0.7) + across * lane
	e.entry_point = g["at"] - out_dir * 2.0 + across * lane * 1.4
	Game.world.add_enemy(e, at)
