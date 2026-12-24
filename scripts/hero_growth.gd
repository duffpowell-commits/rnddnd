extends RefCounted
## What a hero has learned, on screen: the end-of-night card (`night`) and the rows on the YOU sheet (`rows`).
## Marks stand on a line, one line for each rank. Three states, none told by colour alone: a mark still to earn is only a dot,
## an old mark is a short bar, tonight's mark is a tall one and has "+2" written beside it.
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
	## Where mark i goes in a row this big, for what it is: "todo", "old" or "new".
	static func cell(i: int, what: String, big: Vector2) -> Rect2:
		var gap := 3.0
		var wide := 13.0
		var w := (big.x - gap * 12.0 - wide * 2.0) / float(Growth.TOP)
		var x := i * (w + gap)
		for at in Growth.RANK_AT:
			x += wide - gap if at > 0 and i >= at and at < Growth.TOP else 0.0
		var floor_y := big.y - 4.0
		var dot := minf(4.0, w)
		if what == "todo":
			return Rect2(x + (w - dot) * 0.5, floor_y - 4.0 - dot, dot, dot)
		var tall := floor_y - 2.0 if what == "new" else (floor_y - 2.0) * 0.62
		return Rect2(x, floor_y - 2.0 - tall, w, tall)
	func what(i: int) -> String:
		return "old" if i < before else ("new" if i < int(shown + 0.001) else "todo")
	func _draw() -> void:
		for i in Growth.TOP:
			var k := what(i)
			draw_rect(cell(i, k, size), UI.DIM if k == "todo" else UI.ink() if k == "old" or UI.contrast() else UI.ACCENT)
		for at in Growth.RANK_AT.size():                              # the line under each rank's marks
			var from := 0 if at == 0 else int(Growth.RANK_AT[at - 1])
			var a := cell(from, "new", size)
			var b := cell(int(Growth.RANK_AT[at]) - 1, "new", size)
			draw_rect(Rect2(a.position.x, size.y - 3.0, b.end.x - a.position.x, 1.5), UI.DIM)


## The four skills: name and rank, the marks, tonight's gain. `rec` before tonight, `now` with tonight's marks.
static func rows(rec: Dictionary, now: Dictionary, carried: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = "Skills"
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s in Growth.SKILLS:
		var b := int(rec.get(s, 0))
		var a := int(now.get(s, 0))
		var row := HBoxContainer.new()
		row.name = "Skill_" + s
		row.add_theme_constant_override("separation", 10)
		var head := UI.label("%s%s" % [str(Growth.SKILL_NAMES[s]).to_upper(), "" if Growth.rank(a) == 0 else " %d" % Growth.rank(a)], 18)
		if s == carried:                                             # what you carry tonight: gold, and underlined
			if not UI.contrast():
				head.add_theme_color_override("font_color", UI.ACCENT)
			var under := UI.box(Color.TRANSPARENT, UI.ink() if UI.contrast() else UI.ACCENT, 0, 0)
			under.border_width_bottom = 2
			under.set_content_margin_all(0)
			head.add_theme_stylebox_override("normal", under)
		head.name = "Name"
		head.autowrap_mode = TextServer.AUTOWRAP_OFF
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		head.custom_minimum_size.x = 196.0 * UI.font_size(18) / 18.0
		row.add_child(head)
		row.add_child(Marks.new(b, a))
		var plus := UI.label("+%d" % (a - b) if a > b else "", 18, UI.ACCENT)
		plus.name = "Plus"
		plus.autowrap_mode = TextServer.AUTOWRAP_OFF
		plus.custom_minimum_size.x = 34.0 * UI.font_size(18) / 18.0
		row.add_child(plus)
		col.add_child(row)
	return col


## Everything the night changed, in words. The first ones matter most.
static func news(night: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var cls := str(night.cls)
	var to := int(night.look_to)
	if to > int(night.look_from):
		out.append("%s %s: %s" % ["NEW MOVE," if to == 2 else "BETTER", Growth.MOVES[cls][0], Growth.MOVES[cls][to - 1]])
	for u in night.up:
		out.append("%s RANK %d: %s." % [str(Growth.SKILL_NAMES[u[0]]).to_upper(), int(u[1]), Growth.PERKS[u[0]][int(u[1]) - 1]])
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
		out.append("One mark is from the DM, for a great idea.")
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
	var pic := TextureRect.new()
	pic.texture = load(Town.portrait(str(night.cls), int(night.look_to)))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(118, 118) if wide else Vector2(92, 110)
	who.add_child(pic)
	var look := UI.label(Growth.LOOKS[int(night.look_to) - 1], 16, UI.ACCENT)
	look.name = "Look"
	look.autowrap_mode = TextServer.AUTOWRAP_OFF
	who.add_child(look)
	top.add_child(who)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	top.add_child(right)
	var title := UI.label("WHAT YOU LEARNED TONIGHT", 18, UI.DIM)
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
