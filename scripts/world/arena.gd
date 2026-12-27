class_name Arena
extends Node3D
## The lair: a castle that fell into a volcano, and the gold the dragon keeps in the middle of it.
## Move cover around by editing PILLARS, RUINS and ROCKS below; archers find it by themselves.
##
## The ruin has six sizes, one per dragon form. expand() brings the walls down and rebuilds them farther out.
## From level 30 the floor opens onto lava (see CHASMS). Soldiers walk around it, but they can be thrown in.

const GATE_HALF := 1.9 ## half the width of a gate
const B := 0.25 ## brick size
const SEGMENT := 2.0 ## walls are built from pieces this long

## Half width and half depth of the playable floor for each dragon form.
const TIERS: Array[Vector2] = [
	Vector2(16.9, 13.9), Vector2(20.9, 15.9), Vector2(24.9, 19.9),
	Vector2(28.9, 21.9), Vector2(32.9, 25.9), Vector2(36.9, 27.9),
]
const PILLARS: Array[Vector3] = [Vector3(-7.4, 0, -5.2), Vector3(7.4, 0, -5.2), Vector3(-7.4, 0, 5.4), Vector3(7.4, 0, 5.4)] ## Where the pillars stand.
## position, width (x), depth (z)
const RUINS: Array[Array] = [
	[Vector3(-12.2, 0, -8.4), 3.5, 1.0], [Vector3(12.2, 0, -8.4), 3.5, 1.0],
	[Vector3(-12.6, 0, 7.8), 1.0, 3.0], [Vector3(12.6, 0, 7.8), 1.0, 3.0],
	[Vector3(-5.0, 0, 10.2), 2.5, 1.0], [Vector3(5.2, 0, -10.2), 2.5, 1.0],
]
const ROCKS: Array[Vector3] = [Vector3(13.2, 0, 3.1), Vector3(-13.0, 0, -3.0), Vector3(5.0, 0, 10.4), Vector3(-5.2, 0, -10.0)] ## Where the boulders lie.
## Heaps of treasure around the nest: x, height in voxels, z. Low enough to wade through.
const HEAPS: Array[Vector3] = [Vector3(-3.7, 9, -2.9), Vector3(3.9, 8, -2.7), Vector3(-3.9, 7, 3.1), Vector3(3.6, 10, 3.2), Vector3(-5.3, 5, 1.7), Vector3(5.4, 5, -1.6)]
const NEST := 4.3 ## radius of the gold around the middle

## How many blows it takes to break stone in each form. -1: it cannot be broken.
const BLOWS: Array[int] = [-1, 4, 2, 1, 1, 1]
const TRAMPLE_STAGE := 3 ## from this form on, the dragon walks straight through stone
const CHASMS: Array[int] = [0, 0, 0, 5, 7, 9] ## how many in each form: levels 1, 10, 20, 30, 40, 50

# Colours of the ruin
const STONE := Color("665a63") ## most bricks
const STONE_DARK := Color("4a404b") ## shaded bricks
const STONE_LIGHT := Color("877880") ## pale bricks and edges
const SOOT := Color("2f2730") ## burnt stone
const EMBER := Color("ff7a2a") ## glowing cracks

static var tier := 0 ## current size, same as the dragon's form
static var half := TIERS[0] ## half the width and depth of the floor right now
static var gates: Array[Dictionary] = [] ## the four gates: position and outward direction
static var stones: Array[Cover] = [] ## every piece of cover still standing
static var chasms: Array[Vector4] = [] ## x, z, radius, phase of its outline
static var shared_material: ShaderMaterial ## one material for the whole ruin
static var _cache := {} ## finished models, so each is built only once

var _mat: ShaderMaterial ## the shared material
var _floor: ShaderMaterial ## the floor's material


## Sets the arena size and moves the gates to match.
static func set_tier(t: int) -> void:
	tier = clampi(t, 0, TIERS.size() - 1)
	half = TIERS[tier]
	gates = [
		{"at": Vector3(0, 0, -half.y), "out": Vector3(0, 0, -1)},
		{"at": Vector3(half.x, 0, 0), "out": Vector3(1, 0, 0)},
		{"at": Vector3(0, 0, half.y), "out": Vector3(0, 0, 1)},
		{"at": Vector3(-half.x, 0, 0), "out": Vector3(-1, 0, 0)},
	]


## True if a point is on the floor, inside the walls.
static func contains(p: Vector3, margin := 0.0) -> bool:
	return absf(p.x) < half.x - margin and absf(p.z) < half.y - margin


## How many blows stone takes in a given form.
static func blows_for(stage: int) -> int:
	return BLOWS[clampi(stage, 0, BLOWS.size() - 1)]


