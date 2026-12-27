class_name VoxelModel
extends RefCounted
## A small voxel canvas. Paint cells with box() / ellipsoid() / put(), then build() a mesh.
##
## Colour alpha means "how lit": 1 is a normal voxel, lower values glow (see VoxelModel.glow()).

## The six sides of a voxel.
const FACES: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0),
	Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
# For each face: the two in-plane axes, ordered so quads wind clockwise as Godot expects.
const AXES: Array[Array] = [
	[Vector3i(0, 0, 1), Vector3i(0, 1, 0)], [Vector3i(0, 1, 0), Vector3i(0, 0, 1)],
	[Vector3i(1, 0, 0), Vector3i(0, 0, 1)], [Vector3i(0, 0, 1), Vector3i(1, 0, 0)],
	[Vector3i(0, 1, 0), Vector3i(1, 0, 0)], [Vector3i(1, 0, 0), Vector3i(0, 1, 0)],
]
const AO_CURVE: Array[float] = [0.52, 0.70, 0.86, 1.0] ## brightness of a corner, from fully boxed in to open

static var _shader: Shader ## shared by every model

var cells := {} ## the painted voxels: position -> colour
## Random per-voxel brightness variation, so flat areas still look hand-placed.
var jitter := 0.05


## Marks a colour as glowing. 1 is fully lit from inside.
static func glow(c: Color, amount := 1.0) -> Color:
	return Color(c.r, c.g, c.b, 1.0 - amount)


## One material per creature, so each can flash or burn on its own.
static func new_material() -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/voxel.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m


## Paints one voxel.
func put(x: int, y: int, z: int, c: Color) -> void:
	cells[Vector3i(x, y, z)] = c


## Removes one voxel.
func erase(x: int, y: int, z: int) -> void:
	cells.erase(Vector3i(x, y, z))


## Fills an inclusive box.
func box(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, c: Color) -> void:
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			for z in range(z0, z1 + 1):
				cells[Vector3i(x, y, z)] = c


## Same box on both sides of the x = -0.5 mirror plane.
func box2(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, c: Color) -> void:
	box(x0, y0, z0, x1, y1, z1, c)
	box(-1 - x1, y0, z0, -1 - x0, y1, z1, c)


## Fills an ellipsoid. `paint` receives the normalised offset (-1..1 per axis) and the cell, and returns a colour.
func ellipsoid(center: Vector3, radii: Vector3, paint: Callable) -> void:
	var lo := Vector3i((center - radii).floor())
	var hi := Vector3i((center + radii).ceil())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				# Position from the centre, where 1 is the edge
				var o := (Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5) - center) / radii
				if o.length_squared() <= 1.0:
					cells[Vector3i(x, y, z)] = paint.call(o, Vector3i(x, y, z))


## A tapering line of voxels, used for horns, tails and spikes.
func spike(from: Vector3, to: Vector3, r0: float, r1: float, c0: Color, c1: Color) -> void:
	var steps := int(ceilf(from.distance_to(to) * 2.0)) + 1
	for i in steps:
		var f := float(i) / maxf(steps - 1, 1)
		var p := from.lerp(to, f)
		var r := lerpf(r0, r1, f)
		var c := c0.lerp(c1, f)
		var lo := Vector3i((p - Vector3.ONE * r).floor())
		var hi := Vector3i((p + Vector3.ONE * r).floor())
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var q := Vector3(x, y, z) + Vector3(0.5, 0.5, 0.5)
					if q.distance_to(p) <= maxf(r, 0.55):
						cells[Vector3i(x, y, z)] = c


