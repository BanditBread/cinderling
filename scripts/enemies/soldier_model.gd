class_name SoldierModel
extends Node3D
## Bodies and animation for every human enemy. Faces +Z.
##
## Bodies are painted on a fine voxel grid and then smoothed. Every limb has a joint: thigh and shin,
## upper arm and forearm, and a wrist that keeps the weapon pointing where it should. Capes, scarves and
## braids hang from their own joints and lag behind. Each type comes as a man or a woman, in two looks.
##
## Meshes are cached, so a big wave costs no more to build than a small one.

const V := 0.06 ## paint resolution, in world units

# Shared colours
const STEEL := Color("a9b8c9") ## metal
const STEEL_DARK := Color("66758c") ## metal in shadow
const STEEL_LIGHT := Color("dbe6ee") ## metal in light
const WOOD := Color("8a5a3c") ## shafts and bows
const WOOD_DARK := Color("5e3b2e") ## boots and belts
const LEATHER := Color("7a5240") ## gloves and quivers
const DARK := Color("2b2436") ## eyes and visors
const GOLD := Color("f0c04a") ## trim for elites
const CREAM := Color("f3ead6") ## cloth, feathers and horn
const SKINS: Array[Color] = [Color("e8b996"), Color("9a6446"), Color("f0cbb0"), Color("c48a64")] ## skin colours
const HAIRS: Array[Color] = [Color("8a4a2a"), Color("2a2028"), Color("d8b060"), Color("5c3a2c")] ## hair colours

const KINDS: Array[StringName] = [&"footman", &"knight", &"archer", &"mage", &"ranger", &"cleric"] ## every soldier type
const LOOKS := 2 ## variations of each type

static var _cache := {} ## finished meshes, so each is built only once

# Animation inputs, set by Enemy
var material := VoxelModel.new_material() ## one per soldier, so each can flash alone
var speed_ratio := 0.0 ## how fast it moves, 1 is normal speed
var pace := 0.0 ## real walking speed, so feet keep up with the ground
var cheer := false ## jumps for joy when the dragon falls
var charging := false ## caster is building a spell
var charge := 0.0 ## how far along the spell is, 0..1
var drawing := 0.0 ## how far the bow is pulled, 0..1
var spell_color := Color("d9a3ff") ## colour of the glowing orb
var running := false ## elite knight in full charge
var crouch := 0.0 ## leap / dash squash, 0..1
var hop := 0.0 ## height off the ground, for leaps

# Animation state
var _kind := &"footman" ## soldier type
var _pose := Enemy.State.ENTER ## state being shown
var _pose_t := 0.0 ## seconds in that state
var _walk := randf() * TAU ## position in the walk cycle
var _t := randf() * 10.0 ## seconds alive
var _amt := 0.0 ## how much of the walk shows, 0 standing to 1 walking
var _loosed := 0.0 ## bowstring snapping back, fades to 0
var _cast := 0.0 ## throwing gesture, fades to 0
var _parts := {} ## joints by name
var _heights := {} ## where each joint sits
var _orb: MeshInstance3D ## glowing ball while casting
var _orb_mat: StandardMaterial3D ## its colour


## Builds every soldier's meshes ahead of time, so nobody's first appearance causes a hitch.
static func warm_up() -> void:
	for kind in KINDS:
		for elite: bool in [false, true]:
			for woman: bool in [false, true]:
				for look in LOOKS if not elite else 1:
					_meshes_for(kind, elite, woman, look)


## Returns the meshes for a soldier, building them the first time.
static func _meshes_for(kind: StringName, elite: bool, woman: bool, look: int) -> Dictionary:
	var key := "%s_%s_%s_%d" % [kind, elite, woman, look]
	if not _cache.has(key):
		_cache[key] = _make_meshes(kind, elite, woman, look)
	return _cache[key]


## Puts the body together, joint by joint.
func build(kind: StringName, elite: bool, woman := false) -> void:
	_kind = kind
	var made := _meshes_for(kind, elite, woman, 0 if elite else randi() % LOOKS)
	for part: StringName in made:
		var p: Dictionary = made[part]
		var pivot := Node3D.new()
		pivot.position = (p["at"] as Vector3) * V
		if p["on"] == &"":
			add_child(pivot)
		else:
			(_parts[p["on"]] as Node3D).add_child(pivot)
		for mesh: ArrayMesh in p["meshes"]:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = material
			pivot.add_child(mi)
		_parts[part] = pivot
		_heights[part] = pivot.position
	# Casters get a glowing orb
	if kind == &"mage" or kind == &"cleric":
		_orb = MeshInstance3D.new()
		var b := SphereMesh.new()
		b.radius = 0.13
		b.height = 0.26
		b.radial_segments = 8
		b.rings = 4
		_orb.mesh = b
		_orb_mat = StandardMaterial3D.new()
		_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_orb.material_override = _orb_mat
		_orb.position = Vector3(0.0, 2.35, 0.35)
		_orb.visible = false
		add_child(_orb)


## Shows a new state from its beginning.
func set_pose(s: Enemy.State) -> void:
	_pose = s
	_pose_t = 0.0


## The string snaps back.
func loose() -> void:
	_loosed = 1.0


## A quick throw with the free hand.
func cast() -> void:
	_cast = 1.0


## Colours for the scraps that fly when this soldier falls.
func gore_colors() -> Array:
	match _kind:
		&"knight": return [STEEL, STEEL_DARK, STEEL_LIGHT, Color("3f6fc4")]
		&"archer": return [Color("4f8a4a"), Color("38633f"), LEATHER, SKINS[0]]
		&"mage": return [Color("6a3fa8"), Color("4a2a7d"), GOLD, SKINS[0]]
		&"ranger": return [Color("6d4a3a"), Color("c2a15a"), Color("3c4a3a"), SKINS[0]]
		&"cleric": return [CREAM, STEEL, Color("c9524a"), SKINS[0]]
	return [Color("c9963f"), LEATHER, STEEL, SKINS[0]]


# --- paint -------------------------------------------------------------------------------------

## One plain colour.
static func _flat(c: Color) -> Callable:
	return func(_o: Vector3, _k: Vector3i) -> Color: return c


## Cloth with soft vertical folds.
static func _folds(c: Color) -> Callable:
	return func(_o: Vector3, k: Vector3i) -> Color:
		return c.darkened(0.18) if posmod(k.x + k.z, 4) == 0 else c


## Plate with a bright top edge.
static func _plate(c := STEEL, hi := STEEL_LIGHT, lo := STEEL_DARK) -> Callable:
	return func(o: Vector3, _k: Vector3i) -> Color:
		return hi if o.y > 0.55 else (lo if o.y < -0.6 else c)


## Rings of mail.
static func _mail(c := STEEL_DARK) -> Callable:
	return func(_o: Vector3, k: Vector3i) -> Color:
		return c.lightened(0.18) if posmod(k.x + k.y * 2 + k.z, 3) == 0 else c


# --- body building blocks ----------------------------------------------------------------------

## b[part] = soft meshes, hard-edged meshes, where the joint is, and which part it hangs from.
static func _add(b: Dictionary, part: StringName, on: StringName, at: Vector3, soft: Array, hard: Array = []) -> void:
	b[part] = {"on": on, "at": at, "soft": soft, "hard": hard}


