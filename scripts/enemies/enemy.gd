class_name Enemy
extends CharacterBody3D
## Shared behaviour for everything that marches on the dragon:
## health, armour, burning, knockback, blessings, steering, and the enter -> move -> attack rhythm.
## Each soldier type overrides _think() and its attack hooks. Elites also get _wants_special() and _special().

enum State { ENTER, MOVE, WINDUP, RECOVER, STAGGER, SPECIAL, STUNNED, FEAR, DEAD } ## what a soldier is doing right now

## What an elite is called, as [men, women], and the names of each.
const TITLES := {
	&"footman": ["Sergeant", "Sergeant"],
	&"knight": ["Ser", "Dame"],
	&"archer": ["Marksman", "Markswoman"],
	&"mage": ["Magister", "Magistra"],
	&"ranger": ["Pathfinder", "Pathfinder"],
	&"cleric": ["Warpriest", "Warpriestess"],
}
## Names for elites: men first, then women.
const NAMES: Array[Array] = [
	["Aldric", "Ambrose", "Anselm", "Barrow", "Bram", "Brask", "Corwin", "Dunn", "Edmure", "Finch", "Garrick", "Harrow", "Mott", "Odo", "Osric", "Quill", "Silvan", "Tobin", "Ulfric", "Vael"],
	["Beatrix", "Brienne", "Elowen", "Greta", "Hesper", "Hild", "Isolde", "Kestrel", "Lark", "Maud", "Merrin", "Orsolya", "Rowena", "Sable", "Sigrid", "Thessaly", "Una", "Wren", "Yarrow", "Ysolt"],
]

@export_group("Stats")
@export var display_name := "Soldier" ## shown on the soldier's bar
@export var max_health := 30.0 ## before wave scaling
@export var move_speed := 3.0 ## metres per second
@export var damage := 8.0 ## per hit, before wave scaling
@export_range(0, 0.9) var armor := 0.0 ## Reduces claws, tail, bite and lunge. Fire ignores armour.
@export var fire_taken := 1.0 ## Metal cooks (above 1), warded robes do not (below 1).
@export var body_radius := 0.38 ## how wide the soldier is
@export var weight := 1.0 ## Heavier enemies are pushed less.

@export_group("Attack")
@export var attack_range := 1.5 ## how close it must be to attack
@export var windup_time := 0.5 ## seconds of warning before a hit
@export var recover_time := 0.7 ## seconds of rest after a hit
@export var needs_token := true ## Only a few melee attackers may swing at the same time.
@export var special_every := 7.0 ## Seconds between an elite's special attacks.

var health := 30.0 ## current health
var state := State.ENTER ## current state
var state_t := 0.0 ## seconds in that state
var elite := false ## tougher, with a name and a special attack
var woman := false ## which look and name to use
var title := "" ## Elites have names.
var entry_point := Vector3.ZERO ## where to go when first entering
var facing := Vector3(0, 0, 1) ## direction it looks
var show_bar := 0.0 ## seconds the health bar stays visible

var model: SoldierModel ## the drawn body

var _knock := Vector3.ZERO ## push from a hit
var _slam := 0.0 ## damage waiting if thrown into stone
var _burn_t := 0.0 ## seconds of burning left
var _burn_dps := 0.0 ## burning damage per second
var _burn_tick := 0.0 ## time until burning hurts again
var _steer_dir := Vector3.ZERO ## direction chosen by steer()
var _steer_t := 0.0 ## time until steer() looks again
var _flash := 0.0 ## white flash when hit
var _has_token := false ## holds permission to attack
var _orbit := 1.0 ## circles this way: 1 or -1
var _lost_t := 0.0 ## seconds spent outside the walls
var _special_wait := 0.0 ## time until the next special attack
var _backing := 0.0 ## how long an elite has been making room for its special
var _slow_t := 0.0 ## seconds of slowness left
var _slow_factor := 1.0 ## speed while slowed
var _bless_t := 0.0 ## seconds of blessing left
var _rally_t := 0.0 ## seconds of rally left
var _stun_for := 1.5 ## length of a stun
var _fear_for := 0.0 ## length of a fright
var _fire_sum := 0.0 ## fire damage not shown yet
var _fire_show := 0.0 ## time until it is shown