## Fills an angular, tapering solid along Z. Every key is [z, half width, top, bottom, ridge]:
## the section is a six-sided gem shape, `ridge` (0..1) says how broad it still is at the top.
## Straight lines between keys give hard facets, which is what makes a skull look sharp.
func loft(keys: Array, paint: Callable, keel := 0.55, waist := 0.42) -> void:
	for i in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		for z in range(int(floorf(a[0])), int(ceilf(b[0]))):
			var f := clampf((z + 0.5 - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.01), 0.0, 1.0)
			var w := lerpf(a[1], b[1], f)
			var top := lerpf(a[2], b[2], f)
			var low := lerpf(a[3], b[3], f)
			var ridge := lerpf(a[4], b[4], f)
			var mid := lerpf(low, top, waist)
			for y in range(int(floorf(low)), int(ceilf(top))):
				var h := y + 0.5
				if h < low or h > top:
					continue
				var part := (h - mid) / maxf(top - mid, 0.01) if h >= mid else (mid - h) / maxf(mid - low, 0.01)
				# Half the width of the solid at this height
				var reach := w * lerpf(1.0, ridge if h >= mid else keel, part)
				for x in range(int(floorf(-reach)), int(ceilf(reach))):
					if absf(x + 0.5) <= maxf(reach, 0.5):
						var o := Vector3((x + 0.5) / maxf(w, 0.5), part if h >= mid else -part, f)
						cells[Vector3i(x, y, z)] = paint.call(o, Vector3i(x, y, z))


## A copy flipped left-to-right.
func mirrored() -> VoxelModel:
	var m := VoxelModel.new()
	m.jitter = jitter
	for k: Vector3i in cells:
		m.cells[Vector3i(-1 - k.x, k.y, k.z)] = cells[k]
	return m


## Recolours cells that touch air. `paint` gets (cell, colour) and returns the new colour.
func paint_surface(paint: Callable) -> void:
	var changes := {}
	for k: Vector3i in cells:
		for f in FACES:
			if not cells.has(k + f):
				changes[k] = paint.call(k, cells[k])
				break
	cells.merge(changes, true)


## Builds an ArrayMesh with hidden faces removed and corner shading baked in.
func build(voxel_size: float, origin := Vector3.ZERO) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var ao: Array[float] = [1.0, 1.0, 1.0, 1.0]
	for k: Vector3i in cells:
		var base: Color = cells[k]
		var shade := 1.0
		# Glowing voxels keep their exact colour
		if base.a > 0.99 and jitter > 0.0:
			shade = 1.0 + (float(hash(k) % 1000) / 1000.0 - 0.5) * 2.0 * jitter
		for fi in 6:
			var n := FACES[fi]
			# Skip sides hidden by a neighbour
			if cells.has(k + n):
				continue
			var u: Vector3i = AXES[fi][0]
			var v: Vector3i = AXES[fi][1]
			var above := k + n
			# Which neighbours crowd this side? They darken its corners
			var l := 1 if cells.has(above - u) else 0
			var r := 1 if cells.has(above + u) else 0
			var d := 1 if cells.has(above - v) else 0
			var t := 1 if cells.has(above + v) else 0
			if l + r + d + t == 0:
				ao[0] = AO_CURVE[3 - (1 if cells.has(above - u - v) else 0)]
				ao[1] = AO_CURVE[3 - (1 if cells.has(above + u - v) else 0)]
				ao[2] = AO_CURVE[3 - (1 if cells.has(above + u + v) else 0)]
				ao[3] = AO_CURVE[3 - (1 if cells.has(above - u + v) else 0)]
			else:
				ao[0] = AO_CURVE[0 if l + d == 2 else 3 - l - d - (1 if cells.has(above - u - v) else 0)]
				ao[1] = AO_CURVE[0 if r + d == 2 else 3 - r - d - (1 if cells.has(above + u - v) else 0)]
				ao[2] = AO_CURVE[0 if r + t == 2 else 3 - r - t - (1 if cells.has(above + u + v) else 0)]
				ao[3] = AO_CURVE[0 if l + t == 2 else 3 - l - t - (1 if cells.has(above - u + v) else 0)]
			var corner := Vector3(k)
			if n.x + n.y + n.z > 0:
				corner += Vector3(n)
			var uf := Vector3(u)
			var vf := Vector3(v)
			var start := verts.size()
			# Four corners of this side
			verts.append((corner - origin) * voxel_size)
			verts.append((corner + uf - origin) * voxel_size)
			verts.append((corner + uf + vf - origin) * voxel_size)
			verts.append((corner + vf - origin) * voxel_size)
			for i in 4:
				normals.append(Vector3(n))
				var s := shade * lerpf(ao[i], 1.0, 1.0 - base.a)
				colors.append(Color(base.r * s, base.g * s, base.b * s, base.a))
			# Split the quad along the brighter diagonal to avoid shading creases.
			if ao[0] + ao[2] >= ao[1] + ao[3]:
				indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
			else:
				indices.append_array([start + 1, start + 2, start + 3, start + 1, start + 3, start])
	# Hand the finished lists to Godot
	var mesh := ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Like build(), but melts the staircase away: corners are pulled toward their neighbours and shaded