const THIGH := 4.5 ## length of the upper leg
const SHIN := 4.7 ## length of the lower leg


## Both legs, each with a knee. `hips` is half the distance between them.
static func _legs(b: Dictionary, upper: Color, boot: Color, hips: float, r := 1.7, plate: Variant = null) -> void:
	for side: float in [1.0, -1.0]:
		var n := &"thigh_l" if side > 0 else &"thigh_r"
		var t := VoxelModel.new()
		t.spike(Vector3.ZERO, Vector3(0, -THIGH, 0.2), r + 0.35, r, upper, upper)
		var s := VoxelModel.new()
		s.ellipsoid(Vector3(0, -0.1, 0.1), Vector3.ONE * (r + 0.1), _flat(upper.darkened(0.1)))
		s.spike(Vector3(0, -0.4, 0), Vector3(0, -SHIN + 1.5, -0.3), r, r - 0.35, boot, boot)
		s.ellipsoid(Vector3(0, -1.6, -0.35), Vector3(r + 0.05, 1.9, r + 0.2), _flat(boot)) # calf
		s.ellipsoid(Vector3(0, -SHIN + 0.9, 0.9), Vector3(r - 0.1, 1.2, r + 1.2), _flat(boot.darkened(0.12)))
		# Armour over the legs
		if plate is Color:
			t.ellipsoid(Vector3(0, -2.0, 0.5), Vector3(r + 0.5, 2.6, r + 0.5), _plate(plate, (plate as Color).lightened(0.3), (plate as Color).darkened(0.3)))
			s.ellipsoid(Vector3(0, 0, 0.8), Vector3(r + 0.3, 1.4, r), _flat((plate as Color).lightened(0.25)))
			s.ellipsoid(Vector3(0, -2.3, 0.3), Vector3(r + 0.3, 2.2, r + 0.3), _plate(plate, (plate as Color).lightened(0.2), (plate as Color).darkened(0.3)))
		_add(b, n, &"", Vector3(side * hips, THIGH + SHIN, 0), [t])
		_add(b, &"shin_l" if side > 0 else &"shin_r", n, Vector3(0, -THIGH, 0.2), [s])


## Both arms, each with an elbow and a wrist. Whatever is held goes on tool_l / tool_r.
static func _arms(b: Dictionary, sleeve: Color, glove: Color, shoulders: Vector2, r := 1.35, extra := Callable()) -> void:
	for side: float in [1.0, -1.0]:
		var l := side > 0
		var u := VoxelModel.new()
		u.spike(Vector3(0, 0.2, 0), Vector3(side * 0.7, -3.9, 0), r + 0.35, r, sleeve, sleeve)
		var f := VoxelModel.new()
		f.ellipsoid(Vector3(0, 0, 0), Vector3.ONE * (r + 0.05), _flat(sleeve.darkened(0.08)))
		f.spike(Vector3.ZERO, Vector3(0, -3.2, 0.1), r - 0.05, r - 0.3, sleeve.darkened(0.08), glove)
		f.ellipsoid(Vector3(0, -3.9, 0.2), Vector3(1.25, 1.35, 1.3), _flat(glove))
		# Extra pieces, such as shoulder plates or wide sleeves
		if extra.is_valid():
			extra.call(u, f, side)
		var a := &"arm_l" if l else &"arm_r"
		var e := &"fore_l" if l else &"fore_r"
		_add(b, a, &"torso", Vector3(side * shoulders.x, shoulders.y, 0), [u])
		_add(b, e, a, Vector3(side * 0.7, -3.9, 0), [f])


## Puts a weapon or shield in one hand.
static func _hold(b: Dictionary, left: bool, m: VoxelModel) -> void:
	_add(b, &"tool_l" if left else &"tool_r", &"fore_l" if left else &"fore_r", Vector3(0, -3.9, 0.3), [], [m])


## Chest, waist and hips. Women are narrower at the shoulder and waist.
static func _trunk(w: float, d: float, woman: bool, chest: Callable, waist: Callable, hips: Callable) -> VoxelModel:
	var t := VoxelModel.new()
	var top := w * (0.90 if woman else 1.0)
	t.ellipsoid(Vector3(0, -0.2, 0), Vector3(w * (0.92 if woman else 0.88), 2.5, d * 0.98), hips)
	t.ellipsoid(Vector3(0, 2.7, 0), Vector3(w * (0.72 if woman else 0.86), 3.4, d * (0.80 if woman else 0.90)), waist)
	t.ellipsoid(Vector3(0, 6.4, 0.1), Vector3(top, 3.7, d), chest)
	t.ellipsoid(Vector3(0, 9.4, 0), Vector3(1.7, 1.5, 1.7), chest)
	return t


## A bare head with a face, and a beard if given a colour.
static func _head(skin: Color, woman: bool, beard := Color.TRANSPARENT) -> VoxelModel:
	var m := VoxelModel.new()
	m.ellipsoid(Vector3(0, 3.7, 0), Vector3(3.0 if woman else 3.2, 3.7, 3.2), _flat(skin))
	m.box2(1, 3, 2, 1, 4, 3, DARK)
	m.box2(1, 5, 3, 1, 5, 3, skin.darkened(0.45))
	m.box(-1, 2, 3, 0, 3, 3, skin.darkened(0.14)) # nose
	if woman:
		m.box(-1, 1, 2, 0, 1, 2, Color("a84a4a"))
	elif beard.a > 0.0:
		m.ellipsoid(Vector3(0, 1.2, 1.4), Vector3(2.6, 1.9, 2.2), _flat(beard))
		m.box(-1, 1, 3, 0, 1, 3, beard.darkened(0.3))
	return m


## A rope of hair on its own joint, from the back of the head.
static func _braid(b: Dictionary, hair: Color, length := 9.0, at := Vector3(0, 3.0, -2.6)) -> void:
	var m := VoxelModel.new()
	m.spike(Vector3.ZERO, Vector3(0, -length, -0.8), 1.45, 0.8, hair, hair.darkened(0.15))
	for i in int(length / 2.0):
		m.ellipsoid(Vector3(0, -1.0 - i * 2.0, -0.2 - i * 0.16), Vector3(1.6 - i * 0.12, 0.9, 1.5 - i * 0.12), _flat(hair.lightened(0.10) if i % 2 else hair))
	m.ellipsoid(Vector3(0, -length + 1.0, -0.7), Vector3(1.0, 0.7, 1.0), _flat(GOLD))
	_add(b, &"hair", &"head", at, [m])


## Hair worn openly: a full cap, a parting, and a tail on its own joint. Reads from above.
static func _open_hair(b: Dictionary, h: VoxelModel, hair: Color, band: Color, length := 8.0, high := false) -> void:
	h.ellipsoid(Vector3(0, 4.7, -0.7), Vector3(3.7, 3.7, 3.7), func(o: Vector3, k: Vector3i) -> Color: return hair.lightened(0.14) if o.y > 0.6 and posmod(k.x, 3) == 0 else hair)
	for x in range(-2, 2): # the face shows under the fringe
		for y in range(1, 5):
			h.erase(x, y, 3)
	h.spike(Vector3(-2.6, 5.6, 2.6), Vector3(2.6, 6.2, 2.4), 0.9, 0.7, hair, hair.darkened(0.1))
	for side: float in [1.0, -1.0]:
		h.spike(Vector3(side * 2.9, 4.4, 1.6), Vector3(side * 3.1, 0.2, 1.4), 1.0, 0.6, hair, hair.darkened(0.12))
	h.ellipsoid(Vector3(0, 5.6, -0.5), Vector3(3.95, 0.65, 3.95), _flat(band))
	_braid(b, hair, length, Vector3(0, 6.6 if high else 4.0, -3.4))


