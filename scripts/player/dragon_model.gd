class_name DragonModel
extends Node3D
## Builds the dragon out of voxels from its form and evolutions, and animates it. Faces +Z.
##
## `stage` (0 Hatchling .. 5 Elder Dragon) sets size, proportions and how sinister it looks.
## `ranks` are the chosen evolutions. Every UpgradeDB track changes something here,
## so the body is a record of your choices.

const V := 0.1 ## voxel size in world units
const HV := 0.06 ## the head and feet are cut from finer voxels, so they can be sharp
const DUTY := 0.60 ## share of each step a foot spends planted on the ground

# Colours used by certain upgrades
const GOLD := Color("ffd24a") ## Dragonheart
const OBSIDIAN := Color("2c2338") ## dark claws, quills and vents
const IRON := Color("8ea2b5") ## Iron Scales
const IRON_DARK := Color("56657c") ## its shadows
const IRON_LIGHT := Color("c4d3dd") ## its highlights
const STORM := Color("7fe0ef") ## Storm Wings and Gale Wings

## How the skin darkens from form to form.
const HIDE: Array[Color] = [Color("d9432f"), Color("c93629"), Color("ab2a2c"), Color("84212f"), Color("5f1c33"), Color("452038")]
## Back and shadows, by form.
const HIDE_DARK: Array[Color] = [Color("9a2338"), Color("861c33"), Color("66162f"), Color("47122c"), Color("2f0f28"), Color("1e0c20")]
## Highlights, by form.
const HIDE_LIGHT: Array[Color] = [Color("f0743a"), Color("e5632f"), Color("d1502b"), Color("b84028"), Color("a03530"), Color("93364a")]
## Belly plates, by form.
const BELLY: Array[Color] = [Color("f2bd6d"), Color("e8a95c"), Color("cf8a4e"), Color("a86542"), Color("8a4a40"), Color("6e3a42")]
## Horns, spines and teeth, by form.
const BONE: Array[Color] = [Color("f3e4c6"), Color("efdcb8"), Color("e2cba4"), Color("cdb492"), Color("b3a08c"), Color("a39aa0")]
## Wing skin, by form.
const MEMBRANE: Array[Color] = [Color("f39a3e"), Color("ea8436"), Color("d26a30"), Color("ad4a30"), Color("873438"), Color("6a2c46")]

## Fire colours by White Flame rank: [core, mid, edge]
const FIRE := [
	[Color("fff0b0"), Color("ff9a2e"), Color("d8361f")],
	[Color("fff7c8"), Color("ffb52e"), Color("ea4a1c")],
	[Color("fffbe0"), Color("ffd84a"), Color("ff8a1f")],
	[Color("e2fbff"), Color("4cc4ff"), Color("2a5cff")],
	[Color("f4deff"), Color("b45cff"), Color("6a2cff")],
]

const STAGE_SIZE: Array[float] = [1.0, 1.16, 1.34, 1.52, 1.72, 1.95] ## body scale of each form

var ranks := {} ## upgrades to show
var stage := 0 ## form to show
var material := VoxelModel.new_material() ## shared by every part, so the whole body can flash at once

# Animation inputs, set by Dragon (or by a menu).
var speed_ratio := 0.0 ## how fast it moves, 1 is normal speed
var breathing := false ## mouth open, body braced
var lunging := false ## stretched out in a dive
var asleep := false ## curled up, also used when dead
var head_turn := 0.0 ## where the head looks, relative to the body, in radians
var claw_turn := 0.0 ## where a swipe is aimed, relative to the body
var gait := Vector3.ZERO ## velocity in the body's own frame. Feet step to match it.
var turning := 0.0 ## yaw speed of the body, radians per second
var chill := 0.0 ## 0..1 frost tint while slowed

var mouth: Marker3D ## where fire comes out

# Animation timers. Those ending in _t run from 0 to 1 while a move plays.
var _t := 0.0 ## seconds alive
var _walk := 0.0 ## position in the walk cycle
var _claw_t := 1.0 ## swipe
var _claw_side := 1 ## which paw swipes, 1 or -1
var _claw_len := 0.28 ## seconds a swipe takes
var _tail_whip := 0.0 ## tail lash, fades from 1 to 0
var _jaw_open := 0.0 ## how open the mouth is
var _flap := 0.0 ## position in the wing beat
var _lunge_pose := 0.0 ## how far into the dive pose
var _flash := 0.0 ## white flash when hit, fades to 0
var _grow := 1.0 ## swelling when the body changes
var _breath_pose := 0.0 ## how far into the fire-breathing pose
var _bite_t := 1.0 ## bite
var _gust_t := 1.0 ## wing blast
var _roar_t := 1.0 ## roar
var _spit := 0.0 ## mouth snapping open for the flame wall

# The moving parts
var _rig: Node3D ## holds everything, and scales it
var _hips: Node3D ## carries the belly; chest and pelvis bend away from it
var _chest: Node3D ## front of the body
var _pelvis: Node3D ## back of the body
var _neck: Array[Node3D] = [] ## neck segments, shoulders to skull
var _head: Node3D ## skull
var _jaw: Node3D ## lower jaw
var _tail: Array[Node3D] = [] ## tail segments, hips to tip
var _legs: Array[Dictionary] = [] ## upper, lower, foot (nodes), hip, rest (points), seg, side, front
var _turn_lag := 0.0 ## turning speed, smoothed
var _head_now := 0.0 ## head angle, smoothed
var _gait_now := Vector3.ZERO ## walking direction, smoothed
var _wings: Array[Node3D] = [] ## inner wings
var _wing_tips: Array[Node3D] = [] ## outer wings
var _vents: Array[Marker3D] = [] ## where Bellows Lungs embers come out
var _nostrils: Marker3D ## where smoke comes out
var _body_h := 0.55 ## height of the hips above the ground


## Builds a plain Hatchling if nobody set a form yet.
func _ready() -> void:
	if _rig == null:
		configure({}, 0)


## Fire colours for a White Flame rank.
static func fire_colors(flame_rank: int) -> Array:
	return FIRE[clampi(flame_rank, 0, FIRE.size() - 1)]


# --- body measurements. Dragon uses these for its hitbox and reach, so they always match ----------
# In voxels, before scaling.

## Half the length of the torso.
static func _torso_length(s: int) -> float:
	return 5.8 + 0.80 * s


## Half the width of the torso.
static func _torso_width(r: Dictionary, s: int) -> float:
	return 3.7 + 0.22 * s + 0.12 * int(r.get(&"heart", 0))


## How many segments the neck has.
static func _neck_count(s: int) -> int:
	return 2 + s / 2


## Length of one neck segment.
static func _neck_step(s: int) -> float:
	return 1.9 + 0.12 * s


## Body scale, from the form and Old Blood.
static func size_for(r: Dictionary, s: int) -> float:
	return STAGE_SIZE[s] + 0.10 * int(r.get(&"growth", 0))


## Centre of the body to where the neck begins to turn, in world units.
static func neck_distance(r: Dictionary, s: int) -> float:
	return (_torso_length(s) - 1.8) * V * size_for(r, s)


## Centre of the body to the tip of the nose, in world units.
static func nose_distance(r: Dictionary, s: int) -> float:
	var neck := _neck_count(s) * _neck_step(s)
	var head := 9.4 + mini(s, 4) * 0.55
	return (_torso_length(s) - 1.8 + neck + head) * V * 0.92 * size_for(r, s)


## Centre of the body to the base of the tail.
static func rump_distance(r: Dictionary, s: int) -> float:
	return _torso_length(s) * V * size_for(r, s)


## Half the width of the torso.
static func half_width(r: Dictionary, s: int) -> float:
	return (_torso_width(r, s) + 0.2) * V * size_for(r, s)


## Rank taken in an upgrade, 0 if none.
func rank(id: StringName) -> int:
	return int(ranks.get(id, 0))


## Throws the old body away and builds a new one for these upgrades and this form.
func configure(new_ranks: Dictionary, new_stage: int) -> void:
	ranks = new_ranks.duplicate()
	stage = clampi(new_stage, 0, 5)
	if _rig:
		_rig.queue_free()
		remove_child(_rig)
	_neck.clear(); _tail.clear(); _legs.clear(); _wings.clear(); _wing_tips.clear(); _vents.clear()
	_rig = Node3D.new()
	add_child(_rig)
	_rig.scale = Vector3.ONE * size_for(ranks, stage)
	_hips = Node3D.new()
	_rig.add_child(_hips)
	_build_body()
	_build_neck()
	_build_tail()
	_build_legs()
	_build_wings()


# --- small helpers -----------------------------------------------------------------------------

