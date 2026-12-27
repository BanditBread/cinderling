class_name Dragon
extends CharacterBody3D
## The player: claws, a fire meter and a lunge from the start, a bite from level 10,
## a wing blast from level 20 and a wall of flame from level 40.
##
## Body and head turn separately. The body follows your feet, the head follows the mouse,
## and claws and fire go where the head looks.
## Tune the base numbers in the Inspector on res://scenes/dragon.tscn.
##
## The hitbox is a capsule from rump to head, measured from the same numbers the body is drawn with.
## Press F3 in game to see it.

signal evolved(id: StringName) ## an upgrade was just taken

@export_group("Body")
@export var base_health := 100.0 ## at level 1
@export var base_speed := 5.6 ## metres per second
@export var health_per_level := 3.0 ## max health gained each level
@export var health_per_form := 25.0 ## extra max health for each new form
@export var armor_per_form := 0.03 ## damage taken drops by this share per form
@export var might_per_level := 0.015 ## damage bonus per level
@export var might_per_form := 0.10 ## extra damage bonus per form

@export_group("Claws (left mouse)")
@export var claw_damage := 20.0 ## per swipe
@export var claw_range := 1.0 ## how far past the nose a swipe reaches
@export_range(30, 180) var claw_arc_degrees := 125.0 ## how wide a swipe is
@export var claw_cooldown := 0.40 ## seconds between swipes
@export var claw_knockback := 6.0 ## how hard a swipe pushes

@export_group("Fire breath (right mouse)")
@export var fire_capacity := 100.0 ## size of the fire bar
@export var fire_drain := 36.0 ## per second while breathing
@export var fire_regrowth := 9.0 ## per second, after a short pause
@export var fire_per_kill := 8.0 ## fire gained for each kill
@export var breath_length := 5.2 ## measured from the mouth
@export var breath_width := 1.5 ## how wide the blast is
@export var breath_damage := 34.0 ## per second, for as long as an enemy stands in the blast
@export var burn_damage := 9.0 ## per second on top, while alight
@export var burn_time := 3.0 ## counted from the moment they leave the blast
@export var breath_body_turn := 40.0 ## degrees per second the body can turn while breathing
@export var breath_head_turn := 120.0 ## degrees per second the head can sweep while breathing

@export_group("Lunge (space)")
@export var lunge_distance := 4.6 ## metres covered
@export var lunge_time := 0.20 ## seconds it lasts
@export var lunge_cooldown := 1.5 ## seconds before the next one

@export_group("Bite (Q, level 10)")
@export var bite_damage := 60.0 ## to the main target, neighbours take less
@export var bite_heal := 16.0 ## health restored if it lands
@export var bite_heal_percent := 0.05 ## plus this share of max health
@export var bite_cooldown := 5.0 ## seconds before the next one

@export_group("Wing blast (E, level 20)")
@export var gust_radius := 5.0 ## measured from the body
@export var gust_damage := 16.0 ## to everyone in range
@export var gust_push := 20.0 ## how hard it throws them
@export var gust_cooldown := 8.0 ## seconds before the next one

@export_group("Flame wall (F, level 40)")
@export var wall_length := 8.0 ## end to end
@export var wall_seconds := 5.0 ## how long it burns
@export var wall_damage := 40.0 ## per second to anyone standing in it
@export var wall_range := 7.0 ## how far past the nose it can be raised
@export var wall_cooldown := 14.0 ## seconds before the next one

const FIRE_START_COST := 10.0 ## least fire needed to start breathing
const REGROW_DELAY := 0.7 ## seconds before the fire bar starts refilling
const HEAD_LIMIT := 1.25 ## how far the head can turn away from the body, in radians
const BREATH_LIMIT := 0.90 ## the same while breathing fire

# One number per upgrade rank. The first is for "not taken yet".
const STAGGER_CHANCE: Array[float] = [0.0, 0.15, 0.30, 0.45, 0.60] ## Rattling Blows: chance to stagger
const FEAR_CHANCE: Array[float] = [0.0, 0.4, 0.7, 1.0] ## Dread Maw: chance that a killing bite scares others
const FEAR_RADIUS: Array[float] = [0.0, 5.5, 6.5, 7.5] ## Dread Maw: how far the fear spreads
const FEAR_SECONDS: Array[float] = [0.0, 1.2, 1.6, 2.0] ## Dread Maw: how long they flee
const RAM_DAMAGE: Array[float] = [0.0, 30.0, 45.0, 65.0, 90.0] ## Battering Lunge: damage
const RAM_PUSH: Array[float] = [0.0, 9.0, 12.0, 14.0, 16.0] ## Battering Lunge: knockback

var level := 1 ## same as the wave number
var stage := 0 ## form, 0 (Hatchling) to 5 (Elder Dragon)
var ranks := {} ## upgrades taken: id -> rank
var max_health := 100.0 ## full health
var health := 100.0 ## current health
var max_fire := 100.0 ## full fire bar
var fire := 100.0 ## current fire
var armor := 0.0 ## share of damage blocked
var size := 1.0 ## body scale
var might := 1.0 ## damage multiplier from level and form
var alive := true ## false once dead
var controllable := false ## false in menus and while molting
var invulnerable := false ## true while molting

# 0..1, for the HUD
var lunge_ready := 1.0 ## lunge
var bite_ready := 1.0 ## bite
var gust_ready := 1.0 ## wing blast
var wall_ready := 1.0 ## flame wall

var aim := Vector3(0, 0, 1) ## direction from the body to the mouse
var breathing := false ## true while fire is coming out
var slow_left := 0.0 ## seconds of frost slow remaining

# Final numbers, worked out in recalculate()
var _speed := 0.0 ## running speed
var _claw_dmg := 0.0 ## claw damage
var _claw_cd := 0.0 ## seconds between swipes
var _reach := 0.0 ## how far claws reach from the centre
var _nose := 1.5 ## centre to nose
var _neck_at := 0.4 ## centre to neck
var _rump := 0.5 ## centre to rump
var _half_width := 0.4 ## half the body's width
var _breath_dps := 0.0 ## breath damage per second
var _breath_width := 1.5 ## width of the blast
var _breath_len := 5.2 ## length of the blast
var _burn_dps := 0.0 ## burning damage per second
var _regrow := 0.0 ## fire refilled per second
var _kill_fire := 0.0 ## fire gained per kill
var _lunge_dist := 0.0 ## lunge distance
var _lunge_cd := 0.0 ## seconds between lunges
var _push := 1.0 ## knockback multiplier
var _slam := 0.0 ## damage from being thrown into stone
var _crit := 0.0 ## chance to hit twice as hard
var _regen := 0.0 ## health regrown per second
var _thorns := 0.0 ## damage returned to melee attackers
var _stagger := 0.0 ## chance to stagger
var _pyre_damage := 0.0 ## damage of a Pyre Heart burst
var _pyre_radius := 0.0 ## size of a Pyre Heart burst

