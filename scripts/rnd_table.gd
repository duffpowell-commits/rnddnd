extends RefCounted
## The table: the ONE referee. Lives on the host phone only. Phones, the TV and the DM phone are
## "peers" that send small JSON messages; the table answers each seat with the slice of truth that
## seat may know (Rules.view_for). The host's own screen is peer 0 and goes through the same door,
## so the host cannot see more than its seat either.
##
## Messages in:  {"t":"hello","name":..,"role":"player|dm|tv","token":..,"heroes":{..marks..}}   {"t":"act","a":{...}}
## Messages out: {"t":"welcome",...}  {"t":"view","v":{...}}  {"t":"ack","id":..,"ok":..,"err":..}
##               {"t":"refused","why":..}
## A seat is kept by its secret token: a phone that drops and comes back with the same token gets
## the same seat, hero, bag and turn (rejoin), and resent actions are applied at most once.

const Rules = preload("res://scripts/rnd_rules.gd")
const Narrator = preload("res://scripts/rnd_narrator.gd")

const LOCAL_PEER := 0                           # the host phone's own screen; network peers start at 1
## Beats always told from the built-in lines, never sent to the paid robot-DM server: the song came
## after the AI spend was scoped (Codex review of PR #5), so it adds no new paid call.
const LOCAL_BEATS := ["song"]

signal outbox(peer: int, msg: Dictionary)
signal sat                                      # a new seat was given out: save it before it hears about it
signal acted                                    # somebody made a move (not the table passing a turn by itself)
signal changed                                  # state moved: the host saves a checkpoint

var state: Dictionary = {}
var session := ""
var solo := false
var seats: Dictionary = {}                      # seat id -> {token, name, role, peer}
var narrator := Narrator.new()                  # the robot DM's voice (authored lines, or the live server through Net)
var prompts := Narrator.new()                   # prompt cards for a human DM: always the authored lines, never a paid call
var public: Dictionary = {}                     # what the room may read off the TV: join link, Wi-Fi code text
## Remote play (slice 2): this table's room on the DM server, {code, heir}. App phones at a player or
## DM seat are told it, so one of them can take the table over if the host phone dies. Never the TV,
## never a browser tab (it cannot host).
var remote: Dictionary = {}
## May new seats from outside the room sit down in the lobby (Duff's lock: on, one tap off)? Kept
## with the table's save, so a phone that takes the table over keeps a closed table closed.
var invites := true
var mob_delay := 1.1                            # seconds a skeleton "thinks", so phones can follow
const AWAY_LINE := "%s's phone is away, so their turn passes."
var away_pass := 60.0                           # seconds a robot-DM table waits for a gone phone on its turn (TUNE)
var _away_for := ""                             # the hero whose phone the table is waiting on
var _away_wait := 0.0
var _mob_wait := 0.0
var _next_seat := 1
var _slots: Array = []                          # narration asked for, kept in the order the beats happened
var _narrating := false
var _closed := false                            # this phone left the table: nothing that arrives later may speak
var _rng := RandomNumberGenerator.new()


static func open(game_seed: int, cfg: Dictionary = {}, is_solo := false) -> RefCounted:
	var t: RefCounted = new()
	t._rng.randomize()                              # seat keys and the session id never come from the dice seed
	t.state = Rules.new_state(game_seed, cfg)
	t.session = t._word(6)
	t.solo = is_solo
	return t


func _word(n: int) -> String:
	var s := ""
	for i in n:
		s += "abcdefghjkmnpqrstuvwxyz23456789"[_rng.randi() % 31]
	return s


# ---------------------------------------------------------------- peers