## Cloth hanging from the shoulders, on its own joint so it can stream out behind.
static func _cape(b: Dictionary, c: Color, width: float, length: int, flare := 0.10, trim := Color.TRANSPARENT) -> void:
	var m := VoxelModel.new()
	for y in length:
		var w := width + y * flare
		for x in range(int(-w), int(w) + 1):
			var fold := 1 if posmod(x, 3) == 0 else 0
			var paint := c.darkened(0.16) if fold else c
			if trim.a > 0.0 and y >= length - 1:
				paint = trim
			m.box(x, -y, -1 - fold, x, -y, -fold, paint)
	_add(b, &"cape", &"torso", Vector3(0, 8.6, -2.6), [m])


## The skirts of a coat or robe, hanging from the waist and open at the front, so the legs show.
static func _skirt(b: Dictionary, c: Color, trim: Color, r0: float, r1: float, length: int, open := 1.4) -> void:
	var m := VoxelModel.new()
	for y in length:
		var f := float(y) / length
		var r := lerpf(r0, r1, f)
		for x in range(-8, 8):
			for z in range(-8, 8):
				var q := Vector2(x + 0.5, z + 0.5)
				var wave := r + 0.4 * sin(atan2(q.y, q.x) * 7.0)
				if q.length() < wave and q.length() > wave - 1.5:
					# Leave the front open
					if z > 0 and absf(q.x) < open * f * 2.0:
						continue
					m.put(x, -y, z, trim if y >= length - 1 or (z > 0 and absf(q.x) < open * f * 2.0 + 1.0) else (c.darkened(0.17) if posmod(int(atan2(q.y, q.x) * 4.5), 2) == 0 else c))
	_add(b, &"skirt", &"", Vector3(0, THIGH + SHIN + 0.8, 0), [m])


## Blade along +Z, edge down and flat faces sideways, so from above you see a slim blade.
static func _sword(length: int, width: int, guard: Color, blade := STEEL_LIGHT) -> VoxelModel:
	var m := VoxelModel.new()
	m.jitter = 0.02
	m.box(0, 0, -4, 0, 0, 0, WOOD_DARK)
	m.box(0, -1, -5, 0, 0, -5, guard)
	m.box(-1, -width - 1, 1, 1, width, 1, guard)
	for i in length:
		var w := width if i < length - width * 2 else maxi(width - (i - (length - width * 2) + 1) / 2, 0)
		for dy in range(-w, w):
			m.put(0, dy, 2 + i, blade if dy < 0 else blade.darkened(0.22))
	return m


## Shaft along +Z, leaf-shaped head.
static func _spear(ahead: int, behind: int, tassel: Color, broad := false) -> VoxelModel:
	var m := VoxelModel.new()
	m.jitter = 0.02
	m.box(0, 0, -behind, 0, 0, ahead, WOOD)
	m.box(0, 0, -behind - 1, 0, 0, -behind, STEEL_DARK)
	m.box(-1, -1, ahead - 1, 1, 1, ahead, tassel)
	for i in 7:
		var w: int = [1, 1, 1, 1, 1, 0, 0][i]
		m.box(-w, 0, ahead + 1 + i, w, 0, ahead + 1 + i, STEEL_LIGHT)
	if broad:
		for i in 5: # an axe blade on one side, a hook on the other
			m.box(1, 0, ahead - 6 + i, 3 + mini(i, 4 - i), 0, ahead - 6 + i, STEEL)
		m.box(-4, 0, ahead - 4, -1, 0, ahead - 4, STEEL)
	return m


## Upright, grip at the origin, arrow side toward +Z.
static func _bow(c: Color, half: int, recurve := false) -> VoxelModel:
	var m := VoxelModel.new()
	m.jitter = 0.02
	for i in range(-half, half + 1):
		var f := absf(i) / half
		var bend := -3.0 * f * f
		if recurve and f > 0.72:
			bend += (f - 0.72) * 9.0
		m.ellipsoid(Vector3(0.5, i + 0.5, bend + 0.5), Vector3(0.8, 0.85, 0.85), _flat(c if absi(i) > 2 else LEATHER))
		if absi(i) < half:
			m.put(0, i, -3, Color("cfc3b0"))
	return m


## Arrows on the back.
static func _quiver(t: VoxelModel) -> void:
	t.spike(Vector3(1.6, 1.0, -4.2), Vector3(-1.4, 8.4, -4.2), 1.4, 1.5, LEATHER, LEATHER)
	for i in 3:
		t.spike(Vector3(-1.6 - i * 0.6, 8.4, -4.8 + i * 0.7), Vector3(-2.8 - i * 0.6, 12.0, -4.8 + i * 0.7), 0.5, 0.6, WOOD, CREAM)


## A pointed hood that leaves the face open.
static func _hood(h: VoxelModel, cloth: Color, deep: Color, skin: Color) -> void:
	h.ellipsoid(Vector3(0, 4.4, -0.8), Vector3(3.9, 4.5, 3.8), func(o: Vector3, _k: Vector3i) -> Color: return deep if o.y < -0.4 else cloth)
	h.spike(Vector3(0, 6.6, -3.0), Vector3(0, 5.8, -6.4), 2.0, 0.7, cloth, deep)
	# Reopen the face
	for x in range(-2, 2):
		for y in range(1, 6):
			h.put(x, y, 2, skin)
			h.put(x, y, 3, skin if y > 1 else skin.darkened(0.15))
	h.box2(1, 3, 3, 1, 4, 3, DARK)


## A small war banner strapped to an elite's back.
static func _back_banner(b: Dictionary, cloth: Color, trim: Color) -> void:
	var m := VoxelModel.new()
	m.spike(Vector3(0, 0, -5), Vector3(0, 27, -6), 0.6, 0.6, WOOD_DARK, WOOD_DARK)
	m.spike(Vector3(-5, 26, -6), Vector3(5, 26, -6), 0.6, 0.6, trim, trim)
	for x in range(-5, 5):
		var l := 11 + (2 if posmod(x, 5) < 2 else 0)
		for y in l:
			var on_mark := absi(x) + absi(y - 5) < 4 and absi(x) + absi(y - 5) > 1
			m.put(x, 25 - y, -6, trim if on_mark or x == -5 or x == 4 else cloth)
	(b[&"torso"]["hard"] as Array).append(m)


# --- the soldiers ------------------------------------------------------------------------------

