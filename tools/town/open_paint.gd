extends SceneTree
## Opens every squeezed paint file taken out of a finished build and holds it against this project's own paint, byte for byte.
## check_packs.py takes them out and runs this: godot --headless --path . --script tools/town/open_paint.gd -- <folder>
## Last line PAINT PASS (n files), or FAIL lines and exit 1.
const Small = preload("res://scripts/small_paint.gd")


## What is wrong with these bytes as the paint of `path` ("res://assets/models/town/..._v1.webp"), or "".
static func fault(path: String, b: PackedByteArray) -> String:
	var i := Small.unpack(b)
	if i == null:
		return "can't be opened"
	var c := ConfigFile.new()
	var t := CompressedTexture2D.new()
	if c.load(path + ".import") != OK or t.load(str(c.get_value("remap", "path.etc2", ""))) != OK:
		return "has no source to compare with"
	var was := t.get_image()
	if i.get_size() != was.get_size() or i.get_format() != was.get_format():
		return "is %s, not %s" % [i.get_size(), was.get_size()]
	return "" if i.get_data() == was.get_data() else "is not the same picture"


func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var bad := 0
	var n := 0
	for d in ["town", "town_lo"]:
		if not DirAccess.dir_exists_absolute(dir.path_join(d)):
			continue
		for f in DirAccess.get_files_at(dir.path_join(d)):
			n += 1
			var why := fault("res://assets/models/%s/%s" % [d, f.trim_suffix(Small.EXT)], FileAccess.get_file_as_bytes(dir.path_join(d).path_join(f)))
			if why != "":
				bad += 1
				print("FAIL %s/%s %s" % [d, f, why])
	print("PAINT PASS (%d files)" % n if bad == 0 and n > 0 else "FAIL %d of %d paint files" % [bad, n])
	quit(0 if bad == 0 and n > 0 else 1)
