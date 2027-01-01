extends RefCounted
## One place for the look and the touch rules. Every screen builds its UI with these helpers,
## so text size, high contrast and colorblind colours apply everywhere.
##
## Touch rule: the base canvas is 540 wide. On a typical 1080-wide, ~420 dpi phone one base unit
## is ~0.77 dp, so 48 dp is ~62 units. MIN_TOUCH = 72 leaves room for fat fingers; GAP keeps
## buttons from touching.

const MIN_TOUCH := 72
const GAP := 18

## The look (Duff, Jan 1 2027: looks 2 and 3 mixed): stitched plum cloth, paper, and sealing wax with a lamp behind it.
## Four things words can stand on, each with its own colours: the room itself, cloth, paper, and something lit. `theme(surface)`
## has the words and buttons for each; give it to the box that changes the surface and everything inside follows.
## How loud a button is: lit wax (`lit`: the one thing to press), cloth (everything else), a plain sign on the ribbon (map, sheet, pause).
## Alegreya Sans for everything you read, Grenze Gotisch for a hero's name and nothing else. Licences: assets/fonts/SOURCES.md.
## HIGH CONTRAST keeps plain black boxes with white lines: no pictures behind words.
const Piece = preload("res://scripts/ui_piece.gd")
const Half = preload("res://scripts/ui_half.gd")
const BG := Color("150b17")
const PANEL := Color("231523")
const INK := Color("f0e2c8")                 # words on the room and on cloth
const DIM := Color("b9a59d")
const ACCENT := Color("ffc47a")              # a heading there: lamplight
const PAPER_INK := Color("341422")
const PAPER_DIM := Color("47282b")
const WINE := Color("641420")                # a heading on paper
const LIT_INK := Color("421214")             # words on something lit
const BRASS := Color("8a6d3b")
const BRASS_DIM := Color("5a4148")
const LAMP := Color("ffb866")

## Key gameplay colours. Normal set, then Okabe-Ito (safe for every common colour blindness); the second pair is for paper.
const KEYS := {
	"good": [Color("7ddc86"), Color("1fc79a"), Color("0a3a16"), Color("003d2e")],
	"bad": [Color("ff8a7c"), Color("ff9a4d"), Color("6a0a0d"), Color("5a2000")],
	"info": [Color("8fbcff"), Color("7cc8f2"), Color("1a2f63"), Color("08395a")],
	"warn": [Color("f2c94c"), Color("f0e442"), Color("4a2c00"), Color("3a3200")],
}

static var _fonts := {}
static var _themes := {}


static func _font(file: String) -> Font:
	if not _fonts.has(file):
		_fonts[file] = load("res://assets/fonts/rnddnd_font_%s_v1.ttf" % file)
	return _fonts[file]


## Headings, buttons, numbers.
static func head() -> Font:
	return _font("alegreyasans_extrabold")


## The reading face.
static func body() -> Font:
	return _font("alegreyasans_medium")


static func italic() -> Font:
	return _font("alegreyasans_mediumitalic")


## A hero's name on their own sheet.
static func fancy() -> Font:
	return _font("grenzegotisch_bold")


static func _s() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")


static func key(name: String, on_paper := false) -> Color:
	var s := _s()
	var cb: bool = s != null and s.get_value("colorblind")
	return KEYS[name][(1 if cb else 0) + (2 if on_paper and not contrast() else 0)]


static func contrast() -> bool:
	var s := _s()
	return s != null and s.get_value("high_contrast")


static func font_size(base: int) -> int:
	var s := _s()
	var k: float = s.text_scale() if s != null else 1.0
	return int(round(base * k))


static func ink() -> Color:
	return Color.WHITE if contrast() else INK


static func panel_color() -> Color:
	return Color.BLACK if contrast() else PANEL