## Turns painted voxels into a smooth body part.
func _mesh(m: VoxelModel, origin := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m.build_smooth(V, origin, 0.42, 2)
	mi.material_override = material
	return mi


## Finer voxels and hard facets, for skulls and claws.
func _sharp_mesh(m: VoxelModel) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m.build_smooth(HV, Vector3.ZERO, 0.45, 2, 0.8)
	mi.material_override = material
	return mi


## Adds a body part on its own pivot, so it can bend.
func _part(m: VoxelModel, parent: Node3D, at: Vector3, sharp := false) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at * V
	parent.add_child(pivot)
	pivot.add_child(_sharp_mesh(m) if sharp else _mesh(m))
	return pivot


## The main fire colour.
func _hot() -> Color:
	return fire_colors(rank(&"flame"))[1]


## The same colour, glowing.
func _ember(amount := 0.85) -> Color:
	return VoxelModel.glow(_hot(), amount)


## Shadow colour for horns and spines.
func _bone_dark() -> Color:
	return BONE[stage].darkened(0.22)


## Claw colour, from Razor Talons and age.
func _claw_color() -> Color:
	if rank(&"talons") >= 5:
		return _ember(0.8)
	return OBSIDIAN if rank(&"talons") >= 3 or stage >= 4 else BONE[stage]


## Overlapping scales: a dark lower edge on every scale, offset row by row.
func _scale_paint(belly_width := 0.62) -> Callable:
	var gold := rank(&"heart")
	var skin := HIDE[stage]
	var dark := HIDE_DARK[stage]
	var light := HIDE_LIGHT[stage]
	var belly := BELLY[stage]
	return func(o: Vector3, k: Vector3i) -> Color:
		# Striped belly, golden with Dragonheart
		if o.y < -0.28 and absf(o.x) < belly_width:
			var stripe := posmod(k.z, 2) == 0
			var c := belly if stripe else belly.darkened(0.16)
			if gold >= 2:
				c = GOLD if stripe else GOLD.darkened(0.2)
			return c
		if gold >= 4 and o.y < 0.1 and posmod(k.z + k.y, 3) == 0:
			return GOLD.darkened(0.1)
		# Dark line down the back
		if o.y > 0.74 and absf(o.x) < 0.42:
			return dark
		var side := k.x if k.x >= 0 else -1 - k.x
		# Rows of scales
		var row := posmod(k.z, 4)
		var col := posmod(side + k.y + (2 if posmod(k.z, 8) < 4 else 0), 4)
		if row == 0 and col < 3:
			return skin.darkened(0.24)
		if row == 2 and col == 1 and o.y > 0.1:
			return light
		return skin.lerp(dark, clampf(-o.y * 0.35, 0.0, 0.3))


## The same scales for limbs, where there is no belly.
func _limb_paint(base: Color) -> Callable:
	return func(k: Vector3i, c: Color) -> Color:
		if c.a < 0.99 or c == IRON or c == IRON_LIGHT:
			return c
		return base.darkened(0.20) if posmod(k.y * 2 + k.x + k.z, 5) == 0 else c


## Molten lines between the scales. Deep Furnace opens them, and old dragons crack on their own.
func _crack(m: VoxelModel, z_from: int, z_to: int, spots := true) -> void:
	var lines := rank(&"furnace") + maxi(stage - 3, 0)
	var pyre := rank(&"pyre")
	if lines <= 0 and pyre <= 0:
		return
	# More ranks, more cracks
	var hot := _hot()
	var every: int = [0, 11, 8, 6, 4, 4, 3][mini(lines, 6)]
	m.paint_surface(func(k: Vector3i, c: Color) -> Color:
		if k.z < z_from or k.z > z_to or c == IRON or c == IRON_LIGHT or c == IRON_DARK:
			return c
		var side: int = k.x if k.x >= 0 else -1 - k.x
		if every > 0 and side > 0 and posmod(side * 2 + k.y * 3 + k.z * 5 + (k.z / 3) * 2, every) == 0:
			return VoxelModel.glow(hot, minf(0.55 + 0.1 * lines, 0.95))
		if spots and pyre > 0 and k.y > 0 and hash(Vector3i(side / 2, k.y / 2, k.z / 2)) % [1, 17, 11, 7][pyre] == 0:
			return VoxelModel.glow(Color("ff8a1f"), 0.75)
		return c)


# --- body parts --------------------------------------------------------------------------------

## Builds the torso and everything that grows from it.
func _build_body() -> void:
	var m := VoxelModel.new()
	var rx := _torso_width(ranks, stage)
	var ry := 3.1 + 0.14 * stage
	var rz := _torso_length(stage)
	var bone := BONE[stage]
	# Long and low: a narrow waist between a deep chest and heavy hips
	m.ellipsoid(Vector3.ZERO, Vector3(rx * 0.92, ry * 0.94, rz), _scale_paint())
	m.ellipsoid(Vector3(0, 0.1, rz * 0.42), Vector3(rx, ry, rz * 0.52), _scale_paint())
	m.ellipsoid(Vector3(0, 0.0, -rz * 0.42), Vector3(rx * 0.96, ry * 0.96, rz * 0.52), _scale_paint())
	# Haunches and shoulders give the silhouette some muscle.
	for side: float in [-1.0, 1.0]:
		m.ellipsoid(Vector3(side * rx * 0.62, -0.6, rz * 0.45), Vector3(2.2, 2.6, 2.6) * (1.0 + 0.05 * stage), _scale_paint(0.0))
		m.ellipsoid(Vector3(side * rx * 0.62, -0.6, -rz * 0.5), Vector3(2.4, 2.9, 2.9) * (1.0 + 0.05 * stage), _scale_paint(0.0))
	var top := int(floorf(ry)) - 1
	var zr := int(rz)

	# Old dragons show their ribs.
	if stage >= 3:
		var rib := zr - 4
		while rib > -zr + 3:
			for y in range(-2, 2):
				var x := int(rx * sqrt(maxf(1.0 - pow(y / ry, 2.0) - pow(rib / rz, 2.0), 0.0)))
				m.box2(x, y, rib, x, y, rib, bone.darkened(0.35 + 0.05 * stage))
			rib -= 3

	# Heartstone set in the chest, with a matching brand between the shoulders.
	var heart := rank(&"heart")
	if heart > 0:
		var gem := VoxelModel.glow(Color("ff5470"), 0.75)
		var s := 1 + heart / 2
		m.box(-s, -1, zr - 1, s - 1, -1 + s, zr, gem)
		m.box2(s, -1, zr - 1, s, -1 + s, zr - 1, GOLD)
		m.box(-s, -2, zr - 1, s - 1, -2, zr, GOLD)
		m.box(-1 - heart / 3, top + 1, zr / 2, heart / 3, top + 1, zr / 2 + heart / 2, gem)

	# Spine: bone spikes that grow into leaning blades, or iron plates once armoured.
	var armor := rank(&"scales")
	var spines := VoxelModel.new()
	var z := zr - 2
	var i := 0
	while z > -zr:
		var arch := sqrt(maxf(1.0 - pow(float(z) / rz, 2.0), 0.0))
		var y := int(floorf(ry * arch))
		if armor > 0:
			var half := 2 + (1 if armor >= 2 else 0)
			m.box(-half, y, z - 1, half - 1, y, z, IRON)
			m.box(-half, y, z - 1, half - 1, y, z - 1, IRON_DARK)
			m.box2(half - 1, y - 1, z - 1, half, y - 1, z, IRON_DARK)
			m.box(-1, y + 1, z - 1, 0, y + 1, z, IRON_LIGHT)
		if armor == 0 or stage >= 2:
			var tall := 1.4 + stage * 0.85 + (0.7 * stage * 0.4 if i % 2 == 0 else 0.0)
			spines.spike(Vector3(0, y, z), Vector3(0, y + tall, z - tall * 0.55), 1.05, 0.5, _bone_dark(), bone)
			if stage >= 4 and i % 2 == 0:
				spines.spike(Vector3(1.8, y - 0.5, z), Vector3(3.0, y + tall * 0.6, z - tall * 0.5), 0.8, 0.5, _bone_dark(), bone)
				spines.spike(Vector3(-1.8, y - 0.5, z), Vector3(-3.0, y + tall * 0.6, z - tall * 0.5), 0.8, 0.5, _bone_dark(), bone)
		z -= 3
		i += 1
	if armor >= 2:
		for x in range(0, 3):
			m.box2(int(rx) - 1 + x, 2 - x, int(rz * 0.45) - 2, int(rx) + x, 3 - x, int(rz * 0.45) + 2, IRON if x != 1 else IRON_LIGHT)
		spines.spike(Vector3(rx, 3, rz * 0.45), Vector3(rx + 1.8, 5.6 + stage * 0.4, rz * 0.45 - 1.0), 0.9, 0.5, bone, bone)
		spines.spike(Vector3(-rx, 3, rz * 0.45), Vector3(-rx - 1.8, 5.6 + stage * 0.4, rz * 0.45 - 1.0), 0.9, 0.5, bone, bone)
	elif stage >= 3:
		# Shoulder horns come with age.
		for side: float in [-1.0, 1.0]:
			spines.spike(Vector3(side * rx * 0.8, 1.8, rz * 0.45), Vector3(side * (rx + 1.8), 4.0 + stage * 0.5, rz * 0.45 - 2.0), 1.0, 0.5, _bone_dark(), bone)

	# Cinder Hide: quills raked back along the flanks
	var quills := rank(&"thorns")
	if quills > 0:
		var tip := bone if quills < 3 else _ember(0.9)
		for q in 4 + quills:
			var qz := lerpf(rz * 0.7, -rz * 0.75, float(q) / (3 + quills))
			var bulge := sqrt(maxf(1.0 - pow(qz / rz, 2.0), 0.05))
			for side: float in [-1.0, 1.0]:
				spines.spike(Vector3(side * rx * bulge * 0.9, 1.0, qz), Vector3(side * (rx * bulge + 1.4 + quills * 0.7), 1.8 + quills * 0.3, qz - 1.6 - quills * 0.4), 0.7, 0.5, OBSIDIAN, tip)

	# Slow Ember: living crystal between the shoulders
	var crystals := rank(&"regen")
	for c in crystals * 2:
		var cz := rz * 0.45 - c * 1.7
		var lean := 1.0 if c % 2 == 0 else -1.0
		var tall := 3.2 - 0.25 * c + 0.3 * crystals
		spines.spike(Vector3(lean * 1.4, top, cz), Vector3(lean * 2.4, top + tall, cz - 0.6), 1.0, 0.5, VoxelModel.glow(Color("d9406f"), 0.5), VoxelModel.glow(Color("ffb0c8"), 0.85))

	# Bellows vents: little chimneys either side of the spine
	var bellows := rank(&"bellows")
	var vent_marks: Array[Vector3] = []
	if bellows > 0:
		var rows: Array[int] = [zr / 3, -zr / 3]
		if bellows >= 3:
			rows.append(0)
			rows.append(-zr / 3 - 3)
		var h := 1 + bellows
		for row_z in rows:
			m.box2(2, top - 1, row_z - 1, 3, top + h, row_z, OBSIDIAN)
			m.box2(2, top + h, row_z - 1, 3, top + h, row_z, _ember(0.9))
			vent_marks.append(Vector3(3, top + h + 1, row_z))
			vent_marks.append(Vector3(-3, top + h + 1, row_z))

	# Flame Rampart: a sail of fire along the back
	var sail := rank(&"rampart")
	if sail > 0:
		var reach_z: float = [0.0, 0.38, 0.75, 1.0][sail] * rz
		for sz in range(int(-reach_z), int(reach_z)):
			var arch := sqrt(maxf(1.0 - pow(float(sz) / rz, 2.0), 0.0))
			var base := int(ry * arch)
			var tall := 2 + sail + (hash(sz * 5) % 3)
			for y in tall:
				spines.put(0 if sz % 2 else -1, base + y, sz, _ember(0.95) if y < tall - 2 else VoxelModel.glow(fire_colors(rank(&"flame"))[2], 0.9))

	# Hellfire: the shoulders smoulder, then burn
	var hell := rank(&"hellgate")
	if hell > 0:
		for side: float in [-1.0, 1.0]:
			m.ellipsoid(Vector3(side * rx * 0.75, 1.0, rz * 0.45), Vector3(1.5 + 0.3 * hell, 1.6 + 0.2 * hell, 1.8 + 0.3 * hell), func(_o: Vector3, k: Vector3i) -> Color:
				return _ember(0.75) if posmod(k.x + k.z, 2) == 0 else OBSIDIAN)
			if hell >= 2:
				for f in 3:
					spines.spike(Vector3(side * rx * 0.8, 2.0, rz * 0.45 + f * 1.4 - 1.4), Vector3(side * (rx + 0.8), 4.2 + hell + (f % 2), rz * 0.45 + f * 1.4 - 2.8), 0.8, 0.5, _ember(0.95), VoxelModel.glow(fire_colors(rank(&"flame"))[2], 0.9))
		if hell >= 3:
			for a in range(-4, 5):
				var ang := a * 0.34
				spines.spike(Vector3(sin(ang) * rx * 0.8, cos(ang) * ry * 0.8, rz - 2.6), Vector3(sin(ang) * (rx + 2.6), cos(ang) * (ry + 3.0) + 0.4, rz - 4.6), 0.9, 0.5, _ember(0.95), VoxelModel.glow(fire_colors(rank(&"flame"))[2], 0.9))
	_crack(m, -zr, zr)
	m.cells.merge(spines.cells, true)

	_body_h = (4.9 + 0.42 * stage) * V
	_hips.position.y = _body_h
	# Cut into chest, belly and pelvis, overlapping by a voxel so the bends never open up.
	var cut := int(rz / 3.0)
	var parts: Array[VoxelModel] = [VoxelModel.new(), VoxelModel.new(), VoxelModel.new()]
	for k: Vector3i in m.cells:
		if k.z >= cut - 2:
			parts[0].cells[k] = m.cells[k]
		if k.z <= cut + 1 and k.z >= -cut - 2:
			parts[1].cells[k] = m.cells[k]
		if k.z <= -cut + 1:
			parts[2].cells[k] = m.cells[k]
	_chest = Node3D.new()
	_chest.position = Vector3(0, 0, cut * V)
	_chest.add_child(_mesh(parts[0], Vector3(0, 0, cut)))
	_hips.add_child(_chest)
	_hips.add_child(_mesh(parts[1]))
	_pelvis = Node3D.new()
	_pelvis.position = Vector3(0, 0, -cut * V)
	_pelvis.add_child(_mesh(parts[2], Vector3(0, 0, -cut)))
	_hips.add_child(_pelvis)
	for at in vent_marks:
		var mk := Marker3D.new()
		mk.position = at * V
		_hips.add_child(mk)
		_vents.append(mk)


## Builds the neck as a chain of segments, then puts the head on the end.
func _build_neck() -> void:
	var rz := _torso_length(stage)
	var cut := int(rz / 3.0)
	var segs := _neck_count(stage)
	var step := _neck_step(stage)
	var parent: Node3D = _chest
	var at := Vector3(0, 1.0, rz - 1.8 - cut)
	var blooded := rank(&"hunger")
	for i in segs:
		var m := VoxelModel.new()
		var r := lerpf(2.9, 2.15, float(i) / segs) + 0.10 * stage
		m.ellipsoid(Vector3(0, 0, step * 0.5), Vector3(r * 0.94, r, step * 0.5 + 1.7), _scale_paint())
		# Endless Hunger: red throat
		if blooded >= 2:
			m.paint_surface(func(k: Vector3i, c: Color) -> Color:
				if k.y < 0 and absi(k.x * 2 + 1) < 5:
					return Color("7d1022") if blooded == 2 else VoxelModel.glow(Color("ff2a3c"), 0.7)
				return c)
		# Iron Scales: plates on the neck
		if rank(&"scales") > 0:
			m.box(-2, int(r), 0, 1, int(r), 1, IRON)
			m.box(-1, int(r) + 1, 0, 0, int(r) + 1, 0, IRON_LIGHT)
		if stage >= 1:
			m.spike(Vector3(0, r - 0.4, 1.0), Vector3(0, r + 0.9 + stage * 0.5, -0.4 - stage * 0.35), 0.9, 0.5, _bone_dark(), BONE[stage])
		# Flame Rampart: the sail reaches the neck
		if rank(&"rampart") >= 3:
			for z in range(-1, 3):
				for y in 3 + hash(z + i) % 2:
					m.put(0 if z % 2 else -1, int(r) + y, z, _ember(0.95))
		# Deep Furnace: glowing throat
		if rank(&"furnace") >= 3:
			for z in range(0, 3, 2):
				m.box(-2, -int(r) - 1, z, 1, -int(r), z, _ember(0.8))
				m.box2(int(r) - 1, -1, z, int(r) - 1, 0, z, _ember(0.8))
		# Wildfire: flame sacs
		if rank(&"wildfire") >= 2 and i == segs - 1:
			for side: float in [-1.0, 1.0]:
				m.ellipsoid(Vector3(side * 1.7, -1.5, 1.0), Vector3(1.7, 1.5, 1.9), func(_o: Vector3, k: Vector3i) -> Color:
					return _ember(0.7) if posmod(k.z + k.y, 2) == 0 else BELLY[stage])
		_crack(m, -1, 3, false)
		var n := _part(m, parent, at)
		_neck.append(n)
		parent = n
		at = Vector3(0, 0.35, step)
	_build_head(parent, Vector3(0, 0.5, step - 0.4))


## The skull is carved from flat planes: a wedge from the brow to the nose, deep-set slanted eyes,
## swept cheek blades and a hooked beak. Everything here is measured in fine voxels (HV).
func _build_head(parent: Node3D, at: Vector3) -> void:
	var m := VoxelModel.new()
	m.jitter = 0.035
	var growth := rank(&"growth")
	var maw := rank(&"maw")
	var flame := rank(&"flame")
	var armor := rank(&"scales")
	var ram := rank(&"ram")
	var dread := rank(&"dread")
	var skin := HIDE[stage]
	var dark := HIDE_DARK[stage]
	var light := HIDE_LIGHT[stage]
	var bone := BONE[stage]
	var bone_dark := _bone_dark()
	var long := mini(stage, 4)
	# Where the nose ends
	var tip := 14.6 + long * 0.95
	var brow := 6.8 + 0.25 * stage
	var pale := bone.lightened(0.1)
	var hide_paint := func(o: Vector3, k: Vector3i) -> Color:
		var side := k.x if k.x >= 0 else -1 - k.x
		# Skull markings
		if dread >= 1 and k.z < 7 and k.z > -3 and o.y > 0.05 and absf(o.x) > 0.25:
			return pale.darkened(0.12 if (side + k.z) % 3 == 0 else 0.0)
		if dread >= 2 and k.z >= 7 and o.y > -0.1:
			return pale.darkened(0.14 if k.z % 2 == 0 else 0.0)
		if maw >= 2 and k.z > 5 and k.z % 3 == 0 and o.y > 0.1:
			return Color("7d1022") if stage < 4 else Color("c2203a")
		if o.y > 0.55 and absf(o.x) < 0.5:
			return dark
		if o.y < -0.45:
			return skin.darkened(0.25)
		if posmod(k.z + side, 4) == 0 and posmod(k.z - side, 4) == 0:
			return light
		return skin.darkened(0.16) if posmod(k.z * 2 + side + k.y, 6) == 0 else skin
	# Skull, then a hard step down to the snout
	m.loft([[-7.0, 3.6, 3.6, -2.0, 0.40], [-2.5, 6.0, 5.6, -3.2, 0.34], [2.4, 6.6, brow, -3.4, 0.42], [5.2, 5.4, brow - 1.2, -3.0, 0.40]], hide_paint)
	m.loft([[5.2, 4.7, 4.3, -2.8, 0.34], [9.0, 3.4, 3.4, -2.2, 0.36], [tip - 2.4, 2.5, 2.9, -1.9, 0.46], [tip, 2.1, 2.5, -1.8, 0.40], [tip + 1.6, 0.9, 0.9, -1.6, 0.5]], hide_paint)
	# Keel down the middle of the snout
	m.loft([[4.0, 1.1, brow - 0.6, 2.0, 0.4], [8.0, 0.9, 4.4, 2.0, 0.4], [tip - 2.0, 0.6, 3.3, 2.0, 0.5]], func(_o: Vector3, _k: Vector3i) -> Color: return dark if dread < 2 else pale)
	# Hooked beak and nostrils
	m.spike(Vector3(0, 0.8, tip + 0.6), Vector3(0, -2.6, tip + 1.7), 1.0, 0.55, bone_dark, bone)
	for side: float in [-1.0, 1.0]:
		m.ellipsoid(Vector3(side * 1.5, 1.9, tip - 0.6), Vector3(0.75, 0.8, 1.2), func(_o: Vector3, _k: Vector3i) -> Color: return OBSIDIAN)
	# Eyes under the brow: bright and open on a hatchling, a burning slit on an elder
	var eye := VoxelModel.glow([Color("ffe873"), Color("ffd84a"), Color("ffb52e"), Color("ff8a1f"), Color("ff5a1f"), Color("ff3014")][stage], 0.80 + 0.03 * stage)
	if maw >= 3:
		eye = VoxelModel.glow(Color("ff3b3b"), 0.95)
	elif flame >= 3:
		eye = _ember(0.95)
	var open := [1.5, 1.35, 1.1, 0.95, 0.85, 0.85][stage] as float
	for side: float in [-1.0, 1.0]:
		m.spike(Vector3(side * 4.0, 1.5, 8.8), Vector3(side * 5.9, 2.7, 4.2), open + 0.45, open + 0.4, dark.darkened(0.45), dark.darkened(0.45))
		m.spike(Vector3(side * 4.7, 1.9, 8.0), Vector3(side * 6.4, 2.9, 4.8), open, open * 0.9, eye, eye)
	# Brow blades: from the snout, over the eye, back past the skull
	var sharp := VoxelModel.new()
	var blade := 1.0 + 0.10 * stage + 0.08 * growth
	sharp.spike(Vector3(2.4, 4.2, 9.4), Vector3(5.6, brow - 0.6, 3.6), 0.75, 1.25 * blade, dark, dark)
	sharp.spike(Vector3(5.6, brow - 0.6, 3.6), Vector3(8.0 + 0.4 * stage, brow + 0.9 + 0.3 * stage, -3.2 - 0.6 * stage), 1.25 * blade, 0.55, dark, bone_dark if stage >= 2 else light)
	# Cheek blades
	sharp.spike(Vector3(5.2, -0.8, 3.0), Vector3(8.4 + 0.3 * stage, -1.4, -3.4 - 0.5 * stage), 1.35, 0.55, skin, light)
	sharp.spike(Vector3(4.6, -2.4, 1.6), Vector3(7.0 + 0.3 * stage, -3.6, -3.0 - 0.4 * stage), 1.0, 0.5, skin.darkened(0.2), light)
	# Cruel Eye: more of them
	var extra := rank(&"crit")
	var stare := VoxelModel.glow(Color("ff4040"), 0.95)
	if extra >= 1:
		sharp.spike(Vector3(6.2, 2.2, 1.4), Vector3(6.6, 2.6, -0.4), 0.85, 0.7, stare, stare)
	if extra >= 2:
		sharp.spike(Vector3(5.8, 0.8, -1.8), Vector3(5.9, 1.0, -3.2), 0.8, 0.65, stare, stare)
	if extra >= 3:
		m.spike(Vector3(-0.3, brow - 0.1, 3.6), Vector3(-0.3, brow - 1.0, 6.2), 1.3, 0.9, stare, stare)
		m.spike(Vector3(-0.3, brow + 1.0, 4.2), Vector3(-0.3, brow + 0.2, 5.6), 0.5, 0.5, OBSIDIAN, OBSIDIAN)
	# Fangs along the upper jaw. From Drake on, they no longer fit in the mouth.
	var fang := 1.6 + 0.8 * maw + 0.5 * stage
	sharp.spike(Vector3(2.0, -1.2, tip - 1.0), Vector3(2.2, -1.8 - fang, tip - 0.4), 0.8, 0.5, bone_dark, bone)
	sharp.spike(Vector3(2.7, -1.6, tip - 4.0), Vector3(3.0, -2.0 - fang * 0.7, tip - 3.8), 0.75, 0.5, bone_dark, bone)
	for t in 3:
		sharp.spike(Vector3(3.2 + t * 0.4, -2.0, tip - 6.4 - t * 1.6), Vector3(3.4 + t * 0.4, -3.1 - 0.12 * stage, tip - 6.4 - t * 1.6), 0.6, 0.5, bone, bone)
	# Horns, sweeping back in two bends
	var hl := 7.0 + growth * 1.5 + stage * 1.7
	var lift := 0.34 + 0.05 * stage
	var thick := 1.35 + growth * 0.13 + stage * 0.10
	var root := Vector3(3.6, brow - 0.6, -0.6)
	var bend := Vector3(5.6 + stage * 0.55, brow + 0.6 + hl * lift, -hl * 0.62)
	sharp.spike(root, bend, thick, thick * 0.72, bone_dark.darkened(0.15), bone)
	sharp.spike(bend, Vector3(4.6 + stage * 0.35, brow + 0.4 + hl * (lift + 0.16), -hl * 1.05), thick * 0.72, 0.5, bone, bone.lightened(0.18))
	for ring in 3:
		var p := root.lerp(bend, 0.2 + ring * 0.26)
		sharp.ellipsoid(p, Vector3.ONE * (thick + 0.35 - ring * 0.12), func(_o: Vector3, k: Vector3i) -> Color: return bone_dark if k.z % 2 else bone_dark.darkened(0.2))
	# Extra horns come with Old Blood and age
	if growth >= 3 or stage >= 3:
		sharp.spike(Vector3(5.2, 3.0, -1.4), Vector3(9.4 + growth * 0.4 + stage * 0.45, 4.0, -hl * 0.66), 1.2, 0.5, bone_dark, bone)
	if growth >= 4 or stage >= 2:
		sharp.spike(Vector3(5.4, -1.6, 0.4), Vector3(8.8 + stage * 0.4, -2.6, -3.4 - stage * 0.9), 1.0, 0.5, bone_dark, bone)
	if growth >= 5 or stage >= 5:
		m.spike(Vector3(0, 3.0, tip - 3.6), Vector3(0, 8.6, tip - 6.4), 1.3, 0.5, bone_dark, bone)
	if stage >= 5:
		# The crown of an elder
		sharp.spike(Vector3(1.6, brow - 0.2, 0.8), Vector3(2.6, brow + 8.0, -4.0), 1.2, 0.5, bone_dark, bone)
		sharp.spike(Vector3(4.6, brow - 0.8, 1.4), Vector3(8.6, brow + 5.4, -3.4), 1.1, 0.5, bone_dark, bone)
	# Dread Maw: a frill of black thorns behind the skull
	if dread >= 3:
		for t in 5:
			var a := 0.35 + t * 0.52
			sharp.spike(Vector3(sin(a) * 4.0, 1.4 + cos(a) * 3.4, -4.0), Vector3(sin(a) * 11.0, 1.4 + cos(a) * 9.6, -8.0), 1.0, 0.5, OBSIDIAN, Color("6b5a7a"))
	# Battering Lunge: a boss of bone on the brow
	if ram >= 1:
		var plate := 1.0 + 0.22 * ram
		m.loft([[1.0, 3.0 * plate, brow + 0.6 + 0.4 * ram, brow - 2.0, 0.6], [5.0, 3.4 * plate, brow + 0.9 + 0.5 * ram, brow - 2.6, 0.55], [7.6, 2.0 * plate, brow - 0.4 + 0.3 * ram, brow - 3.4, 0.5]], func(o: Vector3, k: Vector3i) -> Color:
			return bone_dark if k.z % 3 == 0 or absf(o.x) > 0.85 else bone)
	if ram >= 2:
		sharp.spike(Vector3(3.2, brow, 4.6), Vector3(6.6, brow + 2.0, 8.0), 1.1, 0.5, bone_dark, bone)
	if ram >= 4:
		var prev := Vector3(5.2, brow - 1.0, -0.4)
		for t in 9:
			var a := t * 0.52
			var next := Vector3(6.6 + t * 0.35, brow - 1.6 + cos(a + 0.6) * 3.6, -2.6 - sin(a + 0.6) * 3.6 + 1.6)
			if t > 0:
				sharp.spike(prev, next, 1.9 - t * 0.14, 1.8 - t * 0.14, bone_dark if t % 2 else bone, bone_dark if t % 2 else bone)
			prev = next
	m.cells.merge(sharp.cells, true)
	m.cells.merge(sharp.mirrored().cells, true)
	# Iron war-crest
	if armor >= 3:
		m.loft([[-6.0, 1.2, brow + 1.6, 2.0, 0.6], [0.0, 1.6, brow + 3.4, 3.0, 0.4], [6.0, 1.2, brow + 0.6, 3.0, 0.4], [9.5, 0.7, 4.8, 3.0, 0.5]], func(o: Vector3, _k: Vector3i) -> Color: return IRON_LIGHT if o.y > 0.4 else IRON)
	# Ear fins, tinted like the fire
	if flame > 0:
		var cols := fire_colors(flame)
		for t in 3 + flame:
			var spread := 0.2 + t * 0.32
			var c: Color = VoxelModel.glow(cols[1] if t % 2 == 0 else cols[2], 0.35 + 0.13 * flame)
			var reach := 5.4 + flame * 1.3 - t * 0.5
			for side: float in [-1.0, 1.0]:
				m.spike(Vector3(side * 6.0, 1.6, -1.6), Vector3(side * (6.4 + cos(spread) * reach * 0.6), 1.6 + sin(spread) * reach * 0.6, -1.6 - reach * 0.8), 0.95, 0.5, dark, c)
	if flame >= 4:
		var cr := fire_colors(flame)
		for t in 7:
			var x := (t - 3) * 1.2
			m.spike(Vector3(x, brow - 0.6, -0.5), Vector3(x * 1.25, brow + 8.0 - absf(x) * 1.0, -2.4), 1.0, 0.5, VoxelModel.glow(cr[0], 0.95), VoxelModel.glow(cr[1], 0.95))
	_crack(m, -5, 4, false)
	_head = _part(m, parent, at, true)

	# Lower jaw
	var j := VoxelModel.new()
	j.jitter = 0.035
	var wide := 0.9 if rank(&"wildfire") >= 1 else 0.0
	var blooded := rank(&"hunger")
	var lip := skin.darkened(0.12) if blooded == 0 else Color("7d1022")
	var gum := Color("7a1830") if blooded < 3 else VoxelModel.glow(Color("ff2a3c"), 0.8)
	var belly := BELLY[stage]
	j.loft([[-1.0, 4.6 + wide, 1.0, -1.6, 0.9], [5.0, 3.6 + wide, 0.8, -1.5, 0.9], [tip - 5.0, 2.5 + wide * 0.8, 0.6, -1.3, 0.85], [tip - 1.4, 1.0 + wide * 0.5, 0.5, -0.7, 0.8]], func(o: Vector3, _k: Vector3i) -> Color:
		if o.y > 0.3 and absf(o.x) < 0.7:
			return gum
		return belly if o.y < -0.35 and absf(o.x) < 0.5 else lip)
	for side: float in [-1.0, 1.0]:
		for t in 5:
			var z := tip - 3.0 - t * 2.0
			var half := lerpf(1.7, 3.6, t / 4.0) + wide * 0.8
			j.spike(Vector3(side * half, 0.4, z), Vector3(side * (half + 0.1), 1.7 + 0.18 * (maw + stage), z + 0.2), 0.6, 0.5, bone_dark, bone)
		# Jaw corner
		j.spike(Vector3(side * (4.2 + wide), -0.4, 1.2), Vector3(side * (6.6 + wide), -1.4, -2.8 - 0.4 * stage), 1.1, 0.5, lip, light)
		if rank(&"wildfire") >= 3:
			for f in 3:
				j.spike(Vector3(side * 4.4, -0.6, 2.0 + f * 2.6), Vector3(side * (8.6 - f * 0.8), -1.2, -1.0 + f * 2.6), 0.9, 0.5, skin, _ember(0.9))
	# Deep Bite: tusks
	var tusk := rank(&"bite")
	if tusk > 0:
		var tc := bone_dark if tusk < 3 else IRON_DARK
		for side: float in [-1.0, 1.0]:
			j.spike(Vector3(side * (3.4 + wide), 0.4, tip - 6.4), Vector3(side * (4.8 + wide + 0.3 * tusk), 3.2 + tusk * 1.6, tip - 4.6), 1.1, 0.5, tc, bone if tusk < 3 else IRON_LIGHT)
	var f := HV / V
	# Hang the jaw, and mark where fire and smoke come out
	_jaw = _part(j, _head, Vector3(0, -2.9, 0.6) * f, true)
	mouth = Marker3D.new()
	mouth.position = Vector3(0, -1.4, tip + 1.0) * HV
	_head.add_child(mouth)
	_nostrils = Marker3D.new()
	_nostrils.position = Vector3(0, 3.0, tip) * HV
	_head.add_child(_nostrils)


## Builds the tail as a chain of segments, with the tip that Scourge Tail earned.
func _build_tail() -> void:
	var rz := _torso_length(stage)
	var cut := int(rz / 3.0)
	var level := rank(&"tail")
	var bone := BONE[stage]
	var segs := 6 + stage / 2
	var parent: Node3D = _pelvis
	var at := Vector3(0, 0.2, -rz + 1.8 + cut)
	for i in segs:
		var f := float(i) / (segs - 1)
		var r := lerpf(2.8 + 0.1 * stage, 0.9, pow(f, 0.85))
		var m := VoxelModel.new()
		m.ellipsoid(Vector3(0, 0, -1.2), Vector3(r, r, 2.5), _scale_paint())
		var y := int(floorf(r))
		# Iron tail plates
		if rank(&"scales") >= 4:
			m.box(-2, y, -2, 1, y, -1, IRON)
			m.box(-1, y + 1, -2, 0, y + 1, -1, IRON_LIGHT)
		# Scourge Tail: side spikes
		if level >= 1 and i >= 2:
			for side: float in [-1.0, 1.0]:
				m.spike(Vector3(side * r * 0.8, 0, -1.0), Vector3(side * (r + 2.2), 0.5, -2.6), 0.7, 0.5, _bone_dark(), bone)
		if rank(&"rampart") >= 3 and i < 4:
			for z in range(-2, 1):
				for h in 3 - i / 2 + hash(z + i * 3) % 2:
					m.put(0 if z % 2 else -1, y + h, z, _ember(0.95))
		_crack(m, -4, 0)
		m.spike(Vector3(0, r - 0.4, -1.0), Vector3(0, r + 0.9 + stage * 0.42, -2.0 - stage * 0.3), 0.9, 0.5, _bone_dark(), bone)
		var n := _part(m, parent, at)
		_tail.append(n)
		parent = n
		at = Vector3(0, 0, -2.4)
	var tip := VoxelModel.new()
	# Rank 3: a burning blade
	if level >= 3:
		for i in 9:
			var w := 3 - absi(i - 3) / 2 if i < 7 else 0
			tip.box(-1 - w, 0, -i - 1, w, 0, -i - 1, _ember(0.9))
			tip.box(-1, 0, -i - 1, 0, 1, -i - 1, OBSIDIAN)
	# Rank 2: a bone mace
	elif level == 2:
		tip.ellipsoid(Vector3(0, 0, -2.5), Vector3(2.6, 2.4, 2.6), func(_o: Vector3, _k: Vector3i) -> Color: return _bone_dark())
		for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(0.7, 0.4, -0.7), Vector3(-0.7, 0.4, -0.7)]:
			tip.spike(Vector3(0, 0, -2.5) + d * 2.0, Vector3(0, 0, -2.5) + d * 4.6, 0.8, 0.5, _bone_dark(), bone)
	else:
		# Otherwise a plain spade
		for i in 5 + stage / 2:
			var w: int = [1, 2, 2, 1, 1, 0, 0][i] if i < 7 else 0
			tip.box(-1 - w, 0, -i - 1, w, 0, -i - 1, HIDE_DARK[stage] if w > 0 else bone)
	_part(tip, parent, at + Vector3(0, 0, 0.4))