## Paints one kind of soldier and turns every part into a mesh.
static func _make_meshes(kind: StringName, elite: bool, woman: bool, look: int) -> Dictionary:
	var b := {}
	var skin := SKINS[(look * 2 + (1 if woman else 0) + KINDS.find(kind)) % SKINS.size()]
	var hair := HAIRS[(look + (2 if woman else 0) + KINDS.find(kind) * 3) % HAIRS.size()]
	match kind:
		&"footman": _footman(b, elite, woman, skin, hair)
		&"knight": _knight(b, elite, woman, hair)
		&"archer": _archer(b, elite, woman, skin, hair)
		&"mage": _mage(b, elite, woman, skin, hair)
		&"ranger": _ranger(b, elite, woman, skin, hair)
		&"cleric": _cleric(b, elite, woman, skin, hair)
	# A parent joint always comes before what hangs from it.
	var order := {}
	while order.size() < b.size():
		for part: StringName in b:
			if not order.has(part) and (b[part]["on"] == &"" or order.has(b[part]["on"])):
				order[part] = b[part]
	b = order
	for part: StringName in b:
		var p: Dictionary = b[part]
		var meshes: Array[ArrayMesh] = []
		for m: VoxelModel in p["soft"]:
			m.jitter = 0.035
			meshes.append(m.build_smooth(V))
		for m: VoxelModel in p["hard"]:
			meshes.append(m.build_smooth(V, Vector3.ZERO, 0.18, 1))
		p["meshes"] = meshes
		p.erase("soft")
		p.erase("hard")
	return b


const WAIST := Vector3(0, THIGH + SHIN, 0) ## where the body sits on the legs


## Foot soldier: kettle hat, round shield and spear. Elites add a crest and a banner.
static func _footman(b: Dictionary, elite: bool, woman: bool, skin: Color, hair: Color) -> void:
	var cloth := Color("d29a3a") if not elite else Color("c2412f")
	var trim := STEEL if not elite else GOLD
	_legs(b, Color("5a4438"), WOOD_DARK, 1.9)
	var t := _trunk(4.4, 3.1, woman, func(o: Vector3, k: Vector3i) -> Color:
		if absf(o.x) < 0.62: return cloth if posmod(k.x, 4) else cloth.darkened(0.14)
		return LEATHER, func(o: Vector3, _k: Vector3i) -> Color: return WOOD_DARK if absf(o.y + 0.3) < 0.18 else cloth, _folds(cloth.darkened(0.10)))
	_add(b, &"torso", &"", WAIST, [t], [])
	_skirt(b, cloth.darkened(0.08), cloth.darkened(0.3), 3.9, 4.5, 4, 0.8)
	var h := _head(skin, woman, hair if hair != HAIRS[2] else Color.TRANSPARENT)
	# Kettle hat, wide and round so it reads from above
	if not woman or elite:
		h.ellipsoid(Vector3(0, 5.8, 0), Vector3(5.0, 1.1, 5.0), _flat(trim.darkened(0.25)))
		h.ellipsoid(Vector3(0, 6.2, 0), Vector3(3.5, 2.7, 3.5), _plate(trim if not elite else STEEL, STEEL_LIGHT, trim.darkened(0.2)))
	var hh: Array = []
	if elite:
		var crest := VoxelModel.new()
		for z in range(-5, 4):
			crest.box(-1, 8, z, 0, 11 - absi(z + 1) / 2, z, cloth.lightened(0.1))
		hh.append(crest)
	_add(b, &"head", &"torso", Vector3(0, 9.8, 0), [h], hh)
	if woman and elite:
		_braid(b, hair, 10.0, Vector3(0, 3.4, -3.4))
	elif woman:
		_open_hair(b, h, hair, STEEL_LIGHT, 7.0)
	_arms(b, cloth, LEATHER, Vector2(4.4 if not woman else 3.9, 8.0), 1.35 if not woman else 1.2)
	var shield := VoxelModel.new()
	for y in range(-5, 6):
		for x in range(-5, 6):
			var r := Vector2(x, y).length()
			if r < 5.4:
				var c := trim.darkened(0.1) if r > 4.3 else (cloth.darkened(0.1) if (x > 0) == (y > 0) else CREAM.darkened(0.1))
				shield.box(x, y, 1, x, y, 1 + (1 if r < 3.4 else 0), c if r > 1.6 else STEEL_LIGHT)
	_hold(b, true, shield)
	_hold(b, false, _spear(15 if not elite else 17, 9, cloth, elite))
	if elite:
		_back_banner(b, cloth, GOLD)


## Knight: full plate, tall shield and long sword. Elites add horns and a crown.
static func _knight(b: Dictionary, elite: bool, woman: bool, hair: Color) -> void:
	var cloth := Color("3f6fc4") if not elite else Color("8e1f35")
	var trim := STEEL_LIGHT if not elite else GOLD
	var steel := STEEL if not elite else Color("7d889c")
	var plate := _plate(steel, steel.lightened(0.35), steel.darkened(0.35))
	_legs(b, STEEL_DARK, steel.darkened(0.35), 2.4, 1.9, steel)
	var t := _trunk(5.6, 4.0, woman, func(o: Vector3, k: Vector3i) -> Color:
		if absf(o.x) < 0.40 and o.z > 0.1: return cloth if absf(o.x) < 0.32 else trim
		return plate.call(o, k), func(o: Vector3, k: Vector3i) -> Color: return steel.darkened(0.3) if posmod(k.y, 2) == 0 and absf(o.z) < 0.9 else steel, _mail())
	_add(b, &"torso", &"", WAIST, [t], [])
	_skirt(b, cloth, trim, 4.6, 5.4, 5, 1.0)
	_cape(b, cloth.darkened(0.22), 4.4 if not woman else 3.9, 17, 0.11, trim.darkened(0.2) if elite else Color.TRANSPARENT)
	var h := VoxelModel.new()
	h.ellipsoid(Vector3(0, 3.8, 0), Vector3(3.6, 4.4, 3.8), plate)
	h.box(-3, 4, 3, 2, 4, 4, DARK)
	h.box(-1, 0, 4, 0, 3, 4, trim)
	h.ellipsoid(Vector3(0, 0.2, 0.2), Vector3(3.2, 1.4, 3.4), _flat(steel.darkened(0.2)))
	var hh: Array = []
	if elite:
		var horn := VoxelModel.new()
		horn.spike(Vector3(3.2, 5.6, 0), Vector3(6.6, 8.2, 0.5), 1.1, 0.8, GOLD, CREAM)
		horn.spike(Vector3(6.6, 8.2, 0.5), Vector3(6.2, 12.0, 1.5), 0.8, 0.5, CREAM, CREAM)
		hh.append(horn)
		hh.append(horn.mirrored())
		for i in 8:
			var a := i * TAU / 8.0
			h.spike(Vector3(sin(a) * 3.4, 6.6, cos(a) * 3.4), Vector3(sin(a) * 3.8, 8.6, cos(a) * 3.8), 0.7, 0.5, GOLD, GOLD)
	elif not woman:
		for z in range(-6, 3):
			var top := 11 - absi(z + 1) / 2 if z > -5 else 7
			h.spike(Vector3(0, 7.5 if z > -4 else 4.0, z), Vector3(0, top, z - 0.8), 1.0, 0.7, cloth.lightened(0.1), cloth.lightened(0.25))
	_add(b, &"head", &"torso", Vector3(0, 10.4, 0), [h], hh)
	if woman and elite:
		_braid(b, hair, 12.0, Vector3(0, 2.0, -3.8))
	elif woman:
		# Hair drawn through the crown of the helm, where the men wear a plume
		h.ellipsoid(Vector3(0, 8.2, -0.8), Vector3(1.8, 1.0, 1.8), _flat(GOLD))
		h.spike(Vector3(0, 8.4, -0.8), Vector3(0, 10.0, -3.4), 1.6, 1.5, hair.lightened(0.1), hair)
		_braid(b, hair, 13.0, Vector3(0, 9.6, -3.6))
	_arms(b, steel.darkened(0.1), steel.darkened(0.35), Vector2(5.6 if not woman else 4.9, 8.6), 1.65 if not woman else 1.45, func(u: VoxelModel, f: VoxelModel, side: float) -> void:
		u.ellipsoid(Vector3(side * 0.6, 0.5, 0), Vector3(2.9, 2.5, 3.0), _plate(trim if elite else steel, trim.lightened(0.2), steel.darkened(0.3)))
		f.ellipsoid(Vector3(0, -0.1, -0.2), Vector3(1.9, 1.5, 1.9), _flat(trim))
		if elite:
			u.spike(Vector3(side * 2.0, 1.8, 0), Vector3(side * 4.6, 5.0, 0), 1.0, 0.5, GOLD, CREAM))
	var s := VoxelModel.new()
	for y in range(-9, 6):
		var w := 4.6 if y > -2 else 4.6 - (-2 - y) * 0.62
		for x in range(int(-w), int(w) + 1):
			var edge := absf(x) >= w - 1.0 or y == 5
			var z := 2 - int(absf(x) * 0.35)
			s.box(x, y, z, x, y, z + 1, trim if edge or x == 0 or y == 1 else cloth)
	_hold(b, true, s)
	_hold(b, false, _sword(28 if not elite else 32, 2, GOLD, STEEL_LIGHT if not elite else Color("f0dcc0")))
	if elite:
		_back_banner(b, cloth, GOLD)


