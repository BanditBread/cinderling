class_name Mage
extends Enemy
## Mage: keeps away and chooses between three spells. The colour of the orb gives it away.
##   Violet blast  - marks the ground under you, then detonates. The mark follows you, then locks.
##   Gold bolt     - a charged bolt that flies straight and bursts on whatever it hits.
##   Blue frost    - leaves frozen ground that hurts while you stand in it. The slowness lingers after.
## A stagger, a fright or the wing blast breaks any charge. Warded robes keep out much of the fire.
##
## Magisters (elite) cast in threes, throw bolts in a ring, and blink away when cornered.

enum Spell { BLAST, BOLT, FROST } ## the three spells

const COLORS := {Spell.BLAST: Color("c06bff"), Spell.BOLT: Color("ffc23a"), Spell.FROST: Color("7fd8ff")} ## orb and warning colours
const CAST_TIME := {Spell.BLAST: 1.0, Spell.BOLT: 0.72, Spell.FROST: 0.62} ## share of windup_time

@export var keep_distance := 8.5 ## favourite distance from the dragon
@export var blast_radius := 2.9 ## size of the violet blast
@export var frost_radius := 2.6 ## size of the frozen ground
@export var bolt_speed := 13.5 ## metres per second
@export_range(0, 1) var lock_at := 0.55 ## Share of the charge after which a mark stops following.
@export var cast_pause := 1.6 ## seconds between spells

var _spell := Spell.BLAST ## spell being cast
var _last := -1 ## previous spell, so it varies
var _marks: Array[MeshInstance3D] = [] ## warnings on the ground
var _targets: Array[Vector3] = [] ## where the spell will land
var _rest := 0.0 ## time until the next spell
var _strafe := 1.0 ## which way it circles
var _base_windup := 1.9 ## normal charging time
var _blink_wait := 0.0 ## time until it can blink again


## Looks like a mage.
func _model_kind() -> StringName:
	return &"mage"


## Starts with a random wait and circling direction.
func _ready() -> void:
	super()
	_base_windup = windup_time
	_rest = randf_range(0.3, 1.2)
	_strafe = [-1.0, 1.0].pick_random()
	if elite:
		blast_radius *= 1.12


## Keeps its distance, circles, and casts when ready.
func _think(delta: float) -> Vector3:
	var to := to_player()
	var dist := Game.player.gap_to(global_position)
	_face(to, delta, 6.0)
	_rest -= delta
	_blink_wait -= delta
	# Cornered: blink away
	if elite and dist < 3.0 and _blink_wait <= 0.0:
		_blink()
		return Vector3.ZERO
	if _rest <= 0.0 and dist < keep_distance + 4.0 and _inside():
		_begin_attack()
		return Vector3.ZERO
	var want := Vector3.ZERO
	if dist < keep_distance - 1.5:
		want = -to.normalized()
	elif dist > keep_distance + 1.5:
		want = to.normalized()
	want += to.normalized().cross(Vector3.UP) * _strafe * 0.45
	if randf() < delta * 0.4:
		_strafe = -_strafe
	return steer(want) * move_speed


## Chooses a spell that makes sense right now, never the same one twice.
func _pick_spell() -> Spell:
	var pool: Array[Spell] = [Spell.BLAST, Spell.BOLT, Spell.FROST]
	if Game.player.slow_left > 0.5:
		pool = [Spell.BLAST, Spell.BOLT] # Punish a slowed dragon
	if not can_see_player():
		pool.erase(Spell.BOLT)
	if pool.size() > 1:
		pool.erase(_last)
	return pool.pick_random()


## Starts charging a spell and draws its warning.
func _begin_attack() -> void:
	_spell = _pick_spell()
	_last = _spell
	windup_time = _base_windup * float(CAST_TIME[_spell])
	super()
	model.charging = true
	model.spell_color = (COLORS[_spell] as Color).lightened(0.25)
	_targets.clear()
	var here := Game.player.body_point(global_position)
	match _spell:
		Spell.BLAST, Spell.FROST:
			_targets.append(here)
			# Two more marks, one on each side
			if elite:
				var away := (here - global_position).normalized()
				var side := away.cross(Vector3.UP) * 3.6
				_targets.append(here + side + away * 1.2)
				_targets.append(here - side + away * 1.2)
			for t in _targets:
				_mark(0, t, blast_radius if _spell == Spell.BLAST else frost_radius)
		Spell.BOLT:
			if elite:
				_mark(0, global_position, 1.4)
			else:
				var m := Game.fx.make_telegraph(2, 1.0, COLORS[_spell])
				m.scale = Vector3(0.12, 1, 11.0)
				m.material_override.set_shader_parameter("world_radius", 11.0)
				Game.fx.add_child(m)
				_marks.append(m)
				_aim_bolt()
	Sfx.play("charge", -5.0, 0.03, 1.0 / float(CAST_TIME[_spell]))


