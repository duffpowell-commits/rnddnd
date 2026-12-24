extends RefCounted
## What a hero has learned, on screen: the end-of-night card (`night`) and the rows on the YOU sheet (`rows`).
## Marks are cells in a row, with a wider gap where a rank begins. Three states, none told by colour alone:
## an empty cell is a frame, an old mark is a small block, tonight's mark fills its cell and has "+2" written beside it.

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
	func _draw() -> void:
		var gap := 3.0
		var wide := 11.0
		var w := (size.x - gap * 12.0 - wide * 2.0) / float(Growth.TOP)
		var x := 0.0
		for i in Growth.TOP:
			if i > 0:
				x += wide if i in Growth.RANK_AT else gap
			var r := Rect2(x, 0, w, size.y)
			if i < before:
				draw_rect(r.grow_individual(-w * 0.16, -size.y * 0.2, -w * 0.16, -size.y * 0.2), UI.ink())
				draw_rect(r, UI.DIM, false, 1.0)
			elif i < int(shown + 0.001):
				draw_rect(r, UI.ink() if UI.contrast() else UI.ACCENT)
			else:
				draw_rect(r, Color(UI.DIM, 0.75), false, 1.5)
			x += w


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
