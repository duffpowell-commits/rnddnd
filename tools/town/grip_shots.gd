extends SceneTree
## Every hero's hands up close, in the pick-screen pose and in play, to judge the grips. Never shipped.
## xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/grip_shots.gd -- out.png [live] hero...
## live = the poses solved fresh from poses.gd. Columns: pose right hand (front, side), pose left hand, idle, mid-swing.
const Town = preload("res://scripts/rnd_town.gd")
const Room = preload("res://scripts/rnd_room_view.gd")
const Poses = preload("res://tools/town/poses.gd")
const S := Vector2i(360, 360)
const VIEWS := [["Pose", "r", 0.0, 0.0], ["Pose", "r", 1.1, 0.0], ["Pose", "l", 0.0, 0.0], ["Pose", "l", -1.1, 0.0], ["idle", "r", -0.5, 0.4], ["idle", "r", -2.0, 0.4], ["hit", "r", -0.5, 0.35]]


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	var live := a[1] == "live"
	var who := a.slice(2 if live else 1)
	root.size = S
	DisplayServer.window_set_size(S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("5c4c40")
	root.add_child(env)
	Town.light = OS.get_environment("LOW") == "1"
	Town.set_fill(0.5)
	var key := OmniLight3D.new()
	key.light_color = Color("ffd6a4")
	key.light_energy = 2.2
	key.omni_range = 12.0
	root.add_child(key)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.set_perspective(float(OS.get_environment("FOV")) if OS.has_environment("FOV") else 14.0, 0.05, 50.0)
	var sheet := Image.create(S.x * VIEWS.size(), S.y * who.size(), false, Image.FORMAT_RGB8)
	for i in who.size():
		for k in VIEWS.size():
			var v: Array = VIEWS[k]
			var b := Town.pose(who[i]) if v[0] == "Pose" else Town.body(who[i])
			root.add_child(b)
			var ap: AnimationPlayer = b.find_child("AnimationPlayer", true, false)
			var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
			var clip := str(v[0])
			if clip == "Pose":
				if live:
					sk.reset_bone_poses()
					var lib := AnimationLibrary.new()
					Poses.add(who[i], sk, lib)
					ap.add_animation_library("live", lib)
					clip = "live/Pose"
			else:
				if live:
					Poses.close_grip(who[i], sk, ap.get_animation_library(""))
				clip = str(Room.CLIPS[who[i]][clip])
			ap.play(clip)
			ap.seek(float(v[3]), true)
			ap.pause()
			await process_frame
			var h := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("middle_01_" + str(v[1])))
			var eye := h.origin + Vector3(0, 0.35, 3.2).rotated(Vector3.UP, float(v[2]))
			cam.look_at_from_position(eye, h.origin)
			key.position = eye + Vector3(-1.0, 1.4, 0.0)
			for f in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, S), Vector2i(S.x * k, S.y * i))
			b.free()
	sheet.save_png(a[0])
	print("OK")
	quit()
