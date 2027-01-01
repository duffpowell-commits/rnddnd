#!/usr/bin/env python3
"""Proves the rnddnd rule tests bite: breaks one rule at a time (in the working tree), runs
tests/run_tests.gd headless, expects at least one test to go red, then puts the file back.
"A new test only counts once you've seen it fail" (standards/12-testing.md), done by machine.
Usage: python3 tools/mutation_check.py   (needs godot on PATH; about 1 minute)
Last line: MUTATIONS ALL CAUGHT (N)  or  MUTATIONS NOT CAUGHT: k. Never run it with unsaved edits:
it rewrites each file and restores it from memory."""
import subprocess, sys, os, tempfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MUTS = [
 # The door button and the story card (Dec 23 2026)
 ("the button by an open door says OPEN", "scripts/rnd_rules.gd", '== "door" and bool(view.door)', '== "door" and false'),
 ("the door is offered with a friend standing in it", "scripts/rnd_rules.gd", '	var what := in_reach(view.actors, me, bool(view.chest))', '	var what := in_reach({me: view.actors[me]}, me, bool(view.chest))'),
 ("a door shuts on whoever stands in it", "scripts/rnd_rules.gd", 'if t == "D" and occupant({"actors": actors}, x, y) == "":', 'if t == "D":'),
 ("the chest is offered twice in a turn", "scripts/rnd_rules.gd", '(what == "chest" and not bool(view.acted))', '(what == "chest")'),
 ("a whisper stays under every later line", "scripts/rnd_rules.gd", '			said = str(e.text)\n			whisper = ""', '			said = str(e.text)'),
 # The bard and the hero pick (Dec 22 2026)
 ("two phones can be the same hero", "scripts/rnd_rules.gd", '	if hero_taken(state, cls):\n		return "someone else', '	if false:\n		return "someone else'),
 ("heroes can be swapped after START", "scripts/rnd_rules.gd", '	if state.phase != "lobby":\n		return "heroes are picked before START"', '	if false:\n		return "heroes are picked before START"'),
 ("anyone can sing", "scripts/rnd_rules.gd", '	if str(a.cls) != "bard":\n		return "only the bard sings"', '	if false:\n		return "only the bard sings"'),
 ("the song is free", "scripts/rnd_rules.gd", "		names.append(str(state.actors[id].name))\n	state.acted = true", "		names.append(str(state.actors[id].name))"),
 ("the song's bonus never reaches the roll", "scripts/rnd_rules.gd", '	var mod := int(a.hit) + int(a.get("inspired", 0))', '	var mod := int(a.hit)'),
 ("the song's bonus is never used up", "scripts/rnd_rules.gd", "	a.inspired = 0\n	var total := r + mod", "	var total := r + mod"),
 ("the bard hits as hard as the others", "scripts/rnd_rules.gd", '	a.dn = int(state.cfg.bard_dmg_sides) if str(a.cls) == "bard" else int(state.cfg.pc_dmg_sides)', '	a.dn = int(state.cfg.pc_dmg_sides)'),
 ("the bard sings to himself", "scripts/rnd_rules.gd", '		if id != me and str(o.kind) == "pc"', '		if str(o.kind) == "pc"'),
 ("the song goes to the paid DM", "scripts/rnd_table.gd", "		var local := str(b.beat) in LOCAL_BEATS", "		var local := false"),
 ("the song works outside a fight", "scripts/rnd_rules.gd", '	if not bool(state.flags.fight):\n		return "the song is for a fight"', '	if false:\n		return "the song is for a fight"'),
 ("the song re-inspires someone already inspired", "scripts/rnd_rules.gd", '		if id != me and str(o.kind) == "pc" and bool(o.alive) and int(o.get("inspired", 0)) == 0', '		if id != me and str(o.kind) == "pc" and bool(o.alive)'),
 ("a typed name is renamed on pick", "scripts/rnd_rules.gd", '	if bool(a.get("auto_name", false)):', '	if true:'),
 ("a picked hero keeps the old body", "scripts/rnd_room_view.gd", "(str(_actors[id].cls) != str(a.cls) or int(_actors[id].look) != Growth.look_of(a)):", "false:"),
 # Marks a player can read, and a tester's saves (Dec 24 2026)
 ("a mark still to earn looks like tonight's", "scripts/hero_growth.gd", '(1.0 if what == "new" else 0.72)', '1.0'),
 ("the marks of a rank run into the next one", "scripts/hero_growth.gd", 'var wide := 0.8 ', 'var wide := 0.0 '),
 # The interface (Jan 1 2027)
 ("paper gets the room's pale words", "scripts/ui.gd", '"paper": [PAPER_INK, PAPER_DIM, WINE]', '"paper": [INK, DIM, ACCENT]'),
 ("a long word splits on the seal", "scripts/ui.gd", 'ok = ok and (one[0] == sub or ', 'ok = ok and (true or '),
 ("a wide button has long stitches", "scripts/ui_piece.gd", 'var n := maxi(1, roundi(a.distance_to(b) / STITCH))', 'var n := 6'),
 ("words on a lit button stay pale", "scripts/ui.gd", 't.set_color(c, "Lit", lit_ink)', 't.set_color(c, "Lit", ink())'),
 ("a seasoned look needs one rank more", "scripts/rnd_growth.gd", 'n >= LOOK_AT[0]', 'n > LOOK_AT[0]'),
 # Squeezed paint in a finished build (Dec 24 2026)
 ("a squeezed file is never opened", "scripts/small_paint.gd", 'if FileAccess.file_exists(path + EXT):', 'if false:'),
 ("a damaged paint file stops the game", "scripts/rnd_town.gd", 't if t != null else Small.plain(k)', 't'),
 ("a paint file's size is taken on trust", "scripts/small_paint.gd", 'if n == 0 or b.decode_u32(12) != n or b.slice(16, 20) != ZSTD:', 'if b.slice(16, 20) != ZSTD:'),
 ("the build check takes any picture for the right one", "tools/town/open_paint.gd", 'return "" if i.get_data() == was.get_data() else "is not the same picture"', 'return ""'),
 ("the paint is stored raw after all", "scripts/small_paint.gd", 'raw.compress(FileAccess.COMPRESSION_ZSTD)', 'raw'),
 # The outfit follows the look you earned (Dec 24 2026)
 ("every hero wears the middle outfit forever", "scripts/rnd_town.gd", '["1", "", "3"][clampi(look, 1, 3) - 1]', '["", "", ""][clampi(look, 1, 3) - 1]'),
 ("a look out of range has no body", "scripts/rnd_town.gd", '[clampi(look, 1, 3) - 1]', '[look - 1]'),
 ("the body keeps last night's outfit", "scripts/rnd_room_view.gd", " or int(_actors[id].look) != Growth.look_of(a)):", "):"),
 ("your own sleeve never changes", "scripts/rnd_room_view.gd", 'str(FIST.get(cls, FIST["knight"])), look)', 'str(FIST.get(cls, FIST["knight"])), 2)'),
 ("the sleeve you see waits for a new weapon", "scripts/rnd_room_view.gd", 'a.get("hand", ""), Growth.look_of(a)]) if show', 'a.get("hand", ""), 0]) if show'),
 ("a grand hero forgets how to hold a weapon", "scripts/rnd_town.gd", 'return body_name.rstrip("13")', 'return body_name.rstrip("1")'),
 ("the night's card shows the old outfit", "scripts/hero_growth.gd", 'str(night.cls), int(night.look_to)', 'str(night.cls), int(night.look_from)'),
 ("the lobby's button shows the plain picture", "scripts/hero_tile.gd", 'Town.portrait(str(h.cls), look)', 'Town.portrait(str(h.cls))'),
 # Slice 2 fix: a phone gone on its own turn (Dec 22 2026)
 ("a gone phone's turn never passes", "scripts/rnd_table.gd", "	if _away_wait < away_pass:\n		return", "	if true:\n		return"),
 ("the turn passes the moment a phone drops", "scripts/rnd_table.gd", "	if _away_wait < away_pass:\n		return", "	if false:\n		return"),
 ("a human DM's table passes turns by itself", "scripts/rnd_table.gd", '	if not solo and str(state.dm) == "robot":', "	if not solo:"),
 ("the wait doesn't start over when the phone comes back", "scripts/rnd_table.gd", "	if who != _away_for:\n		_away_for = who\n		_away_wait = 0.0", "	if who != _away_for and who != \"\":\n		_away_for = who"),
 ("a phone gone in the opening holds the table", "scripts/rnd_table.gd", '		elif state.phase == "opening":', '		elif false:'),
 # Slice 2: remote play + host handoff (Dec 21 2026)
 ("a friend far away may sit down mid-game", "scripts/rnd_relay.gd", '	return invites and str(table.state.phase) == "lobby"', '	return invites'),
 ("invites off still lets strangers in", "scripts/rnd_relay.gd", '	return invites and str(table.state.phase) == "lobby"', '	return str(table.state.phase) == "lobby"'),
 ("a returning remote seat is shut out", "scripts/rnd_relay.gd", 'str(msg.get("role", "player"))) != "":', 'str(msg.get("role", "player"))) == "never":'),
 # PR #4 review fixes (Dec 22 2026)
 ("a known key in another role passes the relay's door", "scripts/rnd_relay.gd", 'table.seat_by_key(str(msg.get("token", "")), str(msg.get("role", "player"))) != ""', 'table.seats.values().any(func(s): return str(s.token) == str(msg.get("token", "")))'),
 ("the checkpoint forgets that invites are off", "scripts/rnd_table.gd", '	t.invites = bool(d.get("invites", true))', '	pass'),
 ("the checkpoint never carries the invite switch", "scripts/rnd_table.gd", '"remote": remote,\n		"invites": invites,', '"remote": remote,'),
 ("a silent host on an open line is never missed", "scripts/rnd_guest.gd", '	if _silent >= QUIET_AFTER and _lost_at < 0:', '	if false:'),
 ("this phone's own sleep counts as the host's silence", "scripts/rnd_guest.gd", '	_silent += minf(dt, 0.5)', '	_silent += dt'),
 ("a heartbeat doesn't reset the wait", "scripts/rnd_guest.gd", '	_silent = 0.0\n	if t in', '	if t in'),
 ("a host frozen before its first heartbeat is never missed", "scripts/rnd_guest.gd", '	if not direct:\n		return', '	if true:\n		return'),
 ("a seat keeps knocking at a sleeping table", "scripts/rnd_guest.gd", '	if code in FINAL:', '	if code == 4001:'),
 ("the table wakes its room by itself", "scripts/rnd_relay.gd", '	table.changed.connect(func(): _dirty = true)', '	table.changed.connect(play_on)'),
 ("the host key goes in the URL", "scripts/rnd_relay.gd", '?as=host" % [ws_base(base), code]', '?as=host&key=%s" % [ws_base(base), code, key]'),
 ("the takeover key goes in the URL", "scripts/rnd_net.gd", '?as=claim" % [Relay.ws_base(server_base()), code]', '?as=claim&heir=%s" % [Relay.ws_base(server_base()), code, str(client.token)]'),
 ("a claim sends the seat key itself", "scripts/rnd_net.gd", '"seat": Table.seat_proof(my_role, str(client.token)),', '"seat": str(client.token),'),
 # The browser's own save store (Dec 23 2026, Vig's play test of build 67)
 ("a save never reaches the browser's own store", "scripts/save_game.gd", "		_box.put(target.get_file(), text)\n", "		pass\n"),
 ("an old copy in the browser beats a newer file", "scripts/save_game.gd", '	if boxed.is_empty() or _newer(filed, boxed):', "	if false:"),
 ("two saves from before the counter: the store always wins", "scripts/save_game.gd", '	if _seq_of(a) == 0 and _seq_of(b) == 0:', '	if false:'),
 ("the time decides even between counted saves", "scripts/save_game.gd", '	if _seq_of(a) == 0 and _seq_of(b) == 0:', '	if true:'),
 ("an uncounted save's time beats a counted one", "scripts/save_game.gd", '	if _seq_of(a) == 0 and _seq_of(b) == 0:', '	if _seq_of(a) == 0 or _seq_of(b) == 0:'),
 ("the clock decides which save is newer", "scripts/save_game.gd", '	return int(d.get("_seq", 0))', '	return int(d.get("_saved_at", 0))'),
 ("every save has the same number", "scripts/save_game.gd", ' if _box != null else 0) + 1', ' if _box != null else 0)'),
 ("the store is not told what only the file knows", "scripts/save_game.gd", '		_box.put(target.get_file(), FileAccess.get_file_as_string(target))', '		pass'),
 ("only the store hears of a clear", "scripts/save_game.gd", '	_put_file(path, text)\n', '	pass\n'),
 ("a clear note is offered as a run", "scripts/save_game.gd", '	return FileAccess.file_exists(path) and not bool(_raw(path).get("_cleared", false))', '	return FileAccess.file_exists(path)'),
 ("the newer save in the browser is ignored", "scripts/save_game.gd", "		_take_newer(target, str(_box.text(target.get_file())))", "		pass"),
 ("a cleared run comes back", "scripts/save_game.gd", '	_box.put(path.get_file(), text)', '	pass'),
 ("playing on never wakes the room", "scripts/rnd_relay.gd", '	if status == "asleep":\n		_wake = true', '	if false:\n		_wake = true'),
 ("a redial wakes a sleeping table", "scripts/rnd_relay.gd", '"wake": "1" if _wake else ""', '"wake": "1"'),
 ("the host never says it wakes the table", "scripts/rnd_relay.gd", '"wake": "1" if _wake else ""', '"wake": ""'),
 ("a phone that joins again can't take the table over", "scripts/rnd_net.gd", '	var kept := Client.recall("heir:" + remote_code, my_role) if remote_code != "" else ""', '	var kept := ""'),
 ("a phone without its seat key may take the table over", "scripts/rnd_net.gd", '	if str(client.token) == "" or str(client.token) != Client.recall("code:" + remote_code, my_role):', '	if false:'),
 ("a Wi-Fi player can't come back by the code", "scripts/rnd_client.gd", '		remember("code:" + by_code, role, token) ', '		pass #'),
 ("a phone hosts a table it has no seat at", "scripts/rnd_net.gd", '	return t if t.seat_by_key(token, role) != "" else null', '	return t'),
 ("a phone doesn't hang up when the session is over", "scripts/rnd_guest.gd", '	if t == "over":', '	if false:'),
 ("a browser seat is listed as one that could host", "scripts/rnd_table.gd", 'in ["player", "dm"] and bool(seats[id].get("app", false)):\n			out', 'in ["player", "dm"]:\n			out'),
 ("the seat key itself goes to the room", "scripts/rnd_table.gd", '	return ("%s:%s" % [role, token]).sha256_text()', '	return "%s:%s" % [role, token]'),
 ("a proof says nothing about the role", "scripts/rnd_table.gd", '	return ("%s:%s" % [role, token]).sha256_text()', '	return token.sha256_text()'),
 ("a new seat is not saved before it hears about it", "scripts/rnd_table.gd", '		sat.emit()\n', ''),
 ("a phone keeps knocking at a finished table", "scripts/rnd_guest.gd", 'const FINAL := {4001: OVER, 4002: ASLEEP, 4004: NO_TABLE}', 'const FINAL := {4002: ASLEEP}'),
 ("the takeover key is never kept", "scripts/rnd_client.gd", '				_keep_heir()', '				pass'),
 ("the table screen learns the heir key", "scripts/rnd_table.gd", 'str(seats[seat].role) in ["player", "dm"] and bool(seats[seat].get("app", false))', 'bool(seats[seat].get("app", false))'),
 ("a browser seat learns the heir key", "scripts/rnd_table.gd", 'str(seats[seat].role) in ["player", "dm"] and bool(seats[seat].get("app", false))', 'str(seats[seat].role) in ["player", "dm"]'),
 ("the heir key is lost in the checkpoint", "scripts/rnd_table.gd", '	t.remote = d.get("remote", {})', '	t.remote = {}'),
 ("the server's table link is not recognised", "scripts/title.gd", '	if q.has("t") and str(q["t"]).length() == 6 and origin.begins_with("http"):', '	if false:'),
 ("whisper leaks to everyone", "scripts/rnd_rules.gd", 'if vis == "all" or role == "dm" or (role == "player" and vis == "seat:" + seat):', 'if true:'),
 ("unseen skeletons sent to phones/TV", "scripts/rnd_rules.gd", 'if role != "dm" and a.kind == "mob" and not bool(a.seen):', 'if false:'),
 ("secret + bag sent to every seat", "scripts/rnd_rules.gd", '		if role == "dm" or id == me:\n			c["inv"]', '		if true:\n			c["inv"]'),
 ("action ids not remembered (resend applies twice)", "scripts/rnd_rules.gd", '	if aid != "" and state.done.has(aid):', '	if false:'),
 ("TV may start / change the DM", "scripts/rnd_rules.gd", '	if role == "tv":\n		err = "the table screen only watches"\n	elif t in', '	if t in', '	if not role in ["dm", "player"]:\n		return "not allowed"\n	if t == "tone":', '	if false:\n		return "not allowed"\n	if t == "tone":'),
 ("a guest phone may start the table", "scripts/rnd_rules.gd", '	if not from_host and role != "dm":\n		return "only the host or the dungeon master can start"', '	if false:\n		return "only the host or the dungeon master can start"'),
 ("a private seat's key works for another role (TV rejoin leak)", "scripts/rnd_table.gd", ' and str(seats[id].token) == token and str(seats[id].role) == role:', ' and str(seats[id].token) == token:'),
 ("a screen adopts and draws a seat of another role", "scripts/rnd_client.gd", '			if str(msg.get("role", role)) != role:', '			if false:', '			if v is Dictionary and not wrong_seat and str(v.get("role", role)) == role:', '			if v is Dictionary:'),
 ("anyone may act on any turn", "scripts/rnd_rules.gd", '	if active(state) != me:\n		return "not your turn"', '	if false:\n		return "not your turn"'),
 ("move allowance ignored", "scripts/rnd_rules.gd", "	var r := reach(state, me, int(state.moves))\n	if not r.has(goal)", "	var r := reach(state, me, 99)\n	if not r.has(goal)"),
 ("personality changes a die", "scripts/rnd_table.gd", '		var human: bool = state.dm == "human"', '		var human: bool = state.dm == "human"\n		if str(state.persona) == "enabler":\n			Rules.roll(state, 20)'),
 ("seat key ignored on rejoin", "scripts/rnd_table.gd", '		if token != "" and str(seats[id].token) == token and str(seats[id].role) == role:', '		if false:'),
 ("seat keys from the dice seed", "scripts/rnd_table.gd", '	t._rng.randomize()                              # seat keys', '	t._rng.seed = game_seed                              # seat keys'),
 ("dice state lost on restore", "scripts/rnd_table.gd", '	t.state = d.get("state", {})\n', '	t.state = d.get("state", {})\n	t.state.rng = 1\n'),
 ("second DM allowed", "scripts/rnd_table.gd", '				if seats[id].role == "dm":\n					outbox.emit(peer, {"t": "refused", "why": "This table already', '				if false:\n					outbox.emit(peer, {"t": "refused", "why": "This table already'),
 ("TV can win the host election", "scripts/rnd_election.gd", '	if not bool(c.get("can_host", false)):\n		return -1', '	if false:\n		return -1'),
 ("QR format bits wrong", "scripts/rnd_qr.gd", "^ 0x5412", "^ 0x5413"),
 ("a skeleton stands in sight of the start", "scripts/rnd_rules.gd", '	"#3.P...#..m.x#",', '	"#3.P.m.#....x#",'),
 ("robot line too long", "scripts/rnd_narrator.gd", '"listen_fail": ["Water. Your own breath. Nothing else, yet."', '"listen_fail": ["Water. Your own breath. Nothing else, yet. ' + "And then a very long sentence that keeps going past what a phone can show at a glance." + '"'),
 ("solo meets two skeletons", "scripts/rnd_rules.gd", '		state.actors.erase("mob_warrior")', '		pass'),
 ("live DM lines skip the phone's cleaning", "scripts/rnd_narrator.gd", '				lines = clean(answer.get("lines", []), ctx, 3 if beat == "opening" else MAX_LINES)', '				lines = answer.get("lines", [])'),
 ("a made-up number from the live DM is shown", "scripts/rnd_narrator.gd", '			if made_up_number(line, ctx):', '			if false:'),
 ("a name hides a made-up thing on the phone", "scripts/rnd_narrator.gd", 'off_room.search(line) != null', 'off_room.search(line.replace(str(ctx.get("who", "~")), " ")) != null'),
 ("a name hides a banned word on the phone", "scripts/rnd_narrator.gd", 'banned.search(line) != null', 'banned.search(line.replace(str(ctx.get("who", "~")), " ")) != null'),
 ("an answer waiting its turn is not saved", "scripts/rnd_table.gd", '		if not _closed and not _narrating and not _slots.is_empty():', '		if false:'),
 ("only plain digits count as numbers on the phone", "scripts/rnd_narrator.gd", 'digits.compile("\\\\p{N}+")', 'digits.compile("[0-9]+")'),
 ("only decimal digits count as numbers on the phone", "scripts/rnd_narrator.gd", 'digits.compile("\\\\p{N}+")', 'digits.compile("\\\\p{Nd}+")'),
 ("the damage may be said twice on the phone", "scripts/rnd_narrator.gd", 'if runs.size() > 1 or dmg == 0', 'if dmg == 0'),
 ("anything may stand before the damage on the phone", "scripts/rnd_narrator.gd", 'return not _finds(BEFORE, before) or ', 'return '),
 ("a sign before the damage is ignored on the phone", "scripts/rnd_narrator.gd", ' or _finds(SIGNED, before)', ''),
 ("anything may stand after the damage on the phone", "scripts/rnd_narrator.gd", ' or not _finds(AFTER, after)', ''),
 ("a scale after the damage is ignored on the phone", "scripts/rnd_narrator.gd", ' or _finds(SCALED, after)', ''),
 ("numbers in words are kept on the phone", "scripts/rnd_narrator.gd", '_finds(WORDS, line) or ', ''),
 ("Roman numbers are kept on the phone", "scripts/rnd_narrator.gd", '_finds(ROMAN, line) or ', ''),
 ("small number words are kept on the phone", "scripts/rnd_narrator.gd", ' or _finds(SMALL_AS_AMOUNT, line)', ''),
 ("the line is cut before it is checked", "scripts/rnd_narrator.gd", 'line = " ".join(line.split(" ", false))', 'line = " ".join(line.split(" ", false)).left(MAX_CHARS)'),
 ("lines on their way are lost on a restart", "scripts/rnd_table.gd", 'for p in d.get("pending", []):', 'for p in []:'),
 ("a line that had arrived loses its words on a restart", "scripts/rnd_table.gd", '		if bool(p.ready):', '		if false:'),
 ("a late line reaches the next session", "scripts/rnd_net.gd", '		table.close() ', '		pass '),
 ("live DM lines are not cut to two", "scripts/rnd_narrator.gd", '			if out.size() >= most:\n				break', '			if false:\n				break'),
 ("the phone keeps asking a server that said no", "scripts/rnd_narrator.gd", '				_rest_until = int(now.call()) + (rest_cap_ms if code == 402 else rest_error_ms)', '				pass'),
 ("over the cap rests no longer than a dead line", "scripts/rnd_narrator.gd", '(rest_cap_ms if code == 402 else rest_error_ms)', '(rest_error_ms)'),
 ("no authored line when the server fails", "scripts/rnd_narrator.gd", '				covered = true\n				fallback.request(beat, ctx, persona, done)\n			else:', '				covered = true\n			else:'),
 ("everything in a beat is sent to the server", "scripts/rnd_narrator.gd", '		for k in SEND:\n			if ctx.has(k):', '		for k in ctx:\n			if ctx.has(k):'),
 ("a transport that answers twice is heard twice", "scripts/rnd_narrator.gd", '			if once.done:\n				return', '			if false:\n				return'),
 ("late lines are never sent on to the seats", "scripts/rnd_table.gd", '		if not _narrating:\n			_broadcast()', '		if false:\n			_broadcast()'),
 ("late lines are spoken in the order they arrive", "scripts/rnd_table.gd", '		var slot: Dictionary = _slots.pop_front()', '		var slot: Dictionary = _slots.pop_back()'),
 ("a human DM's prompt cards call the paid server", "scripts/rnd_table.gd", '		_ask(prompts if human or rest or local else narrator, str(b.beat)', '		_ask(prompts if rest or local else narrator, str(b.beat)'),
 ("the lobby says LIVE when it is not", "scripts/rnd_table.gd", '	v["live"] = live_dm()', '	v["live"] = true'),
 ("ending never reached (leave ignored)", "scripts/rnd_rules.gd", '			state.ending = "cleared" if mobs(state).is_empty() else "slipped"', '			pass'),
 # Heroes that grow (Dec 24 2026)
 ("marks from a phone aren't capped", 'scripts/rnd_growth.gd', 'clampi(int(n), 0, TOP)', 'int(n)'),
 ('unknown heroes get in', 'scripts/rnd_growth.gd', '\tif heroes is Dictionary:\n\t\tfor cls in classes:\n\t\t\tif heroes.has(cls):', '\tif heroes is Dictionary:\n\t\tfor cls in heroes:\n\t\t\tif true:'),
 ('anything teaches as much as what you carry', 'scripts/rnd_growth.gd', 'CARRIED if str(a.get("hand", "")) == skill else OTHER', 'CARRIED'),
 ('a lost night costs nothing', 'scripts/rnd_growth.gd', 'int(ceil(n / 2.0)) if fallen else n', 'n'),
 ('a lost night rounds down', 'scripts/rnd_growth.gd', 'int(ceil(n / 2.0)) if fallen', 'int(n / 2.0) if fallen'),
 ('a new hero never catches up faster', 'scripts/rnd_growth.gd', 'var extra := mini(mini(n, room), TOP - int(before[s]) - n)', 'var extra := 0'),
 ('the doubling overshoots the leader', 'scripts/rnd_growth.gd', '\t\troom -= extra\n', '\t\tpass\n'),
 ('ranks work without carrying the thing', 'scripts/rnd_growth.gd', ' if str(a.get("hand", "")) == skill else 0', '\n\t'),
 ('hearing a night twice can take marks away', 'scripts/rnd_growth.gd', 'a[s] = maxi(int(a[s]), int(b[s]))', 'a[s] = int(b[s])'),
 ("a phone can swap its hero's marks after START", 'scripts/rnd_rules.gd', '\tif state.phase != "lobby":\n\t\treturn\n\tstate["recs"]', '\tstate["recs"]'),
 ('the others see your marks', 'scripts/rnd_rules.gd', '\t\t\tif a.kind == "pc":\n\t\t\t\tc["rec"]', '\t\t\tpass\n\t\tif true:\n\t\t\tif a.kind == "pc":\n\t\t\t\tc["rec"]'),
 ("everyone gets everyone's night", 'scripts/rnd_rules.gd', 'state.get("growth", {}).get(seat, {}).duplicate(true) if role == "player" else {}', 'state.get("growth", {}).duplicate(true)'),
 ("a shut door stops a grown party's skeletons", 'scripts/rnd_rules.gd', '\tif target != "" and _shove_door(state, me, target):', '\tif false:'),
 ("a jammed door doesn't hold", 'scripts/rnd_rules.gd', 'or bool(state.flags.get("jam", false)) ', ''),
 ('skeletons always shove doors', 'scripts/rnd_rules.gd', 'or int(state.get("tough", 0)) < int(state.cfg.get("door_at", 99))', ''),
 ('the cellar never answers', 'scripts/rnd_rules.gd', '\t_toughen(state, heroes(state))\n', '\tpass\n'),
 ('guarding can drop the knight', 'scripts/rnd_rules.gd', 'if half > 0 and int(k.hp) > takes:', 'if half > 0:'),
 ('she guards from anywhere', 'scripts/rnd_rules.gd', 'Growth.has_move(state.actors[id], "knight") and adjacent(state.actors[id], state.actors[who])', 'Growth.has_move(state.actors[id], "knight")'),
 ('a spark goes through walls', 'scripts/rnd_rules.gd', '\\\n\t\tand los(s, int(a.x), int(a.y), int(m.x), int(m.y)) else ""', 'else ""'),
 ('a new mage sparks', 'scripts/rnd_rules.gd', 'far and Growth.has_move(a, "mage")', 'far and str(a.cls) == "mage"'),
 ('a spark hits like a blow', 'scripts/rnd_rules.gd', 'if far and Growth.look_of(a) < 3:', 'if false:'),
 ('backstab needs no friend', 'scripts/rnd_rules.gd', 'if Growth.has_move(a, "rogue") and _friend_beside(state, from, d):', 'if Growth.has_move(a, "rogue"):'),
 ("a full skill uses up the doubling", 'scripts/rnd_growth.gd', 'var extra := mini(mini(n, room), TOP - int(before[s]) - n)', 'var extra := mini(n, room)'),
 ("the extra swing is a whole action", 'scripts/rnd_rules.gd', '		state["swing"] = true ', '		state.acted = false #'),
 ("the extra swing is never used up", 'scripts/rnd_rules.gd', '	state.acted = true\n	state["swing"] = false\n', '	state.acted = true\n'),
 ("an unused swing goes to the next hero", 'scripts/rnd_rules.gd', '	state["again"] = false\n	state["swing"] = false\n', '	state["again"] = false\n'),
 ("the button hides the extra swing", 'scripts/rnd_rules.gd', 'not bool(view.acted) or bool(view.get("swing", false))', 'not bool(view.acted)'),
 ("the phone thinks every door is shut", 'scripts/rnd_rules.gd', '{"door": bool(s.get("door", false)), "fight"', '{"door": false, "fight"'),
 ('follow through never ends', 'scripts/rnd_rules.gd', 'and not bool(state.get("again", false)) and not mobs', 'and not mobs'),
 ('the second verse lasts all night', 'scripts/rnd_rules.gd', '\tstate.actors[id]["step_up"] = 0\n', '\tpass\n'),
 ('a hero can stop on a skeleton', 'scripts/rnd_rules.gd', '\tfor n in past:\n\t\tout.erase(n)\n', '\tpass\n'),
 ('every blow is dodged', 'scripts/rnd_rules.gd', '\t\td["dodged"] = true\n', '\t\tpass\n'),
 ('the DM gives marks all night', 'scripts/rnd_rules.gd', '\t\t\tstate["dm_marked"] = true\n', '\t\t\tpass\n'),
 ("quick fingers don't help", 'scripts/rnd_rules.gd', 'state.acted = Growth.using(a, "lockpick") < 1', 'state.acted = true'),
 ('the card forgets the new move', 'scripts/hero_growth.gd', '\tif to > int(night.look_from):', '\tif false:'),
 ("a finished night isn't kept", 'scripts/rnd_client.gd', '\t\t\t\t\tgrew.emit(str(night.get("cls", "")), night.after)', '\t\t\t\t\tpass'),
 ('the profile is replaced, not added to', 'scripts/rnd_net.gd', '\tprofile["heroes"] = all', '\tprofile = {"heroes": all}'),
]
def run():
    env = dict(os.environ, XDG_DATA_HOME=tempfile.mkdtemp())
    try:
        out = subprocess.run(["godot", "--headless", "--path", R, "--script", "tests/run_tests.gd"], capture_output=True, text=True, timeout=120, env=env).stdout
    except subprocess.TimeoutExpired:
        return ["(test run hung: counts as red)"]
    fails = [l.split()[1] for l in out.splitlines() if l.startswith("FAIL ")]
    if "SCRIPT ERROR" in out and not fails: fails = ["(script error)"]
    if not any(l.startswith("ALL PASS") or l.startswith("FAILED") for l in out.splitlines()) and not fails: fails = ["(no result line)"]
    return fails
base = run()
print("baseline:", "GREEN" if not base else base)
bad = 0
for m in MUTS:
    name, f, old, new = m[:4]
    p = os.path.join(R, f); src = open(p).read()
    if src.count(old) != 1 or (len(m) > 4 and src.count(m[4]) != 1):
        print("SKIP (pattern count %d): %s" % (src.count(old), name)); bad += 1; continue
    cut = src.replace(old, new)
    if len(m) > 4: cut = cut.replace(m[4], m[5])
    open(p, "w").write(cut)
    try:
        fails = run()
    finally:
        open(p, "w").write(src)
    print(("RED  " if fails else "STILL GREEN  ") + name + " -> " + ", ".join(fails))
    if not fails: bad += 1
print("after restore:", "GREEN" if not run() else "NOT GREEN")
print("MUTATIONS", "ALL CAUGHT (%d)" % len(MUTS) if not bad else "NOT CAUGHT: %d" % bad)
sys.exit(1 if bad else 0)