## Joins the fight with a random look, and a name if elite.
func _ready() -> void:
	add_to_group("enemies")
	# Bumps into stone, but not into other soldiers
	collision_layer = 2
	collision_mask = 1
	health = max_health
	_orbit = [-1.0, 1.0].pick_random()
	_steer_t = randf() * 0.15
	_special_wait = randf_range(0.6, 2.0)
	model = SoldierModel.new()
	add_child(model)
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	woman = randf() < 0.5
	model.build(_model_kind(), elite, woman)
	if elite:
		model.scale *= 1.32
		body_radius *= 1.32
		var who := 1 if woman else 0
		title = "%s %s" % [TITLES[_model_kind()][who], NAMES[who].pick_random()]


## Which SoldierModel to build. Overridden per type.
func _model_kind() -> StringName:
	return &"footman"


## Called by WaveDirector before the enemy enters the tree.
func empower(health_mult: float, damage_mult: float, make_elite: bool) -> void:
	max_health *= health_mult
	damage *= damage_mult
	if make_elite:
		elite = true
		max_health *= 2.8
		damage *= 1.15
		weight *= 1.8
		attack_range *= 1.2


## False once dead.
func is_alive() -> bool:
	return state != State.DEAD


# --- frame loop --------------------------------------------------------------------------------

## Runs 60 times a second: timers, then the current state, then movement.
func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	state_t += delta
	# Failsafe: nobody may stay lost outside the walls, or the wave would never end.
	_lost_t = 0.0 if _inside() else _lost_t + delta
	if _lost_t > 16.0:
		_lost_t = 0.0
		global_position = entry_point
		reset_physics_interpolation()
	show_bar = maxf(show_bar - delta, 0.0)
	_special_wait -= delta
	_slow_t = maxf(_slow_t - delta, 0.0)
	_bless_t = maxf(_bless_t - delta, 0.0)
	_rally_t = maxf(_rally_t - delta, 0.0)
	_show_fire(delta)
	_update_burn(delta)
	if state == State.DEAD:
		return

	var player := Game.player
	var move := Vector3.ZERO
	# The dragon is dead: stop fighting and cheer
	if not player.alive:
		_drop_token()
		if state == State.WINDUP or state == State.SPECIAL:
			_cancel_attack()
			_enter(State.MOVE)
		model.cheer = true
	else:
		match state:
			# Walk in through a gate
			State.ENTER:
				var to := _way_in() - global_position
				to.y = 0.0
				move = to.normalized() * move_speed * 1.15
				_face(to, delta, 10.0)
				# Melee soldiers met at the gate fight at the gate.
				var met := needs_token and state_t > 0.5 and player.gap_to(global_position) < 2.6
				if met or (_inside() and global_position.distance_to(entry_point) < 0.6) or (_inside() and state_t > 5.0):
					_enter(State.MOVE)
			# Knocked outside: come back in
			State.MOVE when not _inside() and player.gap_to(global_position) > 2.8:
				_enter(State.ENTER)
			# Free to act: special attack, or think and move
			State.MOVE:
				if elite and _special_wait <= 0.0 and _inside() and _wants_special():
					_special_wait = special_every
					_enter(State.SPECIAL)
					_begin_special()
				elif elite and needs_token and _special_wait <= 0.0 and _backing < 1.1 and player.gap_to(global_position) < 2.6:
					# Too close for the big move: give ground first, still facing you
					_backing += delta
					_face(to_player(), delta, 10.0)
					move = steer(-to_player()) * move_speed * 0.9
				else:
					if _special_wait > 0.0:
						_backing = 0.0
					move = _think(delta)
			# About to hit
			State.WINDUP:
				_windup(delta)
				if state == State.WINDUP and state_t >= windup_time:
					_strike()
					_drop_token()
					_enter(State.RECOVER)
			# Elite special attack
			State.SPECIAL:
				move = _special(delta)
			# Catching breath
			State.RECOVER:
				if state_t >= recover_time:
					_enter(State.MOVE)
			# Knocked off balance
			State.STAGGER:
				if state_t >= STAGGER_TIME:
					_enter(State.MOVE)
			# Seeing stars
			State.STUNNED:
				if randf() < delta * 9.0:
					Game.fx.ember(global_position + Vector3(randf_range(-0.4, 0.4), 1.9, randf_range(-0.4, 0.4)), Color("ffe27a"), 0.4, 0.1, 0.5)
				if state_t >= _stun_for:
					_enter(State.MOVE)
			# Running away
			State.FEAR:
				move = _flee(delta)
				if state_t >= _fear_for:
					_enter(State.MOVE)

	var pace := speed_mult()
	_knock = _knock.move_toward(Vector3.ZERO, 32.0 * delta)
	# A big body shoulders people aside instead of standing in them.
	var gap := player.gap_to(global_position) - body_radius
	if gap < 0.0 and player.alive and state != State.SPECIAL:
		var out := global_position - player.body_point(global_position)
		out.y = 0.0
		move += out.normalized() * minf(-gap * 9.0, 6.0)
	var flat := Vector3(velocity.x, 0, velocity.z)
	var target := move * pace + _knock
	if state == State.SPECIAL:
		flat = move + _knock * 0.2
	else:
		flat = flat.move_toward(target, (90.0 if _knock.length() > 0.5 else 26.0) * delta)
	velocity = flat
	var was_thrown := _knock.length()
	move_and_slide()
	global_position.y = 0.0
	if not Arena.chasms.is_empty() and _at_the_edge():
		return
	# Thrown hard into a wall
	if was_thrown > 6.0 and is_on_wall() and _slam > 0.0:
		_hit_stone()
	# Match the legs to the real speed
	model.pace = (flat - _knock).length() / model.scale.x
	model.speed_ratio = clampf((flat - _knock).length() / maxf(move_speed, 0.1), 0.0, 1.3) if state != State.STAGGER and state != State.STUNNED else 0.0