## True if nothing solid stands within `r` of a point, and it is not over lava.
static func is_open(p: Vector3, r: float) -> bool:
	for s in stones:
		if s.gap_to(p) < r:
			return false
	return lava_gap(p) > r


## Distance to the rim of the nearest chasm. Negative over lava.
static func lava_gap(p: Vector3) -> float:
	var best := INF
	for c in chasms:
		best = minf(best, chasm_edge(p, c))
	return best


## Must match chasm() in ground.gdshader.
static func chasm_edge(p: Vector3, c: Vector4) -> float:
	var d := Vector2(p.x - c.x, p.z - c.y)
	var a := atan2(d.y, d.x)
	return d.length() - c.z * (1.0 + 0.16 * sin(a * 3.0 + c.w) + 0.09 * sin(a * 5.0 + c.w * 2.3))


## True if walking from `a` to `b` would cross a chasm.
static func lava_between(a: Vector3, b: Vector3, margin := 0.3) -> bool:
	if chasms.is_empty():
		return false
	var steps := maxi(int(a.distance_to(b) / 0.5), 1)
	for i in range(1, steps + 1):
		if lava_gap(a.lerp(b, float(i) / steps)) < margin:
			return true
	return false


## True where the floor is covered in treasure.
static func on_gold(p: Vector3) -> bool:
	return Vector2(p.x, p.z * 1.15).length() < NEST + 0.6


## Builds the arena.
func _ready() -> void:
	_build()


## Builds everything for the current size, in the right order.
func _build() -> void:
	if shared_material == null:
		shared_material = VoxelModel.new_material()
	_mat = shared_material
	stones.clear()
	chasms.clear()
	_build_walls()
	_build_cover()
	_open_chasms()
	_build_floor()
	_build_hoard()
	_build_scenery()
	_build_torches()
	_build_smoke()


## Brings the old walls down and rebuilds the ruin at the size for a new form.
func expand(new_tier: int) -> void:
	if new_tier == tier:
		return
	# Dust and stones fly along the old walls
	if Game.fx:
		var old := half
		for i in 26:
			var along := randf_range(-1.0, 1.0)
			var at := Vector3(along * old.x, 0.8, old.y * [-1.0, 1.0].pick_random()) if i % 2 == 0 else Vector3(old.x * [-1.0, 1.0].pick_random(), 0.8, along * old.y)
			Game.fx.burst(at, [STONE, STONE_DARK, STONE_LIGHT, VoxelModel.glow(EMBER)], 18, 6.0, 0.28, 1.2, 14.0, 1.6, 1.4)
	for c in get_children():
		remove_child(c)
		c.queue_free()
	set_tier(new_tier)
	_build()


## Same as _mesh_sized(), at brick size.
func _mesh(key: String, make: Callable) -> ArrayMesh:
	return _mesh_sized(B, key, make)


## Builds a voxel mesh once and reuses it for the rest of the session.
func _mesh_sized(size: float, key: String, make: Callable) -> ArrayMesh:
	if not _cache.has(key):
		var m := VoxelModel.new()
		m.jitter = 0.07
		make.call(m)
		_cache[key] = m.build(size)
	return _cache[key]