# Timers and state that change during a fight
var _claw_timer := 0.0 ## time until the next swipe
var _claw_hit_in := -1.0 ## time until the swipe connects, below 0 when idle
var _claw_yaw := 0.0 ## direction of the current swipe
var _look_yaw := 0.0 ## world direction of the head
var _yaw_before := 0.0 ## body direction last frame
var _lunge_t := 0.0 ## time left in the current lunge
var _lunge_dir := Vector3.ZERO ## direction of the lunge
var _lunge_wait := 0.0 ## time until the next lunge
var _lunge_hits := {} ## who and what this lunge already hit
var _regrow_pause := 0.0 ## time until fire starts refilling
var _breath_tick := 0.0 ## time until fire damages again
var _breath_reach := 0.0 ## how far the blast reaches right now
var _bite_wait := 0.0 ## time until the next bite
var _bite_hit_in := -1.0 ## time until the bite connects
var _gust_wait := 0.0 ## time until the next wing blast
var _gust_hit_in := -1.0 ## time until the wing blast goes off
var _wall_wait := 0.0 ## time until the next flame wall
var _grace := 0.0 ## brief protection after a hit
var _grace_amount := 0.0 ## size of the hit that started the protection
var _knock := Vector3.ZERO ## push from being hit
var _empty_lock := false ## out of fire: release the button before trying again
var _trail := 0.0 ## time until the next lunge spark
var _wade := 0.0 ## time until coins scatter again
var _ramming := false ## this lunge deals damage
var _last_fire := Vector3.INF ## where the lunge's fire trail last reached
var _slow_factor := 1.0 ## speed while chilled, as a share of normal
var _pyres: Array[Vector3] = [] ## places where a Pyre Heart burst is about to happen
var _pyre_wait := 0.0 ## time until the next of those bursts
var _regen_bank := 0.0 ## part of a health point saved up by regeneration

@onready var model: DragonModel = $Model ## the drawn body
@onready var shape: CollisionShape3D = $CollisionShape3D ## collision with walls
@onready var flames: CPUParticles3D = $Flames ## fire particles
@onready var smoke: CPUParticles3D = $Smoke ## smoke particles
@onready var fire_light: OmniLight3D = $FireLight ## glow cast by the breath
@onready var aim_ring: MeshInstance3D = $AimRing ## arrow ring around the feet


## Registers as the player and starts with full health and fire.
func _ready() -> void:
	Game.player = self
	shape.shape = shape.shape.duplicate()
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Fire and the aim ring are placed by hand each frame, so they don't follow the body
	for p: CPUParticles3D in [flames, smoke]:
		p.top_level = true
		p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	aim_ring.top_level = true
	aim_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fire_light.top_level = true
	fire_light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	recalculate()
	health = max_health
	fire = max_fire
	Game.enemy_killed.connect(_on_enemy_killed)


## Rank taken in an upgrade, 0 if none.
func rank(id: StringName) -> int:
	return int(ranks.get(id, 0))


## True once the bite is unlocked.
func has_bite() -> bool:
	return level >= UpgradeDB.BITE_LEVEL


## True once the wing blast is unlocked.
func has_gust() -> bool:
	return level >= UpgradeDB.GUST_LEVEL


## True once the flame wall is unlocked.
func has_wall() -> bool:
	return level >= UpgradeDB.WALL_LEVEL


# --- the body as a target ----------------------------------------------------------------------

## Direction the body faces.
func forward() -> Vector3:
	return Vector3(sin(rotation.y), 0, cos(rotation.y))


## Where the head is looking. Claws and fire go this way.
func look() -> Vector3:
	return Vector3(sin(_look_yaw), 0, cos(_look_yaw))


## Where the neck leaves the shoulders. Fire is measured from here, so it bends with the head.
func throat() -> Vector3:
	return global_position + forward() * _neck_at


## Half the width of the hitbox.
func radius() -> float:
	return _half_width


## The two ends of the hitbox capsule's core line.
func spine() -> PackedVector3Array:
	var f := forward()
	return PackedVector3Array([
		global_position - f * maxf(_rump - _half_width * 0.5, 0.0),
		global_position + f * maxf(_nose - _half_width * 1.2, 0.0)])


## The point along the body closest to `from`.
func body_point(from: Vector3) -> Vector3:
	var s := spine()
	return Geometry3D.get_closest_point_to_segment(Vector3(from.x, 0, from.z), s[0], s[1])


## Distance from a point to the dragon's hide. Zero or less means touching.
func gap_to(from: Vector3) -> float:
	var d := Vector3(from.x, 0, from.z) - body_point(from)
	return d.length() - _half_width


# --- growth ------------------------------------------------------------------------------------