## Updates the hit flash and the burning, frozen, blessed and rallied glow.
func _process(delta: float) -> void:
	_flash = maxf(_flash - delta * 7.0, 0.0)
	var m := model.material
	m.set_shader_parameter("flash", _flash * 0.8)
	m.set_shader_parameter("heat", clampf(_burn_t * 1.5, 0.0, 1.0) * (1.0 if fire_taken <= 1.0 else 1.9))
	m.set_shader_parameter("chill", clampf(_slow_t * 2.0, 0.0, 1.0))
	var aura := 0.0
	if _bless_t > 0.0:
		aura = clampf(_bless_t * 2.0, 0.0, 1.0)
		m.set_shader_parameter("aura_color", Color("ffe08a"))
	elif _rally_t > 0.0:
		aura = clampf(_rally_t * 2.0, 0.0, 1.0)
		m.set_shader_parameter("aura_color", Color("ff6a4a"))
	m.set_shader_parameter("aura", aura)


## Switches to another state.
func _enter(s: State) -> void:
	if state == State.DEAD:
		return # Cinder Hide can kill an attacker in the middle of its own swing
	state = s
	state_t = 0.0
	model.set_pose(s)
	model.running = false
	model.crouch = 0.0


# --- getting in --------------------------------------------------------------------------------

## True inside the arena walls.
func _inside() -> bool:
	return Arena.contains(global_position, 0.2)


## Next point on the way into the arena. Outside, that means lining up with the nearest gate first.
func _way_in() -> Vector3:
	if _inside():
		return entry_point
	var gate: Dictionary = Arena.gates[0]
	for g in Arena.gates:
		if global_position.distance_to(g["at"]) < global_position.distance_to(gate["at"]):
			gate = g
	var at: Vector3 = gate["at"]
	var out: Vector3 = gate["out"]
	# How far to the side of the gate it stands
	var off_lane := (global_position - at).dot(out.cross(Vector3.UP))
	if absf(off_lane) > Arena.GATE_HALF - body_radius:
		return at + out * 2.6
	return at - out * 1.5