# --- legs --------------------------------------------------------------------------------------

## Length of the upper and lower leg, in voxels.
func _leg_lengths() -> Vector2:
	return Vector2(3.5 + 0.22 * stage, 3.6 + 0.24 * stage)


## Every leg is a thigh, a shin and a foot. Nothing is posed by hand: _process() decides where the
## foot goes and _bend_leg() works out the elbow or knee, so the feet stay planted as the body moves.
func _build_legs() -> void:
	var rx := _torso_width(ranks, stage)
	var rz := _torso_length(stage)
	var cut := int(rz / 3.0)
	var skin := HIDE[stage]
	var dark := HIDE_DARK[stage]
	var bone := BONE[stage]
	var talons := rank(&"talons")
	var knuckle := rank(&"knuckle")
	var swift := rank(&"swift")
	var bands := rank(&"stagger")
	var armor := rank(&"scales")
	var bones := _leg_lengths()
	for i in 4:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		var bulk := 1.0 + 0.04 * stage + (0.14 if front and (talons >= 2 or knuckle >= 2) else 0.0)
		# Thigh or upper arm
		var u := VoxelModel.new()
		u.spike(Vector3.ZERO, Vector3(0, -bones.x, 0), 1.85 * bulk, 1.30 * bulk, skin, skin)
		u.ellipsoid(Vector3(0, -bones.x * 0.34, -0.2), Vector3(2.15, bones.x * 0.55, 2.3) * bulk, func(_o: Vector3, _k: Vector3i) -> Color: return skin)
		u.paint_surface(_limb_paint(skin))
		if armor >= 4:
			u.ellipsoid(Vector3(0, -bones.x * 0.4, 0.5), Vector3(2.3, bones.x * 0.42, 2.3) * bulk, func(o: Vector3, _k: Vector3i) -> Color: return IRON_LIGHT if o.y > 0.4 else IRON)
		# Shin or forearm
		var l := VoxelModel.new()
		l.spike(Vector3.ZERO, Vector3(0, -bones.y, 0), 1.40 * bulk, 0.95 * bulk, skin, dark)
		if front:
			l.ellipsoid(Vector3(0, -bones.y * 0.4, 0), Vector3(1.55, bones.y * 0.42, 1.6) * bulk, func(_o: Vector3, _k: Vector3i) -> Color: return skin.darkened(0.06))
		l.paint_surface(_limb_paint(skin.darkened(0.06)))
		if armor >= 4:
			l.box(-1, -int(bones.y) + 1, 1, 0, -1, 1, IRON_LIGHT)
		if front:
			# Rattling Blows: glowing bands
			for b in bands:
				l.ellipsoid(Vector3(0, -0.9 - b * 0.85, 0), Vector3(1.95, 0.55, 1.95) * bulk, func(_o: Vector3, _k: Vector3i) -> Color: return VoxelModel.glow(Color("8fcdf5"), 0.30 + 0.07 * bands))
			if knuckle >= 3:
				l.spike(Vector3(0, -0.6, -0.8), Vector3(0, 0.8, -4.0), 1.0, 0.5, bone.darkened(0.2), bone)
		elif swift > 0:
			var fin := bone if swift == 1 else (HIDE_LIGHT[stage] if swift == 2 else _ember(0.9))
			for f in swift + 1:
				l.spike(Vector3(side * 0.6, -0.8 - f * 1.0, -0.8), Vector3(side * 1.4, 0.0 - f * 1.0, -2.8 - swift * 0.8), 0.7, 0.5, dark, fin)
		# Foot: four spread toes, each with its own claw
		var p := VoxelModel.new()
		p.jitter = 0.03
		var pad := 1.0 + 0.05 * stage + (0.12 if front and talons >= 2 else 0.0)
		p.ellipsoid(Vector3(0, 0.2, 0.4), Vector3(2.6, 1.5, 2.7) * pad, func(_o: Vector3, _k: Vector3i) -> Color: return dark)
		var claw := _claw_color()
		var hook := (2.0 + 0.9 * talons + 0.4 * stage) if front else (1.6 + 0.35 * talons + 0.3 * stage)
		for t in 4:
			var a := (t - 1.5) * 0.44
			var d := Vector3(sin(a), 0, cos(a))
			var knob := d * 4.6 * pad + Vector3(0, 0.5, 0)
			p.spike(d * 1.6 + Vector3(0, 0.6, 0), knob, 1.25 * pad, 0.95 * pad, dark, dark.lightened(0.06))
			p.spike(knob + Vector3(0, 0.2, 0), knob + d * hook + Vector3(0, -0.9 if talons < 4 else -1.4, 0), 0.85 * pad, 0.5, claw.darkened(0.12) if claw.a > 0.9 else claw, claw)
		# Crushing Blows: bone knuckles
		if front and knuckle > 0:
			var kr := 1.9 + knuckle * 0.5
			p.ellipsoid(Vector3(0, 1.0, 1.4), Vector3(kr + 0.9, kr * 0.8, kr), func(o: Vector3, k: Vector3i) -> Color: return bone if o.y > 0.1 and k.x % 3 != 0 else bone.darkened(0.25))
		# Battering Lunge: burning heels
		if not front and rank(&"ram") >= 3:
			p.spike(Vector3(0, 0.6, -1.2), Vector3(0, 2.6, -5.4), 1.3, 0.5, _ember(0.95), VoxelModel.glow(fire_colors(rank(&"flame"))[2], 0.9))
			p.spike(Vector3(0, 0.2, -1.0), Vector3(0, 0.8, -4.6), 1.2, 0.5, _ember(0.95), _ember(0.9))
		var seg := _chest if front else _pelvis
		# Where the leg joins the body, and where the foot rests
		var hip := Vector3(side * (rx - 0.7), -0.3, rz * 0.45 - cut if front else -rz * 0.48 + cut)
		var rest := Vector3(side * (rx + 1.9 + 0.28 * stage), 0, rz * 0.45 + 1.0 if front else -rz * 0.48 - 0.4) * V
		var nodes: Array[Node3D] = []
		for made: MeshInstance3D in [_mesh(u), _mesh(l), _sharp_mesh(p)]:
			var n := Node3D.new()
			n.add_child(made)
			_rig.add_child(n)
			nodes.append(n)
		_legs.append({"upper": nodes[0], "lower": nodes[1], "foot": nodes[2], "hip": hip * V, "rest": rest, "seg": seg, "side": side, "front": front, "now": rest, "yaw": side * 0.25})


