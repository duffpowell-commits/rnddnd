extends SceneTree
## Look at the real room, first person, from chosen tiles. Never shipped.
## xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/room_shots.gd -- <out folder> <w>x<h> x,y,yaw,class ... | top
var view
func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	var wh := a[1].split("x")
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(root.size)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	view = load("res://scripts/rnd_room_view.gd").new()
	root.add_child(view)
	for i in range(2, a.size()):
		var p := a[i].split(",")
		if p[0] == "top":
			view.mode = "top"
		else:
			view.mode = "fp"
			view.watch = "me"
			var me := {"kind": "pc", "cls": p[3] if p.size() > 3 else "knight", "x": int(p[0]), "y": int(p[1]), "f": int(p[2]), "alive": true, "hand": p[4] if p.size() > 4 else "torch"}
			var act := {"me": me}
			for j in range(5, p.size()):                   # more bodies: kind:cls:x:y:f
				var q := p[j].split(":")
				act["b%d" % j] = {"kind": q[0], "cls": q[1], "x": int(q[2]), "y": int(q[3]), "f": int(q[4]), "alive": true, "hand": ""}
			view._first_sync = true
			for id in view._actors.keys():
				view._actors[id].node.queue_free()
			view._actors.clear()
			view.sync({"actors": act, "log": [], "door": i % 2 == 1, "chest": true})
		view.cam.position = Vector3(1000, 0, 0)
		for k in 40:
			view._process(0.1)
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%d.png" % [a[0], i - 2])
		print(i - 2, " tris ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " tex MB ", int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576))
	quit()
