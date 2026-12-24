extends SceneTree
## The fifteen small pictures on the lobby's hero buttons (five heroes, three outfits): each hero in their own pose against the cellar wall.
## xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/pick_pictures.gd -- <out folder>
## Then convert to assets/ui/rnddnd_ui_hero_<name>_v1.webp (docs/TOWN_KIT.md, "Hero buttons").
const Town = preload("res://scripts/rnd_town.gd")
const Rules = preload("res://scripts/rnd_rules.gd")
const S := Vector2i(1056, 1200)                                     # four times the shipped size
## where the picture looks (height), how tall a slice of the world it shows, a nudge sideways, a turn of the hero
const FRAME := {"knight": [1.51, 1.24, 0.0, 6.0], "mage": [1.55, 1.32, -0.05, 4.0], "rogue": [1.50, 1.02, 0.03, 0.0],
	"barbarian": [1.70, 1.60, 0.05, -4.0], "bard": [1.60, 1.06, 0.03, -8.0]}


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var out := OS.get_cmdline_user_args()[0]
	root.size = S
	DisplayServer.window_set_size(S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var view = load("res://scripts/rnd_room_view.gd").new()
	root.add_child(view)
	view.mode = "show"
	await process_frame
	view.set_process(false)
	var at := Rules.cell_center(4, 1) + Vector3(3.3, 0, 2.9)
	var key := SpotLight3D.new()
	key.light_color = Color("ffd6a4")
	key.light_energy = 4.8
	key.spot_range = 14.0
	key.spot_angle = 26.0
	key.spot_attenuation = 1.0
	key.spot_angle_attenuation = 1.6
	key.shadow_enabled = true
	key.shadow_bias = 0.16
	key.shadow_normal_bias = 6.0
	key.shadow_blur = 2.0
	root.add_child(key)
	key.look_at_from_position(at + Vector3(-3.4, 3.0, 4.2), at + Vector3(0, 1.2, 0))
	view._hand_light.position = at + Vector3(1.6, 2.2, 3.6)
	view._hand_light.light_energy = 1.2
	Town.set_fill(0.36)
	var cam: Camera3D = view.cam
	for one in FRAME.size() * 3:
		var f: Array = FRAME.values()[one / 3]
		var who := Town.dressed(FRAME.keys()[one / 3], one % 3 + 1)
		var b := Town.pose(who)
		root.add_child(b)
		b.position = at
		b.rotation_degrees.y = f[3]
		var far := 6.0
		cam.set_perspective(rad_to_deg(2.0 * atan(float(f[1]) * 0.5 / far)), 0.1, 200.0)
		cam.look_at_from_position(at + Vector3(f[2], float(f[0]) + 0.25, far), at + Vector3(f[2], f[0], 0))
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("pick_%s.png" % who))
		b.free()
	print("OK")
	quit()