## Archer: hood, short cape, quiver and longbow.
static func _archer(b: Dictionary, elite: bool, woman: bool, skin: Color, hair: Color) -> void:
	var cloth := Color("4f8a4a") if not elite else Color("2b7480")
	_legs(b, WOOD_DARK, LEATHER, 1.7, 1.45)
	var t := _trunk(3.7, 2.8, woman, func(o: Vector3, k: Vector3i) -> Color:
		if o.z > 0.0 and absf(o.x * 0.9 - o.y * 0.6) < 0.16: return WOOD_DARK
		return cloth.darkened(0.12) if posmod(k.x, 4) == 0 else cloth, func(o: Vector3, _k: Vector3i) -> Color: return LEATHER if absf(o.y + 0.2) < 0.2 else cloth, _folds(cloth.darkened(0.14)))
	_quiver(t)
	_add(b, &"torso", &"", WAIST, [t], [])
	_skirt(b, cloth.darkened(0.1), cloth.darkened(0.35), 3.4, 4.2, 4, 1.0)
	_cape(b, cloth.darkened(0.3), 3.1, 13, 0.08)
	var h := _head(skin, woman, hair if not woman and hair != HAIRS[1] else Color.TRANSPARENT)
	if woman and not elite:
		_open_hair(b, h, hair, Color("c9a24a"), 8.0)
		h.ellipsoid(Vector3(0, 0.2, -1.8), Vector3(3.8, 1.6, 2.6), _flat(cloth.darkened(0.2))) # hood down
	else:
		_hood(h, cloth, cloth.darkened(0.3), skin)
	if woman and elite:
		_braid(b, hair, 10.0, Vector3(1.8, 1.0, 2.0))
	if elite:
		h.spike(Vector3(2.6, 6.5, 0.5), Vector3(4.4, 10.0, -4.0), 0.8, 0.5, GOLD, CREAM)
		h.box(-3, 6, 3, 2, 6, 3, GOLD)
	_add(b, &"head", &"torso", Vector3(0, 9.6, 0), [h])
	_arms(b, cloth, LEATHER, Vector2(3.7 if not woman else 3.3, 8.0), 1.2 if not woman else 1.05)
	_hold(b, true, _bow(WOOD if not elite else GOLD, 11))


## Ranger: feathered hat, long scarf and curved bow.
static func _ranger(b: Dictionary, elite: bool, woman: bool, skin: Color, hair: Color) -> void:
	var cloth := Color("5b4436") if not elite else Color("3a2f52")
	var accent := Color("d8a548") if not elite else Color("e2574c")
	var trousers := Color("3c4a3a")
	_legs(b, trousers, WOOD_DARK, 1.6, 1.4)
	var t := _trunk(3.5, 2.7, woman, func(_o: Vector3, k: Vector3i) -> Color: return cloth.lightened(0.14) if posmod(k.x + k.y, 4) == 0 else cloth,
		func(o: Vector3, _k: Vector3i) -> Color: return accent if absf(o.y + 0.2) < 0.16 else cloth, _folds(trousers))
	t.ellipsoid(Vector3(0, 9.0, 0), Vector3(2.8, 1.5, 2.7), _flat(accent))
	_quiver(t)
	_add(b, &"torso", &"", WAIST, [t], [])
	# A long split scarf instead of a cloak
	var scarf := VoxelModel.new()
	for side: float in [1.0, -1.0]:
		scarf.spike(Vector3(side * 0.9, 0, 0), Vector3(side * 2.0, -7.0, -0.6), 1.2, 0.9, accent, accent.darkened(0.15))
		scarf.spike(Vector3(side * 2.0, -7.0, -0.6), Vector3(side * 1.6, -12.5, -0.2), 0.9, 0.5, accent.darkened(0.15), accent.darkened(0.3))
	_add(b, &"cape", &"torso", Vector3(0, 9.0, -2.4), [scarf])
	var h := _head(skin, woman, hair if not woman else Color.TRANSPARENT)
	h.ellipsoid(Vector3(0, 5.0, -0.7), Vector3(3.4, 3.0, 3.6), _flat(hair))
	h.box(-2, 1, 2, 1, 2, 3, accent) # scarf over the mouth
	if not woman or elite:
		h.ellipsoid(Vector3(0, 6.2, 0.7), Vector3(4.1, 0.9, 5.0), _flat(cloth.darkened(0.25)))
		h.ellipsoid(Vector3(0, 6.9, 0), Vector3(3.0, 1.5, 3.2), _flat(cloth.darkened(0.12)))
	h.spike(Vector3(2.6, 6.8, 0), Vector3(4.0, 10.4, -5.0), 0.9, 0.5, accent, CREAM)
	if elite:
		h.spike(Vector3(-2.6, 6.8, 0), Vector3(-4.0, 10.4, -5.0), 0.9, 0.5, accent, CREAM)
	_add(b, &"head", &"torso", Vector3(0, 9.8, 0), [h])
	if woman and elite:
		_braid(b, hair, 10.0)
	elif woman:
		_open_hair(b, h, hair, accent, 9.0, true)
	_arms(b, cloth, accent.darkened(0.3), Vector2(3.5 if not woman else 3.1, 8.0), 1.15 if not woman else 1.02)
	_hold(b, true, _bow(accent, 9, true))


