class_name Fx
extends Node3D
## All throwaway visuals: voxel debris, claw arcs, shockwave rings and light flashes.

const MAX_BITS := 800 ## most little cubes at once
const FLASHES := 4 ## most light flashes at once
const SPLATS := 90 ## blood marks kept on the floor at once
const BLOOD: Array[Color] = [Color("8a1626"), Color("6b0f1f"), Color("a81f2e")] ## blood colours

var _mm: MultiMesh ## draws every cube in one go
var _mmi: MultiMeshInstance3D ## puts them in the world
var _count := 0 ## cubes in use
# One entry per cube in each list
var _pos := PackedVector3Array() ## position
var _vel := PackedVector3Array() ## velocity
var _col := PackedColorArray() ## colour
var _size := PackedFloat32Array() ## size
var _life := PackedFloat32Array() ## seconds left
var _span := PackedFloat32Array() ## seconds it started with
var _grav := PackedFloat32Array() ## how fast it falls
var _buffer := PackedFloat32Array() ## all of it, packed for the graphics card

var _lights: Array[OmniLight3D] = [] ## lamps used for flashes
var _next_light := 0 ## which lamp is used next
var _splats: MultiMesh ## blood marks on the floor
var _splat_mat: ShaderMaterial ## how they are drawn
var _next_splat := 0 ## which mark is replaced next
var _clock := 0.0 ## seconds since the start, for fading marks
var _telegraph_shader: Shader = preload("res://shaders/telegraph.gdshader") ## ground warnings and rings
var _slash_shader: Shader = preload("res://shaders/slash.gdshader") ## claw and sword arcs


## Prepares the cubes, blood marks and lamps.
func _ready() -> void:
	_pos.resize(MAX_BITS); _vel.resize(MAX_BITS); _col.resize(MAX_BITS); _size.resize(MAX_BITS)
	_life.resize(MAX_BITS); _span.resize(MAX_BITS); _grav.resize(MAX_BITS)
	_buffer.resize(MAX_BITS * 16)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = BoxMesh.new()
	_mm.instance_count = MAX_BITS
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	var bits := ShaderMaterial.new()
	bits.shader = preload("res://shaders/bits.gdshader")
	_mmi.material_override = bits
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 40, 120))
	_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mmi)
	_make_splats()
	for i in FLASHES:
		var l := OmniLight3D.new()
		l.visible = false
		l.omni_attenuation = 1.2
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(l)
		_lights.append(l)
	# Draw one of each effect just under the floor so its shader is compiled before the first fight.
	for shape in 4:
		var t := make_telegraph(shape, 1.0, Color.WHITE)
		add_child(t)
		t.position.y = -0.5
		get_tree().create_timer(0.5).timeout.connect(t.queue_free)
	slash.call_deferred(Vector3.DOWN * 0.6, 0.0, 0.5, 1.0, 1.0, Color.WHITE, Color.WHITE, false, 3.0, 0.5)


## Throws `count` little cubes from a point. Use VoxelModel.glow() colours for sparks.
func burst(at: Vector3, colors: Array, count: int, speed := 5.0, size := 0.1, up := 1.0,
		gravity := 16.0, life := 0.7, spread := 0.25) -> void:
	for i in count:
		# Use a free cube, or replace a random one when all are busy
		var idx := _count
		if _count < MAX_BITS:
			_count += 1
		else:
			idx = randi() % MAX_BITS
		var a := randf() * TAU
		var s := speed * randf_range(0.35, 1.0)
		_pos[idx] = at + Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))
		_vel[idx] = Vector3(cos(a) * s, randf_range(0.4, 1.3) * speed * up, sin(a) * s)
		_col[idx] = colors[randi() % colors.size()]
		_size[idx] = size * randf_range(0.7, 1.35)
		_span[idx] = life * randf_range(0.6, 1.2)
		_life[idx] = _span[idx]
		_grav[idx] = gravity


## A single drifting ember.
func ember(at: Vector3, color: Color, rise := 1.2, size := 0.07, life := 1.2) -> void:
	burst(at, [VoxelModel.glow(color)], 1, 0.35, size, 0.0, -rise, life, 0.12)


## Prepares the blood marks.
func _make_splats() -> void:
	_splats = MultiMesh.new()
	_splats.transform_format = MultiMesh.TRANSFORM_3D
	_splats.use_custom_data = true
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	_splats.mesh = plane
	_splats.instance_count = SPLATS
	_splats.visible_instance_count = 0
	_splat_mat = ShaderMaterial.new()
	_splat_mat.shader = preload("res://shaders/splat.gdshader")
	_splat_mat.render_priority = -50
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _splats
	mmi.material_override = _splat_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(120, 4, 120))
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mmi)