## A flat box with a thin trim: HIGH CONTRAST's every panel and button, and a few small plain things.
static func box(bg: Color, border: Color, width := 2, radius := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


## A painted piece with room for words in it, or HIGH CONTRAST's plain box in its place.
static func piece(kind: String, x := 16.0, y := 10.0, shines := true, tint := Color.WHITE, mirrored := false) -> StyleBox:
	var sb: StyleBox
	if contrast():
		sb = box(Color("333333") if tint in [PRESSED, WARM] else Color.BLACK, Color.WHITE, 5 if kind in ["bar", "row", "seal"] else 3)
	else:
		sb = Piece.of(kind, shines, tint, mirrored)
	return _pad(sb, x, y)


## The colour words stand on, whatever kind of box it is.
static func tone(sb: StyleBox) -> Color:
	if sb is StyleBoxFlat:
		return (sb as StyleBoxFlat).bg_color
	return sb.tone() if sb != null and sb.has_method("tone") else Color.TRANSPARENT


const PRESSED := Color(0.78, 0.74, 0.76)
const WARM := Color(0.9, 0.86, 0.86)        # a lit button held down
const OFF := Color(0.66, 0.62, 0.66)
const SURFACES := {                          # words, quiet words, headings
	"room": [INK, DIM, ACCENT], "cloth": [INK, DIM, ACCENT], "paper": [PAPER_INK, PAPER_DIM, WINE], "lit": [LIT_INK, LIT_INK, LIT_INK]}


static func theme(surface := "room") -> Theme:
	var hc := contrast()
	var id := "%s %d %s %s" % [surface, font_size(100), hc, _s() != null and _s().get_value("colorblind")]
	if not _themes.has(id):
		_themes[id] = _make_theme(surface, hc)
	return _themes[id]


static func _make_theme(surface: String, hc: bool) -> Theme:
	var t := Theme.new()
	var words: Array = SURFACES[surface] if not hc else [Color.WHITE, Color("cccccc"), Color("ffd76a")]
	t.default_font = body()
	t.default_font_size = font_size(24)
	t.set_color("font_color", "Label", words[0])
	for v in [["Heading", words[2]], ["Quiet", words[1]]] + KEYS.keys().map(func(k): return [k.capitalize(), key(k, surface in ["paper", "lit"])]):
		t.set_type_variation(v[0], "Label")
		t.set_color("font_color", v[0], v[1])
	t.set_font("font", "Heading", head())
	# Buttons. "Lit" is the one to press; "Tag" and "Tail" are cloth cut to a point or a swallow's tail; "Sign" lies on the ribbon.
	for v in ["Lit", "Tag", "Tail", "TailFlip", "Sign", "Seal", "SealWait", "Pane"]:
		t.set_type_variation(v, "Button")
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var tint: Color = PRESSED if "pressed" in state else (OFF if state == "disabled" else Color.WHITE)
		var on: bool = state != "disabled"
		for v in ["Button", "OptionButton"]:
			t.set_stylebox(state, v, piece("cloth", 16, 10, on, tint))
		t.set_stylebox(state, "Lit", piece("bar", 24, 12, on, tint if state != "pressed" else WARM) if on else piece("cloth", 24, 12, false, tint))
		t.set_stylebox(state, "Tag", _sides(piece("tag", 16, 10, on, tint), 14, 28))
		t.set_stylebox(state, "Tail", _sides(piece("tail", 16, 10, on, tint), 32, 14))
		t.set_stylebox(state, "TailFlip", _sides(piece("tail", 16, 10, on, tint, true), 14, 32))
		t.set_stylebox(state, "Seal", _pad(piece("seal" if on else "seal_out", 0, 0, on, Color.WHITE if not on else (WARM if "pressed" in state else Color.WHITE)), 16, 20))
		t.set_stylebox(state, "SealWait", _pad(piece("seal_out", 0, 0, false), 16, 20))
		t.set_stylebox(state, "Pane", piece("pane", 0, 0, on, tint))
		t.set_stylebox(state, "Sign", _pad(box(Color(LAMP, 0.28) if "pressed" in state else Color.TRANSPARENT, Color.TRANSPARENT, 0, 6), 8, 2))
	for v in ["Button", "OptionButton"]:
		t.set_font("font", v, head())
		t.set_font_size("font_size", v, font_size(27))
	var lit_ink := Color.WHITE if hc else LIT_INK
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color", "font_pressed_color"]:
		t.set_color(c, "Button", ink())
		t.set_color(c, "OptionButton", ink())
		t.set_color(c, "Lit", lit_ink)
	t.set_color("font_disabled_color", "Button", Color("a895a2") if not hc else Color("999999"))
	# Places to type: a worn patch of the paper itself.
	var field_ink: Color = words[0]
	for state in ["normal", "focus", "read_only"]:
		var sb := box(Color(field_ink, 0.10) if not hc else Color.BLACK, Color(field_ink, 0.5) if state != "focus" else words[2], 2 if not hc else 3, 6)
		for v in ["LineEdit", "TextEdit"]:
			t.set_stylebox(state, v, _pad(sb, 14, 10))
	for v in ["LineEdit", "TextEdit"]:
		t.set_font("font", v, body())
		t.set_color("font_color", v, field_ink)
		t.set_color("font_placeholder_color", v, words[1])
		t.set_color("caret_color", v, field_ink)
	t.set_stylebox("panel", "PopupMenu", _pad(box(PANEL if not hc else Color.BLACK, BRASS_DIM if not hc else Color.WHITE), 12, 10))
	t.set_color("font_color", "PopupMenu", ink())
	t.set_font_size("font_size", "PopupMenu", font_size(26))
	t.set_constant("v_separation", "PopupMenu", 26)
	t.set_stylebox("panel", "PanelContainer", piece("paper", 22, 18))
	# Sliders: a thread to slide a small seal along, fat enough for a thumb.
	var knob: Texture2D = Half.make("res://assets/ui/rnddnd_ui_knob_v1.webp", Rect2(0, 0, 100, 100), Vector2(50, 50))
	for g in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(g, "HSlider", knob)
	for part in [["slider", Color(field_ink, 0.35)], ["grabber_area", words[2]], ["grabber_area_highlight", words[2]]]:
		var track := StyleBoxFlat.new()
		track.bg_color = part[1]
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		track.set_corner_radius_all(4)
		t.set_stylebox(part[0], "HSlider", track)
	for part in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var bar := box(Color(field_ink, 0.10 if part == "scroll" else 0.45), Color.TRANSPARENT, 0, 4)
		bar.content_margin_left = 4
		bar.content_margin_right = 4
		t.set_stylebox(part, "VScrollBar", bar)
	return t


static func _pad(sb: StyleBox, x: float, y: float) -> StyleBox:
	sb.content_margin_left = x
	sb.content_margin_right = x
	sb.content_margin_top = y
	sb.content_margin_bottom = y
	return sb


static func _sides(sb: StyleBox, l: float, r: float) -> StyleBox:
	if not contrast():
		sb.content_margin_left = l
		sb.content_margin_right = r
	return sb


## The one button a screen wants you to press: wax with the lamp behind it.
static func lit(b: Button) -> Button:
	b.theme_type_variation = "Lit"
	return b


## `text` in plain words, as you would say it: no capitals.
static func button(text: String, on_press: Callable = Callable(), h: int = MIN_TOUCH) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", font_size(27))
	b.clip_text = false
	if on_press.is_valid():
		b.pressed.connect(func():
			var a: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Audio")
			if a != null:
				a.sfx("click")
			on_press.call())
	return b


## Two sizes of words on one button: what it does, and under it to what. Each is one label, shrunk together until both fit.
## `says(b)` reads any button's words, whichever way they are written.
static func words(b: Button, main: String, sub: String, main_px: int, sub_px: int, w: float, h: float) -> void:
	var col := b.get_node_or_null("Words") as VBoxContainer
	if col == null:
		col = VBoxContainer.new()
		col.name = "Words"
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_theme_constant_override("separation", -2)
		for n in ["Main", "Sub"]:
			var l := Label.new()
			l.name = n
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.add_theme_constant_override("line_spacing", -4)
			l.add_theme_font_override("font", head())
			col.add_child(l)
		b.add_child(col)
	b.text = ""
	b.accessibility_name = main if sub == "" else main + " " + sub
	var top := col.get_node("Main") as Label
	var low := col.get_node("Sub") as Label
	top.text = main
	low.text = sub
	low.visible = sub != ""
	var px := font_size(main_px)
	var small := font_size(sub_px)
	var f := head()
	while small > 13 and Array(sub.split(" ", false)).any(func(word: String) -> bool: return f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x > w - 1.0):
		small -= 1                                                    # one long name doesn't shrink the word over it
	while px > 15:
		var tall := 0.0
		var ok := true
		for one in [[main, px], [sub, small]]:
			if one[0] != "":
				tall += f.get_multiline_string_size(one[0], HORIZONTAL_ALIGNMENT_CENTER, w, one[1]).y
				for word in str(one[0]).split(" ", false):
					ok = ok and (one[0] == sub or f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, one[1]).x <= w - 1.0)
		if ok and tall <= h:
			break
		px -= 1
		small = mini(small, maxi(13, int(px * 0.82)))
	top.add_theme_font_size_override("font_size", px)
	low.add_theme_font_size_override("font_size", small)
	col.offset_left = (b.custom_minimum_size.x - w) * 0.5 if b.custom_minimum_size.x > w else 0.0
	col.offset_right = -col.offset_left
	ink_words(b)


