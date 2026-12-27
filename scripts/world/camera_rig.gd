class_name CameraRig
extends Node3D
## Orthographic top-down camera that moves in whole pixels.
##
## At low resolution a freely moving camera makes every edge shimmer. This one snaps to the pixel
## grid, then hands the leftover fraction to Main, which slides the finished picture by that much.

const PITCH_DEG := 54.0 ## how steeply it looks down
const DISTANCE := 40.0 ## how far back it sits
## Pixels per world unit. Bigger = closer camera.
const PIXELS_PER_UNIT := 22.0
## The camera backs off as the dragon grows, one step per form.
const FORM_ZOOM: Array[float] = [1.0, 0.94, 0.87, 0.80, 0.73, 0.66]
const MARGIN := 3 ## extra pixels rendered around the screen edge, hidden by the slide

## Fraction of a pixel the finished image must be shifted by. Read by Main.
var subpixel := Vector2.ZERO
## Menu mode: closer view, framed by the menu.
var zoom := 1.0 ## current zoom
var target_zoom := 1.0 ## zoom it is moving toward
var menu_offset := Vector3.ZERO ## shifts the dragon to one side of the menu
var pitch := PITCH_DEG ## current tilt
var target_pitch := PITCH_DEG ## tilt it is moving toward

var _focus := Vector3.ZERO ## point it looks at
var _shake := 0.0 ## strength of the shake, fades to 0
var _shake_t := 0.0 ## time, for the shaking motion

@onready var cam: Camera3D = $Camera3D ## the camera itself


## Sets up a flat camera without perspective.
func _ready() -> void:
	rotation_degrees = Vector3(-PITCH_DEG, 0, 0)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 1.0
	cam.far = 90.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Shakes the view a little more.
func add_shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


## Jumps straight to a point.
func snap_to(point: Vector3) -> void:
	_focus = point


## Follows the dragon, zooms, shakes, and snaps to whole pixels.
func _process(delta: float) -> void:
	var player := Game.player
	if player and is_instance_valid(player):
		var goal := player.get_global_transform_interpolated().origin
		if Game.world.playing:
			var look := Game.aim_point - goal
			look.y = 0.0
			# Lean a little toward the mouse
			goal += look.limit_length(9.0 / target_zoom) * 0.16
			goal = _keep_inside(goal)
		else:
			goal += menu_offset
		_focus = _focus.lerp(goal, 1.0 - exp(-7.0 * delta))
	zoom = lerpf(zoom, target_zoom, 1.0 - exp(-4.0 * delta))
	pitch = lerpf(pitch, target_pitch, 1.0 - exp(-4.0 * delta))
	if absf(pitch - target_pitch) < 0.05:
		pitch = target_pitch
	if absf(zoom - target_zoom) < 0.002:
		zoom = target_zoom
	rotation_degrees = Vector3(-pitch, 0, 0)

	_shake = maxf(_shake - delta * 2.2, 0.0)
	_shake_t += delta * 34.0
	# Shake by moving the focus point
	var kick := Vector3(sin(_shake_t * 1.3), 0, cos(_shake_t)) * _shake * _shake * 0.55 / minf(zoom, 1.0)

	var view_h := float(get_viewport().get_visible_rect().size.y)
	var units_per_px := 1.0 / (PIXELS_PER_UNIT * zoom)
	cam.size = view_h * units_per_px
	var b := global_transform.basis
	var want := (_focus + kick) + b.z * DISTANCE
	var local := b.inverse() * want
	# Round to whole pixels and remember what was left over
	var snapped_x := roundf(local.x / units_per_px) * units_per_px
	var snapped_y := roundf(local.y / units_per_px) * units_per_px
	subpixel = Vector2(local.x - snapped_x, local.y - snapped_y) / units_per_px
	cam.global_position = b * Vector3(snapped_x, snapped_y, local.z)


## Stops the view drifting too far past the walls.
func _keep_inside(p: Vector3) -> Vector3:
	var view := get_viewport().get_visible_rect().size / (PIXELS_PER_UNIT * zoom)
	var half_x := view.x * 0.5
	var half_z := view.y * 0.5 / sin(deg_to_rad(PITCH_DEG))
	var lim_x := maxf(Arena.half.x + 2.6 - half_x, 0.0)
	var lim_z := maxf(Arena.half.y + 2.2 - half_z, 0.0)
	return Vector3(clampf(p.x, -lim_x, lim_x), p.y, clampf(p.z, -lim_z - 0.8, lim_z))
