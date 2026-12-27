class_name EnergyBolt
extends Node3D
## A mage's charged bolt. Slower than an arrow, but claws cannot bat it away,
## and it bursts on whatever it touches. The wing blast scatters it.
## A `mote` is the cleric's weaker version: small, pale, and claws can swat it.

const BURST := 1.2 ## radius of the explosion

var mote := false ## true for the cleric's weaker version
var velocity := Vector3.ZERO ## direction and speed
var damage := 20.0 ## health taken if caught in the burst
var _life := 2.6 ## seconds until it bursts by itself
var _dead := false ## true once burst
var _core: MeshInstance3D ## the glowing ball
var _t := 0.0 ## seconds in flight, for the pulsing


## Builds the glowing ball.
func _ready() -> void:
	add_to_group("enemy_projectiles")
	if mote:
		add_to_group("swattable")
	_core = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.24 if not mote else 0.15
	s.height = s.radius * 2.0
	s.radial_segments = 10
	s.rings = 5
	_core.mesh = s
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("fff0b8") if not mote else Color("fffbe8")
	_core.material_override = m
	add_child(_core)


## Flies forward with a trail of embers, and bursts on stone or on the dragon.
func _physics_process(delta: float) -> void:
	if _dead:
		return
	_life -= delta
	_t += delta
	_core.scale = Vector3.ONE * (1.0 + sin(_t * 40.0) * 0.15)
	var from := global_position
	var to := from + velocity * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	global_position = to
	if randf() < delta * 70.0:
		Game.fx.ember(from, [Color("ffc23a"), Color("ff8a1f"), Color("fff0b8")].pick_random() if not mote else Color("ffe9a0"), 0.3, 0.13 if not mote else 0.08, 0.3)
	if hit or _life <= 0.0 or Game.player.gap_to(to) < 0.2 and not Game.player.is_lunging():
		_explode()


## Bursts and hurts the dragon if it is close enough.
func _explode() -> void:
	if _dead:
		return
	if Game.player.gap_to(global_position) < (BURST if not mote else 0.5):
		Game.player.hurt(damage, global_position - velocity * 0.05, 7.0 if not mote else 2.0)
	if mote:
		Sfx.play("arrow_hit", -10.0, 0.1, 1.6)
	else:
		Game.fx.ring(Vector3(global_position.x, 0, global_position.z), BURST * 1.2, Color("ffd98a"), 0.25)
		Game.fx.flash(global_position, Color("ffc23a"), 3.5, 5.0, 0.2)
		Sfx.play("blast", -9.0, 0.1, 1.6)
	shatter()


## Scatters into sparks without hurting anyone.
func shatter() -> void:
	if _dead:
		return
	_dead = true
	Game.fx.burst(global_position, [VoxelModel.glow(Color("ffc23a")), VoxelModel.glow(Color("fff0b8")), Color("c2701a")], 16 if not mote else 6, 4.5, 0.12, 0.8, 9.0, 0.5, 0.1)
	queue_free()