## Turns form and evolutions into actual numbers. Add new upgrades here and in UpgradeDB.
func recalculate() -> void:
	# Body measurements
	size = DragonModel.size_for(ranks, stage)
	_nose = DragonModel.nose_distance(ranks, stage)
	_neck_at = DragonModel.neck_distance(ranks, stage)
	_rump = DragonModel.rump_distance(ranks, stage)
	_half_width = DragonModel.half_width(ranks, stage)
	# Strength, health and speed
	might = 1.0 + might_per_level * (level - 1) + might_per_form * stage
	max_health = base_health + health_per_level * (level - 1) + health_per_form * stage + 30.0 * rank(&"heart")
	armor = minf(0.12 * rank(&"scales") + armor_per_form * stage, 0.65)
	_speed = base_speed * (1.0 + 0.08 * rank(&"swift") + 0.03 * stage)
	# Claws
	_claw_dmg = claw_damage * might * (1.0 + 0.18 * rank(&"growth")) * (1.0 + 0.22 * rank(&"talons"))
	_claw_cd = claw_cooldown / (1.0 + 0.08 * rank(&"talons"))
	_reach = _nose + claw_range + 0.08 * rank(&"talons") + 0.1 * stage
	# Fire
	max_fire = fire_capacity + 35.0 * rank(&"furnace") + 10.0 * stage
	var hot := might * (1.0 + 0.30 * rank(&"flame"))
	_breath_dps = breath_damage * hot
	_burn_dps = burn_damage * hot
	_breath_width = breath_width * lerpf(1.0, size, 0.7) * (1.0 + 0.30 * rank(&"wildfire"))
	_breath_len = breath_length * lerpf(1.0, size, 0.55) * (1.0 + 0.12 * rank(&"wildfire"))
	_regrow = fire_regrowth * (1.0 + 0.45 * rank(&"bellows"))
	_kill_fire = fire_per_kill + 4.0 * rank(&"bellows")
	# Lunge
	_lunge_dist = lunge_distance * (1.0 + 0.16 * rank(&"wings")) * lerpf(1.0, size, 0.3)
	_lunge_cd = lunge_cooldown * pow(0.82, rank(&"wings"))
	# Effects on enemies
	_push = 1.0 + 0.4 * [0, 1, 1, 2, 3][rank(&"knuckle")]
	_slam = [0.0, 0.0, 25.0, 50.0, 90.0][rank(&"knuckle")] * might
	_crit = 0.10 * rank(&"crit")
	_stagger = STAGGER_CHANCE[rank(&"stagger")]
	_regen = float(rank(&"regen"))
	_thorns = [0.0, 15.0, 30.0, 50.0][rank(&"thorns")] * might
	_pyre_damage = [0.0, 20.0, 40.0, 70.0][rank(&"pyre")] * might
	_pyre_radius = 2.0 + 0.5 * rank(&"pyre")
	# Resize the hitbox, and don't leave bars above their new maximum
	(shape.shape as CylinderShape3D).radius = _half_width * 1.08
	health = minf(health, max_health)
	fire = minf(fire, max_fire)
	_tint_fire()


## One level per wave. Returns true if the dragon should take a new form.
func set_level(n: int) -> bool:
	var before := max_health
	level = n
	recalculate()
	health = minf(health + maxf(max_health - before, 0.0), max_health)
	return UpgradeDB.stage_for(n) > stage


## Molts into the form that belongs to the current level.
func take_form() -> void:
	var before := max_health
	stage = UpgradeDB.stage_for(level)
	model.configure(ranks, stage)
	model.play_evolve()
	recalculate()
	health = minf(health + maxf(max_health - before, 0.0) + max_health * 0.25, max_health)
	fire = max_fire


## Takes an upgrade: numbers and body change together.
func evolve(id: StringName) -> void:
	ranks[id] = rank(id) + 1
	model.configure(ranks, stage)
	model.play_evolve()
	recalculate()
	if id == &"heart":
		health = minf(health + 30.0, max_health)
	if id == &"furnace":
		fire = max_fire
	evolved.emit(id)
	var c: Color = UpgradeDB.TRACKS[id]["color"]
	Game.fx.burst(global_position + Vector3.UP * 0.8, [VoxelModel.glow(c), VoxelModel.glow(Color.WHITE, 0.8)], 60, 6.0, 0.12, 1.2, 9.0, 1.0, 0.5 * size)
	Game.fx.ring(global_position, 4.0 * size, c, 0.5)
	Game.fx.flash(global_position, c, 5.0, 7.0 * size, 0.5)


## Matches the flames to the White Flame rank and to the size of the blast.
func _tint_fire() -> void:
	var cols := DragonModel.fire_colors(rank(&"flame"))
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.5, 0.78])
	g.colors = PackedColorArray([
		VoxelModel.glow(cols[0]), VoxelModel.glow(cols[1]), VoxelModel.glow(cols[2]),
		VoxelModel.glow((cols[2] as Color).darkened(0.45), 0.7)])
	flames.color_ramp = g
	flames.scale_amount_min = 0.6 * lerpf(1.0, _breath_width / breath_width, 0.75)
	flames.scale_amount_max = 1.3 * lerpf(1.0, _breath_width / breath_width, 0.75)
	flames.spread = 5.5 * (1.0 + 0.22 * rank(&"wildfire"))
	fire_light.light_color = cols[1]
	fire_light.omni_range = 6.5 * lerpf(1.0, size, 0.7)


# --- per-frame ---------------------------------------------------------------------------------

## Runs 60 times a second: timers, then movement, then attacks.
func _physics_process(delta: float) -> void:
	# Count down every timer
	_claw_timer = maxf(_claw_timer - delta, 0.0)
	_grace = maxf(_grace - delta, 0.0)
	_regrow_pause = maxf(_regrow_pause - delta, 0.0)
	_lunge_wait = maxf(_lunge_wait - delta, 0.0)
	_bite_wait = maxf(_bite_wait - delta, 0.0)
	_gust_wait = maxf(_gust_wait - delta, 0.0)
	_wall_wait = maxf(_wall_wait - delta, 0.0)
	# Tell the HUD how ready each ability is
	lunge_ready = 1.0 - _lunge_wait / maxf(_lunge_cd, 0.01)
	bite_ready = 1.0 - _bite_wait / maxf(_bite_cd(), 0.01)
	gust_ready = 1.0 - _gust_wait / maxf(_gust_cd(), 0.01)
	wall_ready = 1.0 - _wall_wait / maxf(_wall_cd(), 0.01)
	_knock = _knock.move_toward(Vector3.ZERO, 40.0 * delta)
	slow_left = maxf(slow_left - delta, 0.0)
	model.chill = move_toward(model.chill, 1.0 if slow_left > 0.0 else 0.0, delta * 5.0)
	_run_pyres(delta)

	# Dead or in a cutscene: stand still and cancel everything
	if not alive or not controllable:
		_set_breathing(false)
		velocity = Vector3.ZERO
		model.speed_ratio = 0.0
		model.gait = Vector3.ZERO
		model.turning = 0.0
		model.head_turn = move_toward(model.head_turn, 0.0, delta * 3.0)
		_look_yaw = rotation.y + model.head_turn
		_yaw_before = rotation.y
		model.lunging = false
		_claw_hit_in = -1.0
		_bite_hit_in = -1.0
		_gust_hit_in = -1.0
		_lunge_t = 0.0
		return

	# Slow Ember: regrow whole points of health
	if _regen > 0.0 and health < max_health:
		_regen_bank += _regen * delta
		if _regen_bank >= 1.0:
			_regen_bank -= 1.0
			health = minf(health + 1.0, max_health)

	# Aim
	var to_mouse := Game.aim_point - global_position
	to_mouse.y = 0.0
	if to_mouse.length() > 0.35:
		aim = to_mouse.normalized()
	# Read the movement keys
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var wish := Vector3(input.x, 0, input.y)

	# Lunge the way you are moving, or toward the mouse
	if Input.is_action_just_pressed("lunge") and _lunge_wait <= 0.0 and _lunge_t <= 0.0:
		_start_lunge(wish if wish.length() > 0.1 else aim)

	if _lunge_t > 0.0:
		_do_lunge(delta)
	else:
		# Attacking and frost slow you down
		var slow := 0.62 if breathing else (0.8 if _claw_hit_in >= 0.0 else 1.0)
		if _gust_hit_in >= 0.0:
			slow = 0.3
		if slow_left > 0.0:
			slow *= _slow_factor
		var target := wish * _speed * slow
		# Speed up smoothly, keeping knockback separate
		var flat := Vector3(velocity.x, 0, velocity.z) - _knock
		flat = flat.move_toward(target, (60.0 if wish.length() > 0.1 else 45.0) * delta)
		velocity = flat + _knock
		_turn_body(wish, delta)
		model.speed_ratio = clampf(flat.length() / base_speed, 0.0, 1.4)

	_turn_head(delta)
	velocity.y = 0.0
	_break_through()
	move_and_slide()
	global_position.y = 0.0
	# Tell the model how it is moving, so the legs match
	model.gait = (velocity - _knock).rotated(Vector3.UP, -rotation.y)
	model.turning = lerpf(model.turning, angle_difference(_yaw_before, rotation.y) / delta, 0.4)
	_yaw_before = rotation.y
	_wade_gold(delta)

	# Attacks
	_do_bite(delta)
	_do_gust(delta)
	_do_wall()
	_do_claw(delta)
	_do_breath(delta)

	# Refill the fire bar
	if not breathing and _regrow_pause <= 0.0 and fire < max_fire:
		fire = minf(fire + _regrow * delta, max_fire)


