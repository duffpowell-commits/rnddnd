extends SceneTree
## Pictures of the growing-heroes screens, from the running game:
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --resolution 1280x720 --script tools/growth_shot.gd -- /tmp/out [text_size 0-3] [ends|sheet]
const Rules = preload("res://scripts/rnd_rules.gd")
const Growth = preload("res://scripts/rnd_growth.gd")
var out := "/tmp/out"
var a_only := ""
var text := 0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		text = int(a[1])
		a_only = a[2] if a.size() > 2 else "ends"
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("shot ", n)


## A solo night of `cls` carrying `hand`, with these marks before it; `learn` = what tonight brings.
func _night(net: Node, name: String, cls: String, hand: String, rec: Dictionary, learn: Dictionary, ending: String, extra := {}) -> void:
	net.start_solo("torch", "")
	var st: Dictionary = net.table.state
	net.client.act({"t": "pick", "cls": cls})
	Rules.remember_heroes(st, str(net.client.seat), {cls: rec})
	net.client.act({"t": "start"})
	net.client.act({"t": "hand", "item": hand})
	var me: Dictionary = st.actors.pc_1
	me.learn = learn
	me.merge(extra, true)
	change_scene_to_file("res://scenes/game.tscn")
	await _wait(3.0)
	if name.begins_with("sheet"):
		current_scene._sheet()
	else:
		net.client.act({"t": "listen"})
		if ending == "cleared":
			for m in Rules.mobs(st):
				st.actors[m].alive = false
				st.actors[m].hp = 0
		st.ending = ending
		me.learn = learn
		net.client.act({"t": "face", "f": 1})
	await _wait(6.0)
	await _shot(name)


func _run() -> void:
	await process_frame
	var net: Node = root.get_node("Net")
	var save: Node = root.get_node("Save")
	save.path = "user://shot_run.json"
	save.profile_path = "user://shot_profile.json"
	root.get_node("Settings").set_value("text_size", text)
	if a_only == "sheet":
		await _night(net, "sheet_you_%d" % text, "barbarian", "empty", {"blade": 8, "torch": 3, "lockpick": 1, "empty": 9}, {"empty": 2, "blade": 1}, "")
		var close: Button = current_scene.get_tree().root.find_children("*", "Button", true, false).filter(func(b): return b.text == "CLOSE").back()
		print("CLOSE ends at ", close.get_global_rect().end.y, " of ", current_scene.size.y)
		quit()
		return
	await _night(net, "night_first", "knight", "blade", Growth.fresh(), {"blade": 2, "torch": 1}, "cleared")
	await _night(net, "night_seasoned", "knight", "blade", {"blade": 6, "torch": 2, "lockpick": 1, "empty": 2}, {"blade": 2, "torch": 1}, "cleared")
	await _night(net, "night_fallen", "mage", "torch", {"blade": 1, "torch": 4, "lockpick": 0, "empty": 1}, {"torch": 2, "blade": 1}, "fallen")
	if a_only != "":
		quit()
		return
	await _night(net, "sheet_you", "barbarian", "empty", {"blade": 8, "torch": 3, "lockpick": 1, "empty": 9}, {"empty": 2, "blade": 1}, "")
	quit()
