extends RefCounted
## What a hero has learned, on screen: the end-of-night card (`night`), the rows on it and on the character sheet (`rows`), and
## the character sheet itself (`sheet`).
## Fifteen marks in three groups, one group for each rank. Three states, none told by colour alone: a mark still to earn is an
## empty ring, an old one is filled in, tonight's is filled, bigger, and has "+2" written beside it.
## (Empty marks used to be tall thin frames. Vig, Dec 24 2026, took them for letters the font didn't have.)

const UI = preload("res://scripts/ui.gd")
const Town = preload("res://scripts/rnd_town.gd")
const Growth = preload("res://scripts/rnd_growth.gd")


class Marks:
	extends Control
	var before := 0
	var after := 0
	var shown := 0.0                                                  # counts up from before to after
	func _init(b: int, a: int) -> void:
		before = b
		after = a
		shown = float(b)
		custom_minimum_size = Vector2(150, 22)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _process(dt: float) -> void:
		if shown < after:
			shown = minf(float(after), shown + dt * 5.0)
			queue_redraw()
	## Where mark i goes in a row this big, for what it is: "todo", "old" or "new". The box its circle fills.
	static func cell(i: int, what: String, big: Vector2) -> Rect2:
		var wide := 0.8                                                # a group's gap, in steps
		var step := minf(big.x / (float(Growth.TOP) + wide * 2.0), big.y * 1.15)
		var x := (i + 0.5) * step
		for at in Growth.RANK_AT:
			x += wide * step if i >= at and at < Growth.TOP else 0.0
		var r := minf(step * 0.46, big.y * 0.5) * (1.0 if what == "new" else 0.72)
		return Rect2(x - r, big.y * 0.5 - r, r * 2.0, r * 2.0)
	func what(i: int) -> String:
		return "old" if i < before else ("new" if i < int(shown + 0.001) else "todo")
	func _draw() -> void:
		var ink := get_theme_color("font_color", "Label")
		var bright := get_theme_color("font_color", "Heading")
		for i in Growth.TOP:
			var k := what(i)
			var at := cell(i, k, size)
			var r := at.size.x * 0.5
			if k == "todo":
				draw_arc(at.get_center(), r - 0.8, 0.0, TAU, 24, Color(ink, 0.62), 1.6, true)
			else:
				draw_circle(at.get_center(), r, ink if k == "old" else bright, true, -1.0, true)


## The four skills: name and rank, the marks, tonight's gain. `rec` before tonight, `now` with tonight's marks.
## `tall` puts the marks under the name, with the one you carry on a lit patch (the character sheet); otherwise a line each.
static func rows(rec: Dictionary, now: Dictionary, carried: String, tall := false) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = "Skills"
	col.add_theme_constant_override("separation", 6 if not tall else 9)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in Growth.SKILLS:
		var b := int(rec.get(s, 0))
		var a := int(now.get(s, 0))
		var held: bool = s == carried
		var box := PanelContainer.new()
		box.name = "Skill_" + s
		box.add_theme_stylebox_override("panel", UI.piece("row", 20, 9) if held else UI._pad(StyleBoxEmpty.new(), 20 if tall else 14, 5 if tall else 3))
		if held:
			box.theme = UI.theme("lit")
		col.add_child(box)
		var row: BoxContainer = VBoxContainer.new() if tall else HBoxContainer.new()
		row.name = "Row"
		row.add_theme_constant_override("separation", 2 if tall else 10)
		box.add_child(row)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		row.add_child(line)
		var head := UI.label("%s%s" % [Growth.SKILL_NAMES[s], "" if Growth.rank(a) == 0 else " %d" % Growth.rank(a)], 26 if tall else 18)
		head.name = "Name"
		head.add_theme_font_override("font", UI.head())
		var plus := UI.label("+%d" % (a - b) if a > b else "", 22 if tall else 18, UI.ACCENT)
		plus.name = "Plus"
		for l: Label in [head, plus]:
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			line.add_child(l)
		var marks := Marks.new(b, a)
		if tall:
			if held:
				var say := UI.label("in your hand", 20)
				say.add_theme_font_override("font", UI.italic())
				say.autowrap_mode = TextServer.AUTOWRAP_OFF
				line.add_child(say)
				line.move_child(say, 1)
			marks.custom_minimum_size.y = 18.0
		else:
			head.custom_minimum_size.x = 150.0 * UI.font_size(18) / 18.0
			plus.custom_minimum_size.x = 30.0 * UI.font_size(18) / 18.0
			plus.reparent(row, false)
		row.add_child(marks)
		if not tall:
			row.move_child(marks, 1)
	return col


