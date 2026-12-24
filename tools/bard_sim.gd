extends SceneTree
## Is the bard fair? Plays the same seeded tables twice with the rules bot: once with the usual
## heroes, once with one seat picking the bard instead, and compares how often the party wins.
## Usage: godot --headless --path . --script tools/bard_sim.gd -- [games per party size, default 400]
## Last line: BARD SIM PASS (the bard party wins no more often than the usual party, within 2 points)
## or BARD SIM FAIL.

const Rules = preload("res://scripts/rnd_rules.gd")
const Table = preload("res://scripts/rnd_table.gd")
const Client = preload("res://scripts/rnd_client.gd")
const Bot = preload("res://scripts/rnd_bot.gd")
const HANDS := ["blade", "torch", "lockpick", "empty"]


func _initialize() -> void:
	var n := 400
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			n = int(a)
	var ok := true
	print("players | usual party: won, avg heroes standing | with the bard: won, avg standing, songs/game")
	for players in [1, 2, 3, 4]:
		var base := _run(players, n, false)
		var bard := _run(players, n, true)
		print("%d       | %5.1f%%, %.2f                     | %5.1f%%, %.2f, %.1f" % [players, base.win * 100.0, base.standing,
			bard.win * 100.0, bard.standing, bard.songs])
		if bard.win > base.win + 0.02:
			ok = false
	print("BARD SIM PASS (the bard party wins no more often than the usual party, within 2 points)" if ok else "BARD SIM FAIL")
	quit(0 if ok else 1)


func _run(players: int, n: int, with_bard: bool) -> Dictionary:
	var won := 0
	var standing := 0
	var songs := 0
	for g in n:
		var t: RefCounted = Table.open(7000 + g, {}, false)
		var cs: Array = []
		for i in players:
			var c: RefCounted = Client.new()
			c.persist = false
			c.role = "player"
			c.player_name = "P%d" % i
			var peer := i
			c.send.connect(func(m: Dictionary): t.handle(peer, JSON.parse_string(JSON.stringify(m))))
			cs.append(c)
		t.outbox.connect(func(peer: int, msg: Dictionary):
			if peer < cs.size():
				cs[peer].on_msg(JSON.parse_string(JSON.stringify(msg))))
		for c in cs:
			c.hello()
		if with_bard:
			cs[players - 1].act({"t": "pick", "cls": "bard"})
		cs[0].act({"t": "start"})
		var steps := 0
		while t.state.phase != "ended" and steps < 600:
			steps += 1
			if Rules.mob_turn_due(t.state):
				t.tick(t.mob_delay + 0.1)
				continue
			var moved := false
			for i in cs.size():
				var a: Dictionary = Bot.next_action(cs[i].view, HANDS[i % HANDS.size()])
				if not a.is_empty():
					if str(a.t) == "song":
						songs += 1
					cs[i].act(a)
					moved = true
					break
			if not moved:
				break
		if str(t.state.ending) in ["cleared", "slipped"]:
			won += 1
		standing += Rules.heroes(t.state, true).size()
	return {"win": float(won) / n, "standing": float(standing) / n, "songs": float(songs) / n}