## A few dark drops thrown along `dir`, and one small mark on the floor that dries and fades.
## Kept quiet on purpose. Can be switched off in Settings.
func blood(at: Vector3, dir: Vector3, amount := 1.0) -> void:
	if not Settings.blood:
		return
	var d := dir.normalized()
	for i in int(5 * amount):
		var idx := _count
		if _count < MAX_BITS:
			_count += 1
		else:
			idx = randi() % MAX_BITS
		var spread := d.rotated(Vector3.UP, randf_range(-0.7, 0.7))
		_pos[idx] = at + Vector3(randf_range(-0.12, 0.12), randf_range(-0.1, 0.2), randf_range(-0.12, 0.12))
		_vel[idx] = spread * randf_range(1.5, 4.5) + Vector3.UP * randf_range(1.0, 3.2)
		_col[idx] = BLOOD[randi() % BLOOD.size()]
		_size[idx] = randf_range(0.05, 0.10)
		_span[idx] = randf_range(0.35, 0.6)
		_life[idx] = _span[idx]
		_grav[idx] = 15.0
	# The mark on the floor
	var s := randf_range(0.45, 0.8) * lerpf(1.0, amount, 0.4)
	var spot := at + d * randf_range(0.2, 0.9)
	var basis_ := Basis(Vector3.UP, randf() * TAU).scaled(Vector3(s, 1, s * randf_range(0.7, 1.0)))
	_splats.set_instance_transform(_next_splat, Transform3D(basis_, Vector3(spot.x, 0.02 + _next_splat * 0.0001, spot.z)))
	_splats.set_instance_custom_data(_next_splat, Color(_clock, randf() * 100.0, 0, 0))
	_next_splat = (_next_splat + 1) % SPLATS
	_splats.visible_instance_count = mini(_splats.visible_instance_count + 1, SPLATS)


## Two rows of teeth snapping shut.
func chomp(at: Vector3, yaw: float, size: float) -> void:
	var c := Color("fff4e0")
	var red := Color("c2203a")
	for side: float in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 5:
			var z := (i - 2.0) * 0.34 * size
			var l := (0.62 - absf(i - 2.0) * 0.10) * size
			st.add_vertex(Vector3(0, 0, z - 0.17 * size))
			st.add_vertex(Vector3(0, 0, z + 0.17 * size))
			st.add_vertex(Vector3(-side * l, 0, z))
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = c
		m.no_depth_test = true
		m.render_priority = 20
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		mi.global_position = at
		mi.rotation.y = yaw
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		mi.global_position = at + right * side * 1.1 * size
		var tw := mi.create_tween()
		tw.tween_property(mi, "global_position", at + right * side * 0.12 * size, 0.09).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(m, "albedo_color", red, 0.04)
		tw.tween_property(m, "albedo_color:a", 0.0, 0.16)
		tw.tween_callback(mi.queue_free)


## The wing blast: streaks of wind racing outward, dust and a pressure ring.
func gust(at: Vector3, radius: float) -> void:
	ring(at, radius, Color("d9f6ff"), 0.32)
	ring(at, radius * 0.72, Color("9fe8f5"), 0.4)
	for i in 6:
		var a := i * TAU / 6.0 + randf() * 0.5
		slash(at + Vector3.UP * (0.3 + 0.15 * (i % 3)), a, radius * 0.55, radius * 0.95, 0.42, Color("ffffff"), Color("a8ecf7"), i % 2 == 0, 2.0, 0.34)
	var n := 34
	for i in n:
		var a := i * TAU / n + randf() * 0.2
		var d := Vector3(sin(a), 0, cos(a))
		var idx := _count
		if _count < MAX_BITS:
			_count += 1
		else:
			idx = randi() % MAX_BITS
		_pos[idx] = at + d * radius * 0.25 + Vector3.UP * 0.15
		_vel[idx] = d * radius * randf_range(1.6, 3.0) + Vector3.UP * randf_range(0.2, 1.6)
		_col[idx] = [Color("b8aea6"), Color("8f8791"), Color("d9f6ff")][i % 3]
		_size[idx] = randf_range(0.10, 0.20)
		_span[idx] = randf_range(0.35, 0.6)
		_life[idx] = _span[idx]
		_grav[idx] = 3.0


## A straight glowing line between two points, for healing and blessings.
func beam(from: Vector3, to: Vector3, color: Color, time := 0.35, width := 0.14) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(width, width, maxf(from.distance_to(to), 0.1))
	mi.mesh = b
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	mi.global_position = (from + to) * 0.5
	if from.distance_to(to) > 0.2:
		mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.98 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, time)
	tw.tween_callback(mi.queue_free)


