class_name MainMenu
extends Control
## Title screen. The dragon behind it is the real one, waiting in the real arena.

signal play_pressed ## start a run
signal practice_pressed(level: int) ## start at a later level
signal quit_pressed ## close the game

var _home: VBoxContainer ## title and main buttons
var _help: PanelContainer ## "How to play" panel
var _settings: PanelContainer ## settings panel
var _practice: PanelContainer ## practice panel
var _best: Label ## best run so far
var _play: Button ## button selected at the start


## Lays out the title, the buttons and the side panels.
func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Dark fade behind the text
	var grad := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(UiKit.INK, 0.97), Color(UiKit.INK, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 64
	gt.height = 4
	grad.texture = gt
	grad.set_anchors_preset(PRESET_LEFT_WIDE)
	grad.offset_right = 460
	grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grad)

	_home = VBoxContainer.new()
	_home.set_anchors_preset(PRESET_LEFT_WIDE)
	_home.offset_left = 34
	_home.alignment = BoxContainer.ALIGNMENT_CENTER
	_home.add_theme_constant_override("separation", 5)
	add_child(_home)
	var title := UiKit.shadowed(UiKit.label("Cinderling", UiKit.title_font(), 64, Color("ffb35c")), Color("5a1a2c"))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	_home.add_child(title)
	_home.add_child(UiKit.shadowed(UiKit.body("One small dragon. One very long siege.")))
	_home.add_child(UiKit.spacer(10))
	_play = UiKit.button("Defend the hoard", func() -> void: play_pressed.emit(), 150)
	for b: Button in [
		_play,
		UiKit.button("How to play", func() -> void: _toggle(_help), 150),
		UiKit.button("Practice", func() -> void: _toggle(_practice), 150),
		UiKit.button("Settings", func() -> void: _toggle(_settings), 150),
		UiKit.button("Quit", func() -> void: quit_pressed.emit(), 150),
	]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_home.add_child(b)
	_home.add_child(UiKit.spacer(6))
	_best = UiKit.shadowed(UiKit.small(""))
	_home.add_child(_best)

	_help = _side_panel()
	_fill_help(_help.get_child(0))
	_add_back(_help)
	_settings = _side_panel()
	_settings.get_child(0).add_child(SettingsPanel.new())
	_add_back(_settings)
	_practice = _side_panel()
	_fill_practice(_practice.get_child(0))
	_add_back(_practice)


## Adds a Back button to a panel.
func _add_back(p: PanelContainer) -> void:
	var b := UiKit.button("Back", func() -> void: _toggle(p), 80)
	b.name = "Back"
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.get_child(0).add_child(b)


## Shows the title and buttons, with the latest best run.
func open() -> void:
	_home.show()
	for p: Control in _panels():
		p.hide()
	_best.text = "Best run: wave %d, %d kills" % [Settings.best_wave, Settings.best_kills] if Settings.best_wave > 0 else ""
	_play.grab_focus.call_deferred()


## Opens a panel in place of the buttons, or closes it.
func _toggle(p: Control) -> void:
	var show_it := not p.visible
	for other: Control in _panels():
		other.hide()
	p.visible = show_it
	_home.visible = not show_it
	Game.world.camera_rig.menu_offset.x = -2.55 if show_it else -1.75
	if show_it:
		p.find_child("Back", true, false).grab_focus()
	else:
		_play.grab_focus()


## Esc closes the open panel.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause") and not _home.visible:
		for p: Control in _panels():
			if p.visible:
				_toggle(p)
				return


## All side panels.
func _panels() -> Array[Control]:
	return [_help, _settings, _practice]


## Start as any form, with evolutions picked at random. Handy for trying the later game.
func _fill_practice(v: Control) -> void:
	v.add_child(UiKit.heading("Practice"))
	v.add_child(UiKit.wrapped("Start later in the siege, with random evolutions. Practice runs are not recorded.", 250))
	for form in UpgradeDB.FORMS:
		var level: int = form["level"]
		if level == 1:
			continue
		var b := UiKit.button("Level %d: %s" % [level, form["name"]], func() -> void: practice_pressed.emit(level), 190)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(b)


## An empty panel on the left.
func _side_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PANEL, 0.96), UiKit.EDGE, 12))
	p.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	p.grow_horizontal = Control.GROW_DIRECTION_END
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = 24
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	p.hide()
	add_child(p)
	return p


## Writes the controls and tips.
func _fill_help(v: Control) -> void:
	v.add_child(UiKit.heading("Tooth and claw"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for row: Array in [
		["W A S D", "Move. The mouse aims."],
		["Left mouse", "Claw everything in front of you."],
		["Right mouse", "Breathe fire. It hurts, then burns for 3 s."],
		["Space", "Lunge. Nothing can hit you mid-lunge."],
		["Q", "Bite, from level 10. Restores health."],
		["E", "Wing blast, from level 20."],
		["F", "Wall of flame, from level 40."],
		["Esc", "Pause"],
		["F11 / F3", "Fullscreen / show hitboxes"],
	]:
		grid.add_child(UiKit.body(row[0], UiKit.EMBER))
		grid.add_child(UiKit.body(row[1]))
	v.add_child(UiKit.spacer(2))
	for tip: String in [
		"Fire refills over time, and faster with every kill.",
		"Fire cooks knights in their armour. Mages are warded against it.",
		"Stone stops arrows and flame. From level 10 you can break it.",
		"A stagger, a fright or a wing blast breaks any spell or swing.",
		"Charging knights are stunned if they run into stone.",
	]:
		v.add_child(UiKit.small(tip))
