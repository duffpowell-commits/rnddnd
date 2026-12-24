extends RefCounted
## rnddnd rules engine: one room, turns, movement, sight, one fight. Pure functions over a single
## Dictionary (`state`) so the host phone is the only referee: phones send actions, the host calls
## `apply`, and each seat gets only what `view_for` allows it to know.
##
## Locks this file carries (Duff, Dec 20 2026 interviews, Nexus board 2):
##   - dice, rules and state live here; a DM personality only changes narration text (rnd_narrator.gd)
##   - TV = public truth, player phone = private truth, DM phone = all truth
##   - every action has an id and is applied at most once (no duplicate move, no reroll on resend)
## Narration is never written here: rules push "beats" and the table turns them into lines.

const CELL := 4.0
const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]   # N E S W
const MAX_PLAYERS := 4
const LOG_KEEP := 60
const TONES := ["family", "spooky", "grim"]             # how dark the robot DM may go (lobby pick)

## The Cellar Door: slice 1's single room. # rock, . floor, P pillar (blocks walking and sight),
## 1-4 hero starts, D door (shut until opened), c chest, b barrels, m/w skeletons, x the way out.
## The west hall cannot see the east chamber (wall at x=7), and the closet breaks line of sight
## again, so two heroes can be in two places with two different views (Blitzo #3 clarifier).
const ROOM: Array[String] = [
	"##############",
	"#......#c...b#",
	"#1.P...D.....#",
	"#2.....#######",
	"#3.P...#..m.x#",
	"#4.....#...w.#",
	"#............#",
	"##############",
]

## The five heroes (Duff, Dec 21 2026: "Add a fifth": the bard). Each phone picks one in the lobby;
## a phone that never picks keeps the first free one, in this order. Four seats, five heroes, no two
## alike. Knight, mage, rogue and barbarian play the same in this slice (the look is the choice); the
## bard has one job of his own: a song that steadies the others' next blow, paid for with a lighter die.
const HEROES := [
	{"cls": "knight", "name": "Knight", "line": "Plate and a sword. Plays like the rogue, mage and barbarian."},
	{"cls": "mage", "name": "Mage", "line": "Robe and staff. Plays like the knight, rogue and barbarian."},
	{"cls": "rogue", "name": "Rogue", "line": "Hood and knives. Plays like the knight, mage and barbarian."},
	{"cls": "barbarian", "name": "Barbarian", "line": "Fur and an axe. Plays like the knight, mage and rogue."},
	{"cls": "bard", "name": "Bard", "line": "Lute and a light blade. SING: the others get +2 on their next attack."}]
const HANDS: Array[String] = ["torch", "blade", "lockpick", "empty"]
const HAND_NAMES := {"torch": "Torch", "blade": "Blade", "lockpick": "Lockpick", "empty": "Empty hands"}
## One private line per phone before turn 1. Flavour only in slice 1: no rule reads them yet.
const SECRETS: Array[String] = [
	"You have been in this cellar before. You did not leave by the stairs.",
	"The skeleton in the red scarf owes you money.",
	"You promised someone you would bring back what is in the chest.",
	"You are fairly sure one of the others is lying about why they came.",
	"You can't read the map. You have been nodding along.",
	"Something down here knows your name. You'd like to keep it that way.",
]

## Every gameplay number. The host copies these into state.cfg when a table opens, so the TUNE
## sliders (scripts/rnd_tune.gd) change a live game without touching the rules.
const DEFAULT_CFG := {
	"move_tiles": 4, "sight": 9,
	"pc_hp": 12, "pc_ac": 13, "pc_hit": 4, "pc_dmg_sides": 8, "pc_dmg_bonus": 2,
	"minion_hp": 7, "minion_ac": 11, "minion_hit": 3, "minion_dmg_sides": 6,
	"warrior_hp": 12, "warrior_ac": 13, "warrior_hit": 4, "warrior_dmg_sides": 8,
	"blade_hit_bonus": 1, "torch_sight_bonus": 3, "empty_move_bonus": 1,
	"chest_dc": 12, "draught_heal": 6, "listen_dc": 10,
	"song_hit_bonus": 2, "bard_dmg_sides": 6,
}


# ---------------------------------------------------------------- room

static func room_size() -> Vector2i:
	return Vector2i(ROOM[0].length(), ROOM.size())


static func tile(x: int, y: int) -> String:
	if y < 0 or y >= ROOM.size() or x < 0 or x >= ROOM[y].length():
		return "#"
	return ROOM[y][x]


static func is_floor(x: int, y: int) -> bool:
	return tile(x, y) != "#"