## A hero in a leaded window.
static func window(cls: String, look: int, high := 190.0) -> Control:
	var frame := Control.new()
	frame.name = "Window"
	frame.custom_minimum_size = Vector2(high * 272.0 / 382.0, high)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var pic := TextureRect.new()
	pic.texture = load(Town.portrait(cls, look))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	if not UI.contrast():
		var m := ShaderMaterial.new()
		m.shader = _arch()
		m.set_shader_parameter("shape", load("res://assets/ui/rnddnd_ui_window_cut_v1.webp"))
		pic.material = m
	frame.add_child(pic)
	if not UI.contrast():
		var iron := TextureRect.new()
		iron.texture = load("res://assets/ui/rnddnd_ui_window_v1.webp")
		iron.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		iron.set_anchors_preset(Control.PRESET_FULL_RECT)
		var pad := 26.0 * high / 382.0                                 # the shade round the frame
		iron.offset_left = -pad
		iron.offset_top = -pad
		iron.offset_right = pad
		iron.offset_bottom = pad
		frame.add_child(iron)
	for c: Control in frame.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


static var _cut: Shader
static func _arch() -> Shader:
	if _cut == null:
		_cut = Shader.new()
		_cut.code = "shader_type canvas_item;\nuniform sampler2D shape : filter_linear, repeat_disable;\nvarying vec2 at;\nuniform vec2 box = vec2(1.0);\nvoid vertex() { at = VERTEX / box; }\nvoid fragment() { COLOR.a *= texture(shape, at).a; }"
	return _cut


## The character sheet: who you are and your secret on the left, what you are learning on the right.
static func sheet(box: Container, a: Dictionary, rec: Dictionary, now: Dictionary, wide: bool) -> void:
	var look := int(a.get("g", {}).get("look", 1))
	var cls := str(a.cls)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	if wide:
		var sides := HBoxContainer.new()
		sides.name = "Sides"
		sides.add_theme_constant_override("separation", 26)
		for side: VBoxContainer in [left, right]:
			side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sides.add_child(side)
		right.size_flags_stretch_ratio = 1.12
		box.add_child(sides)
	else:
		box.add_child(left)
		box.add_child(right)
	left.add_theme_constant_override("separation", 14 if UI.font_size(100) < 130 else 8)
	right.add_theme_constant_override("separation", 8)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	left.add_child(top)
	var win := window(cls, look, 190.0 if UI.font_size(100) < 130 else 160.0)
	(win.get_child(0) as Control).resized.connect(func():
		var m := (win.get_child(0) as Control).material as ShaderMaterial
		if m != null:
			m.set_shader_parameter("box", (win.get_child(0) as Control).size))
	top.add_child(win)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.add_theme_constant_override("separation", 0)
	top.add_child(facts)
	var called := UI.label(str(a.name), 52, UI.ACCENT)
	called.name = "HeroName"
	called.add_theme_font_override("font", UI.fancy())
	called.autowrap_mode = TextServer.AUTOWRAP_OFF
	called.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	called.clip_text = true
	called.resized.connect(func(): _shrink(called, UI.font_size(55)))
	facts.add_child(called)
	if str(a.name).to_lower() != cls:
		facts.add_child(_fact(cls.capitalize(), ""))
	facts.add_child(_fact("Health", "%d of %d" % [int(a.hp), int(a.hpm)]))
	facts.add_child(_fact("Armour", str(int(a.get("ac", 0)))))
	facts.add_child(_fact("To hit", "+%d" % int(a.get("hit", 0))))
	var bag: Array = a.get("inv", [])
	facts.add_child(_fact("Bag", ", ".join(PackedStringArray(bag)) if not bag.is_empty() else "empty"))
	UI.secret(left, "For your eyes only", str(a.get("secret", "")), 21 if UI.font_size(100) < 130 else 17)
	if not rec.is_empty():
		right.add_child(rows(rec, now, str(a.get("hand", "")), true))
		var move: String = Growth.move_words(cls, look)
		if move != "":
			right.add_child(UI.label("%s: %s" % [Growth.MOVES[cls][0], move], 18, UI.ACCENT))


