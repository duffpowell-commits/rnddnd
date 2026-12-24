extends RefCounted
## A plain, honest player: looks at ONE seat's view (never the host's state) and picks the next
## action the way a person would. Used by the autoplay bot, the rule tests and stand-in guests, so
## "a whole session can be finished from a phone's view" is checked on every build.

const Rules = preload("res://scripts/rnd_rules.gd")


## The next action for the seat that owns `view`, or {} when there is nothing to do right now.
static func next_action(view: Dictionary, hand := "blade") -> Dictionary:
	var me := str(view.get("you", ""))
	if me == "" or not view.get("actors", {}).has(me):
		return {}
	var a: Dictionary = view.actors[me]
	if view.phase == "opening":
		return {"t": "hand", "item": hand} if str(a.hand) == "" else {}
	if not view.phase in ["explore", "fight"] or str(view.active) != me:
		return {}
	var ctx := Rules.context_action(view)
	if ctx == "listen":
		return {"t": "listen"}
	if ctx.begins_with("attack:"):
		return {"t": "attack", "target": ctx.trim_prefix("attack:")}
	if ctx.begins_with("spark:"):
		return {"t": "attack", "target": ctx.trim_prefix("spark:")}
	if ctx == "song":                                              # the bard, in a fight, out of reach of a blow
		return {"t": "song"}
	if ctx == "use" and int(a.hp) * 2 <= int(a.hpm):
		return {"t": "use"}
	# Walk toward the nearest skeleton in view; with none in view, toward the stairs.
	var goal := Vector2i(-1, -1)
	var best := 9999
	for id in view.actors:
		var m: Dictionary = view.actors[id]
		if m.kind == "mob" and bool(m.alive):
			var d := absi(int(m.x) - int(a.x)) + absi(int(m.y) - int(a.y))
			if d < best:
				best = d
				goal = Vector2i(int(m.x), int(m.y))
	var to_stairs := goal.x < 0
	if to_stairs:
		goal = Rules.find_tiles("x")[0]
		if Vector2i(int(a.x), int(a.y)) == goal:
			return {"t": "leave"}
	var r := Rules.view_reach(view)
	var here := Vector2i(int(a.x), int(a.y))
	var pick := here
	var pick_d := _walk_dist(view, here, goal)
	for c in r:
		var d := _walk_dist(view, c, goal)
		if d < pick_d or (d == pick_d and c != here and pick != here and int(r[c]) < int(r[pick])):
			pick_d = d
			pick = c
	if pick != here:
		return {"t": "move", "to": [pick.x, pick.y]}
	return {"t": "end"}


## Steps between two cells through open floor (doors count as open: the bot just wants a heading).
static func _walk_dist(view: Dictionary, from: Vector2i, to: Vector2i) -> int:
	if from == to:
		return 0
	var seen := {from: 0}
	var q: Array[Vector2i] = [from]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in Rules.DIRS:
			var n := c + d
			if seen.has(n):
				continue
			if n == to:
				return int(seen[c]) + 1
			var t := Rules.tile(n.x, n.y)
			if t == "#" or t == "P" or t == "c" or t == "b" or (t == "D" and not bool(view.door)):
				continue
			seen[n] = int(seen[c]) + 1
			q.append(n)
	return 9999
