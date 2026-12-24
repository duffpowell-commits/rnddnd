@tool
extends EditorExportPlugin
## At export, each of the cellar's paint files goes in squeezed instead of raw. If one can't be read it goes in the old way, and
## tools/town/check_packs.py then fails the build for it.
const Small = preload("res://scripts/small_paint.gd")


func _get_name() -> String:
	return "small_paint"


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if not path.begins_with("res://assets/models/town") or not path.ends_with(".webp"):
		return
	var c := ConfigFile.new()
	var t := CompressedTexture2D.new()
	if c.load(path + ".import") != OK or t.load(str(c.get_value("remap", "path.etc2", ""))) != OK:
		push_error("small_paint: can't read " + path)
		return
	add_file(path + Small.EXT, Small.pack(t.get_image()), false)
	skip()