## Moves every cube: falling, bouncing, shrinking and disappearing.
func _process(delta: float) -> void:
	_clock += delta
	_splat_mat.set_shader_parameter("clock", _clock)
	var i := 0
	while i < _count:
		_life[i] -= delta
		# Gone: move the last cube into its place
		if _life[i] <= 0.0:
			_count -= 1
			_pos[i] = _pos[_count]; _vel[i] = _vel[_count]; _col[i] = _col[_count]
			_size[i] = _size[_count]; _life[i] = _life[_count]; _span[i] = _span[_count]; _grav[i] = _grav[_count]
			continue
		var v := _vel[i]
		v.y -= _grav[i] * delta
		var p := _pos[i] + v * delta
		var half := _size[i] * 0.5
		# Bounce off the floor
		if p.y < half and _grav[i] > 0.0:
			p.y = half
			v = Vector3(v.x * 0.55, -v.y * 0.35, v.z * 0.55)
		_vel[i] = v
		_pos[i] = p
		var s := _size[i] * minf(1.0, _life[i] / _span[i] * 2.5)
		var c := _col[i]
		var o := i * 16
		_buffer[o] = s; _buffer[o + 3] = p.x
		_buffer[o + 5] = s; _buffer[o + 7] = p.y
		_buffer[o + 10] = s; _buffer[o + 11] = p.z
		_buffer[o + 12] = c.r; _buffer[o + 13] = c.g; _buffer[o + 14] = c.b; _buffer[o + 15] = c.a
		i += 1
	_mm.visible_instance_count = _count
	if _count > 0:
		_mm.buffer = _buffer


## A short burst of light.
func flash(at: Vector3, color: Color, energy := 4.0, radius := 5.0, time := 0.25) -> void:
	var l := _lights[_next_light]
	_next_light = (_next_light + 1) % FLASHES
	l.global_position = at + Vector3.UP
	l.light_color = color
	l.omni_range = radius
	l.light_energy = energy
	l.visible = true
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time)
	tw.tween_callback(l.hide)


## Expanding shockwave ring on the floor.
func ring(at: Vector3, radius: float, color: Color, time := 0.35) -> void:
	var q := make_telegraph(0, radius, color)
	add_child(q)
	q.global_position = Vector3(at.x, 0.06, at.z)
	q.scale = Vector3(0.2, 1, 0.2)
	var m: ShaderMaterial = q.material_override
	m.set_shader_parameter("progress", 1.0)
	var tw := q.create_tween().set_parallel()
	tw.tween_property(q, "scale", Vector3(radius, 1, radius), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(f: float) -> void: m.set_shader_parameter("fade", f), 1.0, 0.0, time)
	tw.chain().tween_callback(q.queue_free)


## A flat quad running the ground-warning shader. The caller positions, scales and frees it.
func make_telegraph(shape: int, radius: float, color: Color, half_angle := 0.9) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	mi.mesh = plane
	var m := ShaderMaterial.new()
	m.shader = _telegraph_shader
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("world_radius", radius)
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("half_angle", half_angle)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.scale = Vector3(radius, 1, radius)
	return mi


## The visible claw arc. `yaw` faces +Z, `flip` swings the other way.
func slash(at: Vector3, yaw: float, inner: float, outer: float, half_angle: float, hot: Color, cool: Color,
		flip: bool, marks := 3.0, time := 0.2) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _arc_mesh(inner, outer, half_angle, flip)
	var m := ShaderMaterial.new()
	m.shader = _slash_shader
	m.set_shader_parameter("hot", hot)
	m.set_shader_parameter("cool", cool)
	m.set_shader_parameter("marks", marks)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mi)
	mi.global_position = at
	mi.rotation = Vector3(0.0, yaw, 0.12 if flip else -0.12)
	var tw := mi.create_tween()
	tw.tween_method(func(f: float) -> void: m.set_shader_parameter("t", f), 0.0, 1.0, time)
	tw.tween_callback(mi.queue_free)


## A flat curved strip for slash() to draw on.
func _arc_mesh(inner: float, outer: float, half_angle: float, flip: bool) -> ArrayMesh:
	const STEPS := 18
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in STEPS + 1:
		var f := float(i) / STEPS
		var a := lerpf(-half_angle, half_angle, f)
		var dir := Vector3(sin(a), 0, cos(a))
		var u := 1.0 - f if flip else f
		st.set_uv(Vector2(u, 0.0))
		st.add_vertex(dir * inner)
		st.set_uv(Vector2(u, 1.0))
		st.add_vertex(dir * outer)
	return st.commit()
