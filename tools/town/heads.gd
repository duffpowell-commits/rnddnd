extends SceneTree
## Each hero's head up close, in the game's own light, three angles. Never shipped.
## xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/heads.gd -- out.png knight rogue...
const Town = preload("res://scripts/rnd_town.gd")


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	var who := a.slice(1)
	var S := Vector2i(520, 600)
	root.size = S
	DisplayServer.window_set_size(S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("2a2a30")
	root.add_child(env)
	Town.light = OS.get_environment("LOW") == "1"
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
	key.shadow_blur = 2.0
	root.add_child(key)
	var fill := OmniLight3D.new()
	fill.light_color = Color("ffb866")
	fill.light_energy = 1.2
	root.add_child(fill)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.set_perspective(13.0, 0.05, 50.0)
	cam.make_current()
	var sheet := Image.create(S.x * 3, S.y * who.size(), false, Image.FORMAT_RGB8)
	for i in who.size():
		var b := Town.body(who[i])
		root.add_child(b)
		var ap: AnimationPlayer = b.find_child("AnimationPlayer", true, false)
		ap.play("Idle")
		ap.seek(0.4, true)
		ap.pause()
		await process_frame
		var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
		var h := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))
		var c: Vector3 = h.origin + Vector3(0, 0.13, 0.03)
		key.look_at_from_position(c + Vector3(-2.2, 2.0, 5.2), c)
		fill.position = c + Vector3(1.5, 1.0, 4.0)
		for k in 3:
			var an: float = [0.0, -38.0, 82.0][k]
			cam.look_at_from_position(c + Vector3(0, 0.05, 2.35).rotated(Vector3.UP, deg_to_rad(an)), c)
			for f in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(Vector2i.ZERO, S), Vector2i(S.x * k, S.y * i))
		b.free()
	sheet.save_png(a[0])
	print("OK")
	quit()
