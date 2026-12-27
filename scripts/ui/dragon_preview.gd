class_name DragonPreview
extends SubViewportContainer
## A slowly turning dragon in its own little 3D stage. Used when choosing an evolution.

var model: DragonModel ## the dragon on show

var _vp: SubViewport ## the small stage it is drawn on
var _cam: Camera3D ## its camera
var _turn := 0.6 ## how far it has turned
var _size := 4.0 ## how much the camera shows
var _size_goal := 4.0 ## zoom it is moving toward


## Sets up the stage: light, sun, camera and dragon.
func _ready() -> void:
	stretch = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0, 0, 0, 0)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8f86c4")
	env.environment.ambient_light_energy = 0.75
	_vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -38, 0)
	sun.light_color = Color("ffe0b8")
	sun.light_energy = 1.35
	_vp.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.rotation_degrees = Vector3(-32, 0, 0)
	_cam.size = 4.0
	_vp.add_child(_cam)
	model = DragonModel.new()
	model.speed_ratio = 0.35
	_vp.add_child(model)


## Shows a dragon with these upgrades and this form.
func show_form(ranks: Dictionary, stage: int, evolve := false) -> void:
	model.configure(ranks, stage)
	if evolve:
		model._grow = 0.8
	var s := DragonModel.size_for(ranks, stage)
	# Zoom out more slowly than the dragon grows, so growth stays visible.
	_size_goal = (4.25 + stage * 0.60 + 0.30 * int(ranks.get(&"wings", 0)) + 0.12 * int(ranks.get(&"gale", 0))) * lerpf(1.0, s, 0.78)


## Turns the dragon and eases the zoom.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_turn += delta * 0.55
	model.rotation.y = _turn
	_size = lerpf(_size, _size_goal, 1.0 - exp(-6.0 * delta))
	_cam.size = _size
	_cam.position = Vector3(0, _size * 0.10, 0) + _cam.basis.z * 20.0
