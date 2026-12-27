class_name Hud
extends Control
## In-game display: form and level, health, fire, abilities, wave progress, chosen evolutions and banners.

const ICONS_PER_ROW := 15 ## upgrade icons in one row

var _hp_shown := 1.0 ## health bar, moving smoothly
var _hp_ghost := 1.0 ## pale part that shows health just lost
var _fire_shown := 1.0 ## fire bar, moving smoothly
var _hurt := 0.0 ## red flash after a hit, fades to 0
var _hint_t := 0.0 ## seconds the controls stay visible
var _banner: VBoxContainer ## wave announcement
var _banner_title: Label ## its title
var _banner_sub: Label ## its hint
var _banner_tw: Tween ## its fade
var _hint: Label ## the controls at the bottom


## Creates the banner and the controls line.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_banner = VBoxContainer.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(PRESET_TOP_WIDE)
	_banner.offset_top = 52
	_banner.add_theme_constant_override("separation", 2)
	add_child(_banner)
	_banner_title = UiKit.shadowed(UiKit.label("", UiKit.title_font(), 32, UiKit.TEXT))
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_title)
	_banner_sub = UiKit.shadowed(UiKit.body("", UiKit.TEXT))
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_sub)
	_banner.modulate.a = 0.0
	_hint = UiKit.shadowed(UiKit.body("", UiKit.MUTED))
	_hint.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_hint.offset_top = -54
	_hint.offset_bottom = -38
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)
	Game.wave_started.connect(_on_wave_started)
	Game.wave_cleared.connect(func(_n: int) -> void: _announce("The wave breaks", ""))


## Resets the display for a new run.
func begin() -> void:
	_hp_ghost = 1.0
	remind()


## Shows the controls again for a few seconds, including anything newly unlocked.
func remind() -> void:
	_hint_t = 10.0
	var words := "WASD move    Left click claw    Right click fire    Space lunge"
	var p := Game.player
	if p and p.has_bite():
		words = "Left click claw    Right click fire    Space lunge    Q bite"
	if p and p.has_gust():
		words += "    E wing blast"
	if p and p.has_wall():
		words = "Left claw    Right fire    Space lunge    Q bite    E wing blast    F flame wall"
	_hint.text = words


## Announces the wave with a horn.
func _on_wave_started(_n: int, title: String, hint: String) -> void:
	_announce(title, hint)
	Sfx.play("horn", -6.0, 0.0)


## Fades a banner in, holds it, and fades it out.
func _announce(title: String, sub: String) -> void:
	_banner_title.text = title
	_banner_sub.text = sub
	if _banner_tw:
		_banner_tw.kill()
	_banner.modulate.a = 0.0
	_banner_tw = create_tween()
	_banner_tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	_banner_tw.tween_interval(2.6 if sub != "" else 1.0)
	_banner_tw.tween_property(_banner, "modulate:a", 0.0, 0.5)


## Moves the bars toward the real values.
func _process(delta: float) -> void:
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return
	var f := p.health / p.max_health
	if f < _hp_shown - 0.001:
		_hurt = 1.0
	_hp_shown = lerpf(_hp_shown, f, 1.0 - exp(-20.0 * delta))
	_hp_ghost = maxf(move_toward(_hp_ghost, _hp_shown, delta * 0.35), _hp_shown)
	_fire_shown = lerpf(_fire_shown, p.fire / p.max_fire, 1.0 - exp(-24.0 * delta))
	_hurt = maxf(_hurt - delta * 2.5, 0.0)
	_hint_t = maxf(_hint_t - delta, 0.0)
	_hint.modulate.a = clampf(_hint_t, 0.0, 1.0)
	# Keep clear of the rows of evolutions, however many there are
	var rows := maxi(ceili(float(p.ranks.size()) / ICONS_PER_ROW), 1)
	_hint.offset_top = -32.0 - 22.0 * rows
	_hint.offset_bottom = _hint.offset_top + 16.0
	queue_redraw()