## Places a model in the arena.
func _show(mesh: Mesh, at: Vector3, yaw := 0.0, scale_ := 1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat
	mi.position = at
	mi.rotation.y = yaw
	mi.scale = Vector3.ONE * scale_
	add_child(mi)
	return mi


## Adds an invisible block that nothing can walk through.
func _solid(at: Vector3, size: Vector3, layer := 1, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	body.position = at
	body.rotation.y = yaw
	add_child(body)


## A breakable piece of cover.
func _stone(mesh: Mesh, at: Vector3, size: Vector3, yaw := 0.0) -> Cover:
	var c := Cover.new()
	c.setup(mesh, at, size, yaw, tier, _mat)
	add_child(c)
	stones.append(c)
	return c


## What is left of a stone. Nothing collides with it.
func leave_rubble(at: Vector3, radius: float) -> void:
	var mesh := _mesh_sized(0.14, "rubble", func(m: VoxelModel) -> void:
		for i in 26:
			var a := i * 2.4
			var r := 1.0 + 5.5 * fmod(i * 0.37, 1.0)
			var s := 1 + i % 2
			var x := int(cos(a) * r)
			var z := int(sin(a) * r)
			m.box(x, 0, z, x + s, s - (i % 3) / 2, z + s, [STONE, STONE_DARK, STONE_LIGHT, SOOT][i % 4]))
	_show(mesh, Vector3(at.x, 0, at.z), at.x * 7.0, clampf(radius, 0.8, 1.7))


# --- floor and walls ---------------------------------------------------------------------------

## Lays the floor and tells its shader where the lava is.
func _build_floor() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(170, 150)
	mi.mesh = plane
	_floor = ShaderMaterial.new()
	_floor.shader = preload("res://shaders/ground.gdshader")
	_floor.set_shader_parameter("half_size", half)
	_floor.set_shader_parameter("heat", 0.22 + 0.15 * tier)
	var holes := PackedVector4Array()
	holes.resize(12)
	for i in chasms.size():
		holes[i] = chasms[i]
	_floor.set_shader_parameter("chasms", holes)
	_floor.set_shader_parameter("chasm_count", chasms.size())
	mi.material_override = _floor
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Picks open ground for the chasms: off the roads to the gates, clear of cover and the nest.
func _open_chasms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + tier
	for attempt in 6000:
		if chasms.size() >= CHASMS[tier]:
			break
		var r := rng.randf_range(1.35, 2.15)
		var p := Vector3(rng.randf_range(-half.x + 4.5, half.x - 4.5), 0, rng.randf_range(-half.y + 4.5, half.y - 4.5))
		if absf(p.x) < 3.4 + r or absf(p.z) < 3.4 + r or Vector2(p.x, p.z).length() < 8.0 or not is_open(p, r + lerpf(1.4, 0.7, attempt / 6000.0)):
			continue
		if chasms.any(func(c: Vector4) -> bool: return Vector2(p.x - c.x, p.z - c.y).length() < lerpf(8.5, 5.5, attempt / 6000.0)):
			continue
		chasms.append(Vector4(p.x, p.z, r, rng.randf() * TAU))


## Colour of one brick in the pattern.
static func _brick(x: int, y: int) -> Color:
	var row := y / 2
	var bx := (x + (row % 2) * 2) / 4 + row * 37
	var r := hash(bx) % 100
	var c := STONE if r < 55 else (STONE_DARK if r < 82 else STONE_LIGHT)
	if y % 2 == 0 and (x + (row % 2) * 2) % 4 == 0:
		c = STONE_DARK.darkened(0.15)
	return c


## A straight run of ruined wall along X, with a crumbling top.
static func _paint_wall(m: VoxelModel, length: int, height: int, thick: int, seed_: int, crenels: bool) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 0.055
	for x in length:
		var broken := int(maxf(noise.get_noise_1d(x) * 9.0 - 0.8, 0.0))
		var h := maxi(height - broken * 2, 2)
		if crenels and broken == 0 and (x / 4) % 2 == 0:
			h += 3
		for y in h:
			for z in thick:
				if x > 0 and x < length - 1 and y < h - 2 and z > 0 and z < thick - 1 and height - y > 3:
					continue # hollow core, never seen
				var c := _brick(x + z, y)
				if y >= h - 1 and noise.get_noise_2d(x * 3.0, z * 9.0) > 0.0:
					c = SOOT if (x + z) % 3 else SOOT.lightened(0.08)
				elif y < 2 and noise.get_noise_2d(x * 2.0, 40.0) > 0.12:
					c = c.lerp(SOOT, 0.6)
				m.put(x, y, z, c)


## Builds four walls with a gate in each.
func _build_walls() -> void:
	var th := 4 # bricks thick
	var t := th * B
	var bricks := int(SEGMENT / B)
	var pick := RandomNumberGenerator.new()
	pick.seed = 11 + tier
	# North and south, each split by a gate
	for north: bool in [true, false]:
		var count := roundi((half.x + 1.0 - GATE_HALF) / SEGMENT)
		var h := 9 if north else 3
		var z0 := -half.y - t if north else half.y
		for side: int in [-1, 1]:
			for i in count:
				var v := pick.randi() % 8
				var mesh := _mesh("wall_%s_%d" % [north, v], func(m: VoxelModel) -> void: _paint_wall(m, bricks, h, th, 40 + v * 7, north))
				var x0 := GATE_HALF + i * SEGMENT if side == 1 else -GATE_HALF - (i + 1) * SEGMENT
				_show(mesh, Vector3(x0, 0, z0))
			var run := count * SEGMENT
			_solid(Vector3(side * (GATE_HALF + run * 0.5), 0, z0 + t * 0.5), Vector3(run, 3.0, t))
	# West and east
	for west: bool in [true, false]:
		var count := roundi((half.y - GATE_HALF) / SEGMENT)
		var x_mid := -half.x - t * 0.5 if west else half.x + t * 0.5
		for side: int in [-1, 1]:
			for i in count:
				var v := pick.randi() % 8
				var mesh := _mesh("wall_side_%d" % v, func(m: VoxelModel) -> void: _paint_wall(m, bricks, 7, th, 90 + v * 5, true))
				# Rotated 90 degrees: local +X runs along -Z, local +Z along +X.
				var z1 := GATE_HALF + (i + 1) * SEGMENT if side == 1 else -GATE_HALF - i * SEGMENT
				_show(mesh, Vector3(x_mid - t * 0.5, 0, z1), PI * 0.5)
			var run := count * SEGMENT
			_solid(Vector3(x_mid, 0, side * (GATE_HALF + run * 0.5)), Vector3(t, 3.0, run))
	# Gate towers, and an invisible barrier that only stops the dragon
	for g in gates:
		var at: Vector3 = g["at"]
		var out: Vector3 = g["out"]
		var across := out.cross(Vector3.UP).abs()
		var south := out.z > 0.5
		for s: float in [-1.0, 1.0]:
			var tower := _mesh("tower_%s" % south, func(m: VoxelModel) -> void:
				var h := 13 if not south else 5
				for y in h:
					for x in 6:
						for z in 6:
							if x == 0 or z == 0 or x == 5 or z == 5 or y >= h - 2:
								m.put(x - 3, y, z - 3, _brick(x + z, y))
				for x in [-4, -3, -1, 0, 2, 3]:
					for z in [-4, -3, -1, 0, 2, 3]:
						if absi(x * 2 + 1) >= 7 or absi(z * 2 + 1) >= 7:
							m.put(x, h, z, STONE_LIGHT)
							m.put(x, h + 1, z, STONE)
				m.box(-4, h - 1, -4, 3, h - 1, 3, STONE_DARK))
			_show(tower, at + out * 0.5 + across * s * (GATE_HALF + 0.5))
			_solid(at + out * 0.5 + across * s * (GATE_HALF + 0.5), Vector3(1.6, 3, 1.6))
		_solid(at + out * 0.6, across * GATE_HALF * 2.0 + out.abs() * 1.0 + Vector3.UP * 3.0, 8)


# --- cover -------------------------------------------------------------------------------------

## Places all the breakable stone.
func _build_cover() -> void:
	for i in PILLARS.size():
		_pillar(PILLARS[i], i)
	for i in RUINS.size():
		_ruin(RUINS[i][0], RUINS[i][1], RUINS[i][2], i)
	for i in ROCKS.size():
		_rock(ROCKS[i], i)
	# Every time the arena grew, pieces of the old walls stayed behind.
	for t in range(1, tier + 1):
		var old := TIERS[t - 1]
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var k := t * 4 + int(sx + 1) + int(sz + 1) / 2
				_ruin(Vector3(sx * old.x * (0.62 if t % 2 == 1 else 0.36), 0, sz * (old.y + 0.4)), 3.5, 1.0, k)
				if t % 2 == 1:
					_ruin(Vector3(sx * (old.x + 0.4), 0, sz * old.y * 0.58), 1.0, 3.0, k + 2)
				else:
					_rock(Vector3(sx * old.x, 0, sz * old.y * 0.5), k)
				# Either tight against the new wall, or far enough from it for a wide dragon to walk between.
				_pillar(Vector3(sx * (old.x + 0.2), 0, sz * (old.y + (0.9 if t % 2 == 1 else -0.4))), k)


## A broken pillar, in four heights.
func _pillar(at: Vector3, i: int) -> void:
	var v := i % 4
	var h: int = [9, 6, 7, 11][v]
	var mesh := _mesh("pillar_%d" % v, func(m: VoxelModel) -> void:
		for y in h:
			for x in range(-4, 4):
				for z in range(-4, 4):
					var r := Vector2(x + 0.5, z + 0.5).length()
					var base := y < 2
					if r < (4.3 if base else 3.2):
						if y >= h - 2 and hash(Vector2i(x * 7 + v, z)) % 3 == 0 and not base:
							continue
						var c := STONE if (x + z + y / 3) % 3 else STONE_LIGHT
						if base:
							c = STONE_DARK
						if r > 2.6 and (x + z) % 2 == 0 and not base:
							c = STONE_DARK
						if hash(Vector3i(x, y, z + v)) % 13 == 0:
							c = SOOT
						if y == 3 and not base:
							c = Color("8a5a34") # a band of old bronze
						m.put(x, y, z, c))
	var s := _stone(mesh, at, Vector3(1.75, 2.0, 1.75))
	s.hide_at(at, 1.0)


## A piece of broken wall.
func _ruin(at: Vector3, w: float, d: float, i: int) -> void:
	var v := i % 6
	var mesh := _mesh("ruin_%d_%d_%d" % [v, int(w * 10), int(d * 10)], func(m: VoxelModel) -> void:
		var nx := int(w / B)
		var nz := int(d / B)
		for x in nx:
			for z in nz:
				var brick := x if nx > nz else z
				var across := z if nx > nz else x
				var h := 4 + hash(brick / 2 + v * 13) % 5
				for y in h:
					# A burnt-out window with a glow behind it
					if brick / 2 == 2 and y in [2, 3] and h > 5:
						m.put(x - nx / 2, y, z - nz / 2, VoxelModel.glow(Color("c2451c"), 0.5) if across == 1 else SOOT)
						continue
					var c := _brick(x + z, y)
					if y == h - 1 and hash(Vector2i(x, z + v)) % 3 == 0:
						c = SOOT
					m.put(x - nx / 2, y, z - nz / 2, c))
	var s := _stone(mesh, at, Vector3(w, 2.0, d))
	var along := Vector3(w * 0.25, 0, 0) if w > d else Vector3(0, 0, d * 0.25)
	s.hide_at(at + along, 0.75)
	s.hide_at(at - along, 0.75)


## Boulders are cooled lava: dark rock with fire still in the seams.
func _rock(at: Vector3, i: int) -> void:
	var v := i % 2
	var mesh := _mesh("rock_%d" % v, func(m: VoxelModel) -> void:
		m.ellipsoid(Vector3(0, 0.6, 0), Vector3(3.4, 3.6 + v, 3.0), func(o: Vector3, k: Vector3i) -> Color:
			if (k.x * 2 + k.y * 3 + k.z) % 11 == 0 and o.y < 0.5:
				return VoxelModel.glow(EMBER, 0.6)
			return SOOT.lightened(0.10) if (k.x + k.y * 2 + k.z) % 4 == 0 else (STONE_DARK if o.y > 0.3 else SOOT.lightened(0.04))))
	var s := _stone(mesh, at, Vector3(1.4, 2.0, 1.3), i * 0.9)
	s.hide_at(at, 0.85)


# --- scenery -----------------------------------------------------------------------------------

## The hoard: a carpet of coins around the middle, heaps you can wade through, and richer things on top.
func _build_hoard() -> void:
	# Mostly gold, some bright coins, a few gems
	var paint := func(k: Vector3i) -> Color:
		var r := hash(k) % 40
		if r == 0 and hash(k + Vector3i.ONE) % 3 == 0: return VoxelModel.glow(Color("5fd8c8") if hash(k * 3) % 2 else Color("ff5a78"), 0.5)
		if r < 3: return Color("f2cf6a")
		return Color("a87022") if r < 13 else (Color("b98028") if r < 30 else Color("cb9334"))
	var nest := _mesh_sized(0.1, "nest", func(m: VoxelModel) -> void:
		m.jitter = 0.06
		var n := FastNoiseLite.new()
		n.seed = 5
		n.frequency = 0.05
		var fine := FastNoiseLite.new()
		fine.seed = 9
		fine.frequency = 0.16
		for x in range(-54, 54):
			for z in range(-48, 48):
				var r := Vector2(x, z * 1.15).length() / (NEST * 10.0)
				var edge := 1.0 - r + n.get_noise_2d(x, z) * 0.55
				var level := edge * 3.4 + fine.get_noise_2d(x, z) * 1.6
				# Leave the middle hollowed out, where the dragon sleeps
				level -= maxf(0.42 - r, 0.0) * 5.0
				if level < 0.45 or (level < 0.9 and hash(Vector2i(x, z)) % 3 == 0):
					continue
				var top := clampi(int(level), 0, 3)
				m.put(x, top, z, paint.call(Vector3i(x, top, z)))
				for y in top:
					m.put(x, y, z, Color("8a5a1c")))
	_show(nest, Vector3.ZERO)
	var heap := _mesh_sized(0.1, "heap", func(m: VoxelModel) -> void:
		m.jitter = 0.14
		m.ellipsoid(Vector3(0, -1, 0), Vector3(12, 7.0, 9), func(_o: Vector3, k: Vector3i) -> Color: return paint.call(k))
		for k: Vector3i in m.cells.keys():
			if k.y < 0 or (hash(k) % 5 == 0 and not m.cells.has(k + Vector3i.UP)):
				m.cells.erase(k)
		# A sword someone no longer needs, a crown, a goblet
		m.box(5, 3, 1, 5, 12, 1, Color("c4d3dd"))
		m.box(4, 10, 1, 6, 10, 1, Color("8a5a3c"))
		m.box(5, 11, 1, 5, 12, 1, Color("5e3b2e"))
		for i in 8:
			var a := i * TAU / 8.0
			m.box(-5 + int(roundf(cos(a) * 2.2)), 5, 2 + int(roundf(sin(a) * 2.2)), -5 + int(roundf(cos(a) * 2.2)), 6 + i % 2, 2 + int(roundf(sin(a) * 2.2)), Color("ffe08a")))
	# Heaps around the nest
	for i in HEAPS.size():
		var h := HEAPS[i]
		_show(heap, Vector3(h.x, 0, h.z), i * 1.7, 0.55 + h.y * 0.065)
	var chest := _mesh_sized(0.1, "chest", func(m: VoxelModel) -> void:
		m.box(-5, 0, -3, 4, 4, 2, Color("6e4128"))
		m.box(-5, 0, -3, -5, 5, 2, Color("c8861f"))
		m.box(4, 0, -3, 4, 5, 2, Color("c8861f"))
		m.box(-4, 5, -2, 3, 5, 1, Color("f7cb55"))
		m.box(-2, 6, -1, 1, 6, 0, Color("fff0a8"))
		m.box(-5, 5, -5, 4, 9, -4, Color("7d4c30"))
		m.box(-1, 2, 3, 0, 4, 3, Color("ffe08a"))
		m.put(-3, 6, 0, VoxelModel.glow(Color("ff5a78"), 0.7))
		m.put(2, 6, -1, VoxelModel.glow(Color("5fd8c8"), 0.7)))
	for spot: Array in [[Vector3(-4.6, 0, -1.2), 0.9], [Vector3(4.7, 0, 1.5), -0.7], [Vector3(1.9, 0, -4.3), -0.15]]:
		_show(chest, spot[0], spot[1], 1.15)
	# Overflow in the corners and along the walls
	for at: Vector3 in [Vector3(-half.x + 1.9, 0, -half.y + 1.6), Vector3(half.x - 1.8, 0, -half.y + 1.7), Vector3(-half.x + 1.7, 0, half.y - 1.6), Vector3(half.x - 1.9, 0, half.y - 1.5)]:
		_show(heap, at, at.x, 1.15 + 0.2 * tier)
	# Loose coins scattered around the edge
	var coin := _mesh_sized(0.09, "coin", func(m: VoxelModel) -> void:
		m.box(-1, 0, -1, 0, 0, 0, Color("c48c30"))
		m.put(0, 0, 0, Color("eec25a")))
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var spots: Array[Transform3D] = []
	for i in 620:
		var a := rng.randf() * TAU
		var r := NEST * (0.75 + absf(rng.randfn(0.0, 0.42)))
		var p := Vector3(cos(a) * r, 0, sin(a) * r / 1.15)
		if lava_gap(p) > 0.2:
			spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.35)), p))
	_multi(coin, spots)