# --- lava --------------------------------------------------------------------------------------

## Soldiers stop at the rim of a chasm, unless something is throwing them. Returns true if they fell in.
func _at_the_edge() -> bool:
	if model.hop > 0.2:
		return false
	var gap := Arena.lava_gap(global_position)
	if gap > 0.12:
		return false
	if _knock.length() > 1.5 and gap < 0.0:
		_fall_in()
		return true
	# Step back to solid ground, straight away from the nearest middle.
	var best := Arena.chasms[0]
	for c in Arena.chasms:
		if Arena.chasm_edge(global_position, c) < Arena.chasm_edge(global_position, best):
			best = c
	var out := global_position - Vector3(best.x, 0, best.y)
	out.y = 0.0
	if _knock.length() <= 1.5:
		global_position += out.normalized() * (0.13 - gap)
	return false


## Dies in the lava, with a splash.
func _fall_in() -> void:
	state = State.DEAD
	_drop_token()
	_cancel_attack()
	remove_from_group("enemies")
	collision_layer = 0
	Game.kills += 1
	var at := global_position
	Game.pop(at + Vector3.UP * 1.9, "Into the lava!", Color("ffb35c"), elite)
	Game.fx.burst(at + Vector3.UP * 0.1, [VoxelModel.glow(Color("ff8a2a")), VoxelModel.glow(Color("ffd070")), VoxelModel.glow(Color("d8361f"))], 34, 5.5, 0.15, 1.5, 13.0, 0.9, 0.35)
	Game.fx.flash(at, Color("ff7a2a"), 4.0, 5.0, 0.5)
	Sfx.play("lava", -3.0, 0.1)
	Game.shake(0.2)
	model.set_pose(State.FEAR)
	model.material.set_shader_parameter("heat", 2.0)
	var tw := create_tween()
	tw.tween_property(model, "position:y", -2.6 * model.scale.x, 0.7).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
	Game.enemy_killed.emit(self)


# --- behaviour hooks ---------------------------------------------------------------------------

## Decides movement while free to act. Returns the desired velocity.
func _think(delta: float) -> Vector3:
	var to := to_player()
	var dist := Game.player.gap_to(global_position)
	_face(to, delta, 9.0)
	# Close enough and allowed to attack
	if dist <= attack_range * 0.8 and _take_token():
		_begin_attack()
		return Vector3.ZERO
	if dist <= attack_range * 0.7:
		return Vector3.ZERO
	if needs_token and not _has_token and dist < 2.8 and not Game.world.token_free():
		# No opening: circle instead of piling in.
		var tangent := to.normalized().cross(Vector3.UP) * _orbit
		var hold := to.normalized() * clampf(dist - 2.2, -1.0, 1.0)
		return steer(tangent * 0.8 + hold) * move_speed * 0.55
	return steer(to) * move_speed


## Starts the warning before a hit.
func _begin_attack() -> void:
	_enter(State.WINDUP)


## Runs every frame of the wind-up.
func _windup(delta: float) -> void:
	if state_t < windup_time * 0.6:
		_face(to_player(), delta, 7.0)


## The moment the attack lands.
func _strike() -> void:
	pass


## The attack was interrupted or the target is gone. Must clean up any ground warnings.
func _cancel_attack() -> void:
	pass


## Elites only: is now a good moment for the special attack?
func _wants_special() -> bool:
	return false


## Starts the special attack.
func _begin_special() -> void:
	pass


## Runs every frame of the special. Returns the desired velocity. Call _enter() to leave it.
func _special(_delta: float) -> Vector3:
	_enter(State.MOVE)
	return Vector3.ZERO


const HEADINGS: Array[float] = [0.0, 0.45, -0.45, 0.9, -0.9, 1.35, -1.35, 1.9, -1.9, 2.6] ## turns that steer() tries, nearest first


# --- helpers -----------------------------------------------------------------------------------

## From here to the nearest part of the dragon's body.
func to_player() -> Vector3:
	var d := Game.player.body_point(global_position) - global_position
	d.y = 0.0
	return d


