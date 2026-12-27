class_name FlameWall
extends Node3D
## A line of standing fire. Raised with F from level 40, and left behind by the best Battering Lunge.
## Hurts and ignites soldiers inside it, burns arrows, and nobody walks into it by choice.

static var burning: Array[FlameWall] = [] ## every wall standing right now
static var _shapes := {} ## flame models, one per fire colour

var a := Vector3.ZERO ## one end
var b := Vector3.ZERO ## the other end
var seconds := 5.0 ## how long it burns
var dps := 40.0 ## damage per second inside the fire
var burn_dps := 9.0 ## damage per second from being set alight
var thickness := 1.0 ## 1 is a full wall, less is a thin trail
var deters := true ## soldiers go around it

var _t := 0.0 ## seconds since it was raised
var _tick := 0.0 ## time until damage is dealt again
var _fire: CPUParticles3D ## sparks above the flames
var _tongues: MultiMesh ## the flames themselves
var _roots: Array[Vector3] = [] ## where each flame stands
var _light: OmniLight3D ## glow on the ground around it
var _strip: ShaderMaterial ## scorched ground effect


## Builds the flames, sparks, scorched ground and light between points a and b.
func _ready() -> void:
	burning.append(self)
	var mid := (a + b) * 0.5
	var length := maxf(a.distance_to(b), 0.4)
	var yaw := atan2((b - a).x, (b - a).z)
	var cols := DragonModel.fire_colors(Game.player.rank(&"flame"))
	_grow_tongues(length, cols)
	# Sparks and a little smoke above them
	_fire = CPUParticles3D.new()
	_fire.amount = clampi(int(length * 5.0), 6, 90)
	_fire.lifetime = 0.9
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 0.13
	_fire.mesh = cube
	var bits := ShaderMaterial.new()
	bits.shader = preload("res://shaders/bits.gdshader")
	_fire.material_override = bits
	_fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fire.emission_box_extents = Vector3(0.35 * thickness, 0.3, length * 0.5)
	_fire.direction = Vector3.UP
	_fire.spread = 14.0
	_fire.gravity = Vector3(0, 1.0, 0)
	_fire.initial_velocity_min = 1.4
	_fire.initial_velocity_max = 3.4 * lerpf(0.5, 1.0, thickness)
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.4, 0.75])
	g.colors = PackedColorArray([VoxelModel.glow(cols[0]), VoxelModel.glow(cols[1]), VoxelModel.glow(cols[2])])
	_fire.color_ramp = g
	_fire.position = mid + Vector3.UP * 0.3
	_fire.rotation.y = yaw
	_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fire)
	# Scorched, glowing ground under the flames
	var strip := Game.fx.make_telegraph(3, 1.0, cols[1])
	strip.scale = Vector3(0.75 * thickness, 1, length)
	strip.material_override.set_shader_parameter("progress", 1.0)
	add_child(strip)
	strip.position = a + Vector3.UP * 0.05
	strip.rotation.y = yaw
	_strip = strip.material_override
	if thickness >= 0.9:
		_light = OmniLight3D.new()
		_light.light_color = cols[1]
		_light.omni_range = 4.0 + length * 0.45
		_light.position = mid + Vector3.UP * 1.4
		add_child(_light)
		for i in int(length):
			Game.fx.burst(a.lerp(b, (i + 0.5) / length) + Vector3.UP * 0.3, [VoxelModel.glow(cols[0]), VoxelModel.glow(cols[1])], 5, 4.0, 0.15, 1.6, 9.0, 0.6, 0.2)


