class_name UiKit
## Fonts, colours and small builders shared by every screen, so the UI stays consistent.

const INK := Color("160f1f") ## outlines and shadows
const PANEL := Color("241a33") ## panel background
const PANEL_HI := Color("33244a") ## panel under the mouse
const EDGE := Color("5c4470") ## panel border
const EDGE_HI := Color("ff9a3c") ## border under the mouse
const TEXT := Color("f6e9d4") ## normal text
const MUTED := Color("b3a1c2") ## quiet text
const EMBER := Color("ff9a3c") ## highlights
const CREAM := Color("f6e9d4") ## keycaps
const BLOOD := Color("e5485a") ## danger red

static var _boxes := {} ## finished panels, reused
static var _icons := {} ## finished icons, reused


## Large gothic lettering for titles.
static func title_font() -> Font: return preload("res://assets/fonts/title.ttf")
## Smaller gothic lettering for names.
static func heading_font() -> Font: return preload("res://assets/fonts/heading.ttf")
## Normal reading text.
static func body_font() -> Font: return preload("res://assets/fonts/body.ttf")
## Tiny text for details.
static func small_font() -> Font: return preload("res://assets/fonts/small.ttf")


## A panel with notched pixel corners.
static func box(fill: Color, edge: Color, pad := 6) -> StyleBoxTexture:
	var key := "%s%s%d" % [fill, edge, pad]
	if _boxes.has(key):
		return _boxes[key]
	var img := Image.create(9, 9, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	for i in 9:
		for p: Vector2i in [Vector2i(i, 0), Vector2i(i, 8), Vector2i(0, i), Vector2i(8, i)]:
			img.set_pixelv(p, edge)
	for c: Vector2i in [Vector2i(0, 0), Vector2i(8, 0), Vector2i(0, 8), Vector2i(8, 8)]:
		img.set_pixelv(c, Color.TRANSPARENT)
	for c: Vector2i in [Vector2i(1, 1), Vector2i(7, 1), Vector2i(1, 7), Vector2i(7, 7)]:
		img.set_pixelv(c, edge)
	var s := StyleBoxTexture.new()
	s.texture = ImageTexture.create_from_image(img)
	s.set_texture_margin_all(3)
	s.set_content_margin_all(pad)
	_boxes[key] = s
	return s


## Any text. The four below are shortcuts for common kinds.
static func label(text: String, font: Font, size: int, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Normal text.
static func body(text: String, color := TEXT) -> Label:
	return label(text, body_font(), 16, color)


## Tiny text.
static func small(text: String, color := MUTED) -> Label:
	return label(text, small_font(), 8, color)


## Gothic heading.
static func heading(text: String, scale := 1, color := TEXT) -> Label:
	return label(text, heading_font(), 16 * scale, color)


## Adds a dark shadow, so text reads over the arena.
static func shadowed(l: Label, color := INK) -> Label:
	l.add_theme_color_override("font_shadow_color", color)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## A button with sounds. `action` runs when it is pressed.
static func button(text: String, action: Callable, width := 120) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 20)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_stylebox_override("normal", box(PANEL, EDGE, 4))
	b.add_theme_stylebox_override("hover", box(PANEL_HI, EDGE_HI, 4))
	b.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, EDGE_HI, 4))
	b.add_theme_stylebox_override("pressed", box(EMBER, EDGE_HI, 4))
	b.mouse_entered.connect(func() -> void: Sfx.play("ui_move", -12.0, 0.05))
	b.pressed.connect(func() -> void:
		Sfx.play("ui_pick", -6.0, 0.03)
		action.call())
	return b


## Body text that wraps inside `width` instead of running out of its box.
static func wrapped(text: String, width: int, color := TEXT, small_print := false) -> Label:
	var l := small(text, color) if small_print else body(text, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", 0)
	l.custom_minimum_size = Vector2(width, wrapped_height(text, width, small_print))
	return l


## How tall a text becomes when wrapped to a width.
static func wrapped_height(text: String, width: int, small_print := false) -> float:
	var font := small_font() if small_print else body_font()
	return ceilf(font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, 8 if small_print else 16).y)