## Mage: wide pointed hat, robe and glowing staff. Elites have floating runes.
static func _mage(b: Dictionary, elite: bool, woman: bool, skin: Color, hair: Color) -> void:
	var cloth := Color("6a3fa8") if not elite else Color("8f2468")
	var deep := cloth.darkened(0.3)
	_legs(b, deep, DARK, 1.5, 1.4)
	var t := _trunk(3.8, 3.0, woman, _folds(cloth), func(o: Vector3, _k: Vector3i) -> Color: return GOLD if absf(o.y + 0.3) < 0.16 else cloth, _folds(cloth))
	t.box(-1, 3, 3, 0, 9, 3, GOLD.darkened(0.12))
	t.ellipsoid(Vector3(0, 8.6, 0), Vector3(3.6, 1.5, 3.2), _flat(deep))
	_add(b, &"torso", &"", WAIST, [t], [])
	_skirt(b, cloth, GOLD, 3.8, 5.9, 9, 0.9)
	_cape(b, deep, 3.0, 15, 0.12)
	var h := _head(skin, woman)
	if woman:
		h.ellipsoid(Vector3(0, 4.6, -1.0), Vector3(3.5, 3.6, 3.3), _flat(hair))
		for side: float in [1.0, -1.0]:
			h.spike(Vector3(side * 2.8, 4.0, 0.8), Vector3(side * 3.4, -3.8, 1.6), 1.3, 0.7, hair, hair.darkened(0.15))
	else:
		h.spike(Vector3(0, 1.4, 2.8), Vector3(0, -3.8, 3.6), 1.9, 0.7, CREAM, CREAM.darkened(0.08))
	h.ellipsoid(Vector3(0, 6.0, 0), Vector3(6.4, 1.0, 6.4), _flat(deep))
	h.ellipsoid(Vector3(0, 6.9, 0), Vector3(3.7, 1.3, 3.7), _flat(GOLD))
	h.spike(Vector3(0, 7.2, 0), Vector3(0, 12.0, -1.4), 3.1, 1.9, cloth, cloth)
	h.spike(Vector3(0, 12.0, -1.4), Vector3(0.8, 14.0, -5.6), 1.8, 0.6, cloth, deep)
	h.box(-1, 7, 3, 0, 8, 3, VoxelModel.glow(Color("ffd9ff"), 0.6))
	if elite:
		# A ring of floating runes
		for i in 8:
			var a := i * TAU / 8.0
			h.box(int(roundf(sin(a) * 9.0)) - 1, 5, int(roundf(cos(a) * 9.0)) - 1, int(roundf(sin(a) * 9.0)), 6, int(roundf(cos(a) * 9.0)), VoxelModel.glow(Color("ff8ae0"), 0.9))
	_add(b, &"head", &"torso", Vector3(0, 9.6, 0), [h])
	if woman:
		_braid(b, hair, 13.0, Vector3(0, 4.4, -3.4))
	_arms(b, cloth, skin, Vector2(3.6 if not woman else 3.2, 8.0), 1.25 if not woman else 1.1, func(_u: VoxelModel, f: VoxelModel, _side: float) -> void:
		f.spike(Vector3(0, -0.6, -0.1), Vector3(0, -3.0, -0.3), 1.5, 2.2, cloth, deep) # wide sleeves
		f.ellipsoid(Vector3(0, -3.2, -0.3), Vector3(2.2, 0.6, 2.2), _flat(GOLD.darkened(0.15))))
	var staff := VoxelModel.new()
	staff.spike(Vector3(0.5, -10, 0.5), Vector3(0.5, 12, 0.5), 0.6, 0.6, WOOD_DARK, WOOD)
	for side: float in [1.0, -1.0]:
		staff.spike(Vector3(0.5, 12, 0.5), Vector3(0.5 + side * 2.2, 15, 0.5), 0.6, 0.5, GOLD, GOLD)
	staff.ellipsoid(Vector3(0.5, 15.4, 0.5), Vector3(1.9, 1.9, 1.9), _flat(VoxelModel.glow(Color("c98bff") if not elite else Color("ff8ae0"), 0.85)))
	_hold(b, false, staff)


## A healer who marches with the army: mail and breastplate under a hooded robe, and a lantern on a staff.
static func _cleric(b: Dictionary, elite: bool, woman: bool, skin: Color, hair: Color) -> void:
	var cloth := Color("d9cfba") if not elite else Color("34436e")
	var accent := Color("b5473f") if not elite else GOLD
	var steel := STEEL.darkened(0.08) if not elite else Color("c9b27a")
	_legs(b, STEEL_DARK, WOOD_DARK, 1.8, 1.55, steel)
	var t := _trunk(4.2, 3.2, woman, func(o: Vector3, k: Vector3i) -> Color:
		# A sunburst on the breastplate
		if o.z > 0.4 and (absf(o.x) < 0.14 or absf(o.y - 0.05) < 0.12): return accent
		return _plate(steel, steel.lightened(0.3), steel.darkened(0.3)).call(o, k),
		func(o: Vector3, k: Vector3i) -> Color: return accent if absf(o.y + 0.25) < 0.18 else _mail().call(o, k), _mail())
	_add(b, &"torso", &"", WAIST, [t], [])
	_skirt(b, cloth, accent, 4.1, 5.3, 8, 1.7)
	_cape(b, cloth.darkened(0.12), 3.7, 16, 0.12, accent)
	var h := _head(skin, woman, hair if not woman else Color.TRANSPARENT)
	if woman and not elite:
		_open_hair(b, h, hair, steel, 8.0)
		h.ellipsoid(Vector3(0, 0.2, -1.8), Vector3(4.0, 1.8, 2.8), _flat(cloth.darkened(0.1))) # hood down
	else:
		_hood(h, cloth, cloth.darkened(0.25), skin)
		h.box(-3, 6, 2, 2, 6, 3, steel) # a plain circlet of steel
	h.box(-1, 6, 3, 0, 7, 3, accent)
	if elite:
		for side: float in [1.0, -1.0]: # winged half-helm
			for i in 4:
				h.spike(Vector3(side * 3.4, 5.0 + i * 0.6, -0.4), Vector3(side * (5.0 + i * 0.5), 7.2 + i * 1.2, -3.4 - i * 0.5), 0.7, 0.5, GOLD, CREAM)
	_add(b, &"head", &"torso", Vector3(0, 9.6, 0), [h])
	_arms(b, STEEL_DARK, LEATHER, Vector2(4.2 if not woman else 3.7, 8.0), 1.35 if not woman else 1.2, func(u: VoxelModel, f: VoxelModel, side: float) -> void:
		u.ellipsoid(Vector3(side * 0.4, 0.4, 0), Vector3(2.4, 2.0, 2.5), _plate(steel, steel.lightened(0.3), steel.darkened(0.3)))
		f.ellipsoid(Vector3(0, -1.8, 0), Vector3(1.6, 1.4, 1.6), _flat(steel)))
	var staff := VoxelModel.new()
	staff.spike(Vector3(0.5, -10, 0.5), Vector3(0.5, 13, 0.5), 0.6, 0.6, WOOD_DARK, WOOD)
	staff.spike(Vector3(0.5, 13, 0.5), Vector3(0.5, 14, 3.5), 0.6, 0.5, steel, steel)
	staff.box(-1, 8, 2, 1, 8, 4, steel.darkened(0.2))
	staff.box(-1, 12, 2, 1, 12, 4, steel.darkened(0.2))
	staff.box(-1, 9, 2, 1, 11, 4, VoxelModel.glow(Color("ffe9a0"), 0.9))
	for x: int in [-1, 1]:
		for z: int in [2, 4]:
			staff.box(x, 9, z, x, 11, z, steel.darkened(0.3))
	_hold(b, false, staff)


