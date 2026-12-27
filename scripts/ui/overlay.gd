class_name Overlay
extends Control
## Everything drawn over the 3D view that follows something in it:
## damage numbers, enemy health bars, and arrows pointing at enemies off screen.

const RISE := 26.0 ## how far numbers float up, in pixels

var _pops: Array[Dictionary] = [] ## floating numbers on screen
var _show_hitboxes := false ## switched with F3


## Listens for new floating numbers.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	Game.number_popped.connect(_on_pop)


## Adds a floating number. Drops the oldest when there are too many.
func _on_pop(at: Vector3, text: String, color: Color, big: bool) -> void:
	if _pops.size() > 60:
		_pops.pop_front()
	_pops.append({"at": at, "text": text, "color": color, "big": big, "t": 0.0, "dx": randf_range(-9, 9)})


## F3 shows or hides the hitboxes.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("show_hitboxes"):
		_show_hitboxes = not _show_hitboxes


## Moves the numbers along and removes old ones.
func _process(delta: float) -> void:
	if get_tree().paused:
		return
	for p in _pops:
		p["t"] += delta
	_pops = _pops.filter(func(p: Dictionary) -> bool: return p["t"] < 0.75)
	queue_redraw()


## Where a point in the arena appears on screen.
func _to_screen(at: Vector3) -> Vector2:
	var main := owner as Main
	return Game.world.camera_rig.cam.unproject_position(at) + main.view.position


## Draws bars, names and marks for soldiers, then the floating numbers.
func _draw() -> void:
	if Game.world == null or not Game.world.is_node_ready():
		return
	var area := get_viewport_rect().size
	for e in Game.world.living_enemies():
		var s := _to_screen(e.global_position + Vector3.UP * (3.1 if e.elite else 2.15))
		if e.show_bar > 0.0 or e.elite:
			_bar(s, clampf(e.health / e.max_health, 0, 1), 30 if e.elite else 14, e)
		if e.elite:
			_name(s - Vector2(0, 4), e.title)
		_status(s, e)
		_offscreen_arrow(e, area)
	if _show_hitboxes:
		_draw_hitboxes()
	var small := UiKit.small_font()
	var big := UiKit.body_font()
	for p in _pops:
		var f: float = p["t"] / 0.75
		var s := _to_screen(p["at"]) + Vector2(p["dx"] * f, -RISE * (1.0 - pow(1.0 - f, 3.0)))
		s = s.round()
		var font := big if p["big"] else small
		var fs := 16 if p["big"] else 8
		var w := font.get_string_size(p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		s.x -= roundf(w * 0.5)
		var c: Color = p["color"]
		c.a = 1.0 if f < 0.65 else 1.0 - (f - 0.65) / 0.35
		for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_string(font, s + o, p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.INK, c.a))
		draw_string(font, s, p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## A mark over the head of anyone frightened, staggered or stunned.
func _status(at: Vector2, e: Enemy) -> void:
	var id := &""
	var tint := Color.WHITE
	match e.state:
		Enemy.State.FEAR:
			id = &"fear"
		Enemy.State.STAGGER, Enemy.State.STUNNED:
			id = &"stagger"
			tint = Color("ffe27a")
		_:
			return
	var shiver := Vector2(sin(Time.get_ticks_msec() * 0.05), -absf(sin(Time.get_ticks_msec() * 0.012)) * 3.0)
	var p := (at + Vector2(-6, -17 if not e.elite else -24) + shiver).round()
	var ink := UiKit.icon(id, UiKit.INK) if id == &"stagger" else null
	# Stagger is a drawn star, fear is a speech bubble
	if ink:
		for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_texture(ink, p + o, UiKit.INK)
	else:
		draw_colored_polygon([p + Vector2(6, 21), p + Vector2(1, 12), p + Vector2(11, 12)], Color("b48cff"))
		draw_style_box(UiKit.box(Color("b48cff"), UiKit.INK, 0), Rect2(p - Vector2(2, 2), Vector2(16, 16)))
	draw_texture(UiKit.icon(id, tint), p)


## An elite's name.
func _name(at: Vector2, text: String) -> void:
	var font := UiKit.small_font()
	var p := (at - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x * 0.5, 0)).round()
	for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_string(font, p + o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, UiKit.INK)
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("ffe08a"))


## F3: the exact shapes used for hits. The dragon's is a capsule that grows with it.
func _draw_hitboxes() -> void:
	var p := Game.player
	var ends := p.spine()
	var pts := PackedVector2Array()
	var yaw := p.rotation.y
	for i in 25:
		var a := yaw - PI * 0.5 + PI * i / 24.0
		pts.append(_to_screen(ends[1] + Vector3(sin(a), 0.05, cos(a)) * Vector3(p.radius(), 1, p.radius())))
	for i in 25:
		var a := yaw + PI * 0.5 + PI * i / 24.0
		pts.append(_to_screen(ends[0] + Vector3(sin(a), 0.05, cos(a)) * Vector3(p.radius(), 1, p.radius())))
	pts.append(pts[0])
	draw_polyline(pts, Color("7dff9a"), 1.0)
	for e in Game.world.living_enemies():
		var ring := PackedVector2Array()
		for i in 17:
			var a := TAU * i / 16.0
			ring.append(_to_screen(e.global_position + Vector3(sin(a), 0.05, cos(a)) * Vector3(e.body_radius, 1, e.body_radius)))
		draw_polyline(ring, Color("ff7a7a"), 1.0)


## Health bar: orange while burning, with a gold line while blessed.
func _bar(at: Vector2, f: float, w: int, e: Enemy) -> void:
	var p := (at - Vector2(w * 0.5, 0)).round()
	draw_rect(Rect2(p - Vector2.ONE, Vector2(w + 2, 4)), UiKit.INK)
	draw_rect(Rect2(p, Vector2(w, 2)), Color("4a2338"))
	var c := Color("ffb52e") if e.is_burning() else Color("e5485a")
	if e.elite:
		c = c.lerp(Color("ffd24a"), 0.35)
	if e.is_blessed():
		draw_rect(Rect2(p - Vector2(1, 2), Vector2(w + 2, 1)), Color("ffe08a"))
	draw_rect(Rect2(p, Vector2(ceilf(w * f), 2)), c)


## Arrow at the screen edge, pointing at a soldier out of view.
func _offscreen_arrow(e: Enemy, area: Vector2) -> void:
	var s := _to_screen(e.global_position + Vector3.UP * 0.8)
	if Rect2(Vector2(-6, -6), area + Vector2(12, 12)).has_point(s):
		return
	var pos := s.clamp(Vector2(9, 9), area - Vector2(9, 9)).round()
	var dir := (s - pos).normalized()
	var side := dir.orthogonal()
	var c := Color("ff9a3c") if not e.elite else Color("ffd24a")
	draw_colored_polygon([pos + dir * 6, pos - dir * 3 + side * 5, pos - dir * 3 - side * 5], UiKit.INK)
	draw_colored_polygon([pos + dir * 4, pos - dir * 2 + side * 3, pos - dir * 2 - side * 3], c)