static func find_tiles(ch: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in ROOM.size():
		for x in ROOM[y].length():
			if ROOM[y][x] == ch:
				out.append(Vector2i(x, y))
	return out


static func cell_center(x: int, y: int) -> Vector3:
	return Vector3((x + 0.5) * CELL, 0.0, (y + 0.5) * CELL)


## Does this cell stop sight? Rock, pillars and the shut door do.
static func blocks_sight(state: Dictionary, x: int, y: int) -> bool:
	var t := tile(x, y)
	return t == "#" or t == "P" or (t == "D" and not bool(state.flags.door))


## Can a body stand here? (Ignores who is standing there: see `occupant`.)
static func walkable(state: Dictionary, x: int, y: int) -> bool:
	var t := tile(x, y)
	if t == "#" or t == "P" or t == "c" or t == "b":
		return false
	return t != "D" or bool(state.flags.door)


static func occupant(state: Dictionary, x: int, y: int) -> String:
	for id in state.actors:
		var a: Dictionary = state.actors[id]
		if bool(a.alive) and int(a.x) == x and int(a.y) == y:
			return id
	return ""


## Straight line of sight between two cell centres (Bresenham; the end cells never block).
static func los(state: Dictionary, ax: int, ay: int, bx: int, by: int) -> bool:
	var dx := absi(bx - ax)
	var dy := -absi(by - ay)
	var sx := 1 if ax < bx else -1
	var sy := 1 if ay < by else -1
	var err := dx + dy
	var x := ax
	var y := ay
	while true:
		if x == bx and y == by:
			return true
		if not (x == ax and y == ay) and blocks_sight(state, x, y):
			return false
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
	return false


static func sight_of(state: Dictionary, a: Dictionary) -> int:
	var s: int = int(state.cfg.sight)
	if str(a.get("hand", "")) == "torch":
		s += int(state.cfg.torch_sight_bonus)
	return s


static func can_see(state: Dictionary, a: Dictionary, x: int, y: int) -> bool:
	var d := maxi(absi(int(a.x) - x), absi(int(a.y) - y))
	return d <= sight_of(state, a) and los(state, int(a.x), int(a.y), x, y)


## Steps from the actor to every cell it could walk to: {Vector2i: steps}. Bodies block.
static func reach(state: Dictionary, actor_id: String, max_steps: int) -> Dictionary:
	var a: Dictionary = state.actors[actor_id]
	var start := Vector2i(int(a.x), int(a.y))
	var out := {start: 0}
	var came := {}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if int(out[c]) >= max_steps:
			continue
		for d in DIRS:
			var n := c + d
			if out.has(n) or not walkable(state, n.x, n.y) or occupant(state, n.x, n.y) != "":
				continue
			out[n] = int(out[c]) + 1
			came[n] = c
			q.append(n)
	out["_came"] = came
	return out


# ---------------------------------------------------------------- dice

## One die roll. The generator's whole state is `state.rng`, so a saved table resumes on the same
## sequence and nobody can roll again by reconnecting.
static func roll(state: Dictionary, sides: int) -> int:
	var r: int = int(state.rng)
	r = r * 6364136223846793005 + 1442695040888963407
	state.rng = r
	return int((r >> 33) & 0x7fffffff) % sides + 1


# ---------------------------------------------------------------- state

static func new_state(game_seed: int, cfg: Dictionary = {}) -> Dictionary:
	var c := DEFAULT_CFG.duplicate()
	for k in cfg:
		if c.has(k):
			c[k] = int(cfg[k])
	var s := {
		"v": 1, "rev": 0, "phase": "lobby", "cfg": c, "rng": game_seed,
		"dm": "robot", "persona": "torch", "tone": "spooky", "ai_rest": 0,
		"actors": {}, "order": [], "turn": 0, "round": 1, "moves": 0, "acted": false,
		"log": [], "next_log": 1, "beats": [], "done": [],
		"flags": {"door": false, "chest": false, "fight": false, "first_roll": false, "looted": false},
		"ending": "",
	}
	var mobs := [["m", "minion", "Skeleton"], ["w", "warrior", "Skeleton Warrior"]]
	for m in mobs:
		for p in find_tiles(m[0]):
			var id := "mob_%s" % m[1]
			s.actors[id] = {
				"id": id, "kind": "mob", "cls": m[1], "name": m[2], "seat": "",
				"x": p.x, "y": p.y, "f": 3, "hp": int(c["%s_hp" % m[1]]), "hpm": int(c["%s_hp" % m[1]]),
				"ac": int(c["%s_ac" % m[1]]), "hit": int(c["%s_hit" % m[1]]),
				"dn": int(c["%s_dmg_sides" % m[1]]), "db": 0, "alive": true,
				"seen": false, "shown": false, "hand": "", "secret": "", "inv": []}
	return s


## Seat a hero in the lobby. Returns the actor id, or "" when the table is full or play began.
static func add_hero(state: Dictionary, seat: String, player_name: String) -> String:
	if state.phase != "lobby":
		return ""
	var n := 0
	for id in state.actors:
		if state.actors[id].kind == "pc":
			n += 1
	if n >= MAX_PLAYERS:
		return ""
	var h: Dictionary = {}
	for cand in HEROES:                                            # the first hero nobody has yet
		if not hero_taken(state, str(cand.cls)):
			h = cand
			break
	var spot: Vector2i = find_tiles(str(n + 1))[0]
	var id := "pc_%d" % (n + 1)
	var c: Dictionary = state.cfg
	state.actors[id] = {
		"id": id, "kind": "pc", "cls": h.cls, "name": player_name if player_name != "" else h.name,
		"seat": seat, "x": spot.x, "y": spot.y, "f": 1, "hp": int(c.pc_hp), "hpm": int(c.pc_hp),
		"ac": int(c.pc_ac), "hit": int(c.pc_hit), "dn": int(c.pc_dmg_sides), "db": int(c.pc_dmg_bonus),
		"alive": true, "seen": true, "shown": true, "hand": "", "secret": "", "inv": [], "inspired": 0,
		"auto_name": player_name == ""}                            # the game filled the name in: it follows the hero
	_class_stats(state, state.actors[id])
	state.rev += 1
	return id


static func hero_taken(state: Dictionary, cls: String) -> bool:
	for id in state.actors:
		if state.actors[id].kind == "pc" and str(state.actors[id].cls) == cls:
			return true
	return false


static func hero_info(cls: String) -> Dictionary:
	for h in HEROES:
		if str(h.cls) == cls:
			return h
	return {}


## What a hero's class changes in the numbers. Only the bard differs: a lighter weapon die.
static func _class_stats(state: Dictionary, a: Dictionary) -> void:
	a.dn = int(state.cfg.bard_dmg_sides) if str(a.cls) == "bard" else int(state.cfg.pc_dmg_sides)


## Lobby only: a player's own phone swaps its hero for a free one.
static func _pick(state: Dictionary, role: String, seat: String, action: Dictionary) -> String:
	if role != "player":
		return "only a player picks a hero"
	if state.phase != "lobby":
		return "heroes are picked before START"
	var me := actor_of_seat(state, seat)
	if me == "":
		return "you have no hero at this table"
	var cls := str(action.get("cls", ""))
	var h := hero_info(cls)
	if h.is_empty():
		return "no such hero"
	var a: Dictionary = state.actors[me]
	if str(a.cls) == cls:
		return ""
	if hero_taken(state, cls):
		return "someone else is the %s" % str(h.name).to_lower()
	if bool(a.get("auto_name", false)):
		a.name = h.name                                            # a name the game filled in follows the hero
	a.cls = cls
	_class_stats(state, a)
	return ""


static func heroes(state: Dictionary, alive_only := false) -> Array[String]:
	var out: Array[String] = []
	for id in state.actors:
		var a: Dictionary = state.actors[id]
		if a.kind == "pc" and (bool(a.alive) or not alive_only):
			out.append(id)
	out.sort()
	return out


static func mobs(state: Dictionary, alive_only := true) -> Array[String]:
	var out: Array[String] = []
	for id in state.actors:
		var a: Dictionary = state.actors[id]
		if a.kind == "mob" and (bool(a.alive) or not alive_only):
			out.append(id)
	out.sort()
	return out


static func actor_of_seat(state: Dictionary, seat: String) -> String:
	for id in state.actors:
		if str(state.actors[id].seat) == seat and seat != "":
			return id
	return ""


static func active(state: Dictionary) -> String:
	if state.order.is_empty() or not state.phase in ["explore", "fight"]:
		return ""
	return str(state.order[int(state.turn) % state.order.size()])


static func say(state: Dictionary, vis: String, kind: String, who: String, text: String, die: Dictionary = {}) -> void:
	state.log.append({"n": int(state.next_log), "vis": vis, "kind": kind, "who": who, "text": text, "roll": die})
	state.next_log = int(state.next_log) + 1
	while state.log.size() > LOG_KEEP:
		state.log.pop_front()


static func beat(state: Dictionary, name: String, ctx: Dictionary = {}) -> void:
	state.beats.append({"beat": name, "ctx": ctx})


# ---------------------------------------------------------------- actions

## Apply one action from a seat. `who` = {"seat": id, "role": "player" | "dm" | "tv", "host": bool}
## (`host` is set by the table, never by a message: true only for the host phone's own seat).
## Returns {"ok": bool, "err": String, "dup": bool}. A repeated action id changes nothing.
static func apply(state: Dictionary, who: Dictionary, action: Dictionary) -> Dictionary:
	var aid := str(action.get("id", ""))
	if aid != "" and state.done.has(aid):
		return {"ok": true, "err": "", "dup": true}
	var role := str(who.get("role", ""))
	var seat := str(who.get("seat", ""))
	var t := str(action.get("t", ""))
	var err := "unknown action"
	if role == "tv":
		err = "the table screen only watches"
	elif t in ["start", "persona", "tone"]:
		err = _table_action(state, role, t, action, bool(who.get("host", false)))
	elif t == "pull_line":
		err = _pull_line(state, role)
	elif t == "pick":
		err = _pick(state, role, seat, action)
	elif t in ["whisper", "say", "reveal", "start_fight", "skip", "dm_roll", "set_hp"]:
		err = _dm_action(state, role, t, action) if role == "dm" else "only the dungeon master can do that"
	else:
		var me := actor_of_seat(state, seat)
		if me == "":
			err = "you have no hero at this table"
		else:
			err = _hero_action(state, me, t, action)
	if err == "":
		state.rev = int(state.rev) + 1
		if aid != "":
			state.done.append(aid)
			while state.done.size() > 256:
				state.done.pop_front()
		_check_end(state)
	return {"ok": err == "", "err": err, "dup": false}


static func _table_action(state: Dictionary, role: String, t: String, action: Dictionary, from_host: bool) -> String:
	if not role in ["dm", "player"]:
		return "not allowed"
	if t == "tone":
		var tone := str(action.get("tone", ""))
		if not tone in TONES:
			return "no such tone"
		state.tone = tone
		return ""
	if t == "persona":
		var p := str(action.get("persona", ""))
		if not p in ["enabler", "torch", "host"]:
			return "no such dungeon master"
		state.persona = p
		return ""
	# start: lobby -> opening. Only the host phone's own seat or the dungeon master's seat may
	# start the table; a guest phone cannot (it would deal the cards and shut the door on others).
	if not from_host and role != "dm":
		return "only the host or the dungeon master can start"
	if state.phase != "lobby":
		return "already started"
	var hs := heroes(state)
	if hs.is_empty():
		return "nobody has a hero yet"
	if hs.size() == 1:
		state.actors.erase("mob_warrior")                         # a lone hero meets one skeleton: solo is not punished
	var deck: Array = SECRETS.duplicate()
	for id in hs:
		var k := roll(state, deck.size()) - 1
		state.actors[id].secret = deck[k]
		deck.remove_at(k)
		say(state, "seat:" + str(state.actors[id].seat), "secret", "dm", str(state.actors[id].secret))
	state.phase = "opening"
	state.order = hs
	return ""


static func _hero_action(state: Dictionary, me: String, t: String, action: Dictionary) -> String:
	var a: Dictionary = state.actors[me]
	if t == "hand":
		if state.phase != "opening" or str(a.hand) != "":
			return "hands are already chosen"
		var item := str(action.get("item", ""))
		if not item in HANDS:
			return "no such thing to hold"
		a.hand = item
		if item != "empty":
			a.inv.append(HAND_NAMES[item])
		if item == "blade":
			a.hit = int(a.hit) + int(state.cfg.blade_hit_bonus)
		var waiting := false
		for id in heroes(state):
			if str(state.actors[id].hand) == "":
				waiting = true
		if not waiting:
			_begin(state)
		return ""
	if not state.phase in ["explore", "fight"]:
		return "not playing yet"
	if not bool(a.alive):
		return "your hero is down"
	if t == "face":                                              # looking around is free, any time
		a.f = posmod(int(action.get("f", 0)), 4)
		return ""
	if active(state) != me:
		return "not your turn"
	if not bool(state.flags.first_roll):
		if t != "listen":
			return "roll first"
		var r := roll(state, 20)
		var ok: bool = r >= int(state.cfg.listen_dc)
		state.flags.first_roll = true
		say(state, "all", "roll", me, "%s listens at the dark" % a.name,
			{"sides": 20, "raw": r, "mod": 0, "total": r, "vs": int(state.cfg.listen_dc), "ok": ok, "label": "LISTEN"})
		beat(state, "listen_ok" if ok else "listen_fail", {"who": a.name})
		_start_turn(state)
		return ""
	match t:
		"move":
			return _move(state, me, action)
		"attack":
			return _attack(state, me, str(action.get("target", "")))
		"interact":
			return _interact(state, me)
		"use":
			return _use(state, me)
		"song":
			return _song(state, me)
		"leave":
			if tile(int(a.x), int(a.y)) != "x":
				return "the way out is the stairs"
			state.ending = "cleared" if mobs(state).is_empty() else "slipped"
			return ""
		"end":
			_next_turn(state)
			return ""
	return "unknown action"


static func _begin(state: Dictionary) -> void:
	state.phase = "explore"
	state.turn = 0
	state.round = 1
	state.moves = 0
	state.acted = false
	var hands: Array = []
	for id in heroes(state):
		hands.append(str(state.actors[id].hand))
	beat(state, "opening", {"hands": hands, "first": str(state.actors[state.order[0]].name)})


static func _move_allowance(state: Dictionary, a: Dictionary) -> int:
	var m: int = int(state.cfg.move_tiles)
	if str(a.get("hand", "")) == "empty":
		m += int(state.cfg.empty_move_bonus)
	return m


static func _start_turn(state: Dictionary) -> void:
	var id := active(state)
	if id == "":
		return
	state.moves = _move_allowance(state, state.actors[id])
	state.acted = false


static func _next_turn(state: Dictionary) -> void:
	for i in state.order.size():
		state.turn = int(state.turn) + 1
		if int(state.turn) >= state.order.size():
			state.turn = 0
			state.round = int(state.round) + 1
		if bool(state.actors[state.order[int(state.turn)]].alive):
			break
	_start_turn(state)


static func _move(state: Dictionary, me: String, action: Dictionary) -> String:
	var a: Dictionary = state.actors[me]
	var to: Array = action.get("to", [])
	if to.size() != 2:
		return "where to?"
	var goal := Vector2i(int(to[0]), int(to[1]))
	var r := reach(state, me, int(state.moves))
	if not r.has(goal) or goal == Vector2i(int(a.x), int(a.y)):
		return "too far, or something is in the way"
	# Walk the path a step at a time so sight is checked on every tile (a fight can start mid-walk).
	var path: Array[Vector2i] = []
	var c := goal
	while r["_came"].has(c):
		path.push_front(c)
		c = r["_came"][c]
	for step in path:
		var d := step - Vector2i(int(a.x), int(a.y))
		a.f = DIRS.find(d)
		a.x = step.x
		a.y = step.y
		state.moves = int(state.moves) - 1
		if _spot(state) and not bool(state.flags.fight):
			_start_fight(state, me)
			break
	if tile(int(a.x), int(a.y)) == "x" and not bool(state.flags.get("exit_seen", false)):
		state.flags["exit_seen"] = true
		beat(state, "exit", {"who": a.name, "mobs": mobs(state).size()})
	return ""


## Mark every skeleton a living hero can now see. True when a new one came into view.
static func _spot(state: Dictionary) -> bool:
	var new_one := false
	for mid in mobs(state):
		var m: Dictionary = state.actors[mid]
		if bool(m.seen):
			continue
		for hid in heroes(state, true):
			if can_see(state, state.actors[hid], int(m.x), int(m.y)):
				m.seen = true
				new_one = true
				break
	return new_one


static func _start_fight(state: Dictionary, spotter: String) -> void:
	state.flags.fight = true
	state.phase = "fight"
	for mid in mobs(state):
		state.actors[mid].seen = true                             # the whole pack wakes together
	var rolls: Array = []
	var ids: Array = heroes(state, true)
	ids.append_array(mobs(state))
	for id in ids:
		rolls.append([roll(state, 20), id])
	rolls.sort_custom(func(p, q): return p[0] > q[0] if p[0] != q[0] else str(p[1]) < str(q[1]))
	var order: Array = []
	var parts: PackedStringArray = []
	for p in rolls:
		order.append(p[1])
		parts.append("%s %d" % [state.actors[p[1]].name, p[0]])
	state.order = order
	state.turn = 0
	state.round = 1
	say(state, "all", "sys", "", "Initiative: " + ", ".join(parts))
	beat(state, "fight_start", {"who": str(state.actors[spotter].name), "count": mobs(state).size()})
	_start_turn(state)


static func adjacent(a: Dictionary, b: Dictionary) -> bool:
	return absi(int(a.x) - int(b.x)) + absi(int(a.y) - int(b.y)) == 1


static func _strike(state: Dictionary, from: String, to: String) -> void:
	var a: Dictionary = state.actors[from]
	var d: Dictionary = state.actors[to]
	a.f = DIRS.find(Vector2i(signi(int(d.x) - int(a.x)), signi(int(d.y) - int(a.y))))
	var r := roll(state, 20)
	var mod := int(a.hit) + int(a.get("inspired", 0))              # the bard's song, used up by this swing
	a.inspired = 0
	var total := r + mod
	var hit: bool = r == 20 or (r != 1 and total >= int(d.ac))
	var dmg := 0
	if hit:
		dmg = roll(state, int(a.dn)) + int(a.db)
		if r == 20:
			dmg += roll(state, int(a.dn))
		d.hp = maxi(0, int(d.hp) - dmg)
		if int(d.hp) == 0:
			d.alive = false
	var word := "CRIT" if hit and r == 20 else ("HIT" if hit else "MISS")
	say(state, "all", "roll", from, "%s attacks %s" % [a.name, d.name],
		{"sides": 20, "raw": r, "mod": mod, "total": total, "vs": int(d.ac), "ok": hit,
		"label": word, "dmg": dmg, "target": to})
	var b := "miss"
	if hit:
		b = "kill" if not bool(d.alive) else ("crit" if r == 20 else "hit")
	beat(state, ("pc_" if a.kind == "pc" else "mob_") + b, {"who": str(a.name), "target": str(d.name), "dmg": dmg})


static func _attack(state: Dictionary, me: String, target: String) -> String:
	if bool(state.acted):
		return "you already acted this turn"
	if not state.actors.has(target) or state.actors[target].kind != "mob" or not bool(state.actors[target].alive):
		return "nothing there to hit"
	if not adjacent(state.actors[me], state.actors[target]):
		return "too far to hit"
	if not bool(state.flags.fight):
		_start_fight(state, me)
		if active(state) != me:                                   # someone else won initiative
			return ""
	_strike(state, me, target)
	state.acted = true
	if mobs(state).is_empty():
		state.flags.fight = false
		state.phase = "explore"
		state.order = heroes(state, true)
		state.turn = maxi(0, state.order.find(me))
		beat(state, "fight_won", {"who": str(state.actors[me].name)})
	return ""


## What "open" would move from here: "door", "chest" or "". The first one beside the hero, N E S W; a door
## with somebody standing in it can't move. The host and the button on the phone both ask this.
static func in_reach(actors: Dictionary, me: String, chest_open: bool) -> String:
	var a: Dictionary = actors[me]
	for d in DIRS:
		var x := int(a.x) + d.x
		var y := int(a.y) + d.y
		var t := tile(x, y)
		if t == "D" and occupant({"actors": actors}, x, y) == "":
			return "door"
		if t == "c" and not chest_open:
			return "chest"
	return ""


## Open the door, or shut it, or try the chest: whichever in_reach says.
static func _interact(state: Dictionary, me: String) -> String:
	var a: Dictionary = state.actors[me]
	match in_reach(state.actors, me, bool(state.flags.chest)):
		"door":
			state.flags.door = not bool(state.flags.door)
			beat(state, "door", {"who": a.name, "open": bool(state.flags.door)})
			return ""
		"chest":
			if bool(state.acted):
				return "you already acted this turn"
			if str(a.hand) == "lockpick":
				state.flags.chest = true
				say(state, "all", "sys", me, "%s picks the lock. No roll needed." % a.name)
			else:
				var r := roll(state, 20)
				var ok: bool = r >= int(state.cfg.chest_dc)
				say(state, "all", "roll", me, "%s forces the chest" % a.name,
					{"sides": 20, "raw": r, "mod": 0, "total": r, "vs": int(state.cfg.chest_dc), "ok": ok, "label": "FORCE"})
				state.flags.chest = ok
			state.acted = true
			if bool(state.flags.chest):
				a.inv.append("Healing draught")
				state.flags.looted = true
				beat(state, "chest_open", {"who": a.name})
			else:
				beat(state, "chest_stuck", {"who": a.name})
			return ""
	return "nothing here to open"


static func _use(state: Dictionary, me: String) -> String:
	var a: Dictionary = state.actors[me]
	if bool(state.acted):
		return "you already acted this turn"
	var i: int = a.inv.find("Healing draught")
	if i < 0:
		return "nothing to drink"
	a.inv.remove_at(i)
	a.hp = mini(int(a.hpm), int(a.hp) + int(state.cfg.draught_heal))
	state.acted = true
	say(state, "all", "sys", me, "%s drinks the draught (+%d)." % [a.name, int(state.cfg.draught_heal)])
	return ""


## The bard's job (Duff, Dec 21 2026: "Add a fifth"): instead of attacking, he sings. Every other
## hero who is standing and in his sight gets +song_hit_bonus on their next attack roll (once; it
## doesn't stack). It is his action for the turn. The song never heals, harms or moves anyone.
static func _song(state: Dictionary, me: String) -> String:
	var a: Dictionary = state.actors[me]
	if str(a.cls) != "bard":
		return "only the bard sings"
	if bool(state.acted):
		return "you already acted this turn"
	if not bool(state.flags.fight):
		return "the song is for a fight"
	var heard := song_targets(state, me)
	if heard.is_empty():
		return "nobody in sight needs the song"
	var names: PackedStringArray = []
	for id in heard:
		state.actors[id].inspired = int(state.cfg.song_hit_bonus)
		names.append(str(state.actors[id].name))
	state.acted = true
	say(state, "all", "sys", me, "%s plays a rousing song: %s +%d on the next attack." % [a.name, ", ".join(names), int(state.cfg.song_hit_bonus)])
	beat(state, "song", {"who": str(a.name), "target": names[0] if names.size() == 1 else "the party"})
	return ""


## Who the bard's song would reach: every other standing hero in his sight who isn't already
## inspired. One rule for the host (`_song`) and the phone's SING button (`context_action`), so the
## button never offers a song the host would refuse. Works on the state or on a phone's view.
static func song_targets(s: Dictionary, me: String) -> Array:
	var a: Dictionary = s.actors[me]
	var out: Array = []
	for id in s.actors:
		var o: Dictionary = s.actors[id]
		if id != me and str(o.kind) == "pc" and bool(o.alive) and int(o.get("inspired", 0)) == 0 \
				and can_see(s, a, int(o.x), int(o.y)):
			out.append(id)
	return out


## Table safety (Duff, Dec 21 2026: "Add all three"). Anyone at the table but the TV can pull the
## robot DM's last line: it leaves every screen, the table hears that a line was skipped (not
## why), and the next AI_REST beats are told from the built-in lines instead of the AI.
const AI_REST := 3


static func _pull_line(state: Dictionary, role: String) -> String:
	if not role in ["dm", "player"]:
		return "not allowed"
	var group := -1
	for i in range(state.log.size() - 1, -1, -1):
		var e: Dictionary = state.log[i]
		if str(e.kind) == "say" and str(e.who) == "dm":
			group = int(e.get("g", -1))
			if group < 0:
				state.log.remove_at(i)
			break
	if group < 0 and not state.log.any(func(e): return str(e.kind) == "say"):
		return "no line to skip"
	if group >= 0:
		state.log = state.log.filter(func(e): return not (str(e.kind) == "say" and str(e.who) == "dm" and int(e.get("g", -1)) == group))
	say(state, "all", "sys", "dm", "A line was skipped.")
	state.ai_rest = AI_REST
	return ""


static func _dm_action(state: Dictionary, _role: String, t: String, action: Dictionary) -> String:
	match t:
		"whisper":
			var to := str(action.get("to", ""))
			var text := str(action.get("text", "")).strip_edges().left(140)
			if actor_of_seat(state, to) == "" or text == "":
				return "whisper to whom?"
			say(state, "seat:" + to, "whisper", "dm", text)
			say(state, "dm", "whisper", "dm", "(to %s) %s" % [state.actors[actor_of_seat(state, to)].name, text])
			return ""
		"say":
			var line := str(action.get("text", "")).strip_edges().left(140)
			if line == "":
				return "say what?"
			say(state, "all", "say", "dm", line)
			return ""
		"reveal":
			var id := str(action.get("target", ""))
			if not state.actors.has(id):
				return "reveal what?"
			state.actors[id].shown = true
			state.actors[id].seen = true
			return ""
		"start_fight":
			if bool(state.flags.fight) or not state.phase in ["explore"] or mobs(state).is_empty():
				return "no fight to start"
			_start_fight(state, heroes(state, true)[0])
			return ""
		"skip":
			if active(state) == "":
				return "nobody's turn"
			_next_turn(state)
			return ""
		"dm_roll":
			var sides := clampi(int(action.get("sides", 20)), 2, 100)
			var r := roll(state, sides)
			var open: bool = bool(action.get("public", true))
			say(state, "all" if open else "dm", "roll", "dm", "The DM rolls" if open else "The DM rolls behind the screen",
				{"sides": sides, "raw": r, "mod": 0, "total": r, "vs": 0, "ok": true, "label": "d%d" % sides})
			return ""
		"set_hp":                                                  # the human DM has the last word
			var who := str(action.get("target", ""))
			if not state.actors.has(who):
				return "whose health?"
			var x: Dictionary = state.actors[who]
			x.hp = clampi(int(action.get("hp", 0)), 0, int(x.hpm))
			x.alive = int(x.hp) > 0
			say(state, "dm", "sys", "dm", "DM ruling: %s is at %d." % [x.name, int(x.hp)])
			return ""
	return "unknown action"


static func _check_end(state: Dictionary) -> void:
	if state.phase in ["explore", "fight"] and heroes(state, true).is_empty():
		state.ending = "fallen"
	if state.ending != "" and state.phase != "ended":
		state.phase = "ended"
		state.flags.fight = false
		beat(state, "ending_" + str(state.ending), {"looted": bool(state.flags.looted)})
	elif state.phase == "fight" and mobs(state).is_empty():        # a DM ruling ended it
		state.flags.fight = false
		state.phase = "explore"
		state.order = heroes(state, true)
		state.turn = 0
		_start_turn(state)
	elif state.phase in ["explore", "fight"] and active(state) != "" and not bool(state.actors[active(state)].alive):
		_next_turn(state)


# ---------------------------------------------------------------- skeletons (the engine plays them)

## True when the host should take the next turn itself (a skeleton is up).
static func mob_turn_due(state: Dictionary) -> bool:
	var id := active(state)
	return state.phase == "fight" and id != "" and state.actors[id].kind == "mob"


## One skeleton's whole turn: close on the nearest hero, hit if next to one, pass the turn.
static func mob_step(state: Dictionary) -> void:
	if not mob_turn_due(state):
		return
	var me := active(state)
	var m: Dictionary = state.actors[me]
	var target := _nearest_hero(state, m)
	if target != "":
		if not adjacent(m, state.actors[target]):
			var r := reach(state, me, int(state.cfg.move_tiles))
			var best := Vector2i(int(m.x), int(m.y))
			var best_d := 9999
			var best_steps := 0
			var t: Dictionary = state.actors[target]
			for c in r:
				if not c is Vector2i:
					continue
				var d: int = absi(c.x - int(t.x)) + absi(c.y - int(t.y))
				if d < best_d or (d == best_d and int(r[c]) < best_steps):
					best_d = d
					best = c
					best_steps = int(r[c])
			if best != Vector2i(int(m.x), int(m.y)):
				var prev: Vector2i = r["_came"].get(best, best)
				m.f = DIRS.find(best - prev) if best != prev else int(m.f)
				m.x = best.x
				m.y = best.y
		if adjacent(m, state.actors[target]):
			_strike(state, me, target)
	state.rev = int(state.rev) + 1
	_next_turn(state)
	_check_end(state)


static func _nearest_hero(state: Dictionary, m: Dictionary) -> String:
	var best := ""
	var best_d := 9999
	for hid in heroes(state, true):
		var h: Dictionary = state.actors[hid]
		var d := absi(int(h.x) - int(m.x)) + absi(int(h.y) - int(m.y))
		if d < best_d:
			best_d = d
			best = hid
	return best


# ---------------------------------------------------------------- who may know what

## The slice of the table one seat is allowed to see.
##   tv     public truth: the map, heroes, skeletons the party has seen, public rolls and narration
##   player the public truth plus their own sheet, bag, secret card and whispers
##   dm     everything
static func view_for(state: Dictionary, role: String, seat: String) -> Dictionary:
	var me := actor_of_seat(state, seat) if role == "player" else ""
	var actors := {}
	for id in state.actors:
		var a: Dictionary = state.actors[id]
		if role != "dm" and a.kind == "mob" and not bool(a.seen):
			continue
		var c := {"id": id, "kind": a.kind, "cls": a.cls, "name": a.name, "x": int(a.x), "y": int(a.y),
			"f": int(a.f), "alive": bool(a.alive), "hand": a.hand, "hpm": int(a.hpm), "hp": int(a.hp),
			"inspired": int(a.get("inspired", 0))}
		if role == "dm" or id == me:
			c["inv"] = a.inv.duplicate()
			c["secret"] = a.secret
			c["ac"] = int(a.ac)
			c["hit"] = int(a.hit)
			c["seat"] = a.seat
			c["seen"] = bool(a.seen)
		elif a.kind == "mob" and not bool(a.shown):
			c.erase("hp")                                          # health only once the DM shows it
			c.erase("hpm")
		actors[id] = c
	var lines: Array = []
	for e in state.log:
		var vis := str(e.vis)
		if vis == "all" or role == "dm" or (role == "player" and vis == "seat:" + seat):
			lines.append(e)
	var order: Array = []
	for id in state.order:
		if actors.has(id):
			order.append(id)
	return {
		"rev": int(state.rev), "phase": state.phase, "round": int(state.round), "active": active(state),
		"order": order, "moves": int(state.moves), "acted": bool(state.acted),
		"door": bool(state.flags.door), "chest": bool(state.flags.chest), "fight": bool(state.flags.fight),
		"first_roll": bool(state.flags.first_roll), "ending": state.ending, "dm": state.dm,
		"persona": state.persona, "tone": str(state.get("tone", "spooky")), "you": me, "role": role, "actors": actors, "log": lines.slice(-30),
		"cfg": {"move_tiles": int(state.cfg.move_tiles), "sight": int(state.cfg.sight),
			"torch_sight_bonus": int(state.cfg.torch_sight_bonus), "empty_move_bonus": int(state.cfg.empty_move_bonus),
			"song_hit_bonus": int(state.cfg.song_hit_bonus)},
	}


## Client-side helper for that button's words: "open" beside an open door shuts it.
static func would_shut(view: Dictionary) -> bool:
	return in_reach(view.actors, str(view.you), bool(view.chest)) == "door" and bool(view.door)


## Client-side helper for the story card: the newest public line, and my newest private one while nothing
## public has been said since. An older whisper stays in the log. A human DM's prompt card stays up: it waits for its DM.
static func card_lines(log: Array) -> Dictionary:
	var said := ""
	var whisper := ""
	var hint := ""
	for e in log:
		if str(e.kind) in ["say", "sys"] and str(e.vis) == "all":
			said = str(e.text)
			whisper = ""
		elif str(e.kind) == "whisper":
			whisper = "Whisper: " + str(e.text)
			hint = ""
		elif str(e.kind) == "hint":
			hint = "Prompt: " + str(e.text)
			whisper = ""
	return {"said": said, "mine": whisper if whisper != "" else hint}


## Client-side helper: what would the big context button do for `me` in this view? One of
## "listen", "attack:<id>", "open", "song" (the bard, in a fight), "use", "leave", "" (nothing).
## The host still decides (a song with nobody in sight is refused there).
static func context_action(view: Dictionary) -> String:
	var me := str(view.get("you", ""))
	if me == "" or str(view.get("active", "")) != me or not view.actors.has(me):
		return ""
	if not bool(view.first_roll):
		return "listen"
	var a: Dictionary = view.actors[me]
	var fwd: Vector2i = DIRS[int(a.f)]
	var best := ""
	for id in view.actors:
		var m: Dictionary = view.actors[id]
		if m.kind == "mob" and bool(m.alive) and adjacent(a, m) and not bool(view.acted):
			if best == "" or Vector2i(int(m.x) - int(a.x), int(m.y) - int(a.y)) == fwd:
				best = id
	if best != "":
		return "attack:" + best
	var what := in_reach(view.actors, me, bool(view.chest))
	if what == "door" or (what == "chest" and not bool(view.acted)):
		return "open"
	if str(a.get("cls", "")) == "bard" and bool(view.get("fight", false)) and not bool(view.acted):
		var seen := {"flags": {"door": bool(view.get("door", false))}, "actors": view.actors, "cfg": view.get("cfg", {})}
		if not song_targets(seen, me).is_empty():
			return "song"
	if tile(int(a.x), int(a.y)) == "x":
		return "leave"
	if not bool(view.acted) and a.get("inv", []).has("Healing draught") and int(a.hp) < int(a.hpm):
		return "use"
	return ""


## Client-side reach for tap-to-move highlights, from a view (same walking rules as the host).
static func view_reach(view: Dictionary) -> Dictionary:
	var me := str(view.get("you", ""))
	if me == "" or str(view.get("active", "")) != me or not bool(view.first_roll):
		return {}
	var s := {"flags": {"door": bool(view.door)}, "actors": view.actors}
	var r := reach(s, me, int(view.moves))
	r.erase("_came")
	return r
