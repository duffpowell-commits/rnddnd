extends SceneTree
## Every hero's own blow in first person, frame by frame, and how much of the sleeve's open end shows (should be none).
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --resolution 1170x540 --script tools/swing_shot.gd -- OUTDIR [cls,cls] [outfit 1-3]
const Rules = preload("res://scripts/rnd_rules.gd")
const Growth = preload("res://scripts/rnd_growth.gd")
const AT := [0.0, 0.12, 0.22, 0.32, 0.42, 0.5, 0.6, 0.8]


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(a[0])
	await process_frame
	var net: Node = root.get_node("Net")
	root.get_node("Save").path = "user://shot_run.json"
	root.get_node("Save").profile_path = "user://shot_profile.json"
	for cls in (a[1].split(",") if a.size() > 1 else ["knight", "mage", "rogue", "barbarian", "bard"]):
		net.start_solo("torch", "")
		net.client.act({"t": "pick", "cls": cls})
		Rules.remember_heroes(net.table.state, str(net.client.seat), {cls: [{}, {"blade": 3, "torch": 8}, {"blade": 15, "torch": 8}][(int(a[2]) if a.size() > 2 else 2) - 1]})
		net.client.act({"t": "start"})
		net.client.act({"t": "hand", "item": "torch"})
		change_scene_to_file("res://scenes/game.tscn")
		await create_timer(2.0, true, false, true).timeout
		var rv: Node3D = current_scene.rv
		rv.set_process(false)
		var strip: Array[Image] = []
		for far in ([false, true] if cls == "mage" else [false]):
			for t in AT:
				rv._swing = t
				rv.set("_far", far)
				rv._hands(0.0)
				for i in 2:
					await process_frame
				await RenderingServer.frame_post_draw
				print("%-10s %s t=%.2f open end in sight: %d%%" % [cls, "spark" if far else "blow ", t, rv.sleeve_in_sight()])
				var im := root.get_texture().get_image()
				im.resize(585, 270)
				strip.append(im)
		var sheet := Image.create(585 * 4, 270 * int(ceil(strip.size() / 4.0)), false, strip[0].get_format())
		for i in strip.size():
			sheet.blit_rect(strip[i], Rect2i(0, 0, 585, 270), Vector2i(585 * (i % 4), 270 * (i / 4)))
		sheet.save_png("%s/swing_%s%s.png" % [a[0], cls, a[2] if a.size() > 2 else ""])
	quit()