## The body goes where the feet go, as long as the head can still see the target from there.
## Standing still, it only turns once the neck runs out. Breathing fire, it can barely turn at all.
func _turn_body(wish: Vector3, delta: float) -> void:
	var aim_yaw := atan2(aim.x, aim.z)
	var off := angle_difference(rotation.y, aim_yaw)
	if breathing:
		var short := off - clampf(off, -BREATH_LIMIT * 0.75, BREATH_LIMIT * 0.75)
		var most := deg_to_rad(breath_body_turn) * delta
		rotation.y += clampf(short, -most, most)
		return
	var want := rotation.y + (off - clampf(off, -0.55, 0.55))
	if _claw_hit_in >= 0.0 or _claw_timer > _claw_cd * 0.5:
		want = rotation.y + (off - clampf(off, -0.25, 0.25))
	elif wish.length() > 0.1:
		var lean := angle_difference(aim_yaw, atan2(wish.x, wish.z))
		# More than a right angle away from the aim means backing off, so face the enemy.
		want = aim_yaw + (clampf(lean, -0.95, 0.95) if absf(lean) < 1.95 else 0.0)
	# Bigger dragons turn a little heavier.
	rotation.y = lerp_angle(rotation.y, want, 1.0 - exp(-13.0 / lerpf(1.0, size, 0.35) * delta))


## Turns the head toward the mouse, up to the limit of the neck.
func _turn_head(delta: float) -> void:
	var limit := BREATH_LIMIT if breathing else HEAD_LIMIT
	var want := rotation.y + clampf(angle_difference(rotation.y, atan2(aim.x, aim.z)), -limit, limit)
	if breathing:
		_look_yaw = rotate_toward(_look_yaw, want, deg_to_rad(breath_head_turn) * delta)
	else:
		_look_yaw = lerp_angle(_look_yaw, want, 1.0 - exp(-24.0 * delta))
	var turned := clampf(angle_difference(rotation.y, _look_yaw), -HEAD_LIMIT, HEAD_LIMIT)
	_look_yaw = rotation.y + turned
	model.head_turn = turned


## Coins scatter around your feet in the hoard.
func _wade_gold(delta: float) -> void:
	_wade -= delta * clampf(velocity.length() / 4.0, 0.0, 2.0)
	if _wade > 0.0 or velocity.length() < 1.0 or not Arena.on_gold(global_position):
		return
	_wade = 0.22
	Game.fx.burst(global_position + velocity.normalized() * 0.4 * size + Vector3.UP * 0.1, [Color("cb9334"), Color("f2cf6a"), Color("a87022")], 5, 2.6, 0.09, 1.3, 14.0, 0.6, 0.35 * size)
	Sfx.play("coins", -15.0, 0.2)


## Runs every drawn frame: places the aim ring, flames, smoke and light.
func _process(_delta: float) -> void:
	aim_ring.visible = alive and controllable
	var ring_r := radius() + 0.75 * lerpf(1.0, size, 0.6)
	aim_ring.global_position = get_global_transform_interpolated().origin + Vector3.UP * 0.06
	aim_ring.rotation.y = atan2(aim.x, aim.z)
	aim_ring.scale = Vector3(ring_r, 1, ring_r)
	aim_ring.material_override.set_shader_parameter("world_radius", ring_r)

	# Between physics ticks the body is drawn slightly ahead of its real position. Fire follows the drawn one.
	var drawn := get_global_transform_interpolated().origin - global_position
	var m := model.mouth.global_position + drawn
	var yaw := _look_yaw
	var dir := Vector3(sin(yaw), 0, cos(yaw))
	# Hold the flames at the mouth
	flames.global_position = m
	smoke.global_position = m + dir * maxf(_breath_reach - _head_length(), 0.0) * 0.6
	flames.global_rotation = Vector3(0, yaw, 0)
	smoke.global_rotation = Vector3(0, yaw, 0)
	fire_light.global_position = m + dir * 2.2 * size + Vector3.UP * 0.8
	fire_light.light_energy = lerpf(fire_light.light_energy, randf_range(1.5, 2.3) if breathing else 0.0, 0.35)
	fire_light.visible = fire_light.light_energy > 0.05


## Damage with luck applied. Returns [amount, was it a critical].
func _roll(amount: float) -> Array:
	var lucky := randf() < _crit
	return [amount * randf_range(0.92, 1.08) * (2.0 if lucky else 1.0), lucky]


# --- claws -------------------------------------------------------------------------------------

