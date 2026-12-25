extends RefCounted
## One hero on the lobby's pick screen: picture, name, and whose it is. Three things say a hero is picked or taken,
## and none of them is only a colour: a word (FREE, TAKEN or a filled YOU tag), a thicker frame on yours, and the player's name
## in full on a line of its own, so a player called YOU or FREE can't pass for either.
## Why a tile and not a plain button (Codex on 12d1e0d): a disabled button dims its words with its picture (3.4:1),
## high contrast showed no pick at all, and big text ran out of the button.

const UI = preload("res://scripts/ui.gd")
const Town = preload("res://scripts/rnd_town.gd")
const PICTURE := 118.0
const PAD := 7


static func make(h: Dictionary, holder: String, mine: bool, on_press: Callable, look := 2) -> Button:
	var taken := holder != ""
	var b := UI.button("", on_press, 150)
	b.name = "Hero_" + str(h.cls)
	b.set_meta("look", look)
	b.disabled = taken
	b.set_meta("cls", str(h.cls))
	b.set_meta("mine", mine)
	b.set_meta("holder", holder)
	if mine:
		UI.lit(b)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var edge := (b.get_theme_stylebox(state) if b.has_theme_stylebox_override(state) else UI.theme().get_stylebox(state, "Button")).duplicate() as StyleBoxFlat
		if mine:
			edge.set_border_width_all(6 if UI.contrast() else 5)      # the frame doubles, on top of the tag
		b.add_theme_stylebox_override(state, edge)
	var col := VBoxContainer.new()
	col.name = "Col"
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, PAD)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	b.add_child(col)
	var pic := TextureRect.new()
	pic.name = "Picture"
	pic.texture = load(Town.portrait(str(h.cls), look))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0, PICTURE)
	pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.modulate = Color(1, 1, 1, 0.38) if taken else Color.WHITE
	col.add_child(pic)
	var title := UI.label(str(h.name).to_upper(), 16)
	title.name = "HeroName"
	title.add_theme_font_override("font", UI.head())
	if mine and not UI.contrast():
		title.add_theme_color_override("font_color", UI.ACCENT)
	var who := UI.label("YOU" if mine else ("TAKEN" if taken else "FREE"), 15 if not taken else 13)
	who.name = "Who"
	if mine:                                                         # a filled tag: dark on gold, or black on white
		who.add_theme_font_override("font", UI.head())
		who.add_theme_color_override("font_color", Color.BLACK if UI.contrast() else Color("171208"))
		who.add_theme_stylebox_override("normal", UI.box(Color.WHITE if UI.contrast() else UI.ACCENT, Color.TRANSPARENT, 0, 5))
	elif not taken and not UI.contrast():
		who.add_theme_color_override("font_color", UI.DIM)
	var lines: Array[Label] = [title, who]
	if taken:
		var holding := UI.label(holder, 15)
		holding.name = "Holder"
		lines.append(holding)
	for l in lines:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(l)
	return b


## Lay a tile out for a width: names shrink to stay on one line; a player's name too wide even then wraps and is
## never cut, and the tile grows as tall as its words need.
static func fit(b: Button, w: float, picture := PICTURE) -> void:
	var col := b.get_node_or_null("Col") as VBoxContainer
	if col == null or w < 40.0:
		return
	var inner := w - PAD * 2.0
	var title := col.get_node("HeroName") as Label
	_one_line(title, UI.font_size(16) + 2, 11, inner - 2.0)
	var taken := col.has_node("Holder")
	_one_line(col.get_node("Who"), UI.font_size(13 if taken else 15) + (0 if bool(b.get_meta("mine")) else 2), 11, inner - 2.0)
	if taken:
		_one_line(col.get_node("Holder"), UI.font_size(15) + 2, 13, inner - 2.0)
	(col.get_node("Picture") as Control).custom_minimum_size.y = picture
	var need := picture + float(col.get_theme_constant("separation")) * float(col.get_child_count() - 1)
	for l in _words(b):
		var f := l.get_theme_font("font")
		var s := l.get_theme_font_size("font_size")
		var by_letter := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > inner and not l.text.contains(" ")
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY if by_letter else TextServer.AUTOWRAP_WORD_SMART
		var h := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, inner, s, -1,
			TextServer.BREAK_MANDATORY | (TextServer.BREAK_GRAPHEME_BOUND if by_letter else TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)).y
		h += (roundf(h / f.get_height(s)) - 1.0) * float(l.get_theme_constant("line_spacing"))
		l.custom_minimum_size = Vector2(0, ceilf(h))
		need += ceilf(h)
	b.custom_minimum_size.y = maxf(150.0, need + PAD * 2.0)


