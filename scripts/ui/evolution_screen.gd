class_name EvolutionScreen
extends Control
## Between waves: pick one of three evolutions. Pointing at a card shows the dragon you would become.
## Cards measure their own text and grow to fit it.

signal chosen(id: StringName) ## the player picked this upgrade

const LOCK := 0.45 ## ignore clicks briefly, so a frantic claw swipe does not pick a card
const CARD_WIDTH := 344 ## width of a card
const TEXT_WIDTH := 280 ## width of the text on it

var _preview: DragonPreview ## the dragon you would become
var _form: Label ## form and level under it
var _cards: VBoxContainer ## the three cards
var _ranks := {} ## upgrades taken so far
var _stage := 0 ## current form
var _offer: Array[StringName] = [] ## upgrades on the cards
var _open_t := 0.0 ## seconds since the screen opened
var _hovered := -1 ## card being pointed at, -1 for none


## Lays out the dragon on the left and the cards on the right.
func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	add_child(UiKit.shade(0.74))
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	center.add_child(h)
	var left := VBoxContainer.new()
	h.add_child(left)
	_preview = DragonPreview.new()
	_preview.custom_minimum_size = Vector2(228, 226)
	left.add_child(_preview)
	_form = UiKit.body("", UiKit.TEXT)
	_form.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_form.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_form.custom_minimum_size.x = 228
	left.add_child(_form)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 5)
	h.add_child(right)
	right.add_child(UiKit.label("Choose an evolution", UiKit.title_font(), 32, UiKit.TEXT))
	_cards = VBoxContainer.new()
	_cards.add_theme_constant_override("separation", 5)
	right.add_child(_cards)
	right.add_child(UiKit.small("Click a card, or press 1, 2 or 3"))


## `level` is the level the dragon is about to reach.
func present(ranks: Dictionary, stage: int, level: int, offer: Array[StringName]) -> void:
	_ranks = ranks.duplicate()
	_stage = stage
	_offer = offer
	_open_t = 0.0
	_hovered = -1
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	for i in offer.size():
		_cards.add_child(make_card(i, offer[i]))
	var next := UpgradeDB.stage_for(level)
	if next > stage:
		_form.text = "Next: you become a %s" % UpgradeDB.FORMS[next]["name"]
		_form.add_theme_color_override("font_color", Color("ffd24a"))
	else:
		_form.text = "%s, level %d" % [UpgradeDB.FORMS[stage]["name"], level]
		_form.add_theme_color_override("font_color", UiKit.TEXT)
	_hover(0)


## Builds one card: icon, name, rank and text.
func make_card(index: int, id: StringName) -> Button:
	var t: Dictionary = UpgradeDB.TRACKS[id]
	var tint: Color = t["color"]
	var now := int(_ranks.get(id, 0))
	var most := UpgradeDB.rank_count(id)
	var words: Array = t["ranks"][mini(now, most - 1)]

	var b := Button.new()
	b.add_theme_stylebox_override("normal", UiKit.box(UiKit.PANEL, UiKit.EDGE, 6))
	b.add_theme_stylebox_override("hover", UiKit.box(UiKit.PANEL_HI, tint, 6))
	b.add_theme_stylebox_override("pressed", UiKit.box(UiKit.PANEL_HI, Color.WHITE, 6))
	b.add_theme_stylebox_override("focus", UiKit.box(Color.TRANSPARENT, tint, 6))
	b.mouse_entered.connect(func() -> void: _hover(index))
	b.focus_entered.connect(func() -> void: _hover(index))
	b.pressed.connect(func() -> void: _pick(index))

	var row := HBoxContainer.new()
	row.position = Vector2(9, 6)
	row.add_theme_constant_override("separation", 9)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var art := UiKit.icon_rect(id, tint, 3)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(art)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.custom_minimum_size.x = TEXT_WIDTH
	v.add_child(top)
	var title := UiKit.heading(t["name"], 1, tint.lightened(0.25))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var tag := UiKit.small("New" if now == 0 else "Rank %d of %d" % [now + 1, most], Color("ffe27a") if now == 0 else UiKit.TEXT)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tag)
	# One little square per rank
	var pips := Control.new()
	pips.custom_minimum_size = Vector2(6 * most, 8)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.draw.connect(func() -> void:
		for i in most:
			var c: Color = tint if i < now else (Color.WHITE if i == now else Color("4a3760"))
			pips.draw_rect(Rect2(i * 6, 2, 4, 4), c))
	top.add_child(pips)
	v.add_child(UiKit.wrapped(words[0], TEXT_WIDTH))
	v.add_child(UiKit.wrapped(words[1], TEXT_WIDTH, UiKit.MUTED, true))
	# The card follows its contents, so longer text makes a taller card.
	var fit := func() -> void: b.custom_minimum_size = Vector2(CARD_WIDTH, maxf(row.size.y + 13.0, 54.0))
	row.resized.connect(fit)
	fit.call()
	return b


## Previews the dragon with the card being pointed at.
func _hover(index: int) -> void:
	if index == _hovered or index >= _offer.size():
		return
	_hovered = index
	Sfx.play("ui_move", -12.0, 0.05)
	var next := _ranks.duplicate()
	var id := _offer[index]
	next[id] = int(next.get(id, 0)) + 1
	_preview.show_form(next, _stage, true)


## Counts how long the screen has been open.
func _process(delta: float) -> void:
	_open_t += delta


## Keys 1, 2 and 3 pick a card.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	for i in 3:
		if event.is_action_pressed("pick_%d" % (i + 1)):
			_pick(i)


## Takes a card, once.
func _pick(index: int) -> void:
	if not visible or _open_t < LOCK or index >= _offer.size():
		return
	var id := _offer[index]
	_offer = []
	chosen.emit(id)