## True while another attack or a lunge is in progress.
func _busy() -> bool:
	return _lunge_t > 0.0 or breathing or _bite_hit_in >= 0.0 or _gust_hit_in >= 0.0


## Starts a swipe when the button is held, and lands it a moment later.
func _do_claw(delta: float) -> void:
	if Input.is_action_pressed("claw") and _claw_timer <= 0.0 and not _busy():
		_claw_timer = _claw_cd
		_claw_hit_in = 0.07
		# The shoulders only need to come most of the way round. The arm does the rest.
		var aim_yaw := atan2(aim.x, aim.z)
		var off := angle_difference(rotation.y, aim_yaw)
		rotation.y += off - clampf(off, -0.5, 0.5)
		_claw_yaw = aim_yaw
		model.claw_turn = angle_difference(rotation.y, aim_yaw)
		model.play_claw(minf(0.32, _claw_cd * 0.92))
		Sfx.play("claw", -3.0, 0.12, lerpf(1.1, 0.72, clampf((size - 1.0) / 1.5, 0.0, 1.0)))
		var flip := model.claw_flipped()
		# Swipe colours change with Razor Talons
		var hot := Color("fff3d0")
		var cool := Color("ff7a3a")
		if rank(&"talons") >= 5:
			cool = DragonModel.fire_colors(rank(&"flame"))[1]
		elif rank(&"talons") >= 3:
			hot = Color("f2e6ff")
			cool = Color("8a5cff")
		Game.fx.slash(global_position + Vector3.UP * 0.55 * size, _claw_yaw, _reach * 0.60, _reach + 0.55,
			deg_to_rad(claw_arc_degrees * 0.5), hot, cool, flip, 3.0 + floorf(rank(&"talons") * 0.5))
		# A small step into the swing
		velocity += aim * 2.2
	if _claw_hit_in >= 0.0:
		_claw_hit_in -= delta
		if _claw_hit_in < 0.0:
			_claw_strike()


## The moment a swipe connects: enemies, the tail whip, stone and arrows.
func _claw_strike() -> void:
	var hits := 0
	var front := Vector3(sin(_claw_yaw), 0, cos(_claw_yaw))
	hits += _sweep(front, _reach, deg_to_rad(claw_arc_degrees * 0.5), _claw_dmg, claw_knockback, &"claw")
	var tail := rank(&"tail")
	if tail > 0:
		var tail_reach := _rump + (1.6 + 0.35 * tail) * size
		hits += _sweep(-front, tail_reach, deg_to_rad(60 + 5 * tail), _claw_dmg * [0.0, 0.6, 0.9, 1.35][tail], claw_knockback * 1.3, &"tail")
		Game.fx.slash(global_position + Vector3.UP * 0.4 * size, _claw_yaw + PI, tail_reach * 0.6, tail_reach + 0.3,
			deg_to_rad(60 + 5 * tail), Color("efe0ff"), Color("9a6cff"), not model.claw_flipped(), 1.0, 0.24)
	# Stone gives way, once the dragon is strong enough.
	var chipped := false
	for s: Cover in Arena.stones.duplicate():
		var to_stone := s.global_position - global_position
		to_stone.y = 0.0
		var in_front := front.angle_to(to_stone) < deg_to_rad(claw_arc_degrees * 0.5) and to_stone.length() < _reach + s.radius
		if in_front or (tail > 0 and front.angle_to(to_stone) > 2.0 and to_stone.length() < _rump + 1.6 * size + s.radius):
			s.strike(1, to_stone)
			chipped = true
	if chipped and hits == 0:
		Game.shake(0.08)
	# A swipe also bats arrows out of the air.
	for a: Node3D in get_tree().get_nodes_in_group("swattable"):
		var to := a.global_position - global_position
		to.y = 0.0
		if to.length() < _reach + 0.6 and to.normalized().dot(front) > 0.2:
			a.call(&"shatter")
	if hits > 0:
		Sfx.play("hit", -2.0)
		Game.hitstop(0.045)
		Game.shake(0.14 + 0.04 * mini(hits, 4))


## Hits every enemy inside an arc. Returns how many.
func _sweep(dir: Vector3, reach: float, half_angle: float, amount: float, knock: float, kind: StringName) -> int:
	var hits := 0
	for e: Enemy in Game.world.living_enemies():
		var to := e.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		# Too far away
		if dist > reach + e.body_radius:
			continue
		# Close targets count even at the edge of the arc, so point-blank swings never whiff.
		var slack := asin(clampf(e.body_radius / maxf(dist, 0.01), 0.0, 1.0))
		if dist < 0.6 or dir.angle_to(to) <= half_angle + slack:
			var r := _roll(amount)
			if kind == &"tail" and rank(&"tail") >= 3:
				e.ignite(_burn_dps, burn_time)
			e.take_damage(r[0], kind, to.normalized() * knock * _push * (0.8 + 0.2 * size), r[1], _slam, randf() < _stagger)
			hits += 1
	return hits


# --- bite --------------------------------------------------------------------------------------

## Seconds between bites, with upgrades.
func _bite_cd() -> float:
	return bite_cooldown * pow(0.8, mini(rank(&"hunger"), 2))


