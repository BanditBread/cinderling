class_name GameOverScreen
extends Control
## The end of a run, with the dragon you became.

signal retried ## the player wants another run
signal left ## back to the main menu

var _title: Label ## headline
var _record: Label ## "New best run!" or the practice note
var _stats: GridContainer ## wave, kills, time and form
var _icons: HFlowContainer ## upgrades taken
var _first: Button ## button selected at the start
var _view: DragonPreview ## the turning dragon


## Lays out the screen.
func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(UiKit.shade(0.72))
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	center.add_child(h)
	_view = DragonPreview.new()
	_view.custom_minimum_size = Vector2(230, 210)
	h.add_child(_view)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.custom_minimum_size.x = 210
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	_title = UiKit.label("", UiKit.title_font(), 32, Color("ffb35c"))
	v.add_child(_title)
	_record = UiKit.body("New best run!", Color("ffe27a"))
	v.add_child(_record)
	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 18)
	v.add_child(_stats)
	_icons = HFlowContainer.new()
	_icons.add_theme_constant_override("h_separation", 4)
	_icons.custom_minimum_size.x = 250
	v.add_child(_icons)
	v.add_child(UiKit.spacer(4))
	_first = UiKit.button("Hatch again", func() -> void: retried.emit(), 130)
	_first.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(_first)
	var b := UiKit.button("Main menu", func() -> void: left.emit(), 130)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(b)


## Fills in the results of this run.
func present(record: bool) -> void:
	var ranks := Game.player.ranks
	_title.text = "The hoard is lost"
	_record.visible = record or Game.practice
	_record.text = "New best run!" if record else "Practice run, not recorded"
	for c in _stats.get_children() + _icons.get_children():
		c.queue_free()
	var t := int(Game.run_time)
	for row: Array in [["Fell on wave", str(Game.wave)], ["Soldiers beaten", str(Game.kills)], ["Time", "%d:%02d" % [t / 60, t % 60]], ["Became", UpgradeDB.form_name(Game.player.level)]]:
		_stats.add_child(UiKit.body(row[0], UiKit.MUTED))
		_stats.add_child(UiKit.body(row[1]))
	for id: StringName in ranks:
		_icons.add_child(UiKit.icon_rect(id, UpgradeDB.TRACKS[id]["color"], 1))
		_icons.add_child(UiKit.small("x%d" % ranks[id], UiKit.TEXT))
	_view.show_form(ranks, Game.player.stage)
	_first.grab_focus.call_deferred()
