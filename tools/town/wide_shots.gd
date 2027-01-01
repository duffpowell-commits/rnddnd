extends Node
## Every screen of the game on a phone held sideways, as pictures. Never shipped. Run the scene next to this file:
## OUT=/tmp/w TEXT=1 EDGE=50 xvfb-run godot --path . --rendering-driver opengl3 --resolution 1170x540 res://tools/town/wide_shots.tscn
## TEXT = text size 0..3, EDGE = a pretend camera hole (units), LEFT=1 left-handed, HC=1 high contrast, ONLY=name,name
const UI = preload("res://scripts/ui.gd")
const Rules = preload("res://scripts/rnd_rules.gd")
var out := ""
var only: PackedStringArray


func _ready() -> void:
	go.call_deferred()


func w(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(what: String) -> void:
	if not only.is_empty() and not what in only:
		return
	await w(6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, what])
	print("OK ", what)


func _still(game: Node) -> void:
	game.rv._first_sync = true
	game.rv.sync(game.view)
	for k in 30:
		game.rv._process(0.1)
	await w(20)


func close() -> void:
	for s in get_tree().get_nodes_in_group("sheet"):
		s.queue_free()
	await w(3)


func go() -> void:
	out = OS.get_environment("OUT")
	only = OS.get_environment("ONLY").split(",", false)
	UI.cutout = float(OS.get_environment("EDGE")) if OS.has_environment("EDGE") else 0.0
	var st: Node = get_node("/root/Settings")
	st.values["text_size"] = int(OS.get_environment("TEXT")) if OS.has_environment("TEXT") else 1
	st.values["left_handed"] = OS.get_environment("LEFT") == "1"
	st.values["high_contrast"] = OS.get_environment("HC") == "1"
	st.values["intro_seen"] = true
	load("res://scripts/quality.gd").apply(get_tree(), 2)
	var net: Node = get_node("/root/Net")
	var title: Node = load("res://scenes/title.tscn").instantiate()
	get_tree().root.add_child(title)
	await w(20)
	await shot("title")
	title.solo()
	await shot("solo_sheet")
	title._close()
	title.friends()
	await shot("friends_sheet")
	title._close()
	await w(3)
	load("res://scripts/settings_sheet.gd").open(title)
	await shot("settings")
	await close()
	load("res://scripts/bug_report.gd").open(title)
	await shot("bug")
	await close()
	title.queue_free()
	await w(3)
	net.start_solo("enabler", "Bartholomew-Jo")
	var game: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	await w(20)
	await shot("lobby")
	net.client.act({"t": "pick", "cls": "knight"})
	await w(4)
	net.client.act({"t": "start"})
	await w(8)
	await shot("opening")
	for i in 6:
		net.client.act({"t": "hand", "item": "torch"})
		await w(4)
	var s: Dictionary = net.table.state
	s.phase = "explore"
	s.active = game.me()
	s.first_roll = true
	var a: Dictionary = s.actors[game.me()]
	a.x = 2
	a.y = 5
	a.f = 2
	s.rev += 1
	net.table.refresh()
	game.rv._first_sync = true
	game.rv.sync(game.view)
	for k in 30:
		game.rv._process(0.1)
	await w(20)
	await shot("room")
	a.x = 1
	a.y = 3
	s.rev += 1
	net.table.refresh()
	game.rv._first_sync = true
	game.rv.sync(game.view)
	for k in 30:
		game.rv._process(0.1)
	game._show_die("Bartholomew-Jo listens at the door", {"raw": 17, "mod": 2, "total": 19, "vs": 12, "ok": true, "label": "you hear bones", "sides": 20})
	await get_tree().create_timer(0.8).timeout
	await shot("dice")
	game._sheet()
	await shot("sheet")
	await close()
	game.map_open = true
	game._on_view()
	await w(10)
	game._dice_left = 0.01
	await w(4)
	await shot("map")
	game.map_open = false
	game._on_view()
	game.pause()
	await shot("paused")
	game.resume()
	await w(3)
	net.client.act({"t": "listen"})
	await w(4)
	s = net.table.state
	a = s.actors[game.me()]
	s.moves = 4                                                    # your turn, steps left, then a fight
	a.x = 2
	a.y = 5
	a.f = 2
	s.rev += 1
	net.table.refresh()
	await _still(game)
	await shot("turn")
	for id in s.actors:
		if s.actors[id].kind == "mob":
			s.actors[id].seen = true
			s.actors[id].x = 2
			s.actors[id].y = 4
			s.actors[id].shown = true
			break
	s.phase = "fight"
	s.fight = true
	s.active = game.me()
	a.f = 0
	for f in 4:
		if Rules.DIRS[f] == Vector2i(0, -1):
			a.f = f
	s.rev += 1
	net.table.refresh()
	await _still(game)
	await shot("fight")
	s.ending = "cleared"
	s.phase = "ended"
	s.rev += 1
	net.table.refresh()
	await w(20)
	await shot("ending")
	game.queue_free()
	await w(3)
	net.stop()
	load("res://scripts/rnd_net.gd").HostNetwork.save_card("Cellar Door", "torch-and-rope")
	for seat in ["player", "dm"]:                                  # a table for friends: the host's lobby, then the game master's phone
		net.start_host(seat, "Ann")
		game = load("res://scenes/game.tscn").instantiate()
		get_tree().root.add_child(game)
		get_tree().current_scene = game
		await w(20)
		await shot("host_lobby" if seat == "player" else "gm_lobby")
		if seat == "dm":
			for one in [["gm_whisper", game._dm_whisper], ["gm_say", game._dm_say], ["wifi", game._wifi_sheet]]:
				one[1].call()
				await shot(one[0])
				await close()
		game.queue_free()
		await w(3)
		net.stop()
	get_tree().quit()
