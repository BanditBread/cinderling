class_name PauseMenu
extends Control
## Esc during a run.

signal resumed ## carry on
signal restarted ## start the run again
signal left ## back to the main menu

var _first: Button ## button selected at the start


## Lays out the buttons, with the settings next to them.
func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(UiKit.shade(0.66))
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	center.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	h.add_child(v)
	v.add_child(UiKit.label("Paused", UiKit.title_font(), 32, UiKit.TEXT))
	v.add_child(UiKit.spacer(2))
	_first = UiKit.button("Resume", func() -> void: resumed.emit(), 130)
	v.add_child(_first)
	v.add_child(UiKit.button("Restart run", func() -> void: restarted.emit(), 130))
	v.add_child(UiKit.button("Main menu", func() -> void: left.emit(), 130))
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL, UiKit.EDGE, 12))
	p.add_child(SettingsPanel.new())
	h.add_child(p)


## Selects the first button, for keyboard use.
func open() -> void:
	_first.grab_focus()