static func _fact(what: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := UI.label(what, 21)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.custom_minimum_size.x = 72.0 * UI.font_size(21) / 21.0
	row.add_child(l)
	if value != "":
		var v := UI.label(value, 22)
		v.add_theme_font_override("font", UI.head())
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.clip_text = true
		v.resized.connect(func(): _shrink(v, UI.font_size(25)))
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
	return row


## A name as big as its line allows, never cut.
static func _shrink(l: Label, most: int) -> void:
	var px := most
	while px > 16 and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > l.size.x:
		px -= 1
	if l.get_theme_font_size("font_size") != px:
		l.add_theme_font_size_override("font_size", px)


## Everything the night changed, in words. The first ones matter most.
static func news(night: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var cls := str(night.cls)
	var to := int(night.look_to)
	if to > int(night.look_from):
		out.append("%s %s: %s" % ["New move," if to == 2 else "Better", Growth.MOVES[cls][0], Growth.MOVES[cls][to - 1]])
	for u in night.up:
		out.append("%s rank %d: %s." % [str(Growth.SKILL_NAMES[u[0]]), int(u[1]), Growth.PERKS[u[0]][int(u[1]) - 1]])
	return out


static func notes(night: Dictionary) -> String:
	var out: PackedStringArray = []
	if night.got.is_empty():
		out.append("Nothing new tonight. A hero gets better at what they use.")
	if bool(night.get("halved", false)):
		out.append("Everyone fell, so you keep half of tonight.")
	if bool(night.get("doubled", false)):
		out.append("You learn twice as fast until you catch up with the others.")
	if bool(night.get("dm_mark", false)):
		out.append("One mark is from the GM, for a great idea.")
	var c := str(night.get("carried", ""))
	if out.is_empty() and night.up.is_empty() and Growth.SKILL_NAMES.has(c):
		var next := Growth.next_words(int(night.after[c]))
		if next != "":
			out.append("%s: %s." % [Growth.SKILL_NAMES[c], next])
	return " ".join(out)


## The end-of-night card: the hero, what they learned, and what it brought.
static func night_card(night: Dictionary, wide: bool) -> Control:
	var card := VBoxContainer.new()
	card.name = "Night"
	card.add_theme_constant_override("separation", 10)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	card.add_child(top)
	var who := VBoxContainer.new()
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var win := window(str(night.cls), int(night.look_to), 150.0 if wide else 130.0)
	(win.get_child(0) as Control).resized.connect(func():
		var m := (win.get_child(0) as Control).material as ShaderMaterial
		if m != null:
			m.set_shader_parameter("box", (win.get_child(0) as Control).size))
	who.add_child(win)
	var look := UI.label(Growth.LOOKS[int(night.look_to) - 1], 16, UI.ACCENT)
	look.name = "Look"
	look.autowrap_mode = TextServer.AUTOWRAP_OFF
	who.add_child(look)
	top.add_child(who)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	top.add_child(right)
	var title := UI.label("What you learned tonight", 18, UI.DIM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(title)
	right.add_child(rows(night.before, night.after, str(night.get("carried", ""))))
	for line in news(night):
		var l := UI.label(line, 20, UI.key("good"))
		l.name = "News"
		card.add_child(l)
	var words := notes(night)
	if words != "":
		var n := UI.label(words, 17, UI.DIM)
		n.name = "Notes"
		card.add_child(n)
	return card


## One line for the lobby: what this hero is, and how far this player's one has grown.
static func lobby_line(info: Dictionary, g: Dictionary) -> String:
	var cls := str(info.get("cls", ""))
	var have: PackedStringArray = []
	for s in Growth.SKILLS:
		if int(g.get(s, 0)) > 0:
			have.append("%s %d" % [Growth.SKILL_NAMES[s], int(g[s])])
	var look := int(g.get("look", 1))
	var move := str(Growth.MOVES.get(cls, ["?"])[0])
	if look >= 2:
		return "%s %s: %s. %s" % [info.get("line", ""), Growth.LOOKS[look - 1], ", ".join(have), "%s." % move]
	return "%s %sGrows into %s." % [info.get("line", ""), (", ".join(have) + ". ") if not have.is_empty() else "", move]