## The two labels take the button's own colour: lit, cloth, or off.
static func ink_words(b: Button) -> void:
	var c := LIT_INK if b.theme_type_variation in ["Lit", "Seal"] and not b.disabled else (Color("c0aab0") if b.disabled else INK)
	if contrast():
		c = Color.WHITE if not b.disabled else Color("999999")
	for n in ["Main", "Sub"]:
		(b.get_node("Words/" + n) as Label).add_theme_color_override("font_color", c)


static func says(b: Button) -> String:
	return b.text.replace("\n", " ") if b.text != "" else b.accessibility_name


## No line of a few letters alone at the end ("now."): a short last word keeps the one before it.
static func together(text: String) -> String:
	var at := text.rfind(" ")
	return text if text.count(" ") < 3 or text.length() - at > 7 or text.length() - text.rfind(" ", at - 1) > 15 else text.left(at) + "\u00a0" + text.substr(at + 1)


## A button with a plain sign on it instead of a word: "pause", "left" or "right".
static func sign_button(what: String, spoken: String, on_press: Callable, big: float, h: int = MIN_TOUCH) -> Button:
	var b := button("", on_press, h)
	b.accessibility_name = spoken
	var pic := TextureRect.new()
	pic.name = "Sign"
	pic.texture = load("res://assets/ui/rnddnd_ui_sign_%s_v1.webp" % what)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.set_anchors_preset(Control.PRESET_CENTER)
	pic.offset_left = -big * 0.5
	pic.offset_right = big * 0.5
	pic.offset_top = -big * 0.5
	pic.offset_bottom = big * 0.5
	pic.modulate = ink()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pic)
	return b


