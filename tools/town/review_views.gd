extends SceneTree
## The pictures a reviewer asks for, from the real room: hands in the dark and by the lamp, both sets, and bodies mid-move.
## LOW=1 xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/review_views.gd -- <out folder> <w>x<h> name=x,y,f,cls,item[,kind:cls:x:y:f:move:seconds[:yaw]] ...
## Never shipped.


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	var wh := a[1].split("x")
	root.size = Vector2i(int(wh[0]), int(wh[1]))
	DisplayServer.window_set_size(root.size)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var low := OS.get_environment("LOW") == "1"
	root.get_node("Settings").values["low_graphics"] = low
	for i in range(2, a.size()):
		var view: Node3D = load("res://scripts/rnd_room_view.gd").new()
		root.add_child(view)
		var shot := a[i].split("=")
		var p := shot[1].split(",")
		view.mode = "fp"
		view.watch = "me"
		var act := {"me": {"kind": "pc", "cls": p[3], "x": int(p[0]), "y": int(p[1]), "f": int(p[2]), "alive": true, "hand": p[4]}}
		for j in range(5, p.size()):
			var q := p[j].split(":")
			act["b%d" % j] = {"kind": q[0], "cls": q[1], "x": int(q[2]), "y": int(q[3]), "f": int(q[4]), "alive": true, "hand": ""}
		view.sync({"actors": act, "log": [], "door": true, "chest": true})
		view.cam.position = Vector3(1000, 0, 0)
		for k in 40:
			view._process(0.1)
		for j in range(5, p.size()):
			var q := p[j].split(":")
			var e: Dictionary = view._actors["b%d" % j]
			e.anim.play(view._clip(e, q[5]), 0.0)
			e.anim.seek(float(q[6]), true)
			e.anim.pause()
			if q.size() > 7:
				e.yaw = deg_to_rad(float(q[7]))
				e.node.rotation.y = e.yaw
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [a[0], shot[0], "low" if low else "full"])
		print("OK ", shot[0])
		view.queue_free()
		await process_frame
	quit()
