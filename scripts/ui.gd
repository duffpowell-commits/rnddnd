extends RefCounted
## One place for the look and the touch rules. Every screen builds its UI with these helpers,
## so text size, high contrast and colorblind colours apply everywhere.
##
## Touch rule: the base canvas is 540 wide. On a typical 1080-wide, ~420 dpi phone one base unit
## is ~0.77 dp, so 48 dp is ~62 units. MIN_TOUCH = 72 leaves room for fat fingers; GAP keeps
## buttons from touching.

const MIN_TOUCH := 72
const GAP := 18

## The look (Dec 21 2026, "Lethemoor style"): soot-dark panels, thin brass trim, torch-gold accent.
## Cinzel for headings, buttons and dice; IM Fell English for anything the DM says or you read.
## Built in code so the web build ships no .tres. Fonts and licences: assets/fonts/SOURCES.md.
const BG := Color("0b0a0d")
const PANEL := Color("15121a")
const INK := Color("ecdfc6")
const DIM := Color("a59b88")
const ACCENT := Color("e9b44c")
const BRASS := Color("8a6d3b")
const BRASS_DIM := Color("4d3f29")

## Key gameplay colours. Normal set, then Okabe-Ito (safe for every common colour blindness).
const KEYS := {
	"good": [Color("5fcf6a"), Color("009e73")],
	"bad": [Color("f0554d"), Color("d55e00")],
	"info": [Color("6aa6ff"), Color("56b4e9")],
	"warn": [Color("f2c94c"), Color("f0e442")],
}

static var _head: Font
static var _body: Font
static var _italic: Font


## Cinzel, a little heavy: headings, buttons, numbers.
static func head() -> Font:
	if _head == null:
		var v := FontVariation.new()
		v.base_font = load("res://assets/fonts/rnddnd_font_cinzel_v1.ttf")
		v.variation_opentype = {"wght": 650}
		_head = v
	return _head


## IM Fell English: the reading face.
static func body() -> Font:
	if _body == null:
		_body = load("res://assets/fonts/rnddnd_font_imfell_v1.ttf")
	return _body


static func italic() -> Font:
	if _italic == null:
		_italic = load("res://assets/fonts/rnddnd_font_imfell_italic_v1.ttf")
	return _italic


static func _s() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")


static func key(name: String) -> Color:
	var s := _s()
	var cb: bool = s != null and s.get_value("colorblind")
	return KEYS[name][1 if cb else 0]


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


## A flat box with a thin trim: every panel, card and button is one of these.
static func box(bg: Color, border: Color, width := 2, radius := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = body()
	t.default_font_size = font_size(22)
	var hc := contrast()
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := box({"normal": Color("1b1722"), "hover": Color("231d2b"), "pressed": Color("3d2c12"),
			"focus": Color("1b1722"), "disabled": Color("121016")}[state],
			ACCENT if state == "pressed" else (BRASS_DIM if state == "disabled" else BRASS))
		if hc:
			sb.bg_color = Color.BLACK if state != "pressed" else Color("333333")
			sb.border_color = Color.WHITE
			sb.set_border_width_all(3)
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 0 if hc else 4
		sb.shadow_offset = Vector2(0, 2)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		t.set_stylebox(state, "Button", sb)
	t.set_font("font", "Button", head())
	t.set_color("font_color", "Button", ink())
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_hover_color", "Button", ink())
	t.set_color("font_disabled_color", "Button", Color("6f6858") if not hc else Color("999999"))
	t.set_color("font_color", "Label", ink())
	t.set_font("font", "LineEdit", body())
	t.set_stylebox("normal", "LineEdit", _pad(box(Color("0d0b11"), BRASS_DIM if not hc else Color.WHITE), 14, 10))
	t.set_stylebox("focus", "LineEdit", _pad(box(Color("0d0b11"), ACCENT if not hc else Color.WHITE), 14, 10))
	t.set_color("font_color", "LineEdit", ink())
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_font("font", "OptionButton", head())
	var p := box(panel_color(), Color.WHITE if hc else BRASS, 3 if hc else 2, 12)
	p.bg_color.a = 1.0 if hc else 0.97
	p.shadow_color = Color(0, 0, 0, 0.6)
	p.shadow_size = 0 if hc else 12
	t.set_stylebox("panel", "PanelContainer", _pad(p, 22, 20))
	# Sliders: a fat grabber so a thumb can hold it.
	var grab := GradientTexture2D.new()
	grab.width = 44
	grab.height = 44
	grab.fill = GradientTexture2D.FILL_RADIAL
	grab.fill_from = Vector2(0.5, 0.5)
	grab.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, ACCENT)
	g.set_offset(1, 0.98)
	g.set_color(1, Color(ACCENT, 0))
	grab.gradient = g
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	var track := StyleBoxFlat.new()
	track.bg_color = BRASS_DIM
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	track.set_corner_radius_all(6)
	t.set_stylebox("slider", "HSlider", track)
	return t


static func _pad(sb: StyleBoxFlat, x: int, y: int) -> StyleBoxFlat:
	sb.content_margin_left = x
	sb.content_margin_right = x
	sb.content_margin_top = y
	sb.content_margin_bottom = y
	return sb


## The one button a screen wants you to press: lit gold.
static func lit(b: Button) -> Button:
	if contrast():
		return b
	for state in ["normal", "hover"]:
		var sb := (b.get_theme_stylebox(state) if b.has_theme_stylebox_override(state) else theme().get_stylebox(state, "Button")).duplicate() as StyleBoxFlat
		sb.bg_color = Color("3a2a10")
		sb.border_color = ACCENT
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", ACCENT)
	b.add_theme_color_override("font_hover_color", ACCENT)
	return b


static func button(text: String, on_press: Callable = Callable(), h: int = MIN_TOUCH) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", font_size(22))
	b.clip_text = false
	if on_press.is_valid():
		b.pressed.connect(func():
			var a: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Audio")
			if a != null:
				a.sfx("click")
			on_press.call())
	return b


static func label(text: String, size: int = 22, color: Color = Color(0, 0, 0, 0)) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# A gold label is a heading: Cinzel. Everything else is for reading: Fell, a touch larger
	# because it runs small for its point size.
	var heading := color.a > 0 and color.is_equal_approx(ACCENT)
	l.add_theme_font_override("font", head() if heading else body())
	l.add_theme_font_size_override("font_size", font_size(size) if heading else font_size(size) + 2)
	l.add_theme_color_override("font_color", color if color.a > 0 else ink())
	return l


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
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", GAP)
	box.set_meta("sheet", root)
	if not is_wide(parent):
		panel.add_child(box)
		return box
	var room := parent.get_viewport().get_visible_rect().size
	panel.custom_minimum_size.x = minf(width * 1.75, room.x - 2.0 * edge(parent))
	box.add_theme_constant_override("separation", 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.name = "SheetScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var tall := VBoxContainer.new()
	tall.add_theme_constant_override("separation", 12)
	panel.add_child(tall)
	tall.add_child(scroll)
	scroll.add_child(box)
	var foot := HBoxContainer.new()                                  # see foot() below
	foot.name = "SheetFoot"
	foot.add_theme_constant_override("separation", 12)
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
		if into != box:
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
static func fit_button(b: Button, base: int, w: float, h: float) -> void:
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f: Font = head()                                            # the buttons' font and their 16-unit margins, by name: before a
	var px := font_size(base)                                       # button is in the scene its theme is Godot's own, and SHEET split
	w -= 34.0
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
