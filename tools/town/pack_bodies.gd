extends SceneTree
## A handmade body (raw mesh + weights + joints from tools/town/src) on the game's own skeleton (UAL, the same bones
## the rigs in assets/models/ual*.glb use), with only the clips the room plays. Paint is put on at load by rnd_town.gd.
## godot --headless --path . --script tools/town/pack_bodies.gd -- <raw folder> <out res:// folder> <prefix> name...
## The heroes also get "Pose", how they stand on the pick screen (tools/town/poses.gd; add_poses.gd redoes only that).
const KEEP := ["Idle", "Walk", "Sword_Idle", "Sword_Regular_A", "Sword_Regular_B", "Sword_Attack", "Punch_Cross", "Spell_Simple_Shoot",
	"Hit_Chest", "Hit_Head", "Death01", "Zombie_Idle", "Zombie_Scratch", "Zombie_Walk_Fwd", "Idle_Talking"]
const LOOPS := ["Idle", "Walk", "Sword_Idle", "Zombie_Idle", "Zombie_Walk_Fwd", "Idle_Talking"]
## These look at the floor. Lift neck and head (each by this much) so a player at eye height meets the face.
const CHIN_UP := {"Zombie_Idle": 26.0, "Zombie_Walk_Fwd": 22.0, "Sword_Idle": 13.0}
const Poses = preload("res://tools/town/poses.gd")
var raw := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	raw = a[0]
	Poses.Town.light = a[1].contains("town_lo")                     # the grips close on this set's own pieces
	for i in range(3, a.size()):
		var b := _body(a[2] + a[i])
		b.name = a[i]
		Poses.add(a[i], b.get_node("Skeleton3D"), (b.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library(""))
		Poses.close_grip(a[i], b.get_node("Skeleton3D"), (b.get_node("AnimationPlayer") as AnimationPlayer).get_animation_library(""))
		_own(b, b)
		var ps := PackedScene.new()
		ps.pack(b)
		print(a[i], " ", error_string(ResourceSaver.save(ps, a[1].path_join("rnddnd_town_body_%s_v1.scn" % a[i]), ResourceSaver.FLAG_COMPRESS)))
		b.free()
	quit()


func _own(n: Node, r: Node) -> void:
	for c in n.get_children():
		c.owner = r
		_own(c, r)


func _body(m: String) -> Node3D:
	var src: Node = load("res://assets/models/ual1_standard.glb").instantiate()
	var ks: Skeleton3D = src.find_children("*", "Skeleton3D", true, false)[0]
	var joints: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(raw.path_join(m + "_joints.json")))
	var root := Node3D.new()
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	root.add_child(sk)
	var rest: Array[Transform3D] = []
	var order: Array[String] = []
	for i in ks.get_bone_count():
		var nm := ks.get_bone_name(i)
		if not joints.has(nm):
			continue
		var id := sk.get_bone_count()
		order.append(nm)
		var o: Array = joints[nm]
		rest.append(Transform3D(ks.get_bone_global_rest(i).basis.orthonormalized(), Vector3(o[0], o[1], o[2])))
		sk.add_bone(nm)
		var pa := -1 if ks.get_bone_parent(i) < 0 else order.find(ks.get_bone_name(ks.get_bone_parent(i)))
		sk.set_bone_parent(id, pa)
		sk.set_bone_rest(id, rest[id] if pa < 0 else rest[pa].affine_inverse() * rest[id])
	sk.reset_bone_poses()
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = _mesh(m, joints.keys(), order)
	sk.add_child(mi)
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	for s in ["hand_r", "hand_l", "spine_03"]:
		var at := BoneAttachment3D.new()
		at.name = "At_" + s
		at.bone_name = s
		sk.add_child(at)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap)
	var lib := AnimationLibrary.new()
	_clips(src, ks, sk, lib)
	var s2: Node = load("res://assets/models/ual2_standard.glb").instantiate()
	_clips(s2, s2.find_children("*", "Skeleton3D", true, false)[0], sk, lib)
	var d: Animation = lib.get_animation("Death01")
	var dead := Animation.new()                             # lying still, for a body that was already down
	dead.length = 0.1
	for t in d.get_track_count():
		var k := dead.add_track(d.track_get_type(t))
		dead.track_set_path(k, d.track_get_path(t))
		dead.track_insert_key(k, 0.0, d.track_get_key_value(t, d.track_get_key_count(t) - 1))
	lib.add_animation("Dead", dead)
	ap.add_animation_library("", lib)
	src.free()
	s2.free()
	return root


