extends SceneTree
## Saves for a play tester who can't play eight nights to see a grand hero. Nothing in them is typed by hand: the honest bot
## (rnd_bot.gd) plays whole nights with the real rules until every hero has the look, the game's own code keeps what they learned
## and writes both files, and the run stops on the player's turn with a skeleton in reach.
## godot --headless --path . --script tools/play_saves.gd      -> docs/play_saves/{seasoned,grand}/{profile,run}.json
## In the app they are user://profile.json and user://run.json. In a browser: IndexedDB "saves:" + the page's path, store "s", keys
## "profile.json" and "run.json", each the file's text. Put both in with the game closed, open it, and press CONTINUE.
const Rules = preload("res://scripts/rnd_rules.gd")
const Table = preload("res://scripts/rnd_table.gd")
const Client = preload("res://scripts/rnd_client.gd")
const Bot = preload("res://scripts/rnd_bot.gd")
const Growth = preload("res://scripts/rnd_growth.gd")
const OUT := "res://docs/play_saves"
const HAND := {"knight": "blade", "mage": "torch", "rogue": "lockpick", "barbarian": "blade", "bard": "torch"}


func _init() -> void:
	_run.call_deferred()


## A solo night to its end; what this hero knows afterwards.
func _night(sd: int, cls: String, rec: Dictionary) -> Dictionary:
	var t: RefCounted = Table.open(sd, {}, true)
	var c: RefCounted = Client.new()
	c.persist = false
	t.outbox.connect(func(_p: int, m: Dictionary): c.on_msg(m))
	c.heroes = {cls: rec}
	c.send.connect(func(m: Dictionary): t.handle(0, m))
	c.hello()
	c.act({"t": "pick", "cls": cls})
	c.act({"t": "start"})
	for n in 400:
		if t.state.phase == "ended":
			break
		if Rules.mob_turn_due(t.state):
			t.tick(2.0)
			continue
		var act: Dictionary = Bot.next_action(c.view, HAND[cls])
		if act.is_empty():
			break
		c.act(act)
	return t.state.growth.get("s1", {}).get("after", rec)


func _run() -> void:
	await process_frame
	var net: Node = root.get_node("Net")
	var save: Node = root.get_node("Save")
	for one in [["seasoned", 2, "mage"], ["grand", 3, "knight"]]:
		var dir := "%s/%s" % [OUT, one[0]]
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		save.path = dir + "/run.json"
		save.profile_path = dir + "/profile.json"
		for f in [save.path, save.profile_path]:
			if FileAccess.file_exists(f):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		var nights := []
		for cls: String in HAND:
			var rec := Growth.fresh()
			var n := 0
			while Growth.look(rec) < int(one[1]) and n < 60:
				rec = _night(n * 31 + cls.length() * 7919, cls, rec)
				n += 1
			net.keep_hero(cls, rec)
			nights.append("%s %d nights, look %d" % [cls, n, Growth.look(rec)])
		var found := false
		for again in 40:
			net.start_solo(HAND[one[2]], "")
			net.client.act({"t": "pick", "cls": one[2]})
			net.client.act({"t": "start"})
			var st: Dictionary = net.table.state
			for n in 300:
				if st.phase == "ended":
					break
				if Rules.mob_turn_due(st):
					net.table.tick(2.0)
					continue
				var act: Dictionary = Bot.next_action(net.client.view, HAND[one[2]])
				if act.is_empty():
					break
				if str(act.t) == "attack" and int(st.actors.pc_1.hp) >= 8:
					found = true
					break
				net.client.act(act)
			if found:
				break
		net.stop()
		print("%s: %s; run saved with a blow ready: %s" % [one[0], ", ".join(nights), found])
	quit()