## Two-bone reach: puts the foot at `foot` and bends the joint toward `pole`. Stretches slightly if it must.
func _bend_leg(leg: Dictionary, hip: Vector3, foot: Vector3, pole: Vector3, toe: Basis) -> void:
	var bones := _leg_lengths() * V
	var reach := foot - hip
	var d := maxf(reach.length(), 0.02)
	var stretch := maxf(d / ((bones.x + bones.y) * 0.995), 1.0)
	var a := bones.x * stretch
	var b := bones.y * stretch
	var dir := reach / d
	# Where the joint sits between hip and foot
	var along := clampf((a * a + d * d - b * b) / (2.0 * d), -a, a)
	# Push the joint out toward the pole
	var out := pole - dir * pole.dot(dir)
	out = out.normalized() if out.length() > 0.001 else Vector3.UP
	var knee := hip + dir * along + out * sqrt(maxf(a * a - along * along, 0.0))
	(leg["upper"] as Node3D).transform = Transform3D(_limb_basis(knee - hip, stretch), hip)
	(leg["lower"] as Node3D).transform = Transform3D(_limb_basis(foot - knee, stretch), knee)
	(leg["foot"] as Node3D).transform = Transform3D(toe, foot)


## A basis whose -Y points down the limb and whose +Z faces forward.
func _limb_basis(dir: Vector3, stretch: float) -> Basis:
	var y := -dir.normalized()
	var ahead := Vector3(0, 0.25, 1)
	var z := (ahead - y * ahead.dot(y)).normalized()
	return Basis(y.cross(z), y * stretch, z)