## Starts a bite on Q, and lands it a moment later.
func _do_bite(delta: float) -> void:
	if Input.is_action_just_pressed("bite") and has_bite() and _bite_wait <= 0.0 and _lunge_t <= 0.0 and _gust_hit_in < 0.0:
		_bite_wait = _bite_cd()
		_bite_hit_in = 0.13
		_set_breathing(false)
		# Nothing can hurt the dragon while the jaws close
		_grace = maxf(_grace, 0.18)
		_grace_amount = maxf(_grace_amount, 9999.0)
		rotation.y = atan2(aim.x, aim.z)
		_look_yaw = rotation.y
		velocity += aim * 7.0
		model.play_bite()
		Sfx.play("bite", -1.0, 0.06, lerpf(1.1, 0.75, clampf((size - 1.0) / 1.5, 0.0, 1.0)))
	if _bite_hit_in < 0.0:
		return
	_bite_hit_in -= delta
	if _bite_hit_in >= 0.0:
		return
	var front := forward()
	var reach := _nose + (1.5 + (0.6 if rank(&"hunger") >= 2 else 0.0)) * lerpf(1.0, size, 0.6)
	Game.fx.chomp(global_position + front * (_nose + 0.3 * size) + Vector3.UP * 0.6 * size, rotation.y, 1.45 * size)
	# The closest one in front of the mouth gets the full bite, neighbours are grazed.
	var caught: Array[Enemy] = []
	for e: Enemy in Game.world.living_enemies():
		var to := e.global_position - global_position
		to.y = 0.0
		if to.length() < reach + e.body_radius and (to.length() < 0.8 or front.angle_to(to) < 0.7):
			caught.append(e)
	# Bites break stone too
	for s: Cover in Arena.stones.duplicate():
		if s.gap_to(global_position + front * reach * 0.8) < 0.5:
			s.strike(2, front)
	if caught.is_empty():
		return
	var tip := global_position + front * _nose
	caught.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.global_position.distance_squared_to(tip) < b.global_position.distance_squared_to(tip))
	var power := bite_damage * might * (1.0 + 0.35 * rank(&"bite")) * (1.0 + 0.10 * rank(&"growth"))
	var prey := caught[0]
	for i in caught.size():
		var e := caught[i]
		var r := _roll(power if i == 0 else power * 0.4)
		e.take_damage(r[0], &"bite", front * 4.0 * _push, r[1], _slam, randf() < _stagger)
	# A bite that lands heals
	var mend := (bite_heal + max_health * bite_heal_percent) * (1.0 + 0.4 * rank(&"bite"))
	heal(mend, true)
	Sfx.play("heal", -7.0)
	Game.hitstop(0.07)
	Game.shake(0.3)
	# The rest only happens if the bite killed
	if prey.is_alive():
		return
	if rank(&"hunger") >= 3:
		_bite_wait = 0.0
	if randf() < FEAR_CHANCE[rank(&"dread")]:
		_spread_fear()


## Everyone who saw that bite runs for it.
func _spread_fear() -> void:
	var d := rank(&"dread")
	var scared := 0
	for e: Enemy in Game.world.living_enemies():
		if gap_to(e.global_position) < FEAR_RADIUS[d] * lerpf(1.0, size, 0.3):
			e.frighten(FEAR_SECONDS[d])
			scared += 1
	if scared > 0:
		Sfx.play("fear", -2.0, 0.05)
		Game.fx.ring(global_position, _half_width + FEAR_RADIUS[d], Color("9a5cff"), 0.45)
		model.play_roar()


# --- wing blast --------------------------------------------------------------------------------

## Seconds between wing blasts, with upgrades.
func _gust_cd() -> float:
	return gust_cooldown * pow(0.85, maxi(rank(&"razor") - 1, 0))


## How far the wing blast reaches.
func gust_reach() -> float:
	return (_half_width + gust_radius * lerpf(1.0, size, 0.55)) * (1.0 + 0.20 * rank(&"gale"))


## Starts a wing blast on E, and sets it off a moment later.
func _do_gust(delta: float) -> void:
	if Input.is_action_just_pressed("gust") and has_gust() and _gust_wait <= 0.0 and _lunge_t <= 0.0:
		_gust_wait = _gust_cd()
		_gust_hit_in = 0.19
		_set_breathing(false)
		model.play_gust()
		Sfx.play("gust", 0.0, 0.05)
	if _gust_hit_in < 0.0:
		return
	_gust_hit_in -= delta
	if _gust_hit_in >= 0.0:
		return
	var reach := gust_reach()
	var push := gust_push * (1.0 + 0.30 * rank(&"gale")) * lerpf(1.0, _push, 0.5)
	var power := gust_damage * might * (1.0 + 0.70 * rank(&"razor"))
	for e: Enemy in Game.world.living_enemies():
		var gap := gap_to(e.global_position)
		if gap > reach:
			continue
		# Throw everyone directly away from the body
		var away := e.global_position - body_point(e.global_position)
		away.y = 0.0
		if away.length() < 0.05:
			away = forward()
		if rank(&"razor") >= 1:
			e.slow(0.5, 2.0)
		e.take_damage(power * randf_range(0.92, 1.08), &"gust", away.normalized() * push * lerpf(1.0, 0.8, clampf(gap / reach, 0.0, 1.0)), false, _slam)
	# It also cracks nearby stone, scatters shots and clears frost
	for s: Cover in Arena.stones.duplicate():
		if s.gap_to(body_point(s.global_position)) < _half_width + reach * 0.35:
			s.strike(1, s.global_position - global_position)
	for a: Node3D in get_tree().get_nodes_in_group("enemy_projectiles"):
		if gap_to(a.global_position) < reach:
			a.call(&"shatter")
	for f: Node3D in get_tree().get_nodes_in_group("frost"):
		if gap_to(f.global_position) < reach + 1.0:
			f.call(&"disperse")
	slow_left = 0.0
	Game.fx.gust(global_position, _half_width + reach)
	Game.shake(0.45)


# --- wall of flame -----------------------------------------------------------------------------

## Seconds between flame walls, with upgrades.
func _wall_cd() -> float:
	return wall_cooldown * pow(0.85, rank(&"hellgate"))


## Raised across your aim, where the mouse points. Soldiers will not walk through it.
func _do_wall() -> void:
	if not Input.is_action_just_pressed("flame_wall") or not has_wall() or _wall_wait > 0.0 or _lunge_t > 0.0:
		return
	_wall_wait = _wall_cd()
	# As far as the mouse, within limits
	var far := clampf((Game.aim_point - global_position).length(), _nose + 1.2, _nose + wall_range)
	var length := wall_length * lerpf(1.0, size, 0.35) * (1.0 + 0.25 * rank(&"rampart"))
	var dps := wall_damage * might * (1.0 + 0.30 * rank(&"flame")) * (1.0 + 0.40 * rank(&"hellgate"))
	var across := aim.cross(Vector3.UP)
	var at := global_position + aim * far
	Game.world.spawn_flame(at - across * length * 0.5, at + across * length * 0.5, wall_seconds + rank(&"rampart"), dps, _burn_dps, 1.0)
	model.play_spit()
	Sfx.play("flame_wall", -1.0, 0.04)
	Game.shake(0.4)


# --- fire breath -------------------------------------------------------------------------------
# Standing in the blast hurts every tenth of a second, and sets the enemy alight as well.
# The burning lasts `burn_time` after they get out.

## Distance from the neck to the mouth.
func _head_length() -> float:
	return maxf(_nose - _neck_at, 0.3)


