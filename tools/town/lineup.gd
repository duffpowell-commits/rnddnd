extends SceneTree
## The five heroes side by side in the cellar, for a picture. Never shipped.
## xvfb-run godot --path . --rendering-driver opengl3 --script tools/town/lineup.gd -- out.png [w h] [pose|live]
## A hero's name after that shows the one hero in worn, seasoned and grand clothes instead. pose = the pick-screen poses; live = the same, solved fresh from poses.gd without packing the bodies again
const Town = preload("res://scripts/rnd_town.gd")
const Rules = preload("res://scripts/rnd_rules.gd")
const Poses = preload("res://tools/town/poses.gd")
var WHO := [["knight", "Sword_Idle", 0.4, 18.0], ["mage", "Idle_Talking", 1.1, 10.0], ["bard", "Sword_Idle", 0.2, 0.0], ["rogue", "Sword_Idle", 0.7, -14.0], ["barbarian", "Idle", 0.6, -14.0]]


func _initialize() -> void:
	go.call_deferred()


func go() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 4:
		WHO = [1, 2, 3].map(func(k): return [Town.dressed(a[4], k), "Idle", 0.6, 14.0 * (2 - k)])
	root.size = Vector2i(int(a[1]), int(a[2])) if a.size() > 2 else Vector2i(1600, 1000)
	DisplayServer.window_set_size(root.size)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_3d = Viewport.MSAA_4X
	var view = load("res://scripts/rnd_room_view.gd").new()
	root.add_child(view)
	view.mode = "show"
	await process_frame
	view.set_process(false)
	var mid := Rules.cell_center(4, 1) + Vector3(2.2, 0, 1.9)
	for i in WHO.size():
		var how := a[3] if a.size() > 3 else ""
		var b := Town.pose(WHO[i][0]) if how != "" else Town.body(WHO[i][0])
		root.add_child(b)
		b.position = mid + Vector3((i - (WHO.size() - 1) * 0.5) * (1.55 if how == "" else 1.62), 0, 0.35 * absf(i - (WHO.size() - 1) * 0.5) * -1.0 + 0.4)
		b.rotation_degrees.y = WHO[i][3]
		var ap: AnimationPlayer = b.find_child("AnimationPlayer", true, false)
		if how == "live":
			var lib := AnimationLibrary.new()
			var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
			sk.reset_bone_poses()
			Poses.add(WHO[i][0], sk, lib)
			ap.add_animation_library("live", lib)
		ap.play("live/Pose" if how == "live" else "Pose" if how == "pose" else str(WHO[i][1]))
		ap.seek(WHO[i][2], true)
		if how != "":
			b.rotation_degrees.y *= 0.4
		ap.pause()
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
	key.look_at_from_position(mid + Vector3(-2.2, 3.4, 5.6), mid + Vector3(0, 0.9, 0))
	var cam: Camera3D = view.cam
	cam.set_perspective(25.0 if a.size() < 4 else 29.5, 0.1, 200.0)
	cam.look_at_from_position(mid + Vector3(0, 1.75, 8.2), mid + Vector3(0, 1.05, 0))
	view._hand_light.position = mid + Vector3(1.5, 2.6, 4.5)
	view._hand_light.light_energy = 1.2
	Town.set_fill(0.42)
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	print("OK")
	quit()
