class_name FormScreen
extends Control
## Shown when the dragon takes a new form at level 10, 20, 30, 40 and 50.
## At 10, 20 and 40 it also announces the new ability and the key it is on.

signal continued ## the player pressed Continue

## The new ability at each of these levels.
const ABILITIES := {
	UpgradeDB.BITE_LEVEL: {"key": "Q", "icon": &"bite", "color": Color("ff7a8a"), "name": "Bite unlocked",
		"text": "Press Q to snap at whatever is in front of you. Heavy damage, and every bite that lands restores health. Bite evolutions can now appear between waves."},
	UpgradeDB.GUST_LEVEL: {"key": "E", "icon": &"gust", "color": Color("9fe8f5"), "name": "Wing blast unlocked",
		"text": "Press E to throw everyone around you back. Light damage, but it stops spells, scatters arrows and clears frost. Wing blast evolutions can now appear between waves."},
	UpgradeDB.WALL_LEVEL: {"key": "F", "icon": &"wall", "color": Color("ff9a4a"), "name": "Flame wall unlocked",
		"text": "Press F to raise a wall of fire where you point. It burns whoever stands in it, eats arrows, and soldiers will not walk through. Flame wall evolutions can now appear between waves."},
}
## What each form can do to the lair itself.
const STONE_LINES := {
	10: "Your blows can break stone now.",
	20: "Stone breaks in half as many blows.",
	30: "You walk straight through stone. The floor splits open: throw soldiers into the lava.",
	40: "More of the floor has fallen into the lava.",
	50: "The mountain is coming apart.",
}
const LOCK := 0.5 ## ignore the button briefly, so it isn't pressed by accident
const WIDTH := 300 ## width of the text

var _preview: DragonPreview ## the new form, turning
var _column: VBoxContainer ## the text beside it
var _open_t := 0.0 ## seconds since the screen opened


## Lays out the dragon on the left and the text on the right.
func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(UiKit.shade(0.74))
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	center.add_child(h)
	_preview = DragonPreview.new()
	_preview.custom_minimum_size = Vector2(260, 250)
	h.add_child(_preview)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 4)
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(_column)


## Writes the text for a new form.
func present(level: int, ranks: Dictionary, stage: int, player: Dragon) -> void:
	_open_t = 0.0
	for c in _column.get_children():
		_column.remove_child(c)
		c.queue_free()
	var form: Dictionary = UpgradeDB.FORMS[stage]
	_column.add_child(UiKit.body("Level %d" % level, UiKit.EMBER))
	_column.add_child(UiKit.shadowed(UiKit.label(form["name"], UiKit.body_font(), 32, UiKit.TEXT)))
	_column.add_child(UiKit.wrapped(form["line"], WIDTH, UiKit.MUTED))
	_column.add_child(UiKit.spacer(2))
	for line: String in [
		"+%d max health, and a quarter of it healed" % roundi(player.health_per_form),
		"+%d%% damage with everything" % roundi(player.might_per_form * 100.0),
		"A bigger body with longer reach",
		"The old walls fall. The arena is larger.",
		STONE_LINES.get(int(form["level"]), ""),
	]:
		if line == "":
			continue
		_column.add_child(UiKit.wrapped(line, WIDTH))
	if ABILITIES.has(int(form["level"])):
		_column.add_child(UiKit.spacer(2))
		_column.add_child(_ability(ABILITIES[int(form["level"])]))
	_column.add_child(UiKit.spacer(2))
	var b := UiKit.button("Continue", _go, 120)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_column.add_child(b)
	b.grab_focus.call_deferred()
	_preview.show_form(ranks, stage, true)


## A box with the new key, its icon and what it does.
func _ability(a: Dictionary) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.box(UiKit.PANEL_HI, a["color"], 8))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)
	row.add_child(UiKit.keycap(a["key"]))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	row.add_child(v)
	var top := HBoxContainer.new()
	top.add_child(UiKit.icon_rect(a["icon"], a["color"], 1))
	top.add_child(UiKit.body(a["name"], (a["color"] as Color).lightened(0.3)))
	v.add_child(top)
	v.add_child(UiKit.wrapped(a["text"], WIDTH - 66, UiKit.TEXT, true))
	return p


## Counts how long the screen has been open.
func _process(delta: float) -> void:
	_open_t += delta


## Continues to the next wave.
func _go() -> void:
	if visible and _open_t >= LOCK:
		continued.emit()