## Builds one pair of wings, or two with full Storm Wings.
func _build_wings() -> void:
	var level := rank(&"wings")
	var pairs := 2 if level >= 4 else 1
	for p in pairs:
		var span := 8.5 + 2.6 * level + 1.3 * stage + 1.0 * rank(&"gale")
		var chord := 6.5 + 0.9 * level + 0.8 * stage
		# The second pair is smaller
		if p == 1:
			span *= 0.62
			chord *= 0.7
		var inner := _wing_panel(int(span * 0.5), chord, chord * 1.05, false, level)
		var outer := _wing_panel(int(span * 0.8), chord * 1.05, 1.0, true, level)
		var rz := _torso_length(stage)
		for side: int in [1, -1]:
			var im := inner if side == 1 else inner.mirrored()
			var om := outer if side == 1 else outer.mirrored()
			var n := _part(im, _chest if p == 0 else _hips, Vector3(side * 2.4, 2.4 - p * 0.5, rz * 0.32 - int(rz / 3.0) if p == 0 else rz * 0.32 - 4.5))
			_wings.append(n)
			_wing_tips.append(_part(om, n, Vector3(side * float(int(span * 0.5) + 1), 0, 0)))


## One membrane panel lying in the XZ plane, leading edge along z = 0, growing toward +X.
## Older wings are ragged: holes, and a torn trailing edge.
func _wing_panel(length: int, chord_a: float, chord_b: float, is_tip: bool, level: int) -> VoxelModel:
	var m := VoxelModel.new()
	var gale := rank(&"gale")
	var razor := rank(&"razor")
	var web := MEMBRANE[stage]
	var web_dark := web.lerp(HIDE_DARK[stage], 0.55)
	var tatter := maxi(stage - 2, 0)
	for x in length + 1:
		var f := float(x) / maxf(length, 1)
		var c := lerpf(chord_a, chord_b, f * f if is_tip else f)
		var scallop := absf(sin(f * PI * (2.0 if is_tip else 1.0))) * 1.6
		var depth := int(maxf(c - scallop, 1.0))
		if tatter > 0 and posmod(x, 4) != 3:
			depth -= hash(Vector2i(x * 7, 1 if is_tip else 2)) % (1 + tatter)
		depth = maxi(depth, 1)
		# Every fourth column is a wing finger
		var rib := posmod(x, 4) == 3
		if rib and gale > 0:
			depth += gale
		for z in depth + 1:
			if tatter > 0 and not rib and z > 2 and hash(Vector3i(x / 2, z / 2, 5 if is_tip else 9)) % 13 < tatter - 0:
				continue
			var col := web.lerp(web_dark, float(z) / maxf(depth, 1))
			if rib:
				col = HIDE_DARK[stage] if gale == 0 else BONE[stage].darkened(0.15)
				if gale >= 3 and z > depth - 3:
					col = VoxelModel.glow(STORM, 0.85)
			if level >= 3 and z >= depth - 1:
				col = VoxelModel.glow(STORM, 0.6)
			m.put(x, 0, -z, col)
		m.put(x, 0, 1, HIDE_DARK[stage])
		m.put(x, 1, 0, HIDE[stage] if level < 2 else HIDE_LIGHT[stage])
		m.put(x, 1, 1, HIDE[stage])
		# Razor Wind: blades along the front edge
		if razor > 0 and posmod(x, 3) == 1:
			var blade := BONE[stage] if razor < 3 else OBSIDIAN
			m.box(x, 0, 2, x, 0, 2 + razor, blade)
	# A claw at the end of the wing
	if is_tip:
		m.box(length, 0, 1, length, 1, 2 + level / 2 + stage / 2, BONE[stage])
	elif stage >= 2:
		m.spike(Vector3(length, 1, 1), Vector3(length + 0.5, 1.5, 3.5 + stage * 0.6), 0.8, 0.5, _bone_dark(), BONE[stage])
	return m


