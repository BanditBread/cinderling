class_name Arrow
extends Node3D
## A straight-flying arrow. Stops at stone, can be batted away by claws, burns up in dragon fire.
## Ranger arrows are `swift`: faster, with a bright trail.

static var _mesh: ArrayMesh ## normal arrow model, built once
static var _swift_mesh: ArrayMesh ## ranger arrow model, built once

var velocity := Vector3.ZERO ## direction and speed
var damage := 8.0 ## health taken on a hit
var swift := false ## ranger arrow
var _life := 3.0 ## seconds until it breaks by itself
var _dead := false ## true once broken


## Builds the arrow from three boxes: shaft, tip and fletching.
static func _build(shaft: Color, fletch: Color) -> ArrayMesh:
	var m := VoxelModel.new()
	m.box(-1, -1, -5, 0, 0, 4, shaft)
	m.box(-1, -1, 5, 0, 0, 6, Color("e8f0f5"))
	m.box(-2, -1, -6, 1, 0, -4, fletch)
	return m.build(0.07)


## Joins the lists that claws and the wing blast look through, and shows the right model.
func _ready() -> void:
	add_to_group("enemy_projectiles")
	add_to_group("swattable")
	if _mesh == null:
		_mesh = _build(Color("a87447"), Color("f6e9d2"))
		_swift_mesh = _build(Color("5b4436"), VoxelModel.glow(Color("ffd24a"), 0.6))
	var mi := MeshInstance3D.new()
	mi.mesh = _swift_mesh if swift else _mesh
	mi.material_override = VoxelModel.new_material()
	add_child(mi)
	rotation.y = atan2(velocity.x, velocity.z)


## Flies forward and checks for stone, the dragon and fire.
func _physics_process(delta: float) -> void:
	if _dead:
		return
	_life -= delta
	var from := global_position
	var to := from + velocity * delta
	# Look along this frame's path, so a fast arrow can't skip through a wall
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))
	if hit or _life <= 0.0:
		shatter()
		return
	global_position = to
	if swift:
		Game.fx.ember(from, Color("ffd24a"), 0.2, 0.07, 0.2)
	var p := Game.player
	if not p.alive:
		return
	# Test the end and the middle of the step against the dragon
	if minf(p.gap_to(to), p.gap_to((from + to) * 0.5)) < 0.12:
		if p.hurt(damage, from - velocity * 0.1, 3.0):
			Sfx.play("arrow_hit", -6.0)
			shatter()
			return
	# Dragon fire burns arrows up
	if p.in_fire(to, 0.9) or FlameWall.at(to):
		Game.fx.ember(global_position, Color("ff9a2e"), 2.0, 0.14)
		shatter()


## Breaks the arrow into splinters.
func shatter() -> void:
	if _dead:
		return
	_dead = true
	Game.fx.burst(global_position, [Color("a87447"), Color("f6e9d2")], 5, 2.5, 0.07, 0.8, 14.0, 0.5, 0.05)
	Sfx.play("arrow_hit", -16.0, 0.2, 1.3)
	queue_free()