func handle(peer: int, msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"hello":
			_hello(peer, msg)
		"act":
			var seat := seat_of(peer)
			var a: Variant = msg.get("a", {})
			if seat == "" or not a is Dictionary:
				outbox.emit(peer, {"t": "refused", "why": "say hello first"})
				return
			# `host` = this message came through the host phone's own door (peer 0), never from the network.
			var res: Dictionary = Rules.apply(state, {"seat": seat, "role": seats[seat].role, "host": peer == LOCAL_PEER}, a)
			outbox.emit(peer, {"t": "ack", "id": str(a.get("id", "")), "ok": res.ok, "err": res.err})
			if res.ok and not res.dup:
				_after_change()
				acted.emit()


func _hello(peer: int, msg: Dictionary) -> void:
	var requested := str(msg.get("session", ""))
	if requested != "" and requested != session:
		outbox.emit(peer, {"t": "refused", "why": "That table has changed. Scan the current table code."})
		return
	var token := str(msg.get("token", ""))
	var role := str(msg.get("role", "player"))
	var who := str(msg.get("name", "")).strip_edges().left(14)
	if not role in ["player", "dm", "tv"]:
		outbox.emit(peer, {"t": "refused", "why": "unknown role"})
		return
	var seat := seat_by_key(token, role)
	if seat == "":
		if role == "dm":
			for id in seats:
				if seats[id].role == "dm":
					outbox.emit(peer, {"t": "refused", "why": "This table already has a dungeon master."})
					return
			if state.phase != "lobby":
				outbox.emit(peer, {"t": "refused", "why": "The game has started. Join as the table screen to watch."})
				return
		seat = "s%d" % _next_seat
		if role == "player":
			if Rules.add_hero(state, seat, who, msg.get("heroes", {})) == "":
				outbox.emit(peer, {"t": "refused", "why": "The table is full or already playing. Join as the table screen to watch."})
				return
		_next_seat += 1
		seats[seat] = {"token": _word(16), "name": who, "role": role, "peer": -1, "app": bool(msg.get("app", false))}
		if role == "dm":
			state.dm = "human"
		sat.emit()
	elif role == "player":
		Rules.remember_heroes(state, seat, msg.get("heroes", {}))     # back in the lobby: the phone may know more now
	for id in seats:                                                 # one live connection per seat
		if int(seats[id].peer) == peer:
			seats[id].peer = -1
	seats[seat].peer = peer
	seats[seat]["app"] = bool(msg.get("app", false))
	outbox.emit(peer, {"t": "welcome", "seat": seat, "token": seats[seat].token, "role": role, "session": session})
	state.rev = int(state.rev) + 1
	_after_change()


## The seat a key opens, or "". Welcome back, same seat: only when the key AND the role asked for
## both match. A key shown with another role (a phone that was a player now joining as the table
## screen) opens nothing: it is treated as a new arrival, so a private seat can never come back on
## a TV. The relay's door (rnd_relay.gd admits) asks this same question.
func seat_by_key(token: String, role: String) -> String:
	for id in seats:
		if token != "" and str(seats[id].token) == token and str(seats[id].role) == role:
			return id
	return ""


## What a phone shows the table's room instead of its seat key, to prove it has a seat in the
## checkpoint (server/lib/relay.mjs). The key can't be worked out from it.
static func seat_proof(role: String, token: String) -> String:
	return ("%s:%s" % [role, token]).sha256_text()


## A proof for every seat that could host this table: app phones at a player or the DM seat.
func host_proofs() -> Array:
	var out: Array = []
	for id in seats:
		if str(seats[id].role) in ["player", "dm"] and bool(seats[id].get("app", false)):
			out.append(seat_proof(str(seats[id].role), str(seats[id].token)))
	return out


func drop(peer: int) -> void:
	for id in seats:
		if int(seats[id].peer) == peer:
			seats[id].peer = -1
			state.rev = int(state.rev) + 1
			_broadcast()


func seat_of(peer: int) -> String:
	for id in seats:
		if int(seats[id].peer) == peer:
			return id
	return ""


# ---------------------------------------------------------------- the loop

## Call every frame on the host. Skeleton turns are taken here, one at a time, with a short pause.
func tick(dt: float) -> void:
	_away_tick(dt)
	if Rules.mob_turn_due(state):
		_mob_wait += dt
		if _mob_wait >= mob_delay:
			_mob_wait = 0.0
			Rules.mob_step(state)
			_after_change()
	else:
		_mob_wait = 0.0


## A hero whose phone is gone holds the whole table at a robot-DM table: nobody can skip for them
## (Duff, Dec 21: fix the stuck turn). After `away_pass` seconds of that phone being gone, the
## table passes the turn for it (or, in the opening, gives that hero empty hands). The wait starts
## over each time the phone goes away; a phone back in time keeps its turn. At a human DM's table
## the DM has SKIP and decides.
func _away_tick(dt: float) -> void:
	var who := ""
	if not solo and str(state.dm) == "robot":
		if state.phase in ["explore", "fight"]:
			var act := Rules.active(state)
			if act != "" and str(state.actors[act].kind) == "pc" and not _seat_on(str(state.actors[act].seat)):
				who = act
		elif state.phase == "opening":
			for id in Rules.heroes(state):
				if str(state.actors[id].hand) == "" and not _seat_on(str(state.actors[id].seat)):
					who = id
					break
	if who != _away_for:
		_away_for = who
		_away_wait = 0.0
	if who == "":
		return
	_away_wait += dt
	if _away_wait < away_pass:
		return
	_away_wait = 0.0
	_away_for = ""
	var hero: Dictionary = state.actors[who]
	var res: Dictionary
	if state.phase == "opening":
		res = Rules.apply(state, {"seat": str(hero.seat), "role": "player", "host": false}, {"t": "hand", "item": "empty", "id": "away-" + _word(8)})
	else:
		res = Rules.apply(state, {"seat": "", "role": "dm", "host": true}, {"t": "skip", "id": "away-" + _word(8)})
	if res.ok:
		Rules.say(state, "all", "sys", "dm", AWAY_LINE % str(hero.name))
		_after_change()


func _seat_on(seat: String) -> bool:
	return seats.has(seat) and int(seats[seat].peer) >= 0


func _after_change() -> void:
	_narrate()
	_broadcast()
	changed.emit()


## Turn the rules' beats into lines. Robot DM: spoken to everyone. Human DM: offered to the DM
## phone as a prompt card instead, because at a human table the human has the last word.
## A line may come back at once (authored lines) or a moment later (the live server). Either way
## lines are spoken in the order their beats happened, and they are only ever text: the rules have
## already moved on by the time a line arrives, and nothing a line says can change them.
func _narrate() -> void:
	var beats: Array = state.beats
	state.beats = []
	_narrating = true
	for b in beats:
		var human: bool = state.dm == "human"
		# After someone pulls a line, the next few beats come from the book, not the AI.
		var rest := not human and int(state.get("ai_rest", 0)) > 0
		if rest:
			state.ai_rest = int(state.ai_rest) - 1
		var ctx: Dictionary = b.ctx.duplicate()
		ctx["tone"] = str(state.get("tone", "spooky"))               # the AI follows the table's tone pick
		var local := str(b.beat) in LOCAL_BEATS
		_ask(prompts if human or rest or local else narrator, str(b.beat), ctx, "host" if human else str(state.persona),
			"dm" if human else "all", "hint" if human else "say")
		if solo and str(b.beat) in ["opening", "fight_start"]:        # solo keeps a private whisper slot
			for id in seats:
				if seats[id].role == "player":
					_ask(prompts if int(state.get("ai_rest", 0)) > 0 else narrator, "side_note", {"tone": str(state.get("tone", "spooky"))}, str(state.persona), "seat:" + str(id), "whisper")
	_narrating = false


func _ask(voice: RefCounted, beat: String, ctx: Dictionary, persona: String, vis: String, kind: String) -> void:
	var slot := {"ready": false, "lines": [], "vis": vis, "kind": kind, "beat": beat, "ctx": ctx, "persona": persona}
	_slots.append(slot)
	voice.narrate(beat, ctx, persona, func(lines: Array):
		slot.lines = lines
		slot.ready = true
		_speak()
		# Still waiting behind an earlier line: nothing to show yet, but the saved table should have it.
		if not _closed and not _narrating and not _slots.is_empty():
			changed.emit())


## Say every line whose turn has come. Lines that arrive late get their own update to every seat.
func _speak() -> void:
	if _closed:
		return
	var said := false
	while not _slots.is_empty() and bool(_slots[0].ready):
		var slot: Dictionary = _slots.pop_front()
		var group := int(state.next_log)                               # one beat's lines share a group: a skip pulls them together
		for l in slot.lines:
			Rules.say(state, str(slot.vis), str(slot.kind), "dm", str(l))
			state.log[-1]["g"] = group
			said = true
	if said:
		state.rev = int(state.rev) + 1
		if not _narrating:
			_broadcast()
			changed.emit()


const AI_WARN_LINE := "The AI DM has used 80% of this month's $5."
const AI_CAPPED_LINE := "The AI DM is out of budget for the month. Built-in lines from here."

## The DM server's spend report came back with a narration (Duff, Dec 21: "tell me if the budget is
## hit"). Every screen may see it (no amounts, just how much of the month is used); each notice is
## said to the table once. After the cap the built-in lines carry on by themselves.
func on_ai_budget(b: Dictionary) -> void:
	var was: Dictionary = state.get("ai", {})
	var now := {"warn": bool(b.get("warn", false)), "capped": bool(b.get("capped", false)),
		"percent": clampf(float(b.get("percent", 0.0)), 0.0, 100.0), "resets": str(b.get("resets_at", "")).left(10)}
	state.ai = now
	if now.capped and not bool(was.get("capped", false)):
		Rules.say(state, "all", "sys", "dm", AI_CAPPED_LINE)
	elif now.warn and not now.capped and not bool(was.get("warn", false)):
		Rules.say(state, "all", "sys", "dm", AI_WARN_LINE)
	if now.hash() != was.hash():
		refresh()
		changed.emit()


## True while the robot DM's lines come from the live server (shown in the lobby: it is the part
## of the game that costs money).
func live_dm() -> bool:
	return state.dm == "robot" and narrator.provider is Narrator.Remote and narrator.provider.transport.is_valid()


## True while the robot DM speaks from its built-in lines: no server on this table, or the last beat got no answer (down, slow, capped).
## A person in the DM's seat is never "offline".
func dm_offline() -> bool:
	return state.dm == "robot" and (not live_dm() or bool(narrator.provider.covered))


func _broadcast() -> void:
	for id in seats:
		var p := int(seats[id].peer)
		if p >= 0:
			outbox.emit(p, {"t": "view", "v": view_of(id)})


## Push fresh views to every seat (after the host changes something outside the rules, like the join codes).
func refresh() -> void:
	state.rev = int(state.rev) + 1
	_broadcast()


func view_of(seat: String) -> Dictionary:
	var v: Dictionary = Rules.view_for(state, str(seats[seat].role), seat).duplicate(true)
	var list: Array = []
	for id in seats:
		var s: Dictionary = seats[id]
		list.append({"name": s.name, "role": s.role, "on": int(s.peer) >= 0,
			"actor": Rules.actor_of_seat(state, id), "seat": id if seats[seat].role == "dm" else ""})
	v["seats"] = list
	v["session"] = session
	v["solo"] = solo
	v["join"] = public if state.phase == "lobby" else {}
	v["live"] = live_dm()
	v["dm_off"] = dm_offline()
	v["ai"] = state.get("ai", {}).duplicate()
	if not remote.is_empty() and str(seats[seat].role) in ["player", "dm"] and bool(seats[seat].get("app", false)):
		v["heir"] = remote.duplicate()
	return v


## This phone is done with the table (quit, or another table opened). A line still on its way from
## the live server lands on nothing: it must not reach the next session's screens.
func close() -> void:
	_closed = true
	_slots.clear()


# ---------------------------------------------------------------- save / restore (host restart)

func snapshot() -> Dictionary:
	var keep := {}
	for id in seats:
		keep[id] = {"token": seats[id].token, "name": seats[id].name, "role": seats[id].role, "peer": -1,
			"app": bool(seats[id].get("app", false))}
	return {"session": session, "solo": solo, "next_seat": _next_seat, "seats": keep, "state": state, "remote": remote,
		"invites": invites,
		"pending": _slots.duplicate(true)}                          # lines asked for and not spoken yet


static func restore(d: Dictionary) -> RefCounted:
	var t: RefCounted = new()
	t._rng.randomize()
	t.session = str(d.get("session", ""))
	t.solo = bool(d.get("solo", false))
	t._next_seat = int(d.get("next_seat", 1))
	t.seats = d.get("seats", {})
	t.state = d.get("state", {})
	t.remote = d.get("remote", {})
	t.invites = bool(d.get("invites", true))
	# Lines that were still on their way when the app closed: the ones that had arrived are spoken as
	# they are, the rest get the built-in line for their beat, in the order the beats happened. Nobody
	# is seated yet, so every phone simply finds them in its first view.
	t._narrating = true
	for p in d.get("pending", []):
		if bool(p.ready):
			t._slots.append(p.duplicate(true))
			t._speak()
		else:
			t._ask(t.prompts, str(p.beat), p.ctx, str(p.persona), str(p.vis), str(p.kind))
	t._narrating = false
	return t
