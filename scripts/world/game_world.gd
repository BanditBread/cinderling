class_name GameWorld
extends Node3D
## The 3D side of the game: arena, dragon, enemies, effects and camera.
## Main creates a fresh copy for every run, so nothing carries over by accident.

## Sun and ambient light per dragon form. The light gets redder as the volcano wakes.
const MOODS: Array[Array] = [
	[Color("ffd2a6"), 1.36, Color("8d80bc"), 0.76],
	[Color("ffc899"), 1.36, Color("8a7aba"), 0.77],
	[Color("ffbb88"), 1.35, Color("8872b6"), 0.80],
	[Color("ffae78"), 1.34, Color("866cb2"), 0.83],
	[Color("ffa06a"), 1.33, Color("8466ae"), 0.87],
	[Color("ff9460"), 1.33, Color("8260aa"), 0.92],
]

## Set by Main before the world enters the tree.
static var start_level := 1

@onready var camera_rig: CameraRig = $CameraRig ## the camera
@onready var player: Dragon = $Dragon ## the dragon
@onready var enemies: Node3D = $Enemies ## soldiers live under this node
@onready var projectiles: Node3D = $Projectiles ## arrows, bolts, frost and fire live under this one
@onready var director: WaveDirector = $WaveDirector ## sends in the waves
@onready var fx: Fx = $Fx ## visual effects
@onready var arena: Arena = $Arena ## walls, floor and cover

var playing := false ## false behind the main menu

var _living: Array[Enemy] = [] ## soldiers still standing
var _tokens_out := 0 ## soldiers attacking right now
var _someone_fell := false ## the list above needs refreshing


## Registers itself and sets the arena size before anything is built.
func _enter_tree() -> void:
	Game.world = self
	Game.fx = get_node("Fx")
	Arena.set_tier(UpgradeDB.stage_for(start_level))


## Prepares all soldier models and the light.
func _ready() -> void:
	SoldierModel.warm_up()
	Game.enemy_killed.connect(func(_e: Enemy) -> void: _someone_fell = true)
	set_mood(Arena.tier, 0.0)


## Counts the time played.
func _physics_process(delta: float) -> void:
	if playing and player.alive:
		Game.run_time += delta


## Hands over control and sends the first wave.
func begin_run() -> void:
	playing = true
	player.controllable = true
	director.start_wave(start_level)


## Changes the light to suit a form, at once or slowly.
func set_mood(stage: int, time: float) -> void:
	var m := MOODS[stage]
	var sun: DirectionalLight3D = $Sun
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	if time <= 0.0:
		sun.light_color = m[0]
		sun.light_energy = m[1]
		env.ambient_light_color = m[2]
		env.ambient_light_energy = m[3]
		return
	var tw := create_tween().set_parallel()
	tw.tween_property(sun, "light_color", m[0], time)
	tw.tween_property(sun, "light_energy", m[1], time)
	tw.tween_property(env, "ambient_light_color", m[2], time)
	tw.tween_property(env, "ambient_light_energy", m[3], time)


# --- enemies -----------------------------------------------------------------------------------

## Puts a soldier into the arena.
func add_enemy(e: Enemy, at: Vector3) -> void:
	e.position = at
	enemies.add_child(e)
	_living.append(e)


## Everyone still standing. The list is only rebuilt when somebody falls.
func living_enemies() -> Array[Enemy]:
	if _someone_fell:
		_someone_fell = false
		_living = _living.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.is_alive())
	return _living


## Soldiers close to a point, leaving out one of them.
func allies_near(point: Vector3, radius: float, except: Enemy) -> Array[Enemy]:
	return living_enemies().filter(func(e: Enemy) -> bool:
		return e != except and e.is_alive() and e.global_position.distance_to(point) < radius)


# Melee attackers take turns: a token is permission to start a swing.

## How many may attack at once. Grows with the waves and the dragon.
func _token_limit() -> int:
	return 2 + Game.wave / 4 + player.stage


## True if another soldier may attack.
func token_free() -> bool:
	return _tokens_out < _token_limit()


## Hands out a permission to attack. False if none are left.
func take_token() -> bool:
	if not token_free():
		return false
	_tokens_out += 1
	return true


## Takes the permission back.
func return_token() -> void:
	_tokens_out = maxi(_tokens_out - 1, 0)


# --- things that fly or burn -------------------------------------------------------------------

## Shoots an arrow.
func spawn_arrow(at: Vector3, velocity: Vector3, damage: float, swift := false) -> void:
	var a := Arrow.new()
	a.velocity = velocity
	a.damage = damage
	a.swift = swift
	a.position = at
	projectiles.add_child(a)


## `mote` is the small light a cleric throws.
func spawn_bolt(at: Vector3, velocity: Vector3, damage: float, mote := false) -> void:
	var b := EnergyBolt.new()
	b.mote = mote
	b.velocity = velocity
	b.damage = damage
	b.position = at
	projectiles.add_child(b)


## Leaves a patch of frozen ground.
func spawn_frost(at: Vector3, radius: float, seconds: float, damage: float) -> void:
	var f := FrostField.new()
	f.radius = radius
	f.seconds = seconds
	f.damage = damage
	f.position = at
	projectiles.add_child(f)


## A line of standing fire from `a` to `b`.
func spawn_flame(a: Vector3, b: Vector3, seconds: float, dps: float, burn_dps: float, thickness: float) -> void:
	var w := FlameWall.new()
	w.a = Vector3(a.x, 0, a.z)
	w.b = Vector3(b.x, 0, b.z)
	w.seconds = seconds
	w.dps = dps
	w.burn_dps = burn_dps
	w.thickness = thickness
	w.deters = thickness >= 0.9
	projectiles.add_child(w)


## Calls down a rain of arrows.
func spawn_rain(at: Vector3, radius: float, damage: float) -> void:
	var r := ArrowRain.new()
	r.radius = radius
	r.damage = damage
	r.position = Vector3(at.x, 0, at.z)
	projectiles.add_child(r)


## Removes everything in the air and burning on the ground.
func clear_projectiles() -> void:
	for a in projectiles.get_children():
		a.queue_free()