# --- poses -------------------------------------------------------------------------------------

## Starts a swipe, with the other paw each time.
func play_claw(duration := 0.28) -> void:
	_claw_t = 0.0
	_claw_len = duration
	_claw_side = -_claw_side
	if rank(&"tail") > 0:
		_tail_whip = 1.0


## True when the current swipe comes from the other side.
func claw_flipped() -> bool:
	return _claw_side < 0


## Starts the bite.
func play_bite() -> void:
	_bite_t = 0.0


## Starts the wing blast.
func play_gust() -> void:
	_gust_t = 0.0


## Starts a roar.
func play_roar() -> void:
	_roar_t = 0.0


## The mouth snaps open to raise a wall of flame.
func play_spit() -> void:
	_spit = 1.0


## Flashes the body white.
func play_flash(amount := 1.0) -> void:
	_flash = maxf(_flash, amount)


## The body swells and settles when it changes.
func play_evolve() -> void:
	_grow = 0.55
	_flash = 1.0


## Poses the whole body every frame, from the walk to the wing beat.
func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(_flash - delta * 6.0, 0.0)
	material.set_shader_parameter("flash", _flash * 0.9)
	material.set_shader_parameter("chill", chill)
	_grow = lerpf(_grow, 1.0, 1.0 - exp(-8.0 * delta))
	var base := size_for(ranks, stage)
	_rig.scale = Vector3.ONE * base * (_grow + sin(_grow * PI) * 0.12)

	# Move every timer along
	_lunge_pose = move_toward(_lunge_pose, 1.0 if lunging else 0.0, delta * (14.0 if lunging else 6.0))
	_breath_pose = move_toward(_breath_pose, 1.0 if breathing else 0.0, delta * 7.0)
	_claw_t = minf(_claw_t + delta / maxf(_claw_len, 0.01), 1.0)
	_tail_whip = maxf(_tail_whip - delta * 3.6, 0.0)
	_bite_t = minf(_bite_t + delta / 0.34, 1.0)
	_gust_t = minf(_gust_t + delta / 0.55, 1.0)
	_roar_t = minf(_roar_t + delta / 2.2, 1.0)
	# How far into each move the body is, 0 to 1 and back
	var swing := sin(_claw_t * PI)
	var snap := sin(clampf(_bite_t * 1.15, 0.0, 1.0) * PI)
	var roar := sin(clampf(_roar_t, 0.0, 1.0) * PI)
	var roaring := smoothstep(0.0, 0.25, roar)
	# Jaw: wide open early in a bite, then slams shut
	var gape := 1.0 if breathing else roaring * 1.1
	_spit = maxf(_spit - delta * 2.4, 0.0)
	gape = maxf(gape, _spit * 1.3)
	if _bite_t < 1.0:
		gape = 1.35 if _bite_t < 0.38 else 0.0
	_jaw_open = lerpf(_jaw_open, gape, 1.0 - exp((-18.0 if _bite_t >= 1.0 else -40.0) * delta))

	# Wing blast: draw back, then hurl everything forward
	var draw := 0.0
	var hurl := 0.0
	if _gust_t < 1.0:
		draw = smoothstep(0.0, 0.3, _gust_t) * (1.0 - smoothstep(0.3, 0.42, _gust_t))
		hurl = smoothstep(0.3, 0.42, _gust_t) * (1.0 - smoothstep(0.6, 1.0, _gust_t))

	# --- the walk ---
	# Diagonal pairs of feet, with the spine bending from side to side to lengthen every step.
	var want := gait / base
	if gait == Vector3.ZERO and speed_ratio > 0.0:
		want = Vector3(0, 0, speed_ratio * 4.0) # menus and previews only set speed_ratio
	_gait_now = _gait_now.lerp(want, 1.0 - exp(-14.0 * delta))
	_turn_lag = lerpf(_turn_lag, turning, 1.0 - exp(-7.0 * delta))
	var pace := maxf(_gait_now.length(), absf(_turn_lag) * 0.45)
	var walking := smoothstep(0.15, 1.3, pace)
	var step := 0.80 + 0.09 * stage
	_walk = fmod(_walk + delta * minf(TAU * pace * DUTY / step, 17.0), TAU)
	var beat := cos(_walk)
	var sway := (0.20 + 0.015 * stage) * walking
	var breathe := sin(_t * 2.0) * 0.012

	# Body: bobs with each step, crouches, and leans into attacks
	_hips.position = Vector3(
		sin(_walk) * 0.045 * walking,
		_body_h + cos(_walk * 2.0) * 0.018 * walking + breathe - _lunge_pose * 0.10 + draw * 0.10 - _breath_pose * 0.05 - (_body_h * 0.42 if asleep else 0.0),
		snap * 0.34 + hurl * 0.10 + swing * 0.13 - _breath_pose * 0.06)
	_hips.rotation = Vector3(
		_lunge_pose * 0.10 - draw * 0.26 + hurl * 0.08 - roaring * 0.12,
		0.0,
		sin(_walk) * 0.05 * walking - _turn_lag * 0.02)
	# Shoulders turn into a swipe, hips turn the other way
	var twist := swing * 0.34 * _claw_side
	_chest.rotation = Vector3(-roaring * 0.10 - swing * 0.06, -beat * sway + twist + clampf(head_turn * 0.22, -0.3, 0.3) + clampf(_turn_lag * 0.05, -0.25, 0.25), -sin(_walk) * 0.05 * walking + swing * 0.16 * _claw_side)
	_pelvis.rotation = Vector3(0.0, beat * sway - twist * 0.4 - clampf(_turn_lag * 0.05, -0.25, 0.25), sin(_walk) * 0.06 * walking)

	# --- feet ---
	for i in _legs.size():
		_step(i, delta, step, pace, walking, draw, hurl)

	# --- neck and head: whatever the shoulders do, the head keeps looking where you aim ---
	_head_now = lerp_angle(_head_now, head_turn, 1.0 - exp(-22.0 * delta))
	var idle_look := sin(_t * 0.9) * 0.05 * (1.0 - walking)
	var turn := _head_now - _chest.rotation.y + idle_look
	var n := _neck.size()
	var stalk := 0.05 * stage
	var bob := sin(_walk * 2.0 + 0.6) * 0.03 * walking
	# How far the neck dips: down for fire and bites, up for a roar
	var pitch := (-0.62 + stalk + _breath_pose * 0.34 + _lunge_pose * 0.42 + snap * 0.46 - roaring * 0.45 - swing * 0.22 + bob + (0.8 if asleep else 0.0))
	for i in n:
		# The base of the neck does less, the top does more: a curve instead of a hinge
		var share := lerpf(0.7, 1.3, float(i) / maxf(n - 1, 1)) / n
		_neck[i].rotation = Vector3(pitch * share, turn * 0.58 * share, sin(_t * 1.3 - i * 0.6) * 0.02)
	_head.rotation = Vector3(
		-pitch * 0.78 - _jaw_open * 0.14 - snap * 0.12 - roaring * 0.30 + sin(_t * 2.0) * 0.02 + stalk * 0.5,
		turn * 0.42 + sin(_t * 60.0) * 0.025 * roaring,
		-turn * 0.10 + beat * 0.03 * walking)
	_jaw.rotation.x = _jaw_open * 0.62 + swing * 0.22 + 0.04 + maxf(sin(_t * 0.7), 0.0) * 0.03

	# --- tail: a wave that starts at the hips and runs to the tip, dragging behind every turn ---
	var whip := sin(_tail_whip * PI) * 0.42 * _claw_side
	for i in _tail.size():
		var wave := sin(_t * 1.5 - i * 0.55) * 0.06 + cos(_walk - 0.8 - i * 0.62) * (0.10 + 0.012 * i) * walking
		var drag := clampf(-_turn_lag * 0.045, -0.22, 0.22)
		_tail[i].rotation = Vector3(-0.09 + 0.035 * i + _lunge_pose * 0.03, wave + drag + whip - (_pelvis.rotation.y * 0.7 if i == 0 else 0.0) + (0.36 if asleep else 0.0), 0.0)

	# --- wings: folded at rest, beating when moving fast, swept back in a lunge ---
	var run := clampf(pace / 4.0, 0.0, 1.2)
	_flap += delta * (2.0 + run * 5.0)
	for i in _wings.size():
		var side := 1.0 if i % 2 == 0 else -1.0
		var second := i >= 2
		var amp := 0.08 + 0.15 * run
		var f := sin(_flap - (0.7 if second else 0.0)) * amp
		var up := 0.34 + f - _lunge_pose * 0.30 + _breath_pose * 0.25 + draw * 0.75 - hurl * 0.5 + roaring * 0.45
		var back := 0.62 - 0.10 * run + _lunge_pose * 0.7 - _breath_pose * 0.30 + draw * 0.5 - hurl * 1.2 - roaring * 0.6 + (0.35 if second else 0.0) + beat * 0.06 * side * walking
		# Folded flat while asleep
		if asleep:
			up = 0.05
			back = 1.0
		_wings[i].rotation = Vector3(0.0, side * back, side * up)
		_wing_tips[i].rotation = Vector3(0.0, side * (0.34 + _lunge_pose * 0.5 - hurl * 0.75 - roaring * 0.25), side * (-0.42 + sin(_flap - 0.9) * amp * 1.3 + draw * 0.3))

	_leak(delta)


