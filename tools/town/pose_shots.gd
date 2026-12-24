extends SceneTree
## Every hero in their pick-screen pose, one phone-shaped picture each, side by side: from the front, then from the side.
## xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/pose_shots.gd -- out.png live|pose knight mage...
const Town = preload("res://scripts/rnd_town.gd")
const Poses = preload("res://tools/town/poses.gd")
const S := Vector2i(400, 640)


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	var who := a.slice(2)
	root.size = S
	DisplayServer.window_set_size(S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("5c4c40")
	root.add_child(env)
	Town.set_fill(0.42)
	var key := SpotLight3D.new()
	key.light_color = Color("ffd6a4")
	key.light_energy = 3.0
	key.spot_range = 14.0
	key.spot_angle = 48.0
	key.spot_attenuation = 0.6
	key.shadow_enabled = true
	key.shadow_bias = 0.16
	key.shadow_normal_bias = 6.0
	root.add_child(key)
	key.look_at_from_position(Vector3(-2.2, 3.4, 5.6), Vector3(0, 0.9, 0))
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.set_perspective(25.0, 0.1, 50.0)
	var sheet := Image.create(S.x * who.size(), S.y * 2, false, Image.FORMAT_RGB8)
	for i in who.size():
		var b := Town.pose(who[i])
		root.add_child(b)
		if a[1] == "live":
			var ap: AnimationPlayer = b.find_child("AnimationPlayer", true, false)
			var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
			sk.reset_bone_poses()
			var lib := AnimationLibrary.new()
			Poses.add(who[i], sk, lib)
			ap.add_animation_library("live", lib)
			ap.play("live/Pose")
			ap.advance(0.0)
		for k in 2:
			cam.look_at_from_position(Vector3(0, 1.5, 5.8).rotated(Vector3.UP, [0.0, 1.2][k]), Vector3(0, 1.08, 0))
			for f in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, S), Vector2i(S.x * i, S.y * k))
		b.free()
	sheet.save_png(a[0])
	print("OK")
	quit()