## Words. A gold one (ACCENT) is a heading, DIM is quiet, a key() colour means what it means; each takes the shade that reads on
## whatever it stands on, from the theme of the box it is put in.
static func label(text: String, size: int = 22, color: Color = Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("line_spacing", -2)
	var kind := ""
	if color.a > 0.0:
		kind = "Heading" if color.is_equal_approx(ACCENT) else ("Quiet" if color.is_equal_approx(DIM) else "")
		for k in KEYS:
			if kind == "" and color.is_equal_approx(key(k)):
				kind = k.capitalize()
	if kind != "":
		l.theme_type_variation = kind
		if size >= 26:
			l.add_theme_font_override("font", head())
	elif color.a > 0.0:
		l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size(size + 3))
	return l


## A patch of cloth to put private words on. Returns the box to fill.
static func patch(parent: Node, kind := "cloth", x := 18.0, y := 14.0) -> VBoxContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", piece(kind, x, y))
	p.theme = theme("lit" if kind == "row" else "cloth")
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	p.add_child(col)
	return col


## "For your eyes only" and a hero's secret, or any other words for one person.
static func secret(parent: Node, title: String, text: String, size := 22) -> Label:
	var col := patch(parent)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var words_l: Array[Label] = [label(title, 20, ACCENT), label(together(text), size)]
	for l in words_l:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(l)
	return words_l[1]


## Held sideways (or any wide window). rnddnd is played this way since Dec 22 2026 (Duff: "This should be widescreen");
## the upright layouts stay for a browser window somebody made narrow.
static func is_wide(n: Node) -> bool:
	var s := n.get_viewport().get_visible_rect().size
	return s.x > s.y


## How far in from the left and right edges things must sit: the camera hole or the notch is at one end of a phone held
## sideways, and which end depends on how it was turned, so both ends keep the bigger distance.
static var cutout := -1.0                                           # tests set this; below zero = ask the phone
static func edge(n: Node) -> float:
	var hole := cutout
	if hole < 0.0:
		hole = 0.0
		if OS.get_name() == "Android":
			var win := DisplayServer.window_get_size()
			var safe := DisplayServer.get_display_safe_area()
			var k := n.get_viewport().get_visible_rect().size.x / maxf(win.x, 1.0)
			hole = clampf(maxf(safe.position.x, win.x - safe.end.x) * k, 0.0, 90.0)
	return maxf(20.0, hole + 6.0)


