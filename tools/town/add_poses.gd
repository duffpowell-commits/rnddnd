extends SceneTree
## Puts the pick-screen pose and the closed grip (poses.gd) into the bodies already in the game, both sets, without baking them again.
## godot --headless --path . --script tools/town/add_poses.gd [-- name...]
const Poses = preload("res://tools/town/poses.gd")
const Town = preload("res://scripts/rnd_town.gd")


func _initialize() -> void:
	var who := OS.get_cmdline_user_args()
	for d in ["town", "town_lo"]:
		Town.light = d == "town_lo"                                     # the grips close on this set's own pieces
		var all := {}
		for n in Town.HOLDS:                                            # everyone who carries something, in every outfit
			for look in [1, 2, 3]:
				all[Town.dressed(n, look)] = str(Town.HOLDS[n]) != ""
		for n in all:
			if not all[n] or (not who.is_empty() and not n in who):
				continue
			var f := "res://assets/models/%s/rnddnd_town_body_%s_v1.scn" % [d, n]
			var b: Node3D = (load(f) as PackedScene).instantiate()
			var lib := (b.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library("")
			if lib.has_animation("Pose"):
				lib.remove_animation("Pose")
			Poses.add(n, b.get_node("Skeleton3D"), lib)
			Poses.close_grip(n, b.get_node("Skeleton3D"), lib)
			var ps := PackedScene.new()
			ps.pack(b)
			print(d, " ", n, " ", error_string(ResourceSaver.save(ps, f, ResourceSaver.FLAG_COMPRESS)))
			b.free()
	quit()