## Draws many copies of one model at almost no cost.
func _multi(mesh: ArrayMesh, spots: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Bones, helmets, banners, and the volcano outside the walls. None of it blocks the way.
func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var area := (half.x * half.y) / (TIERS[0].x * TIERS[0].y)
	var pebble := _mesh_sized(0.1, "pebble", func(m: VoxelModel) -> void:
		m.box(-1, 0, -1, 1, 0, 0, STONE_DARK)
		m.box(0, 1, -1, 1, 1, 0, STONE))
	var shard := _mesh_sized(0.1, "shard", func(m: VoxelModel) -> void:
		m.spike(Vector3(0, 0, 0), Vector3(1.5, 5, 0.5), 1.3, 0.5, SOOT, STONE_DARK)
		m.spike(Vector3(-2, 0, 1), Vector3(-3, 3, 1.5), 1.0, 0.5, SOOT, SOOT.lightened(0.1))
		m.put(0, 0, 1, VoxelModel.glow(EMBER, 0.6)))
	var bones := _mesh_sized(0.08, "bones", func(m: VoxelModel) -> void:
		var c := Color("b8a894")
		m.box(-4, 0, 0, 3, 0, 0, c)
		m.box(-4, 0, -1, -4, 0, 1, c)
		m.box(3, 0, -1, 3, 0, 1, c)
		m.box(1, 0, 3, 3, 2, 5, c)
		m.box(1, 1, 5, 1, 1, 5, SOOT)
		m.box(3, 1, 5, 3, 1, 5, SOOT))
	var helm := _mesh_sized(0.08, "helm", func(m: VoxelModel) -> void:
		m.ellipsoid(Vector3(0, 0.5, 0), Vector3(3, 3.4, 3), func(o: Vector3, _k: Vector3i) -> Color: return Color("7b8494") if o.y > 0.3 else Color("4c5363"))
		m.box(-2, 1, 2, 1, 1, 3, SOOT))
	_scatter(pebble, int(110 * area), rng, 0.0)
	_scatter(shard, int(46 * area), rng, 0.55)
	_scatter(bones, int(16 * area), rng, 0.25)
	_scatter(helm, int(7 * area), rng, 0.3)
	# Torn banners on the north wall
	var banner := _mesh_sized(0.1, "banner", func(m: VoxelModel) -> void:
		for x in 7:
			var l: int = [15, 17, 12, 18, 14, 9, 13][x]
			for y in l:
				var c := Color("6e1a26") if x > 0 and x < 6 else Color("b87a1c")
				if absi(x - 3) + absi(y - 8) < 4 and absi(x - 3) + absi(y - 8) > 1:
					c = Color("b87a1c")
				if y >= l - 2:
					c = VoxelModel.glow(EMBER, 0.6) if (x + y) % 2 == 0 else SOOT # still smouldering
				m.put(x - 3, -y, 0, c)
		m.box(-5, 1, 0, 5, 1, 1, Color("3d2a26")))
	var x0 := 6.0
	while x0 < half.x - 2.0:
		_show(banner, Vector3(x0, 2.05, -half.y + 0.1))
		_show(banner, Vector3(-x0, 2.05, -half.y + 0.1))
		x0 += 7.0
	# Outside: basalt columns standing in the lava, dead trees and what is left of the towers
	var basalt: Array[ArrayMesh] = []
	for v in 3:
		basalt.append(_mesh("basalt_%d" % v, func(m: VoxelModel) -> void:
			for i in 7:
				var a := i * 2.4 + v
				var cx := int(cos(a) * (i * 0.75))
				var cz := int(sin(a) * (i * 0.75))
				var h := 11 - i + (hash(i * 7 + v) % 4) + v
				for x in range(-2, 2):
					for z in range(-2, 2):
						for y in h:
							var c := SOOT.lightened(0.05 * (i % 3)) if y < h - 1 else STONE_DARK
							if y < 2:
								c = VoxelModel.glow(Color("ff5a1a"), 0.55 - 0.2 * y)
							m.put(cx + x, y, cz + z, c)))
	var tower := _mesh("fallen_tower", func(m: VoxelModel) -> void:
		for y in 26:
			for x in range(-7, 7):
				for z in range(-7, 7):
					var r := Vector2(x + 0.5, z + 0.5).length()
					var lip := 6.9 if y in [18, 19, 20] else 6.0
					var gone := 19 + int(5.0 * sin(atan2(z, x) * 1.5 + 0.6))
					if r < lip and r > lip - 1.8 and y < gone:
						m.put(x, y, z, VoxelModel.glow(Color("ff8a2a"), 0.7) if y in [11, 12, 13] and absi(x) < 2 and z > 0 else _brick(int(atan2(z, x) * 6.0), y)))
	var snag := _mesh_sized(0.16, "snag", func(m: VoxelModel) -> void:
		var bark := Color("241c22")
		m.spike(Vector3(0, 0, 0), Vector3(1, 12, 0), 1.4, 0.8, bark, bark)
		m.spike(Vector3(1, 12, 0), Vector3(-1, 19, 1), 0.8, 0.5, bark, bark.lightened(0.1))
		m.spike(Vector3(0.6, 8, 0), Vector3(6, 14, 2), 0.7, 0.5, bark, VoxelModel.glow(EMBER, 0.5))
		m.spike(Vector3(0.6, 10, 0), Vector3(-5, 15, -2), 0.7, 0.5, bark, bark)
		m.spike(Vector3(1, 12, 0), Vector3(4, 17, -3), 0.6, 0.5, bark, VoxelModel.glow(EMBER, 0.4)))
	# Scatter them outside, away from the roads to the gates
	for i in int(44 * lerpf(1.0, area, 0.4)):
		var side := rng.randi() % 4
		var hx := half.x
		var hy := half.y
		var p := Vector3.ZERO
		match side:
			0: p = Vector3(rng.randf_range(-hx - 9, hx + 9), 0, rng.randf_range(-hy - 11, -hy - 3.0))
			1: p = Vector3(rng.randf_range(hx + 3, hx + 11), 0, rng.randf_range(-hy - 3, hy + 5))
			2: p = Vector3(rng.randf_range(-hx - 11, -hx - 3), 0, rng.randf_range(-hy - 3, hy + 5))
			3: p = Vector3(rng.randf_range(-hx - 9, hx + 9), 0, rng.randf_range(hy + 5.0, hy + 12))
		if absf(p.x) < 3.4 or absf(p.z) < 3.4:
			continue
		_show(basalt[i % 3] if i % 4 else snag, p, rng.randf() * TAU, rng.randf_range(0.75, 1.3))
	for sx: float in [-1.0, 1.0]:
		_show(tower, Vector3(sx * (half.x + 1.6), 0, -half.y - 1.6), 0.4 * sx)
		_show(tower, Vector3(sx * half.x * 0.52, 0, -half.y - 3.4), 1.4 * sx, 0.85)


## Smoke drifts over everything in one sheet, and stands in columns outside the walls.
func _build_smoke() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(170, 150)
	mi.mesh = plane
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/smoke.gdshader")
	m.render_priority = 30
	m.set_shader_parameter("half_size", half)
	m.set_shader_parameter("density", 0.80 + 0.05 * tier)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = 3.4
	add_child(mi)
	var spots: Array[Vector3] = [Vector3(-half.x - 2.2, 0, -half.y * 0.5), Vector3(half.x + 2.2, 0, half.y * 0.45), Vector3(half.x * 0.6, 0, -half.y - 2.4), Vector3(-half.x * 0.3, 0, -half.y - 2.6)]
	for c in chasms:
		spots.append(Vector3(c.x, 0, c.y))
	# One smoke column at each spot, thinner over the lava
	for i in spots.size():
		var f := CPUParticles3D.new()
		var inside := i >= 4
		f.amount = 7 if inside else 16
		f.lifetime = 3.4
		f.preprocess = 3.0
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * (0.22 if inside else 0.55)
		f.mesh = bm
		f.material_override = _mat
		f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		f.emission_sphere_radius = 0.9
		f.direction = Vector3(0.35, 1, -0.1)
		f.spread = 10.0
		f.gravity = Vector3(0.25, 0, 0)
		f.initial_velocity_min = 0.6
		f.initial_velocity_max = 1.3
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.25))
		curve.add_point(Vector2(0.4, 1))
		curve.add_point(Vector2(1, 0.05))
		f.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		grad.offsets = PackedFloat32Array([0, 0.12, 0.3, 0.6])
		grad.colors = PackedColorArray([VoxelModel.glow(Color("ff8a2a")), Color("5a3a3a"), Color("40343c"), Color("2c242c")])
		f.color_ramp = grad
		f.position = spots[i] + Vector3.UP * (0.05 if inside else 0.6)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f)