static func _words(b: Button) -> Array[Label]:
	var out: Array[Label] = []
	for n in ["HeroName", "Who", "Holder"]:
		if b.has_node("Col/" + n):
			out.append(b.get_node("Col/" + n))
	return out


## The biggest size, up to `most`, that keeps a label on one line; `least` when nothing does (then it wraps).
static func _one_line(l: Label, most: int, least: int, w: float) -> void:
	var px := most
	while px > least and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w:
		px -= 1
	l.add_theme_font_size_override("font_size", px)


## What's wrong with a tile on screen, for the rule test and the bot. Empty = fine.
static func faults(b: Button) -> PackedStringArray:
	var out: PackedStringArray = []
	var cls := str(b.get_meta("cls"))
	var pic := b.get_node("Col/Picture") as TextureRect
	if pic.texture == null or pic.texture.resource_path != Town.portrait(cls, int(b.get_meta("look"))) or pic.size.y < 100.0:
		out.append("%s shows the wrong picture or none" % cls)
	var back := (b.get_theme_stylebox("disabled" if b.disabled else "normal") as StyleBoxFlat)
	var box := b.get_global_rect().grow(1.0)
	for l in _words(b):
		if not box.encloses(l.get_global_rect()) or l.get_visible_line_count() < l.get_line_count():
			out.append("%s: '%s' runs out of its tile" % [cls, l.text])
		var tag := l.get_theme_stylebox("normal") as StyleBoxFlat
		var c := contrast(l.get_theme_color("font_color"), tag.bg_color if tag != null and tag.bg_color.a > 0.9 else back.bg_color)
		if c < 4.5:
			out.append("%s: '%s' is only %.1f:1 against its tile" % [cls, l.text, c])
	var who := (b.get_node("Col/Who") as Label).text
	var mine := bool(b.get_meta("mine"))
	var holder := str(b.get_meta("holder"))
	var badge := (b.get_node("Col/Who") as Label).has_theme_stylebox_override("normal")      # the filled tag, whatever the words say
	if who != ("YOU" if mine else ("TAKEN" if holder != "" else "FREE")) or badge != mine:
		out.append("%s says %s%s" % [cls, who, " in a tag" if badge else ""])
	if mine != (back.get_border_width(SIDE_LEFT) >= 5):
		out.append("%s: the thick frame is on the wrong tile" % cls)
	if b.has_node("Col/Holder") != (holder != "") or (holder != "" and ((b.get_node("Col/Holder") as Label).text != holder or not b.disabled)):
		out.append("%s doesn't say %s has it" % [cls, holder])
	return out


## Whether a tile shows what the table says, for the rule test and the bot. The table's side comes in as facts about a seat, never
## as words: is it taken, is it mine, and the holder's own name. So a guest called FREE or YOU can't make a wrong tile look right.
static func disagrees(b: Button, taken: bool, mine: bool, holder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var cls := str(b.get_meta("cls"))
	var other := taken and not mine
	var who := b.get_node("Col/Who") as Label
	var word := "YOU" if mine else ("TAKEN" if other else "FREE")
	if who.text != word:
		out.append("%s: the tile's own word is %s, want %s" % [cls, who.text, word])
	if who.has_theme_stylebox_override("normal") != mine:
		out.append("%s: the filled tag is %s" % [cls, "missing" if mine else "on somebody else's tile"])
	if b.disabled != other:
		out.append("%s: the tile %s be pressed" % [cls, "can't" if b.disabled else "can still"])
	var line := b.get_node_or_null("Col/Holder") as Label
	if (line != null) != other:
		out.append("%s: %s" % [cls, "a holder's name on a tile nobody else has" if line != null else "no line with the holder's name"])
	elif line != null and line.text != holder:
		out.append("%s: held by '%s', the tile says '%s'" % [cls, holder, line.text])
	return out


## WCAG contrast ratio of two colours.
static func contrast(a: Color, b: Color) -> float:
	var x := a.srgb_to_linear().get_luminance()
	var y := b.srgb_to_linear().get_luminance()
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)