# --- animation ---------------------------------------------------------------------------------

## Moves a joint toward a pose. Quick, but never instant, so one movement flows into the next.
func _to(part: StringName, goal: Vector3, k: float) -> void:
	var n: Node3D = _parts.get(part)
	if n:
		n.rotation = n.rotation.lerp(goal, k)


## Poses every joint each frame, from the walk to the current attack.
func _process(delta: float) -> void:
	_t += delta
	_pose_t += delta
	_loosed = maxf(_loosed - delta * 4.0, 0.0)
	_cast = maxf(_cast - delta * 2.6, 0.0)
	var parent := get_parent() as Enemy
	var wind := parent.windup_time if parent else 0.5
	var rec := parent.recover_time if parent else 0.6
	# How much to walk, and how long the strides are
	var speed := pace if pace > 0.0 else speed_ratio * 3.0
	_amt = lerpf(_amt, clampf(speed / 1.6, 0.0, 1.0), 1.0 - exp(-12.0 * delta))
	var reach := clampf(0.42 + speed * 0.085, 0.42, 0.95) # longer strides at speed
	var leg := (THIGH + SHIN) * V
	_walk = fmod(_walk + delta * minf(PI * speed / (2.0 * leg * sin(reach)), 17.0), TAU)
	var s := sin(_walk)
	var c := cos(_walk)
	var fear := _pose == Enemy.State.FEAR

	# --- legs: the knee folds as the foot comes through, and straightens to land ---
	var bend := crouch
	_to(&"thigh_l", Vector3(-s * reach * _amt - bend * 0.9, 0, 0.05), 1.0)
	_to(&"thigh_r", Vector3(s * reach * _amt - bend * 0.5, 0, -0.05), 1.0)
	_to(&"shin_l", Vector3((0.12 + maxf(c, 0.0) * 1.15 * reach) * _amt + 0.06 + bend * 1.5, 0, 0), 1.0)
	_to(&"shin_r", Vector3((0.12 + maxf(-c, 0.0) * 1.15 * reach) * _amt + 0.06 + bend * 1.3, 0, 0), 1.0)
	var dip := (1.0 - cos(reach * absf(s))) * leg * _amt
	position.y = hop - dip * 0.8 - bend * 0.22 + (absf(sin(_t * 7.0)) * 0.22 if cheer else 0.0)

	# --- everything above the belt ---
	var fast := 1.0 - exp(-20.0 * delta)
	var sharp := 1.0 - exp(-45.0 * delta)
	var k := fast
	var breath := sin(_t * 2.2) * 0.02
	var torso := Vector3(0.05 + 0.13 * _amt + breath, s * 0.16 * _amt, -c * 0.045 * _amt)
	var head := Vector3(-0.04 - 0.08 * _amt, 0, 0)
	var arm_l := Vector3(s * 0.55 * _amt, 0, 0.10)
	var arm_r := Vector3(-s * 0.55 * _amt, 0, -0.10)
	var bend_l := -0.35 - 0.45 * _amt - maxf(-s, 0.0) * 0.35 * _amt
	var bend_r := -0.35 - 0.45 * _amt - maxf(s, 0.0) * 0.35 * _amt
	# Where the things in the hands point, measured against the chest rather than the forearm
	var tool_l := Vector3.ZERO
	var tool_r := Vector3.ZERO

	match _kind:
		&"footman":
			# Shield up, spear low
			arm_l = Vector3(-0.55 + s * 0.08 * _amt, -0.35, 0.22)
			bend_l = -1.15
			tool_l = Vector3(0.05, -0.15, 0)
			arm_r = Vector3(0.42 - s * 0.14 * _amt, 0, -0.16)
			bend_r = -1.30
			tool_r = Vector3(-0.22 + c * 0.04 * _amt, 0.06, 0)
			if _pose == Enemy.State.WINDUP:
				var f := ease(clampf(_pose_t / wind, 0, 1), 0.4)
				arm_r = Vector3(lerpf(0.42, 1.05, f), 0, -0.30)
				bend_r = lerpf(-1.3, -1.75, f)
				tool_r = Vector3(-0.02, 0.10, 0)
				torso.y = -0.60 * f
				torso.x = 0.02
				head.y = 0.5 * f
			elif _pose == Enemy.State.RECOVER:
				# The whole body goes in behind the point
				var f := ease(clampf(_pose_t / rec, 0, 1), 3.0)
				k = sharp if _pose_t < 0.12 else fast
				arm_r = Vector3(-1.45, 0.0, 0).lerp(arm_r, f)
				bend_r = lerpf(-0.08, bend_r, f)
				tool_r = Vector3(0.10, -0.5, 0).lerp(tool_r, f)
				torso.y = lerpf(0.62, torso.y, f)
				torso.x = lerpf(0.38, torso.x, f)
				head.y = lerpf(-0.45, 0.0, f)
		&"knight":
			# Shield up
			arm_l = Vector3(-0.50 + s * 0.08 * _amt, -0.30, 0.20)
			bend_l = -1.20
			tool_l = Vector3(0.05, -0.12, 0)
			# At rest the sword slopes back over the shoulder, edge forward
			arm_r = Vector3(-0.10 - s * 0.16 * _amt, 0, -0.20)
			bend_r = -1.45
			tool_r = Vector3(-1.05 + c * 0.05 * _amt, 0.0, 0)
			# Charging behind the shield
			if running:
				arm_l = Vector3(-1.25, -0.45, 0.1)
				bend_l = -0.55
				arm_r = Vector3(0.30, 0, -0.25)
				bend_r = -1.35
				tool_r = Vector3(-0.05, 0.06, 0)
				torso.x = 0.48
				head.x = -0.35
			elif _pose == Enemy.State.WINDUP:
				var f := ease(clampf(_pose_t / wind, 0, 1), 0.35)
				arm_r = arm_r.lerp(Vector3(-2.55, 0.1, -0.35), f)
				bend_r = lerpf(-1.45, -0.95, f)
				tool_r = Vector3(lerpf(-1.05, -2.45, f), 0, 0)
				torso = Vector3(-0.20 * f, -0.55 * f, 0)
				head.y = 0.45 * f
			elif _pose == Enemy.State.RECOVER:
				# Overhead chop: the edge leads all the way down
				var f := ease(clampf(_pose_t / rec, 0, 1), 3.0)
				k = sharp if _pose_t < 0.14 else fast
				arm_r = Vector3(-0.95, 0.35, 0).lerp(arm_r, f)
				bend_r = lerpf(-0.10, bend_r, f)
				tool_r = Vector3(0.34, 0.0, 0).lerp(tool_r, f)
				torso = Vector3(0.42, 0.62, 0).lerp(torso, f)
				head.y = lerpf(-0.45, 0.0, f)
		&"archer", &"ranger":
			# Bow held low
			arm_l = Vector3(-0.42 + s * 0.12 * _amt, 0, 0.22)
			bend_l = -0.75
			tool_l = Vector3(0.45, 0, 0.75)
			var d := drawing
			var special := _pose == Enemy.State.WINDUP
			if special:
				d = ease(clampf(_pose_t / 0.35, 0, 1), 0.5)
			if d > 0.0 or _loosed > 0.0:
				# Side-on: bow arm straight out, the other hand draws back to the cheek
				var f := maxf(smoothstep(0.0, 0.25, d), _loosed)
				var lift := 0.75 if special else 0.0
				torso.y = lerpf(torso.y, -0.85, f)
				torso.x = lerpf(torso.x, 0.02 - lift * 0.3, f)
				head.y = 0.80 * f
				arm_l = arm_l.lerp(Vector3(-1.50 - lift, 0.80, 0.0), f)
				bend_l = lerpf(bend_l, -0.06, f)
				tool_l = tool_l.lerp(Vector3(-lift, 0.80, 0.42), f)
				var pull := d if d > 0.0 else 0.0
				arm_r = arm_r.lerp(Vector3(lerpf(-1.45, -1.25, pull) - lift, lerpf(0.9, -0.75, pull), -0.1), f)
				bend_r = lerpf(bend_r, lerpf(-0.6, -2.25, pull), f)
				if _loosed > 0.0 and d <= 0.0:
					arm_r = Vector3(-1.1, -1.1, -0.2)
					bend_r = -1.2
					k = sharp
		&"mage", &"cleric":
			# Leaning on the staff
			arm_r = Vector3(-0.55 - s * 0.10 * _amt, -0.05, -0.22)
			bend_r = -0.95
			tool_r = Vector3(0.10 + s * 0.05 * _amt, 0, -0.05)
			# Both hands raised, shaking as the spell grows
			if charging:
				var tremble := sin(_t * 40.0) * 0.05 * charge
				arm_r = Vector3(-1.25 - charge * 0.8 + tremble, 0.1, -0.35)
				bend_r = -0.55
				tool_r = Vector3(-0.10 - charge * 0.2, 0, -0.12)
				arm_l = Vector3(-1.45 - charge * 0.9 - tremble, -0.1, 0.40)
				bend_l = -0.45
				torso.x = -0.10 * charge
				head.x = -0.22 * charge
			elif _pose == Enemy.State.RECOVER:
				var f := clampf(_pose_t / rec, 0, 1)
				arm_r = Vector3(-1.35, 0.1, 0).lerp(arm_r, f)
				tool_r = Vector3(0.85, 0, 0).lerp(tool_r, f)
				arm_l = Vector3(-1.40, 0.1, 0.1).lerp(arm_l, f)
				torso.x = lerpf(0.30, torso.x, f)
			# Throwing a mote with the free hand
			if _cast > 0.0:
				var f := sin(_cast * PI)
				arm_l = arm_l.lerp(Vector3(-1.55, 0.05, 0.05), f)
				bend_l = lerpf(bend_l, -0.10, f)
				torso.y = lerpf(torso.y, -0.40, f)

	if _pose == Enemy.State.STAGGER:
		# Knocked off balance: chest back, arms thrown wide, then a stumble forward
		var f := sin(clampf(_pose_t / Enemy.STAGGER_TIME, 0, 1) * PI)
		torso += Vector3(-0.60 * f, sin(_pose_t * 16.0) * 0.18 * f, 0.10 * f)
		head.x = -0.45 * f
		arm_l = Vector3(-0.3, 0, 1.15 * f)
		arm_r = Vector3(-0.3, 0, -1.15 * f)
		bend_l = -0.6
		bend_r = -0.6
		k = sharp
	# Swaying, head rolling
	elif _pose == Enemy.State.STUNNED:
		torso = Vector3(0.30, sin(_t * 3.1) * 0.18, sin(_t * 2.6) * 0.16)
		head = Vector3(0.30 + sin(_t * 3.4) * 0.12, 0, cos(_t * 3.4) * 0.25)
		arm_l = Vector3(0.05, 0, 0.15)
		arm_r = Vector3(0.05, 0, -0.15)
		bend_l = -0.12
		bend_r = -0.12
	elif fear:
		# Arms over the head, running
		torso = Vector3(0.30, s * 0.22, sin(_t * 22.0) * 0.05)
		head = Vector3(0.18, sin(_t * 17.0) * 0.22, 0)
		arm_l = Vector3(-2.55 + sin(_t * 19.0) * 0.25, 0, 0.35)
		arm_r = Vector3(-2.55 + cos(_t * 21.0) * 0.25, 0, -0.35)
		bend_l = -1.0
		bend_r = -1.0
	# Weapon in the air
	if cheer:
		arm_r = Vector3(-2.75, 0, -0.2)
		bend_r = -0.2
		tool_r = Vector3(-1.2 if _kind != &"mage" and _kind != &"cleric" else 0.0, 0, 0)

	# Move every joint toward its pose
	_to(&"torso", torso, k)
	_to(&"head", head - Vector3(torso.x * 0.6, 0, torso.z * 0.6), k)
	_to(&"arm_l", arm_l, k)
	_to(&"arm_r", arm_r, k)
	_to(&"fore_l", Vector3(bend_l, 0, 0), k)
	_to(&"fore_r", Vector3(bend_r, 0, 0), k)
	_level(&"tool_l", &"arm_l", &"fore_l", tool_l)
	_level(&"tool_r", &"arm_r", &"fore_r", tool_r)

	# --- cloth and hair: slow to start, slow to stop ---
	var slow := 1.0 - exp(-6.0 * delta)
	var stream := 0.10 + clampf(speed * 0.13, 0.0, 0.85)
	_to(&"cape", Vector3(stream + sin(_t * 6.0) * 0.06 * _amt + (0.3 if running else 0.0), 0, sin(_t * 3.1) * 0.05 + s * 0.05 * _amt), slow)
	_to(&"hair", Vector3(stream * 0.9 + sin(_t * 7.0) * 0.07 * _amt, 0, -s * 0.14 * _amt), slow)
	_to(&"skirt", Vector3(0.03 + 0.10 * _amt, 0, s * 0.05 * _amt), slow)
	if _parts.has(&"skirt"):
		(_parts[&"skirt"] as Node3D).scale.z = 1.0 + absf(s) * 0.12 * _amt * reach

	if _orb:
		_orb.visible = charging
		if charging:
			_orb_mat.albedo_color = spell_color
			_orb.scale = Vector3.ONE * (0.5 + charge * 1.7 + sin(_t * 30.0) * 0.12)


## The wrist: turns whatever is held so that it points the way the chest wants, not the way the forearm does.
func _level(tool: StringName, arm: StringName, fore: StringName, goal: Vector3) -> void:
	var n: Node3D = _parts.get(tool)
	if n:
		n.basis = ((_parts[arm] as Node3D).basis * (_parts[fore] as Node3D).basis).inverse() * Basis.from_euler(goal)