## A modal sheet: dims everything under it and swallows touches. Returns the VBox to fill.
## The sheet node itself is box.get_meta("sheet"); free it to close.
## On a wide screen the sheet is wider, its buttons pair up side by side, and it scrolls if it is still too tall.
static func sheet(parent: Node, width: int = 460) -> VBoxContainer:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.theme = theme()
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_to_group("sheet")
	parent.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.02, 0.05, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var tall := VBoxContainer.new()                                  # the paper, and under it the buttons that close it (foot() below)
	tall.add_theme_constant_override("separation", 12)
	center.add_child(tall)
	var panel := PanelContainer.new()
	panel.name = "Paper"
	panel.custom_minimum_size = Vector2(width, 0)
	panel.theme = theme("paper")
	panel.add_theme_stylebox_override("panel", piece("sheet", 26, 20))
	tall.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", GAP)
	box.set_meta("sheet", root)
	if not is_wide(parent):
		panel.add_child(box)
		return box
	var room := parent.get_viewport().get_visible_rect().size
	panel.custom_minimum_size.x = minf(width * 1.82, room.x - 2.0 * edge(parent))
	box.add_theme_constant_override("separation", 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.name = "SheetScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	scroll.add_child(box)
	var foot := HBoxContainer.new()
	foot.name = "SheetFoot"
	foot.add_theme_constant_override("separation", 20)
	foot.visible = false
	tall.add_child(foot)
	box.set_meta("foot", foot)
	foot.minimum_size_changed.connect(func(): _fit_sheet.call_deferred(box.get_instance_id(), room.y - 64.0))
	var id := box.get_instance_id()                                  # by id: a sheet can be closed before these run
	box.minimum_size_changed.connect(func(): _fit_sheet.call_deferred(id, room.y - 64.0))
	_fill_sheet.call_deferred(id, room.y - 64.0)
	return box


## Buttons that stay in sight under a sheet that scrolls. Upright, a sheet doesn't scroll: they go at the end of the list.
static func foot(box: Container, buttons: Array) -> void:
	var into: Container = box
	if box.has_meta("foot"):
		into = box.get_meta("foot")
		into.visible = true
	for b: Button in buttons:
		into.add_child(b)
		if into != box and buttons.size() == 1:                     # one alone keeps a button's width
			into.alignment = BoxContainer.ALIGNMENT_CENTER
			b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, 400.0)
		elif into != box:
			if b.theme_type_variation == "":
				b.theme_type_variation = "Tag"                         # it points at the lit one beside it
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


static func _fill_sheet(id: int, most: float) -> void:
	if is_instance_id_valid(id):
		two_up(instance_from_id(id))
		_fit_sheet(id, most)


## As tall as what it holds, up to the screen; after that it scrolls.
static func _fit_sheet(id: int, most: float) -> void:
	if not is_instance_id_valid(id):
		return
	var box := instance_from_id(id) as VBoxContainer
	var scroll := box.get_parent() as ScrollContainer
	if scroll == null:
		return
	var under: Control = box.get_meta("foot")
	if under.visible:
		most -= under.get_combined_minimum_size().y + 12.0
	scroll.custom_minimum_size.y = minf(box.get_combined_minimum_size().y, most)
	if scroll.is_inside_tree() and not scroll.get_tree().process_frame.is_connected(scroll.queue_sort):
		scroll.get_tree().process_frame.connect(scroll.queue_sort, CONNECT_ONE_SHOT)      # the words settle a frame late


## Pair up what a sheet lists: buttons, text boxes, and a slider with its name, two to a row. An odd one keeps the full width.
static func two_up(box: Container) -> void:
	var runs: Array = [[]]
	var kids := box.get_children()
	var i := 0
	while i < kids.size():
		var c := kids[i] as Control
		if c is Label and i + 1 < kids.size() and kids[i + 1] is HSlider:
			runs[-1].append([c, kids[i + 1]])
			i += 1
		elif c is Button or c is LineEdit:
			runs[-1].append([c])
		else:
			runs.append([])
		i += 1
	for run: Array in runs:
		for k in range(0, run.size() - 1, 2):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			box.add_child(row)
			box.move_child(row, (run[k][0] as Node).get_index())
			for cell: Array in [run[k], run[k + 1]]:
				var into: Container = row
				if cell.size() > 1:
					into = VBoxContainer.new()
					row.add_child(into)
				for c: Control in cell:
					c.reparent(into, false)
					c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					if c is Button and not c is OptionButton:
						c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				into.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if into != row:
					into.size_flags_stretch_ratio = 1.0


## Shrink a button's words until they fit a box (never a word split, never cut).
static func fit_button(b: Button, base: int, w: float, h: float, pad := 34.0) -> void:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f: Font = head()                                            # the buttons' font and their 16-unit margins, by name: before a
	var px := font_size(base)                                       # button is in the scene its theme is Godot's own, and SHEET split
	w -= pad
	while px > 12:
		var ok := f.get_multiline_string_size(b.text, HORIZONTAL_ALIGNMENT_CENTER, w, px).y <= h - 14.0
		for word in b.text.replace("\n", " ").split(" ", false):
			ok = ok and f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= w
		if ok:
			break
		px -= 1
	b.add_theme_font_size_override("font_size", px)


static func close_sheet(box: Node) -> void:
	if is_instance_valid(box) and box.has_meta("sheet"):
		box.get_meta("sheet").queue_free()


## Short haptic tick, respecting the Vibration setting.
static func buzz(ms: int = 30) -> void:
	var s := _s()
	if s != null and s.get_value("vibration"):
		Input.vibrate_handheld(ms)