## Slowed, rallied, or hurrying across a big arena to reach the fight.
func speed_mult() -> float:
	var m := (_slow_factor if _slow_t > 0.0 else 1.0) * (1.35 if _rally_t > 0.0 else 1.0)
	if Arena.tier > 0 and Game.player.gap_to(global_position) > 8.0:
		m *= 1.0 + 0.14 * Arena.tier
	return m


## Damage per hit, higher when rallied.
func attack_damage() -> float:
	return damage * (1.2 if _rally_t > 0.0 else 1.0)


## Turns smoothly toward a direction.
func _face(dir: Vector3, delta: float, rate: float) -> void:
	if dir.length_squared() < 0.001:
		return
	rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-rate * delta))
	facing = Vector3(sin(rotation.y), 0, cos(rotation.y))


## Hits the player if any part of the dragon is inside a wedge in front of this enemy.
func _melee_hit(reach: float, half_angle: float, amount: float, knock: float) -> bool:
	var dist := Game.player.gap_to(global_position)
	if dist > reach:
		return false
	if dist > 0.2 and facing.angle_to(to_player()) > half_angle:
		return false
	return Game.player.hurt(amount, global_position, knock, self)


## Turns a wish direction into one that avoids stone, lava, standing fire and other soldiers.
## Looks along several headings and takes the one that gets closest to the wish with room to walk.
func steer(wish: Vector3) -> Vector3:
	if wish.length_squared() < 0.0001:
		return Vector3.ZERO
	_steer_t -= get_physics_process_delta_time()
	if _steer_t <= 0.0:
		_steer_t = 0.10
		var dir := wish.normalized()
		var best := dir
		var top := -INF
		for turn: float in HEADINGS:
			var d := dir.rotated(Vector3.UP, turn * _orbit)
			var room := _room(d, 1.9 + body_radius)
			# Going the same way as a moment ago is worth a little: no dithering at corners.
			var score := cos(turn) + 1.5 * minf(room, 1.0) + 0.25 * d.dot(_steer_dir)
			if score > top:
				top = score
				best = d
			if turn == 0.0 and room >= 1.0:
				break
		# Keep a little space from other soldiers
		var push := Vector3.ZERO
		for other: Enemy in Game.world.living_enemies():
			if other == self:
				continue
			var gap := global_position - other.global_position
			gap.y = 0.0
			var want := body_radius + other.body_radius + 0.35
			var g := gap.length()
			if g < want and g > 0.001:
				push += gap / g * (1.0 - g / want)
		_steer_dir = (best + push * 1.5).limit_length(1.0)
	return _steer_dir


## How much of a step in this direction is free, 0..1. Checks both shoulders, not just the middle.
func _room(dir: Vector3, far: float) -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP * 0.4
	var side := dir.cross(Vector3.UP) * body_radius * 0.9
	var free := 1.0
	for off: Vector3 in [side, -side]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + off, from + off + dir * far, 1))
		if hit:
			free = minf(free, (hit.position as Vector3).distance_to(from + off) / far)
	# Lava and standing fire count as blocked
	if not Arena.chasms.is_empty() and Arena.lava_gap(global_position + dir * far * 0.7) < 0.35:
		free = minf(free, 0.15)
	if not FlameWall.burning.is_empty() and FlameWall.between(global_position, global_position + dir * far):
		free = minf(free, 0.1)
	return free


## True if no stone is between this soldier and the dragon.
func can_see_player() -> bool:
	return _clear_line(Game.player.body_point(global_position))


## True if no stone is in the way to a point.
func _clear_line(to: Vector3) -> bool:
	var a := global_position + Vector3.UP * 0.7
	var b := Vector3(to.x, 0.7, to.z)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


## Asks for permission to attack. True if granted.
func _take_token() -> bool:
	if not needs_token or _has_token:
		return true
	_has_token = Game.world.take_token()
	return _has_token


## Gives the permission back so someone else can attack.
func _drop_token() -> void:
	if _has_token:
		_has_token = false
		Game.world.return_token()


