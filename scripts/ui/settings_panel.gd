class_name SettingsPanel
extends VBoxContainer
## Volume, screen shake and fullscreen. Used by both the main menu and the pause menu.


## Adds one row per setting.
func _ready() -> void:
	add_theme_constant_override("separation", 6)
	add_child(UiKit.heading("Settings"))
	_slider("Music", Settings.music_volume, func(v: float) -> void:
		Settings.music_volume = v
		Settings.apply())
	_slider("Sound effects", Settings.sfx_volume, func(v: float) -> void:
		Settings.sfx_volume = v
		Settings.apply()
		Sfx.play("ui_move", -8.0))
	_toggle("Screen shake", Settings.screen_shake, func(on: bool) -> void: Settings.screen_shake = on)
	_toggle("Blood", Settings.blood, func(on: bool) -> void: Settings.blood = on)
	_toggle("Fullscreen", Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply())


## A label with room for a control beside it.
func _row(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := UiKit.body(text)
	l.custom_minimum_size.x = 100
	h.add_child(l)
	add_child(h)
	return h


## A slider from 0 to 1. Saves when you let go.
func _slider(text: String, value: float, changed: Callable) -> void:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(120, 14)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var track := StyleBoxFlat.new()
	track.bg_color = Color("3a2747")
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var fill := track.duplicate()
	fill.bg_color = UiKit.EMBER
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	var knob := Image.create(5, 12, false, Image.FORMAT_RGBA8)
	knob.fill(UiKit.TEXT)
	var kt := ImageTexture.create_from_image(knob)
	for n: String in ["grabber", "grabber_highlight", "grabber_disabled"]:
		s.add_theme_icon_override(n, kt)
	s.value_changed.connect(changed)
	s.drag_ended.connect(func(_c: bool) -> void: Settings.save())
	_row(text).add_child(s)


## An on/off button. Saves at once.
func _toggle(text: String, on: bool, changed: Callable) -> void:
	var b := UiKit.button("On" if on else "Off", func() -> void: pass, 44)
	b.set_meta("on", on)
	b.pressed.connect(func() -> void:
		var now: bool = not b.get_meta("on")
		b.set_meta("on", now)
		b.text = "On" if now else "Off"
		changed.call(now)
		Settings.save())
	_row(text).add_child(b)