## Spreads copies of a small model over the floor, mostly near the walls.
func _scatter(mesh: ArrayMesh, count: int, rng: RandomNumberGenerator, min_edge: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var p := Vector3.ZERO
		for attempt in 12:
			p = Vector3(rng.randf_range(-half.x + 0.4, half.x - 0.4), 0, rng.randf_range(-half.y + 0.4, half.y - 0.4))
			var edge := maxf(absf(p.x) / half.x, absf(p.z) / half.y)
			if edge > min_edge + rng.randf() * (1.0 - min_edge) and (absf(p.x) > 2.2 and absf(p.z) > 2.0 or min_edge == 0.0) and lava_gap(p) > 0.35:
				break
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.3)), p))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## Two burning braziers and a light at every gate.
func _build_torches() -> void:
	var brazier := _mesh_sized(0.1, "brazier", func(m: VoxelModel) -> void:
		m.box(-1, 0, -1, 0, 8, 0, Color("2b2330"))
		m.box(-3, 9, -3, 2, 10, 2, Color("2b2330"))
		m.box(-2, 11, -2, 1, 11, 1, VoxelModel.glow(Color("ff9a2e"), 0.9))
		m.box(-3, 0, -3, 2, 0, 2, Color("2b2330")))
	for g in gates:
		var at: Vector3 = g["at"]
		var out: Vector3 = g["out"]
		var across := out.cross(Vector3.UP).abs()
		for s: float in [-1.0, 1.0]:
			var p := at - out * 0.9 + across * s * (GATE_HALF + 0.9)
			_show(brazier, p)
			var f := CPUParticles3D.new()
			f.amount = 14
			f.lifetime = 0.7
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE * 0.17
			f.mesh = bm
			f.material_override = _mat
			f.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			f.emission_box_extents = Vector3(0.16, 0.05, 0.16)
			f.direction = Vector3.UP
			f.spread = 8.0
			f.gravity = Vector3.ZERO
			f.initial_velocity_min = 0.7
			f.initial_velocity_max = 1.4
			var curve := Curve.new()
			curve.add_point(Vector2(0, 1))
			curve.add_point(Vector2(1, 0.1))
			f.scale_amount_curve = curve
			var grad := Gradient.new()
			grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
			grad.offsets = PackedFloat32Array([0, 0.3, 0.65])
			grad.colors = PackedColorArray([VoxelModel.glow(Color("fff0b0")), VoxelModel.glow(Color("ff9a2e")), VoxelModel.glow(Color("d8361f"))])
			f.color_ramp = grad
			f.position = p + Vector3.UP * 1.2
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(f)
		var l := OmniLight3D.new()
		l.light_color = Color("ff8f3a")
		l.light_energy = 1.7
		l.omni_range = 7.5
		l.omni_attenuation = 1.4
		l.position = at - out * 1.2 + Vector3.UP * 1.8
		add_child(l)


## A few embers always hang in the air.
func _process(delta: float) -> void:
	if Game.fx and randf() < delta * (5.0 + 3.0 * tier):
		var c := Game.player.global_position if Game.player else Vector3.ZERO
		var p := c + Vector3(randf_range(-20, 20), randf_range(0.1, 2.0), randf_range(-14, 14))
		Game.fx.ember(p, Color("ffb35c"), 0.35, 0.06, 2.6)