# --- help from friends -------------------------------------------------------------------------

## Healed by a cleric.
func mend(amount: float) -> void:
	if state == State.DEAD:
		return
	var before := health
	health = minf(health + amount, max_health)
	show_bar = 4.0
	Game.pop(global_position + Vector3.UP * 2.0, "+%d" % roundi(health - before), Color("b8f07a"))
	Game.fx.burst(global_position + Vector3.UP, [VoxelModel.glow(Color("d8ffb0")), VoxelModel.glow(Color("ffe9a0"))], 8, 1.2, 0.09, 0.8, -1.8, 0.8, 0.35)


## Damage taken is cut by 45% while blessed.
func bless(seconds: float) -> void:
	_bless_t = maxf(_bless_t, seconds)


## True while blessed.
func is_blessed() -> bool:
	return _bless_t > 0.0


## Faster and harder-hitting for a while.
func rally(seconds: float) -> void:
	_rally_t = maxf(_rally_t, seconds)


# --- damage ------------------------------------------------------------------------------------

const PHYSICAL: Array[StringName] = [&"claw", &"tail", &"lunge", &"bite", &"gust"] ## blocked by armour
const FIERY: Array[StringName] = [&"fire", &"burn", &"pyre"] ## changed by fire_taken
const STAGGER_TIME := 0.55 ## seconds off balance


## kind: &"claw", &"tail", &"lunge", &"bite", &"gust", &"thorns", &"pyre", &"stone",
## &"fire" (direct blast) or &"burn" (lingering flames).
## `slam` is how much hitting a wall would hurt if this push throws them into one.
## `stagger` knocks them out of whatever they were doing. Elites shrug off half of those.
func take_damage(amount: float, kind: StringName, push := Vector3.ZERO, critical := false, slam := 0.0, stagger := false) -> void:
	if state == State.DEAD:
		return
	var physical := kind in PHYSICAL
	# Armour stops part of a physical hit, and only half as well against a bite
	if physical:
		amount *= 1.0 - armor * (0.5 if kind == &"bite" else 1.0)
	elif kind in FIERY:
		amount *= fire_taken
	if _bless_t > 0.0:
		amount *= 0.55
	health -= amount
	show_bar = 4.0
	var at := global_position + Vector3.UP * 0.9
	if physical:
		_flash = 1.0
		_knock += push / weight
		_slam = slam
		Game.pop(global_position + Vector3.UP * 1.9, str(roundi(amount)), Color("ffd24a") if critical else Color("fff1cf"), critical)
		if kind == &"claw" or kind == &"tail":
			Game.fx.blood(at, push, 1.0 if armor < 0.2 else 0.6)
		elif kind == &"bite":
			Game.fx.blood(at, push, 2.4)
		# Sparks off metal
		if armor > 0.2 and kind != &"gust":
			Game.fx.burst(at, [VoxelModel.glow(Color("fff2b0"), 0.8), Color("aebccb"), Color("7b8aa0")], 5, 4.5, 0.08)
			Sfx.play("clang", -7.0)
		# The wing blast always breaks an attack. Everything else needs Rattling Blows and some luck.
		if kind == &"gust" or (stagger and (not elite or randf() < 0.5)):
			_interrupt(State.STAGGER)
			if kind != &"gust":
				Sfx.play("stagger", -5.0, 0.1)
	else:
		_knock += push / weight * 0.35
		# Add up breath damage, _show_fire() displays it
		if kind == &"fire":
			_fire_sum += amount
			_flash = maxf(_flash, 0.35)
		elif kind != &"burn":
			_flash = 0.8
			Game.pop(global_position + Vector3.UP * 1.9, str(roundi(amount)), Color("ffb35c"))
	if health <= 0.0:
		_die(push)


## Breaks off an attack and does something involuntary instead.
func _interrupt(into: State) -> void:
	if state == State.DEAD or state == State.STUNNED:
		return
	_cancel_attack()
	_drop_token()
	_enter(into)


