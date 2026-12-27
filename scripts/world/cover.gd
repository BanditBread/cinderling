class_name Cover
extends StaticBody3D
## A piece of stone that stops arrows, fire and feet: pillar, broken wall or boulder.
##
## From level 10 the dragon can break it. How many blows it takes is up to Arena.blows_for():
## claws, tail and wing blast count as one blow, a bite or a lunge as two.
## From level 30 a dragon simply walks through.

var radius := 0.9 ## half its width
var blows := -1 ## how many are left. -1 means it cannot be broken yet.
var marks: Array[Vector3] = [] ## places to hide behind, for archers

var _most := 1 ## blows it could take when new
var _mesh: MeshInstance3D ## the drawn stone
var _rest_at := Vector3.ZERO ## where it sits when not shaking
var _shiver := 0.0 ## shaking after a blow, fades to 0
var _gone := false ## true once broken


## Gives the stone its shape, place and strength.
func setup(mesh: Mesh, at: Vector3, size: Vector3, yaw: float, stage: int, material: Material) -> void:
	position = at
	rotation.y = yaw
	collision_layer = 1
	collision_mask = 0
	radius = maxf(size.x, size.z) * 0.5
	blows = Arena.blows_for(stage)
	_most = maxi(blows, 1)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	add_child(cs)
	_mesh = MeshInstance3D.new()
	_mesh.mesh = mesh
	_mesh.material_override = material
	add_child(_mesh)
	set_process(false)


## Adds a hiding place, given in the arena's own coordinates.
func hide_at(at: Vector3, r: float) -> void:
	marks.append(Vector3(at.x, r, at.z))
	var m := Marker3D.new()
	add_child(m)
	m.position = (at - position).rotated(Vector3.UP, -rotation.y)
	m.set_meta("cover_radius", r)
	m.add_to_group("cover")


## Distance from a point to the stone's edge, roughly.
func gap_to(p: Vector3) -> float:
	var box: BoxShape3D = (get_child(0) as CollisionShape3D).shape
	var l := (p - position).rotated(Vector3.UP, -rotation.y)
	var q := Vector2(absf(l.x) - box.size.x * 0.5, absf(l.z) - box.size.z * 0.5)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


## Hits the stone. Returns true if it broke.
func strike(power: int, dir: Vector3) -> bool:
	if _gone:
		return false
	var at := global_position + Vector3.UP * 0.9
	# Too strong for this dragon: only chips fly
	if blows < 0:
		Game.fx.burst(at - dir * radius, [Arena.STONE_LIGHT, Arena.STONE], 4, 3.0, 0.08, 0.8, 14.0, 0.4)
		return false
	blows -= power
	if blows <= 0:
		crumble(dir)
		return true
	_shiver = 1.0
	set_process(true)
	# Cracks fill with heat as it gives way.
	if _mesh.material_override == Arena.shared_material:
		_mesh.material_override = VoxelModel.new_material()
	(_mesh.material_override as ShaderMaterial).set_shader_parameter("heat", 0.75 * (1.0 - float(blows) / _most))
	Game.fx.burst(at, [Arena.STONE_LIGHT, Arena.STONE, Arena.STONE_DARK], 12, 4.0, 0.14, 1.0, 15.0, 0.7, radius * 0.6)
	Sfx.play("stone_hit", -4.0, 0.12)
	return false


## Falls apart and leaves rubble.
func crumble(dir: Vector3) -> void:
	if _gone:
		return
	_gone = true
	Arena.stones.erase(self)
	var at := global_position
	var d := dir.normalized() * 2.0
	for i in 3:
		Game.fx.burst(at + Vector3.UP * (0.3 + i * 0.5) + d * 0.1 * i, [Arena.STONE_LIGHT, Arena.STONE, Arena.STONE_DARK, Arena.SOOT], 14, 5.5, 0.26 - i * 0.05, 1.1, 15.0, 1.1, radius * 0.7)
	Game.fx.burst(at + Vector3.UP * 0.3, [Color("6b5d63"), Color("4a3f48")], 12, 3.0, 0.32, 0.5, -0.6, 1.0, radius)
	Game.fx.ring(at, radius + 1.0, Color("e8c8a8"), 0.3)
	Game.shake(0.28)
	Sfx.play("crumble", -1.0, 0.12)
	get_parent().call(&"leave_rubble", at, radius)
	queue_free()


## Shakes for a moment after a blow.
func _process(delta: float) -> void:
	_shiver = maxf(_shiver - delta * 4.0, 0.0)
	_mesh.position = _rest_at + Vector3(sin(_shiver * 40.0), 0, cos(_shiver * 33.0)) * 0.07 * _shiver
	if _shiver <= 0.0:
		set_process(false)