## Two staggered rows of flames, each one a carved tongue that leaps and sways on its own.
func _grow_tongues(length: float, cols: Array) -> void:
	var key := str(cols[1])
	if not _shapes.has(key):
		var m := VoxelModel.new()
		m.jitter = 0.0
		m.spike(Vector3(0, 0, 0), Vector3(0.6, 9, 0), 4.0, 2.7, VoxelModel.glow(cols[0]), VoxelModel.glow(cols[1]))
		m.spike(Vector3(0.6, 9, 0), Vector3(-0.8, 19, 0.4), 2.7, 0.6, VoxelModel.glow(cols[1]), VoxelModel.glow(cols[2]))
		m.spike(Vector3(-2.4, 2, 1), Vector3(-4.0, 11, 1.6), 2.0, 0.6, VoxelModel.glow(cols[0]), VoxelModel.glow(cols[2]))
		_shapes[key] = m.build_smooth(0.07, Vector3.ZERO, 0.4, 1)
	_tongues = MultiMesh.new()
	_tongues.transform_format = MultiMesh.TRANSFORM_3D
	_tongues.mesh = _shapes[key]
	var n := maxi(int(length / (0.34 if thickness >= 0.9 else 0.42)), 2)
	_tongues.instance_count = n
	for i in n:
		var side := (0.24 if i % 2 else -0.24) * thickness
		var along := (b - a).normalized()
		_roots.append(a.lerp(b, (i + 0.5) / n) + along.cross(Vector3.UP) * side)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _tongues
	mmi.material_override = VoxelModel.new_material()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_dance()


## Moves every flame: rising, leaping, swaying and dying down.
func _dance() -> void:
	# Rises from one end of the wall to the other, dies down together
	for i in _roots.size():
		var up := clampf((_t - 0.25 * i / _roots.size()) * 6.0, 0.0, 1.0) * clampf((seconds - _t) * 2.0, 0.0, 1.0)
		var p := i * 2.399
		var tall := (1.0 + 0.30 * sin(_t * 11.0 + p) + 0.16 * sin(_t * 19.0 + p * 1.7)) * lerpf(0.42, 1.15, thickness) * up
		var wide := lerpf(0.55, 1.0, thickness) * lerpf(0.4, 1.0, up) * (1.0 + 0.10 * sin(_t * 9.0 + p * 2.0))
		var lean := Basis(Vector3(1, 0, 0), 0.16 * sin(_t * 7.0 + p)) * Basis(Vector3(0, 0, 1), 0.18 * sin(_t * 8.3 + p * 1.3)) * Basis(Vector3.UP, p)
		_tongues.set_instance_transform(i, Transform3D(lean * Basis.from_scale(Vector3(wide, maxf(tall, 0.01), wide)), _roots[i]))


## Animates the flames every frame.
func _process(_delta: float) -> void:
	_dance()


## Forgets the wall when the arena is cleared.
func _exit_tree() -> void:
	burning.erase(self)


## Hurts and ignites soldiers in the fire ten times a second, until it burns out.
func _physics_process(delta: float) -> void:
	_t += delta
	_strip.set_shader_parameter("fade", clampf((seconds - _t) * 2.0, 0.0, 0.9))
	if _light:
		_light.light_energy = randf_range(1.6, 2.3) * clampf(minf(_t * 5.0, (seconds - _t) * 2.0), 0.0, 1.0)
	if _t > seconds:
		_fire.emitting = false
		burning.erase(self)
		if _t > seconds + 0.8:
			queue_free()
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick += 0.1
	for e: Enemy in Game.world.living_enemies():
		if gap_to(e.global_position) < 0.35 * thickness + e.body_radius:
			e.ignite(burn_dps, Game.player.burn_time)
			e.take_damage(dps * 0.1, &"fire")


## Distance from a point to the middle line of the wall.
func gap_to(p: Vector3) -> float:
	var q := Geometry3D.get_closest_point_to_segment(Vector3(p.x, 0, p.z), a, b)
	return Vector2(p.x - q.x, p.z - q.z).length()


## True if going from `from` to `to` would mean walking through standing fire.
static func between(from: Vector3, to: Vector3) -> bool:
	for w in burning:
		if not w.deters:
			continue
		var hit: Variant = Geometry2D.segment_intersects_segment(Vector2(from.x, from.z), Vector2(to.x, to.z), Vector2(w.a.x, w.a.z), Vector2(w.b.x, w.b.z))
		if hit != null or w.gap_to(to) < 0.7:
			return true
	return false


## True if a point is inside any flames, for burning arrows out of the air.
static func at(p: Vector3) -> bool:
	for w in burning:
		if w.gap_to(p) < 0.45 * w.thickness:
			return true
	return false