## Breathes fire while the button is held and there is fire left.
func _do_breath(delta: float) -> void:
	var held := Input.is_action_pressed("breath")
	if not held:
		_empty_lock = false
	var can := held and not _empty_lock and _lunge_t <= 0.0 and _bite_hit_in < 0.0 and _gust_hit_in < 0.0
	if breathing:
		can = can and fire > 0.0
		if fire <= 0.0:
			_empty_lock = true
			Sfx.play("fizzle", -6.0)
	else:
		can = can and fire >= FIRE_START_COST
		if held and not _empty_lock and fire < FIRE_START_COST:
			_empty_lock = true
			Sfx.play("fizzle", -6.0)
	_set_breathing(can)
	if not breathing:
		_breath_reach = 0.0
		return

	fire = maxf(fire - fire_drain * delta, 0.0)
	_regrow_pause = REGROW_DELAY

	var dir := look()
	var full := _head_length() + _breath_len
	var reach := full
	# Stone stops fire: enemies behind cover are safe until you move around it, or break it.
	var from := throat() + Vector3.UP * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * (full + 1.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		reach = minf(from.distance_to(hit.position), full)
	_breath_reach = move_toward(maxf(_breath_reach, _head_length()), reach, 40.0 * size * delta)
	# Make the particles fly exactly as far as the blast reaches
	flames.lifetime = 0.42
	var v := maxf(_breath_reach - _head_length() + 0.5, 1.0) / 0.42
	flames.initial_velocity_min = v * 0.82
	flames.initial_velocity_max = v

	Game.shake(0.9 * delta)
	_breath_tick -= delta
	# Damage is dealt ten times a second
	if _breath_tick > 0.0:
		return
	_breath_tick += 0.1
	var half_w := _breath_width * 0.5
	for e: Enemy in Game.world.living_enemies():
		if in_fire(e.global_position, half_w + e.body_radius, e.body_radius + 0.4):
			e.ignite(_burn_dps, burn_time)
			e.take_damage(_breath_dps * 0.1, &"fire", dir * 0.9 * _push)


## True if a point is inside the blast right now.
func in_fire(point: Vector3, half_width := 0.7, extra := 0.0) -> bool:
	if not breathing:
		return false
	var to := point - throat()
	to.y = 0.0
	var dir := look()
	# How far along the blast the point is
	var along := to.dot(dir)
	return along > 0.0 and along < _breath_reach + extra and (to - dir * along).length() < half_width


## How far fire reaches from the dragon's centre in open ground.
func fire_reach() -> float:
	return _nose + _breath_len


## Turns the fire, smoke and sound on or off.
func _set_breathing(on: bool) -> void:
	if on == breathing:
		return
	breathing = on
	model.breathing = on
	flames.emitting = on
	smoke.emitting = on
	Sfx.loop("breath", on, -4.0)
	if on:
		_breath_tick = 0.0
		Sfx.play("ignite", -4.0)


# --- lunge -------------------------------------------------------------------------------------
# On its own a lunge only gets you out of trouble. Battering Lunge turns it into an attack.

## Begins a lunge.
func _start_lunge(dir: Vector3) -> void:
	_lunge_dir = dir.normalized()
	_lunge_t = lunge_time
	_lunge_wait = _lunge_cd
	_lunge_hits.clear()
	_claw_hit_in = -1.0
	_ramming = rank(&"ram") > 0
	_last_fire = global_position
	model.lunging = true
	Sfx.play("lunge", -3.0)
	Game.fx.burst(global_position + Vector3.UP * 0.1, [Color("b8aea6"), Color("8f8791")], 12, 3.0 * size, 0.12 * size, 0.4, 8.0, 0.5)


## Moves the lunge along, and rams enemies if that upgrade is taken.
func _do_lunge(delta: float) -> void:
	_lunge_t -= delta
	velocity = _lunge_dir * (_lunge_dist / lunge_time)
	rotation.y = lerp_angle(rotation.y, atan2(_lunge_dir.x, _lunge_dir.z), 1.0 - exp(-30.0 * delta))
	_trail -= delta
	if _trail <= 0.0:
		_trail = 0.015
		var c: Color = Color("ffb35c") if rank(&"wings") < 3 else Color("7fe0ef")
		Game.fx.burst(global_position + Vector3.UP * 0.5 * size, [VoxelModel.glow(c, 0.8), DragonModel.HIDE[stage]], 3, 0.8, 0.13 * size, 0.2, 0.0, 0.35, 0.3 * size)
	var ram := rank(&"ram")
	if _ramming:
		for e: Enemy in Game.world.living_enemies():
			if _lunge_hits.has(e) or gap_to(e.global_position) > e.body_radius + 0.45:
				continue
			_lunge_hits[e] = true
			var to := e.global_position - global_position
			to.y = 0.0
			var push := (to.normalized() + _lunge_dir * 0.6).normalized()
			var r := _roll(RAM_DAMAGE[ram] * might)
			e.take_damage(r[0], &"lunge", push * RAM_PUSH[ram] * _push, r[1], _slam, randf() < _stagger)
			Game.shake(0.14)
			Sfx.play("hit", -4.0)
		# Rank 3: leave fire behind
		if ram >= 3 and global_position.distance_to(_last_fire) > 1.0:
			Game.world.spawn_flame(_last_fire, global_position, 2.2, _breath_dps * 0.6, _burn_dps, 0.55)
			_last_fire = global_position
	if _lunge_t <= 0.0:
		model.lunging = false
		velocity = _lunge_dir * _speed
		if ram >= 4:
			_shockwave()


## The end of a fully grown Battering Lunge.
func _shockwave() -> void:
	var r := _half_width + 2.4 * lerpf(1.0, size, 0.5)
	for e: Enemy in Game.world.living_enemies():
		if gap_to(e.global_position) < r:
			var away := e.global_position - body_point(e.global_position)
			away.y = 0.0
			e.take_damage(40.0 * might, &"lunge", away.normalized() * 11.0 * _push, false, _slam, randf() < _stagger)
	Game.fx.ring(global_position, _half_width + r, Color("ffd9a0"), 0.3)
	Game.fx.burst(global_position + Vector3.UP * 0.1, [Arena.STONE_LIGHT, Arena.STONE, VoxelModel.glow(Arena.EMBER)], 30, 6.0, 0.16, 0.6, 14.0, 0.7, 0.6 * size)
	Game.shake(0.45)
	Sfx.play("slam", -2.0)


## From level 10 a lunge cracks stone, and from level 30 nothing made of stone slows the dragon down.
func _break_through() -> void:
	if stage < 1 or velocity.length() < 0.5:
		return
	var lunging_now := _lunge_t > 0.0
	if not lunging_now and stage < Arena.TRAMPLE_STAGE:
		return
	var ahead := velocity.normalized() * 0.35
	for s: Cover in Arena.stones.duplicate():
		if _lunge_hits.has(s) or s.global_position.distance_to(global_position) > _nose + _half_width + 3.0:
			continue
		# Whichever part of the long body is about to touch it
		var ends := spine()
		var near := INF
		for f: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			near = minf(near, s.gap_to(ends[0].lerp(ends[1], f) + ahead))
		if near > _half_width + 0.15:
			continue
		if stage >= Arena.TRAMPLE_STAGE:
			s.crumble(velocity)
		else:
			_lunge_hits[s] = true
			s.strike(2, velocity)


## True during a lunge.
func is_lunging() -> bool:
	return _lunge_t > 0.0


# --- taking damage -----------------------------------------------------------------------------

## Returns true if the hit landed. `attacker` is set for melee, so Cinder Hide knows who to burn.
func hurt(amount: float, from: Vector3, knock := 5.0, attacker: Enemy = null) -> bool:
	if not alive or not controllable or invulnerable or _lunge_t > 0.0:
		return false
	# Right after a hit, only a bigger one gets through, and only the difference.
	var raw := amount
	if _grace > 0.0:
		if amount <= _grace_amount:
			return false
		amount -= _grace_amount
	# Start the short protection
	_grace = 0.35
	_grace_amount = raw
	var final := amount * (1.0 - armor)
	health = maxf(health - final, 0.0)
	var away := global_position - from
	away.y = 0.0
	_knock = away.normalized() * knock / size
	# How big the hit was compared to max health
	var share := final / max_health
	model.play_flash(clampf(share * 7.0, 0.18, 1.0)) # Scratches glint, real hits blaze
	Game.pop(global_position + Vector3.UP * 1.6 * size, str(ceili(final)), Color("ff6b6b"), share >= 0.15)
	Game.fx.burst(global_position + Vector3.UP * 0.7 * size, [DragonModel.HIDE[stage], DragonModel.HIDE_LIGHT[stage], DragonModel.HIDE_DARK[stage]], 10, 4.0, 0.1 * size)
	Game.shake(clampf(share * 2.5, 0.18, 0.6))
	Sfx.play("hurt", -1.0, 0.08, lerpf(1.0, 0.7, clampf((size - 1.0) / 1.5, 0.0, 1.0)))
	# Cinder Hide strikes back
	if attacker and _thorns > 0.0:
		attacker.ignite(_burn_dps, burn_time)
		attacker.take_damage(_thorns, &"thorns", -away.normalized() * 3.0)
	if share >= 0.15:
		Game.hitstop(0.06)
	if health <= 0.0:
		_die()
	return true


## Cold that seeps in. Ignores the short protection after a hit, and does not knock back.
func sting(amount: float) -> void:
	if not alive or not controllable or invulnerable or _lunge_t > 0.0:
		return
	var final := amount * (1.0 - armor)
	health = maxf(health - final, 0.0)
	Game.pop(global_position + Vector3.UP * 1.5 * size, str(maxi(roundi(final), 1)), Color("9fdcff"))
	if health <= 0.0:
		_die()


## Frost. Never stacks, the stronger and longer one wins.
func chill(factor: float, seconds: float) -> void:
	if not alive or _lunge_t > 0.0 or invulnerable:
		return
	if slow_left <= 0.0:
		Sfx.play("frost", -8.0)
	_slow_factor = factor if slow_left <= 0.0 else minf(_slow_factor, factor)
	slow_left = maxf(slow_left, seconds)


## Restores health, with a green number if asked.
func heal(amount: float, show_number := false) -> void:
	if not alive:
		return
	var before := health
	health = minf(health + amount, max_health)
	if show_number:
		Game.pop(global_position + Vector3.UP * 2.0 * size, "+%d" % roundi(health - before), Color("8fe07a"), true)
		Game.fx.burst(global_position + Vector3.UP * size, [VoxelModel.glow(Color("8fe07a")), VoxelModel.glow(Color("d8ffb0"))], 14, 1.6, 0.1, 0.8, -1.5, 0.9, 0.6 * size)


## Rewards for a kill: fire, health and a Pyre Heart burst.
func _on_enemy_killed(e: Enemy) -> void:
	if not alive:
		return
	fire = minf(fire + _kill_fire, max_fire)
	if rank(&"maw") > 0:
		heal(2.0 * rank(&"maw"))
	if _pyre_damage > 0.0 and e.is_burning():
		_pyres.append(e.global_position)


## Pyre bursts go off one after another, so chains ripple instead of firing all at once.
func _run_pyres(delta: float) -> void:
	_pyre_wait -= delta
	if _pyres.is_empty() or _pyre_wait > 0.0:
		return
	_pyre_wait = 0.07
	var at: Vector3 = _pyres.pop_front()
	var cols := DragonModel.fire_colors(rank(&"flame"))
	Game.fx.burst(at + Vector3.UP * 0.5, [VoxelModel.glow(cols[0]), VoxelModel.glow(cols[1]), VoxelModel.glow(cols[2])], 26, 6.0, 0.15, 0.9, 9.0, 0.6, 0.3)
	Game.fx.ring(at, _pyre_radius, cols[1], 0.3)
	Game.fx.flash(at, cols[1], 3.0, 5.0, 0.25)
	Sfx.play("ignite", -3.0, 0.15, 0.8)
	for e: Enemy in Game.world.living_enemies():
		var to := e.global_position - at
		to.y = 0.0
		if to.length() < _pyre_radius + e.body_radius:
			e.ignite(_burn_dps, burn_time)
			e.take_damage(_pyre_damage, &"pyre", to.normalized() * 5.0)


## Falls down, and tells the rest of the game.
func _die() -> void:
	alive = false
	_set_breathing(false)
	model.asleep = true
	Sfx.play("death", 0.0, 0.0)
	Game.fx.burst(global_position + Vector3.UP * 0.7, [VoxelModel.glow(Color("ff9a2e")), DragonModel.HIDE[stage], DragonModel.HIDE_DARK[stage]], 70, 7.0, 0.13 * size, 1.2, 14.0, 1.4, 0.5 * size)
	Game.fx.flash(global_position, Color("ff7a3a"), 7.0, 9.0, 0.8)
	Game.hitstop(0.35)
	Game.player_died.emit()
