extends SceneTree
## Raw meshes from the handmade kit (tools/town/src, `<name>.bin`) -> small .res meshes the game loads.
## godot --headless --path . --script tools/town/pack_meshes.gd -- <folder with .bin files> <out res:// folder> <prefix> name...
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(3, a.size()):
		var f := FileAccess.open(a[0].path_join(a[2] + a[i] + ".bin"), FileAccess.READ)
		if f == null:
			push_error("no mesh " + a[i])
			continue
		var nv := f.get_32()
		var nf := f.get_32()
		var pos := f.get_buffer(nv * 12).to_float32_array()
		var nor := f.get_buffer(nv * 12).to_float32_array()
		var uv := f.get_buffer(nv * 8).to_float32_array()
		f.get_buffer(nv * 16)
		var ix := f.get_buffer(nf * 12).to_int32_array()
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var u := PackedVector2Array()
		for k in nv:
			v.append(Vector3(pos[k * 3], pos[k * 3 + 1], pos[k * 3 + 2]))
			n.append(Vector3(nor[k * 3], nor[k * 3 + 1], nor[k * 3 + 2]))
			u.append(Vector2(uv[k * 2], uv[k * 2 + 1]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = u
		arr[Mesh.ARRAY_INDEX] = ix
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		print(a[i], " ", nf, " triangles ", error_string(ResourceSaver.save(m, a[1].path_join("rnddnd_town_%s_v1.res" % a[i]), ResourceSaver.FLAG_COMPRESS)))
	quit()