## with smooth normals. Shapes keep their voxel paint but read as rounded bodies instead of stacked cubes.
## `relax` 0..1 is how strongly corners move, `passes` how many times.
func build_smooth(voxel_size: float, origin := Vector3.ZERO, relax := 0.55, passes := 2, facet := 0.0) -> ArrayMesh:
	var ids := {} # corner -> index into the arrays below
	var points := PackedVector3Array()
	var quads := PackedInt32Array()
	var tints := PackedColorArray()
	for k: Vector3i in cells:
		var base: Color = cells[k]
		var shade := 1.0
		if base.a > 0.99 and jitter > 0.0:
			shade = 1.0 + (float(hash(k) % 1000) / 1000.0 - 0.5) * 2.0 * jitter
		for fi in 6:
			var n := FACES[fi]
			# Collect the visible sides, sharing corners between them
			if cells.has(k + n):
				continue
			var u: Vector3i = AXES[fi][0]
			var v: Vector3i = AXES[fi][1]
			var c0 := k
			if n.x + n.y + n.z > 0:
				c0 += n
			for corner: Vector3i in [c0, c0 + u, c0 + u + v, c0 + v]:
				var id: int = ids.get(corner, -1)
				if id < 0:
					id = points.size()
					ids[corner] = id
					points.append(Vector3(corner))
				quads.append(id)
			tints.append(Color(base.r * shade, base.g * shade, base.b * shade, base.a))
	var mesh := ArrayMesh.new()
	if points.is_empty():
		return mesh
	var count := points.size()
	var faces := tints.size()
	# Pull every corner toward the average of its neighbours
	for pass_ in passes:
		var sums := PackedVector3Array()
		sums.resize(count)
		var weights := PackedInt32Array()
		weights.resize(count)
		for f in faces:
			var a := quads[f * 4]
			var b := quads[f * 4 + 1]
			var c := quads[f * 4 + 2]
			var d := quads[f * 4 + 3]
			sums[a] += points[b] + points[d]
			sums[b] += points[a] + points[c]
			sums[c] += points[b] + points[d]
			sums[d] += points[a] + points[c]
			weights[a] += 2; weights[b] += 2; weights[c] += 2; weights[d] += 2
		for i in count:
			points[i] = points[i].lerp(sums[i] / weights[i], relax)
	# Average the direction of the sides around each corner, for smooth shading
	var corner_normals := PackedVector3Array()
	corner_normals.resize(count)
	for f in faces:
		var a := quads[f * 4]
		var b := quads[f * 4 + 1]
		var c := quads[f * 4 + 2]
		var d := quads[f * 4 + 3]
		var fn := (points[d] - points[b]).cross(points[c] - points[a])
		corner_normals[a] += fn; corner_normals[b] += fn; corner_normals[c] += fn; corner_normals[d] += fn
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(faces * 4)
	normals.resize(faces * 4)
	colors.resize(faces * 4)
	indices.resize(faces * 6)
	# Write out the triangles. `facet` mixes some flat shading back in for hard edges
	for f in faces:
		var flat_n := Vector3.ZERO
		if facet > 0.0:
			flat_n = (points[quads[f * 4 + 3]] - points[quads[f * 4 + 1]]).cross(points[quads[f * 4 + 2]] - points[quads[f * 4]]).normalized() * facet
		for j in 4:
			var at := f * 4 + j
			var id := quads[at]
			verts[at] = (points[id] - origin) * voxel_size
			normals[at] = (corner_normals[id].normalized() + flat_n).normalized()
			colors[at] = tints[f]
		var s := f * 4
		var o := f * 6
		indices[o] = s; indices[o + 1] = s + 1; indices[o + 2] = s + 2
		indices[o + 3] = s; indices[o + 4] = s + 2; indices[o + 5] = s + 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Convenience: mesh + MeshInstance3D in one go.
func instance(voxel_size: float, material: Material, origin := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = build(voxel_size, origin)
	mi.material_override = material
	return mi
