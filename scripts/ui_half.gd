@tool
extends Texture2D
## A picture shown at half its size, for the few places that take a picture but no size (a slider's knob): sharp on a phone,
## whose screen has about two pixels to a canvas unit.

var of: Texture2D
var size := Vector2(46, 46)
var from := Rect2()                         # the part of the picture that counts


static func make(path: String, part: Rect2, to: Vector2) -> Texture2D:
	var t: Texture2D = (load("res://scripts/ui_half.gd") as GDScript).new()
	t.of = load(path)
	t.from = part
	t.size = to
	return t


func _get_width() -> int:
	return int(size.x)


func _get_height() -> int:
	return int(size.y)


func _has_alpha() -> bool:
	return true


func _draw(ci: RID, pos: Vector2, modulate: Color, _transpose: bool) -> void:
	RenderingServer.canvas_item_add_texture_rect_region(ci, Rect2(pos, size), of.get_rid(), from, modulate)


func _draw_rect(ci: RID, rect: Rect2, _tile: bool, modulate: Color, _transpose: bool) -> void:
	RenderingServer.canvas_item_add_texture_rect_region(ci, rect, of.get_rid(), from, modulate)


func _draw_rect_region(ci: RID, rect: Rect2, _src: Rect2, modulate: Color, _transpose: bool, _clip: bool) -> void:
	RenderingServer.canvas_item_add_texture_rect_region(ci, rect, of.get_rid(), from, modulate)
