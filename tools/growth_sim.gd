extends SceneTree
## Simulated games for heroes that grow: does the cellar stay about as hard as it is for new heroes?
## godot --headless --path . --script tools/growth_sim.gd -- [games per line] [tough_hp_pct]
## Every seat is played by the honest bot (rnd_bot.gd). Prints, per party size and level of growth, how often the
## party cleared the cellar, how often everyone fell, and heroes lost per game. Then how fast heroes grow: the
## same party playing night after night, always carrying the same thing.
const Rules = preload("res://scripts/rnd_rules.gd")
const Table = preload("res://scripts/rnd_table.gd")
const Client = preload("res://scripts/rnd_client.gd")
const Bot = preload("res://scripts/rnd_bot.gd")
const Growth = preload("res://scripts/rnd_growth.gd")
const CLS := ["knight", "mage", "rogue", "barbarian", "bard"]
const HANDS := ["blade", "torch", "lockpick", "empty"]
## marks in what the hero carries, and in everything else
const LEVELS := {"new": [0, 0], "one good night": [3, 0], "seasoned": [8, 3], "grand": [15, 8], "everything": [15, 15],
	"one grand": []}                                              # the first hero grand, the others new


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var games := int(a[0]) if a.size() > 0 else 300
	var cfg := {}
	if a.size() > 1:
		cfg = {"tough_hp_pct": int(a[1])}
	print("games per line: %d  %s" % [games, cfg])
	for size in [1, 2, 3, 4]:
		for lv in LEVELS:
			_line(size, lv, games, cfg)
	for size in [1, 4]:
		_nights(size, games / 4)
	quit()




## One night with these heroes; returns the table when it is over.
func _night(sd: int, cls: Array, hands: Array, recs: Array, cfg: Dictionary) -> RefCounted:
	var size := cls.size()
	var t: RefCounted = Table.open(sd, cfg, size == 1)
	var cs: Array = []
	t.outbox.connect(func(p: int, m: Dictionary): cs[p].on_msg(m))
	for i in size:
		var c: RefCounted = Client.new()
		c.persist = false
		cs.append(c)
		c.heroes = {cls[i]: recs[i]}
		c.send.connect(func(m: Dictionary): t.handle(i, m))
		c.hello()
	for again in 2:                                                  # a taken hero frees up as the others pick theirs
		for i in size:
			cs[i].act({"t": "pick", "cls": cls[i]})
	cs[0].act({"t": "start"})
	for n in 400:
		if t.state.phase == "ended":
			break
		if Rules.mob_turn_due(t.state):
			t.tick(2.0)
			continue
		var moved := false
		for i in size:
			var act: Dictionary = Bot.next_action(cs[i].view, hands[i])
			if not act.is_empty():
				cs[i].act(act)
				moved = true
				break
		if not moved:
			break
	return t


func _line(size: int, lv: String, games: int, cfg: Dictionary) -> void:
	var won := 0
	var fell := 0
	var lost := 0
	for g in games:
		var cls: Array = []
		var hands: Array = []
		var recs: Array = []
		for i in size:
			cls.append(CLS[(g + i) % 5])
			hands.append(HANDS[(g / 5 + i) % 4])
			var m: Array = LEVELS[lv] if lv != "one grand" else (LEVELS["grand"] if i == 0 else LEVELS["new"])
			var rec := {}
			for s in HANDS:
				rec[s] = m[0 if s == hands[i] else 1]
			recs.append(rec)
		var t := _night(g * 7919 + size, cls, hands, recs, cfg)
		won += int(t.state.ending == "cleared")
		fell += int(t.state.ending == "fallen")
		lost += size - Rules.heroes(t.state, true).size()
	print("%d hero%s  %-15s cleared %5.1f%%  all fell %5.1f%%  heroes lost %.2f" % [size, "  " if size == 1 else "es", lv,
		100.0 * won / games, 100.0 * fell / games, float(lost) / games])


func _nights(size: int, runs: int) -> void:
	const N := 10
	var look := PackedFloat32Array()
	var ranks := PackedFloat32Array()
	look.resize(N)
	ranks.resize(N)
	for g in runs:
		var cls: Array = []
		var hands: Array = []
		var recs: Array = []
		for i in size:
			cls.append(CLS[(g + i) % 5])
			hands.append(HANDS[(g / 5 + i) % 4])
			recs.append(Growth.fresh())
		for n in N:
			var t := _night(g * 104729 + n * 31, cls, hands, recs, {})
			for i in size:
				recs[i] = t.state.growth.get("s%d" % (i + 1), {}).get("after", recs[i])
				look[n] += float(Growth.look(recs[i])) / (runs * size)
				ranks[n] += float(Growth.ranks_total(recs[i])) / (runs * size)
	print("%d hero%s, night by night: ranks %s" % [size, "" if size == 1 else "es", ", ".join(Array(ranks).map(func(x): return "%.1f" % x))])
	print("%d hero%s, night by night: look  %s" % [size, "" if size == 1 else "es", ", ".join(Array(look).map(func(x): return "%.1f" % x))])