## A key drawn like a keycap.
static func keycap(key: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(CREAM, Color("b3a1c2"), 5))
	var l := label(key, body_font(), 32, INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(24, 0)
	p.add_child(l)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


## Empty space between things.
static func spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


## Dims whatever is behind a screen.
static func shade(alpha := 0.6) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(INK, alpha)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# --- pixel icons -------------------------------------------------------------------------------
# '#' = track colour, '+' = lighter, '-' = darker, 'o' = near-white, 'x' = near-black

## The drawings, 12 x 12, one for each upgrade and ability.
const ICONS := {
	&"heart": [
		"            ", "  ##   ##   ", " #++# ####  ", " #+######-  ", " ########-  ", " ########-  ",
		"  ######-   ", "   ####-    ", "    ##-     ", "     -      ", "            ", "            "],
	&"growth": [
		" o        o ", " oo      oo ", "  o+    +o  ", "  ++####++  ", "   ######   ", "  ########  ",
		"  #x####x#  ", "  ########  ", "   ######   ", "   #x##x#   ", "    ####    ", "            "],
	&"scales": [
		"            ", " ++++++++++ ", " +########- ", " +##++++##- ", " +##+##+##- ", " +##+##+##- ",
		"  ##++++##  ", "  -######-  ", "   -####-   ", "    -##-    ", "     --     ", "            "],
	&"furnace": [
		"            ", "   xxxxxx   ", "  x######x  ", " x##++++##x ", " x#++oo++#x ", " x#+oooo+#x ",
		" x#++oo++#x ", " x##++++##x ", " xx######xx ", "  xxxxxxxx  ", "  xx    xx  ", "            "],
	&"flame": [
		"     #      ", "     ##     ", "    ###  #  ", "  # ####    ", "  ##+###-   ", "  ##++##--  ",
		" ##+oo+##-  ", " ##+oo+##-  ", " ###oo+#--  ", "  ##++##-   ", "   ####-    ", "            "],
	&"bellows": [
		"  #   #  #  ", " #   #  #   ", "  #   #  #  ", " #   #  #   ", "            ", " xx  xx  xx ",
		" x+  x+  x+ ", " xx  xx  xx ", " xxxxxxxxxx ", " xxxxxxxxxx ", "            ", "            "],
	&"talons": [
		"            ", " #   #   #  ", " ##  ##  ## ", " +#  +#  +# ", " +#- +#- +#-", "  #-  #-  #-",
		"  #-  #-  #-", "  -   -   - ", "  -   -   - ", " -   -   -  ", "            ", "            "],
	&"wings": [
		"            ", " #          ", " ##+        ", " #+##+      ", " #+#+###    ", " -#+#+###   ",
		"  -#+#+###  ", "   -#-#-### ", "    -  - ## ", "          # ", "            ", "            "],
	&"tail": [
		"         +  ", "        +#+ ", "       +###+", "        +#+ ", "        #+  ", "       ##   ",
		"  -   ##    ", " ### ##-    ", " -####-     ", "  -##-      ", "            ", "            "],
	&"maw": [
		"            ", " ########## ", "############", "#o##o##o##o#", " o  o  o  o ", " o        o ",
		"            ", "  o  oo  o  ", " #o##oo##o# ", " ########## ", "  --------  ", "            "],
	&"regen": [
		"     +      ", "    +#+     ", "    +#-  +  ", "   ++#- +#+ ", "   +##- +#- ", " + +##-++#- ",
		"+#++##-+##- ", "+#-+##-+##- ", "+#-+##-+##- ", "+##+##-+##- ", " ---------  ", "            "],
	&"swift": [
		"            ", " +++++++    ", "   ######+  ", "            ", "  +++++++   ", "    ######+ ",
		"            ", " +++++++    ", "   ######+  ", "            ", "            ", "            "],
	&"thorns": [
		"     +      ", " +   #   +  ", " +#  #  #+  ", "  ## # ##   ", "   #####    ", "++#######++ ",
		"   #####    ", "  ## # ##   ", " -#  #  #-  ", " -   #   -  ", "     -      ", "            "],
	&"knuckle": [
		"            ", "  ++ ++ ++  ", " +##+##+##+ ", " ####### ## ", " ########## ", " -######### ",
		"  -#######- ", "   ######-  ", "   -####-   ", "    ----    ", "            ", "            "],
	&"crit": [
		"            ", "            ", "   ######   ", "  ##oooo##  ", " ##oo##oo## ", "##oo#xx#oo##",
		"##oo#xx#oo##", " ##oo##oo## ", "  ##oooo##  ", "   ######   ", "            ", "            "],
	&"wildfire": [
		"          # ", "     +   ## ", " xx ++  ##+ ", "xxxx+++###+ ", "xxxxoo+###++", "xxxxooo+####",
		"xxxxoo+###++", "xxxx+++###+ ", " xx ++  ##+ ", "     +   ## ", "          # ", "            "],
	&"pyre": [
		"     +      ", " +   #   +  ", "  #  +  #   ", "   #+++#    ", "    +o+     ", "++#+ooo+#++ ",
		"    +o+     ", "   #+++#    ", "  #  +  #   ", " +   #   +  ", "     +      ", "            "],
	&"bite": [
		" ########## ", "############", "#o#o#oo#o#o#", " o o oo o o ", " o   oo   o ", "            ",
		" o   oo   o ", " o o oo o o ", "#o#o#oo#o#o#", "############", " ########## ", "            "],
	&"hunger": [
		"            ", "  ## ## ##  ", " ######### +", " o#o#o#o#o +", "  - - - -   ", "      #     ",
		"     ###    ", "    #+###   ", "    #+###-  ", "    #####-  ", "     ---    ", "            "],
	&"gale": [
		"   #####    ", "  #     #   ", "        #   ", " +++++##    ", "            ", " ########## ",
		"           #", "  ++++   ## ", "      +     ", "      +     ", "   +++      ", "            "],
	&"razor": [
		"         ++ ", "       ++#  ", "     ++##   ", "   ++##-    ", " ++##-   ++ ", " --    ++#  ",
		"     ++##   ", "   ++##-    ", " ++##-      ", " ---        ", "            ", "            "],
	&"gust": [
		"     ##     ", "    ####    ", " +  #  #  + ", "#+       +# ", "## +   + ## ", " ##+   +##  ",
		"  ##   ##   ", " + ## ## +  ", "+   ###   + ", "     #      ", "            ", "            "],
	&"frost": [
		"     o      ", "  o  #  o   ", "   # # #    ", "    ###     ", " o ##o## o  ", "o###ooo###o ",
		" o ##o## o  ", "    ###     ", "   # # #    ", "  o  #  o   ", "     o      ", "            "],
	&"lunge": [
		"            ", "      ##    ", "       ##   ", " ---    ##  ", "  #########+", "############",
		"  #########+", " ---    ##  ", "       ##   ", "      ##    ", "            ", "            "],
	&"wall": [
		"  #   #     ", "  #  ##  #  ", " ##  #+  ## ", " #+ ##+ #+# ", "##+ #++##+##", "#++##o+#++##",
		"#+o+#oo+#o+#", "#+oo+oo++o+#", "##+oooooo+##", " #++oooo++# ", "xxxxxxxxxxxx", "            "],
	&"stagger": [
		"   #     #  ", "    #   #   ", "     # #    ", " ##       ##", "    +++     ", "   +ooo+    ",
		"   +ooo+    ", "    +++     ", " ##       ##", "     # #    ", "    #   #   ", "   #     #  "],
	&"ram": [
		"            ", "  ###  ###  ", " ##+#  #+## ", " #+      +# ", " #+ #### +# ", " ##++##++## ",
		"  #######+  ", "   ######   ", "   #xx#x#   ", "    ####    ", "     ##     ", "            "],
	&"dread": [
		"#    ##    #", "##  ####  ##", " ##oooooo## ", "  oooooooo  ", "  oxxooxxo  ", " #oxxooxxo# ",
		"##oooxxooo##", "   oooooo   ", "   oxoxox   ", "   oxoxox   ", "            ", "            "],
	&"rampart": [
		"     #      ", "   # ##  #  ", "  ## #+ ##  ", "  #+##+#+#  ", " ##+#+++#+# ", " #+++oo+++# ",
		" #++oooo++# ", "----------- ", " -##-##-##- ", " -##-##-##- ", " ---------- ", "            "],
	&"hellgate": [
		"   ######   ", "  #++++++#  ", " #+      +# ", " #+  ##  +# ", " #+ #++# +# ", " #+ #o+# +# ",
		" #+##oo##+# ", " #+#+oo+#+# ", " #+#oooo#+# ", " ##+oooo+## ", " xxxxxxxxxx ", "            "],
	&"fear": [
		"            ", "  oooooooo  ", " oooooooooo ", " oxxooooxxo ", " oxxxooxxxo ", " oxxooooxxo ",
		" oooooooooo ", "  oooxxooo  ", "   oxxxxo   ", "   oxxxxo   ", "    oooo    ", "            "],
	&"skull": [
		"            ", "   ######   ", "  ########  ", "  #xx##xx#  ", "  #xx##xx#  ", "  ###xx###  ",
		"   ######   ", "   #x##x#   ", "   #x##x#   ", "            ", "            ", "            "],
}


## Turns one of the drawings above into a picture, in any colour.
static func icon(id: StringName, tint := Color.WHITE) -> ImageTexture:
	var key := "%s%s" % [id, tint]
	if _icons.has(key):
		return _icons[key]
	var rows: Array = ICONS[id]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		var row: String = rows[y]
		for x in mini(row.length(), 12):
			var c := Color.TRANSPARENT
			match row[x]:
				"#": c = tint
				"+": c = tint.lightened(0.4)
				"-": c = tint.darkened(0.35)
				"o": c = Color("fff6e0")
				"x": c = Color("2c2038")
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	_icons[key] = t
	return t


## An icon as a screen element, enlarged without blurring.
static func icon_rect(id: StringName, tint: Color, scale := 1) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(id, tint)
	r.custom_minimum_size = Vector2(12, 12) * scale
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The mouse pointer: a small crosshair for aiming.
static func cursor(scale: int) -> ImageTexture:
	var img := Image.create(11, 11, false, Image.FORMAT_RGBA8)
	for i in 11:
		if absi(i - 5) >= 2:
			for off: int in [-1, 0, 1]:
				var edge := off != 0
				var c := Color("2c2038") if edge else Color("fff3d0")
				if not edge or true:
					if img.get_pixel(5 + off, i).a == 0.0: img.set_pixel(5 + off, i, c)
					if img.get_pixel(i, 5 + off).a == 0.0: img.set_pixel(i, 5 + off, c)
	img.set_pixel(5, 5, Color("ff9a3c"))
	img.resize(11 * scale, 11 * scale, Image.INTERPOLATE_NEAREST)
	return ImageTexture.create_from_image(img)