## Draws everything on the display.
func _draw() -> void:
	var p := Game.player
	if p == null or not is_instance_valid(p):
		return
	var small := UiKit.small_font()
	var body := UiKit.body_font()
	var area := size

	# Vignette when badly hurt, freshly hit or frozen
	var danger := maxf(_hurt * 0.5, clampf((0.32 - _hp_shown) * 2.6, 0.0, 0.7) * (0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.008)))
	_vignette(area, Color(0.78, 0.1, 0.2), danger)
	_vignette(area, Color(0.55, 0.85, 1.0), clampf(p.slow_left * 3.0, 0.0, 0.8))

	# Soft plates keep the readouts legible over a busy floor
	var hp_px := clampf(110.0 * pow(p.max_health / 100.0, 0.55), 110, 190)
	var fire_px := clampf(110.0 * pow(p.max_fire / 100.0, 0.8), 110, 190)
	var plate := UiKit.box(Color(UiKit.INK, 0.55), Color(UiKit.INK, 0.55), 0)
	draw_style_box(plate, Rect2(4, 4, maxf(maxf(hp_px, fire_px) + 29, 206), 68))
	draw_style_box(plate, Rect2(roundf(area.x * 0.5) - 68, 4, 136, 41))
	draw_style_box(plate, Rect2(area.x - 62, 4, 58, 36))

	# Form, health and fire. The bars get longer as the dragon's pools grow.
	var x := 10.0
	var y := 10.0
	var form := UpgradeDB.form_name(p.level)
	_text(body, Vector2(x + 16, y + 8), form, 16, UiKit.TEXT)
	_text(small, Vector2(x + 22 + body.get_string_size(form, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, y + 7), "Level %d" % p.level, 8, UiKit.EMBER)
	y += 13
	draw_texture(UiKit.icon(&"heart", Color("e5485a")), Vector2(x, y - 1))
	_meter(Rect2(x + 16, y, hp_px, 9), _hp_shown, _hp_ghost, Color("e5485a") if p.slow_left <= 0.0 else Color("5aa8d8"), Color("ff8a8a") if p.slow_left <= 0.0 else Color("c4ecff"))
	_text(small, Vector2(x + 20, y + 7), "%d / %d" % [ceili(p.health), roundi(p.max_health)], 8, Color.WHITE)
	y += 14
	var cols := DragonModel.fire_colors(p.rank(&"flame"))
	draw_texture(UiKit.icon(&"flame", cols[1]), Vector2(x, y - 2))
	var low := p.fire < Dragon.FIRE_START_COST
	_meter(Rect2(x + 16, y, fire_px, 7), _fire_shown, _fire_shown, (cols[1] as Color).darkened(0.45) if low else cols[1], cols[0])
	y += 12

	# Abilities
	var ax := x
	ax = _ability(Vector2(ax, y), &"lunge", "Space", p.lunge_ready, Color("7fd6e8"), "")
	ax = _ability(Vector2(ax, y), &"bite", "Q", p.bite_ready, Color("ff7a8a"), "" if p.has_bite() else "Lv %d" % UpgradeDB.BITE_LEVEL)
	ax = _ability(Vector2(ax, y), &"gust", "E", p.gust_ready, Color("9fe8f5"), "" if p.has_gust() else "Lv %d" % UpgradeDB.GUST_LEVEL)
	_ability(Vector2(ax, y), &"wall", "F", p.wall_ready, Color("ff9a4a"), "" if p.has_wall() else "Lv %d" % UpgradeDB.WALL_LEVEL)

	# Wave progress
	var dir := Game.world.director
	var cx := roundf(area.x * 0.5)
	if Game.wave > 0:
		_text_centered(body, Vector2(cx, 21), "Wave %d" % Game.wave, 16, UiKit.TEXT)
		var total := maxi(dir.total(), 1)
		var left := dir.remaining()
		_meter(Rect2(cx - 60, 26, 120, 5), 1.0 - float(left) / total, 0.0, UiKit.EMBER, Color("ffd9a0"))
		_text_centered(small, Vector2(cx, 41), "%d left" % left if left > 0 else "cleared", 8, UiKit.MUTED)

	# Kills and time
	var t := int(Game.run_time)
	_text_right(small, Vector2(area.x - 10, 18), "%d:%02d" % [t / 60, t % 60], 8, UiKit.MUTED)
	var ks := str(Game.kills)
	_text_right(body, Vector2(area.x - 10, 34), ks, 16, UiKit.TEXT)
	draw_texture(UiKit.icon(&"skull", UiKit.TEXT), Vector2(area.x - 26 - body.get_string_size(ks, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, 23))

	# Evolutions taken so far, in rows from the bottom up
	var taken: Array[StringName] = []
	for id: StringName in UpgradeDB.TRACKS:
		if p.rank(id) > 0:
			taken.append(id)
	for i in taken.size():
		var id := taken[i]
		var tint: Color = UpgradeDB.TRACKS[id]["color"]
		var at := Vector2(10.0 + (i % ICONS_PER_ROW) * 21.0, area.y - 24.0 - (i / ICONS_PER_ROW) * 22.0)
		draw_style_box(UiKit.box(Color(UiKit.PANEL, 0.85), UiKit.EDGE, 2), Rect2(at, Vector2(18, 16)))
		draw_texture(UiKit.icon(id, tint), at + Vector2(3, 2))
		for n in p.rank(id):
			draw_rect(Rect2(at.x + 2 + n * 3, at.y + 17, 2, 2), tint)


## Colours the edges of the screen.
func _vignette(area: Vector2, tint: Color, strength: float) -> void:
	if strength <= 0.01:
		return
	for i in 6:
		var c := Color(tint, strength * (0.34 - i * 0.055))
		var w := 5.0
		var o := i * w
		draw_rect(Rect2(o, o, area.x - o * 2, w), c)
		draw_rect(Rect2(o, area.y - o - w, area.x - o * 2, w), c)
		draw_rect(Rect2(o, o + w, w, area.y - o * 2 - w * 2), c)
		draw_rect(Rect2(area.x - o - w, o + w, w, area.y - o * 2 - w * 2), c)


## One ability slot: icon that refills from the bottom, and its key. Returns where the next slot starts.
func _ability(at: Vector2, icon_id: StringName, key: String, charge: float, tint: Color, locked: String) -> float:
	var up := charge >= 1.0 and locked == ""
	draw_style_box(UiKit.box(Color(UiKit.PANEL, 0.9), tint if up else UiKit.EDGE.darkened(0.2), 2), Rect2(at, Vector2(18, 18)))
	var full := UiKit.icon(icon_id, tint)
	var dim := UiKit.icon(icon_id, Color("5a4a70"))
	draw_texture(full if up else dim, at + Vector2(3, 3))
	# Fill the icon as it recharges
	if not up and locked == "":
		var rows := floorf(12.0 * clampf(charge, 0.0, 1.0))
		if rows > 0.0:
			draw_texture_rect_region(full, Rect2(at + Vector2(3, 15 - rows), Vector2(12, rows)), Rect2(0, 12 - rows, 12, rows))
	var small := UiKit.small_font()
	var words := key if locked == "" else locked
	_text(small, at + Vector2(21, 12), words, 8, UiKit.TEXT if up else Color("8d7ba0"))
	return at.x + 26 + small.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x


## One bar, with a pale trail for what was just lost.
func _meter(r: Rect2, f: float, ghost: float, c: Color, hi: Color) -> void:
	draw_rect(r.grow(1), UiKit.INK)
	draw_rect(r, Color("3a2747"))
	if ghost > f:
		draw_rect(Rect2(r.position, Vector2(roundf(r.size.x * clampf(ghost, 0, 1)), r.size.y)), Color("f6e9d4"))
	var w := roundf(r.size.x * clampf(f, 0, 1))
	if w > 0:
		draw_rect(Rect2(r.position, Vector2(w, r.size.y)), c)
		draw_rect(Rect2(r.position, Vector2(w, 1)), hi)
		draw_rect(Rect2(r.position + Vector2(0, r.size.y - 1), Vector2(w, 1)), c.darkened(0.3))


## Text with a dark shadow.
func _text(font: Font, at: Vector2, s: String, fs: int, c: Color) -> void:
	draw_string(font, at + Vector2.ONE, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.INK)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## The same, centred on a point.
func _text_centered(font: Font, at: Vector2, s: String, fs: int, c: Color) -> void:
	_text(font, at - Vector2(roundf(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5), 0), s, fs, c)


## The same, ending at a point.
func _text_right(font: Font, at: Vector2, s: String, fs: int, c: Color) -> void:
	_text(font, at - Vector2(roundf(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x), 0), s, fs, c)