## Seen something eaten. Runs from the dragon for a while, elites half as long.
func frighten(seconds: float) -> void:
	if state == State.DEAD or state == State.STUNNED:
		return
	_fear_for = seconds * (0.5 if elite else 1.0) * randf_range(0.9, 1.1)
	_interrupt(State.FEAR)


## Runs away from the dragon, weaving a little.
func _flee(delta: float) -> Vector3:
	var away := -to_player().normalized().rotated(Vector3.UP, _orbit * 0.35 * sin(state_t * 5.0))
	_face(away, delta, 14.0)
	return steer(away) * move_speed * 1.3


## Damage from standing in fire adds up quietly and is shown four times a second.
func _show_fire(delta: float) -> void:
	_fire_show -= delta
	if _fire_sum <= 0.0 or _fire_show > 0.0:
		return
	_fire_show = 0.25
	var hot := fire_taken > 1.0
	Game.pop(global_position + Vector3.UP * 1.9, str(maxi(roundi(_fire_sum), 1)), Color("ffe08a") if hot else (Color("ffb35c") if fire_taken >= 1.0 else Color("b89a90")), hot)
	Sfx.play("sizzle", -13.0, 0.15)
	_fire_sum = 0.0


## Smashed into stone: takes the extra damage.
func _hit_stone() -> void:
	var hurt_by := _slam
	_slam = 0.0
	_knock = Vector3.ZERO
	Game.fx.burst(global_position + Vector3.UP * 0.8, [Color("8e8698"), Color("575170"), Color("d8d0dc")], 12, 4.0, 0.11)
	Sfx.play("slam", -4.0)
	Game.shake(0.15)
	take_damage(hurt_by, &"stone")


## Slows this soldier for a while.
func slow(factor: float, seconds: float) -> void:
	_slow_factor = factor
	_slow_t = maxf(_slow_t, seconds)


## Sets this enemy alight. Being caught again refreshes the timer.
func ignite(dps: float, seconds: float) -> void:
	if _burn_t <= 0.0:
		_burn_tick = 0.25
		Sfx.play("ignite", -12.0, 0.2, 1.4)
	_burn_dps = maxf(dps, _burn_dps)
	_burn_t = seconds


## True while on fire.
func is_burning() -> bool:
	return _burn_t > 0.0


## Deals burning damage twice a second and gives off embers.
func _update_burn(delta: float) -> void:
	if _burn_t <= 0.0:
		_burn_dps = 0.0
		return
	_burn_t -= delta
	var cols := DragonModel.fire_colors(Game.player.rank(&"flame"))
	if randf() < delta * 22.0:
		Game.fx.ember(global_position + Vector3(randf_range(-0.3, 0.3), randf_range(0.4, 1.5), randf_range(-0.3, 0.3)), cols[randi() % 3], 3.0, 0.13, 0.55)
	_burn_tick -= delta
	if _burn_tick <= 0.0:
		_burn_tick += 0.5
		var amount := _burn_dps * 0.5
		Game.pop(global_position + Vector3.UP * 1.5, str(maxi(roundi(amount * fire_taken), 1)), cols[2])
		take_damage(amount, &"burn")


## Falls apart, and tells the rest of the game.
func _die(push: Vector3) -> void:
	state = State.DEAD
	_drop_token()
	_cancel_attack()
	remove_from_group("enemies")
	collision_layer = 0
	Game.kills += 1
	var at := global_position + Vector3.UP * 0.8
	var colors := model.gore_colors()
	if _burn_t > 0.0:
		colors = colors + [VoxelModel.glow(Color("ff8a2a")), Color("2c2338")]
	else:
		Game.fx.blood(at, push if push.length() > 0.1 else Vector3.FORWARD, 1.4)
	Game.fx.burst(at, colors, 40 if elite else 24, 5.0 + minf(push.length(), 12.0) * 0.25, 0.12 if elite else 0.09, 1.0, 16.0, 1.1, 0.4)
	if elite:
		Game.fx.ring(global_position, 3.0, Color("ffd24a"), 0.5)
		Game.shake(0.4)
	Sfx.play("die", -4.0, 0.15)
	Game.enemy_killed.emit(self)
	queue_free()