## Decides where one foot is this frame, then bends the leg to reach it.
func _step(i: int, delta: float, step: float, pace: float, walking: float, draw: float, hurl: float) -> void:
	var leg := _legs[i]
	var side: float = leg["side"]
	var front: bool = leg["front"]
	var rest: Vector3 = leg["rest"]
	var ankle := 1.5 * HV
	# Where this foot is in its step. Diagonal feet move together
	var phase := fmod(_walk + (0.0 if (i == 1 or i == 2) else PI), TAU) / TAU
	# How this foot must travel so it stays still on the ground: with the body, plus the body's turn
	var travel := _gait_now + Vector3(rest.z, 0, -rest.x) * _turn_lag
	travel = travel / maxf(pace, 0.4) * step
	travel = travel.limit_length(step)
	# On the ground it slides back, in the air it swings forward
	var f := 0.5 - phase / DUTY if phase < DUTY else -0.5 + smoothstep(0.0, 1.0, (phase - DUTY) / (1.0 - DUTY))
	var up := 0.0 if phase < DUTY else sin((phase - DUTY) / (1.0 - DUTY) * PI)
	# Where the foot wants to be
	var goal := rest + travel * f * walking
	goal.y = ankle + up * (0.19 + 0.025 * stage) * walking
	var toe_pitch := up * 0.55 * walking
	if front:
		goal += Vector3(0, draw * 0.34, draw * 0.10 - hurl * 0.05)
	# Diving: front feet reach forward, back feet trail
	if _lunge_pose > 0.0:
		var dive := rest + (Vector3(-side * 0.10, 0.10, 0.62) if front else Vector3(-side * 0.05, 0.16, -0.62))
		goal = goal.lerp(dive, _lunge_pose)
	# Curled in close
	if asleep:
		goal = rest + Vector3(side * 0.12, ankle, 0.25 if front else 0.2)
	if breathing and front:
		goal += Vector3(side * 0.10, 0, 0.12) * _breath_pose # brace
	var smooth := 40.0
	# A swipe: the paw cocks out wide, then rakes across well in front of the chest.
	var is_claw := front and side == float(_claw_side)
	var turn := side * 0.25
	if is_claw and _claw_t < 1.0:
		var sweep := smoothstep(0.02, 0.58, _claw_t)
		var angle := claw_turn + side * lerpf(1.75, -0.85, sweep)
		var far := (1.00 + 0.06 * stage) * (0.72 + 0.42 * sin(clampf(_claw_t * 1.7, 0.0, 1.0) * PI))
		var centre := _chest.position + _hips.position + Vector3(0, 0, 0.40)
		var rake := centre + Vector3(sin(angle), 0, cos(angle)) * far
		rake.y = 0.36 + 0.30 * sin(sweep * PI) - 0.12 * sweep
		var hold := smoothstep(0.0, 0.10, _claw_t) * (1.0 - smoothstep(0.62, 1.0, _claw_t))
		goal = goal.lerp(rake, hold)
		turn = lerpf(turn, angle - side * 0.7, hold)
		toe_pitch = lerpf(toe_pitch, 0.5, hold)
		smooth = 90.0
	# Ease the foot there, then bend the leg to match
	var now: Vector3 = leg["now"]
	now = now.lerp(goal, 1.0 - exp(-smooth * delta))
	leg["now"] = now
	leg["yaw"] = lerp_angle(leg["yaw"], turn, 1.0 - exp(-30.0 * delta))
	var hip := _hips.transform * ((leg["seg"] as Node3D).transform * (leg["hip"] as Vector3))
	# Lizard knees: out to the side and up, elbows leaning back, hind knees leaning forward
	var pole := Vector3(side * 1.0, 0.85, -0.55 if front else 0.75)
	_bend_leg(leg, hip, now, pole, Basis(Vector3.UP, leg["yaw"]) * Basis(Vector3.RIGHT, toe_pitch))


## Embers from the back vents, smoke from the nose. Only the real dragon does this, not previews.
func _leak(delta: float) -> void:
	if Game.fx == null or Game.player == null or not is_instance_valid(Game.player) or Game.player.model != self:
		return
	var bellows := rank(&"bellows")
	if not _vents.is_empty() and randf() < (3.6 + 4.5 * bellows) * delta:
		var v: Marker3D = _vents.pick_random()
		Game.fx.ember(v.global_position, _hot(), 2.2, 0.09, 0.8)
	if stage >= 2 and randf() < (1.0 + stage * 1.6) * delta:
		Game.fx.burst(_nostrils.global_position, [Color("3a3344"), Color("544a5e")], 1, 0.3, 0.09 + 0.02 * stage, 0.4, -1.6, 0.9, 0.08)
	if stage >= 4 and randf() < stage * 1.4 * delta:
		Game.fx.ember(_head.global_position + Vector3(randf_range(-0.3, 0.3), 0.3, 0), _hot(), 1.6, 0.08, 0.8)