## Draws one warning circle on the ground.
func _mark(shape: int, at: Vector3, radius: float) -> void:
	var m := Game.fx.make_telegraph(shape, radius, COLORS[_spell])
	Game.fx.add_child(m)
	m.global_position = Vector3(at.x, 0.07, at.z)
	_marks.append(m)


## Keeps the bolt's warning line pointing where the mage looks.
func _aim_bolt() -> void:
	if not elite and not _marks.is_empty():
		_marks[0].global_position = Vector3(global_position.x, 0.05, global_position.z) + facing * 0.5
		_marks[0].rotation.y = rotation.y


## Charges the spell while the marks follow the dragon, then lock.
func _windup(delta: float) -> void:
	var f := state_t / windup_time
	model.charge = f
	if _spell == Spell.BOLT:
		if f < 0.8:
			_face(to_player(), delta, 6.0)
		_aim_bolt()
	else:
		if f < lock_at:
			var drift := Game.player.body_point(_targets[0]) - _targets[0]
			drift *= 1.0 - exp(-4.5 * delta)
			for i in _targets.size():
				_targets[i] += drift
		_face(_targets[0] - global_position, delta, 5.0)
		for i in _marks.size():
			_marks[i].global_position = Vector3(_targets[i].x, 0.07, _targets[i].z)
		if randf() < delta * 26.0 * f:
			var a := randf() * TAU
			var t: Vector3 = _targets.pick_random()
			Game.fx.ember(t + Vector3(cos(a), 0.05, sin(a)) * blast_radius * randf(), COLORS[_spell], 3.0, 0.1, 0.6)
	for m in _marks:
		m.material_override.set_shader_parameter("progress", f)


## Lets the spell go.
func _strike() -> void:
	var targets := _targets.duplicate()
	_cancel_attack()
	_rest = cast_pause * randf_range(0.8, 1.3)
	match _spell:
		Spell.BLAST:
			for at: Vector3 in targets:
				_explode(at)
			Game.shake(0.35)
			Sfx.play("blast", -2.0)
		Spell.FROST:
			for at: Vector3 in targets:
				Game.world.spawn_frost(Vector3(at.x, 0, at.z), frost_radius, 5.5, attack_damage() * 0.18)
			Sfx.play("frost", -2.0)
		Spell.BOLT:
			Sfx.play("bolt", -3.0)
			var from := global_position + Vector3.UP * 0.9
			# A ring of ten bolts
			if elite:
				for i in 10:
					var d := facing.rotated(Vector3.UP, i * TAU / 10.0)
					Game.world.spawn_bolt(from + d * 0.7, d * bolt_speed * 0.75, attack_damage() * 0.8)
			else:
				Game.world.spawn_bolt(from + facing * 0.7, facing * bolt_speed, attack_damage() * 0.95)


## The violet blast goes off.
func _explode(target: Vector3) -> void:
	var at := Vector3(target.x, 0, target.z)
	Game.fx.burst(at + Vector3.UP * 0.3, [VoxelModel.glow(Color("c06bff")), VoxelModel.glow(Color("f3d9ff")), Color("5b2a8c")], 44, 7.5, 0.15, 1.1, 15.0, 0.9, blast_radius * 0.5)
	Game.fx.ring(at, blast_radius * 1.15, Color("e0b0ff"), 0.35)
	Game.fx.flash(at, Color("b86bff"), 6.0, 8.0, 0.35)
	if Game.player.gap_to(at) < blast_radius - 0.15:
		Game.player.hurt(attack_damage(), at, 9.0)


## Teleports to the farthest safe spot out of 14 tries.
func _blink() -> void:
	_blink_wait = 5.0
	var here := global_position
	var best := here
	var score := -INF
	for i in 14:
		var a := randf() * TAU
		var p := here + Vector3(cos(a), 0, sin(a)) * randf_range(5.0, 9.0)
		if not Arena.contains(p, 1.5) or not Arena.is_open(p, 1.0):
			continue
		var s := Game.player.gap_to(p)
		if s > score:
			score = s
			best = p
	for at: Vector3 in [here, best]:
		Game.fx.burst(at + Vector3.UP * 0.9, [VoxelModel.glow(Color("ff8ae0")), VoxelModel.glow(Color("f3d9ff")), Color("5b2a8c")], 22, 3.0, 0.12, 1.0, -1.0, 0.6, 0.3)
	Sfx.play("blink", -3.0)
	global_position = best
	reset_physics_interpolation()
	_rest = minf(_rest, 0.35)


## Drops the spell and removes its warnings.
func _cancel_attack() -> void:
	model.charging = false
	model.charge = 0.0
	for m in _marks:
		m.queue_free()
	_marks.clear()
	if state == State.WINDUP and state_t < windup_time:
		_rest = cast_pause