func _mesh(m: String, from: Array, to: Array[String]) -> ArrayMesh:
	var f := FileAccess.open(raw.path_join(m + ".bin"), FileAccess.READ)
	var nv := f.get_32()
	var nf := f.get_32()
	var pos := f.get_buffer(nv * 12).to_float32_array()
	var nor := f.get_buffer(nv * 12).to_float32_array()
	var uv := f.get_buffer(nv * 8).to_float32_array()
	f.get_buffer(nv * 16)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	for k in nv:
		v.append(Vector3(pos[k * 3], pos[k * 3 + 1], pos[k * 3 + 2]))
		n.append(Vector3(nor[k * 3], nor[k * 3 + 1], nor[k * 3 + 2]))
		u.append(Vector2(uv[k * 2], uv[k * 2 + 1]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = u
	a[Mesh.ARRAY_INDEX] = f.get_buffer(nf * 12).to_int32_array()
	var s := FileAccess.open(raw.path_join(m + ".skn"), FileAccess.READ)
	a[Mesh.ARRAY_TANGENT] = s.get_buffer(nv * 16).to_float32_array()
	var bi := s.get_buffer(nv * 16).to_int32_array()
	for j in bi.size():
		bi[j] = to.find(str(from[bi[j]]))
	a[Mesh.ARRAY_BONES] = bi
	a[Mesh.ARRAY_WEIGHTS] = s.get_buffer(nv * 16).to_float32_array()
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return r


## Turns carry over as they are; only the hips travel, scaled to these legs.
func _clips(src: Node, ks: Skeleton3D, sk: Skeleton3D, lib: AnimationLibrary) -> void:
	var ap: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
	var hip := ks.find_bone("pelvis")
	var ratio := sk.get_bone_global_rest(sk.find_bone("thigh_l")).origin.y / ks.get_bone_global_rest(ks.find_bone("thigh_l")).origin.y
	for n in ap.get_animation_list():
		var nm := String(n)
		if not nm in KEEP or lib.has_animation(nm):
			continue
		var a: Animation = ap.get_animation(n)
		var c := Animation.new()
		c.length = a.length
		c.loop_mode = Animation.LOOP_LINEAR if nm in LOOPS else Animation.LOOP_NONE
		for t in a.get_track_count():
			var b := String(a.track_get_path(t).get_concatenated_subnames())
			var i := sk.find_bone(b)
			if i < 0 or b == "root":
				continue
			var ty := a.track_get_type(t)
			if ty != Animation.TYPE_ROTATION_3D and not (ty == Animation.TYPE_POSITION_3D and b == "pelvis"):
				continue
			var k := c.add_track(ty)
			c.track_set_path(k, NodePath("Skeleton3D:" + b))
			for q in a.track_get_key_count(t):
				var x = a.track_get_key_value(t, q)
				var tm := a.track_get_key_time(t, q)
				if ty == Animation.TYPE_POSITION_3D:
					c.position_track_insert_key(k, tm, sk.get_bone_rest(i).origin + (x - ks.get_bone_rest(hip).origin) * ratio)
				else:
					if CHIN_UP.has(nm) and b in ["neck_01", "Head"]:
						# turn about the bone's own side-to-side axis (world X in the rest pose)
						var side := (sk.get_bone_global_rest(i).basis.inverse() * Vector3.RIGHT).normalized()
						x = (x as Quaternion) * Quaternion(side, deg_to_rad(-float(CHIN_UP[nm])))
					c.rotation_track_insert_key(k, tm, x)
		lib.add_animation(nm, c)
