@tool
extends StyleBox
## One painted piece of the interface (cloth, paper, wax), cut in nine so it fits any size, with its seam sewn on in code: a wider
## button gets more stitches, never longer ones. Pictures: assets/ui/, made by tools/town/src/ui_pieces.py, two picture pixels to a
## canvas unit. scripts/ui.gd hands these out; nothing else should need to make one.

const PX := 0.5                            # canvas units to a picture pixel
const PAD := 26.0                          # the soft shade round a piece, in picture pixels
const STITCH := 14.5                       # from one stitch to the next, in canvas units
const THREAD := Vector2(9.6, 5.0)
const LIT := "res://assets/ui/rnddnd_ui_thread_v1.webp"
const OUT := "res://assets/ui/rnddnd_ui_thread_out_v1.webp"
## name: left, top, right and bottom parts that don't stretch (picture pixels, shade not counted), the seam, how far in it runs, the
## colour words stand on: the picture's own average, for contrast checks (test_ui_piece_tones_are_the_pictures).
const KINDS := {
	"sheet": [60, 60, 60, 60, "", 0.0, "c4965f"], "paper": [50, 50, 50, 50, "", 0.0, "c69760"],
	"cloth": [40, 40, 40, 40, "box", 7.0, "48252b"], "tag": [40, 40, 64, 40, "tag", 7.0, "48252b"], "tail": [64, 40, 40, 40, "tail", 7.0, "48252b"],
	"ribbon": [40, 30, 40, 90, "ribbon", 6.5, "48252b"], "bar": [90, 76, 90, 76, "", 0.0, "febd6e"], "row": [60, 50, 60, 50, "box", 6.5, "f1a762"],
	"seal": [0, 0, 0, 0, "", 0.0, "fcb668"], "seal_out": [0, 0, 0, 0, "", 0.0, "471c1a"], "pane": [0, 0, 0, 0, "", 0.0, "476261"]}

var kind := "cloth"
var lit := true                            # the thread shines: you can press it
var tint := Color.WHITE
var flip := false                          # a tail that points the other way
var sews: PackedFloat32Array = []          # a ribbon's cross seams, from its top
var _tex: Texture2D
var _thread: Texture2D


static func of(what: String, shines := true, colour := Color.WHITE, mirrored := false) -> StyleBox:
	var p: StyleBox = (load("res://scripts/ui_piece.gd") as GDScript).new()
	p.kind = what
	p.lit = shines
	p.tint = colour
	p.flip = mirrored
	p._tex = load("res://assets/ui/rnddnd_ui_%s_v1.webp" % what)
	p._thread = load(LIT if shines else OUT)
	return p


## The colour behind the words, as bright as the tint leaves it.
func tone() -> Color:
	return Color(KINDS[kind][6]) * Color(tint, 1.0)


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow(PAD * PX + 2.0)


func _draw(ci: RID, rect: Rect2) -> void:
	if _tex == null or rect.size.x < 1.0 or rect.size.y < 1.0:
		return
	var k: Array = KINDS[kind]
	var shade_top := 0.0 if kind == "ribbon" else PAD                  # the ribbon hangs from above the screen
	var to := rect.grow_individual(PAD * PX, shade_top * PX, PAD * PX, PAD * PX)
	var big := _tex.get_size()
	if k[0] == 0:                                                     # round things keep their shape
		RenderingServer.canvas_item_add_texture_rect(ci, to, _tex.get_rid(), false, tint)
		return
	var cut := [float(k[0]) + PAD, float(k[1]) + shade_top, float(k[2]) + PAD, float(k[3]) + PAD]
	var fit := minf(1.0, minf(to.size.x / ((cut[0] + cut[2]) * PX), to.size.y / ((cut[1] + cut[3]) * PX)))
	var from_x := [0.0, cut[0], big.x - cut[2], big.x]
	var from_y := [0.0, cut[1], big.y - cut[3], big.y]
	var l: float = cut[0] * PX * fit
	var r: float = cut[2] * PX * fit
	var at_x := [to.position.x, to.position.x + l, to.end.x - r, to.end.x]
	var at_y := [to.position.y, to.position.y + cut[1] * PX * fit, to.end.y - cut[3] * PX * fit, to.end.y]
	for i in 3:
		for j in 3:
			var d := Rect2(at_x[i], at_y[j], at_x[i + 1] - at_x[i], at_y[j + 1] - at_y[j])
			if d.size.x <= 0.0 or d.size.y <= 0.0:
				continue
			if flip:
				d.position.x = to.position.x + to.end.x - d.end.x
				d.size.x = -d.size.x
			RenderingServer.canvas_item_add_texture_rect_region(ci, d, _tex.get_rid(), Rect2(from_x[i], from_y[j], from_x[i + 1] - from_x[i], from_y[j + 1] - from_y[j]), tint)
	if k[4] != "":
		for line in seam(rect):
			_sew(ci, line[0], line[1])
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D.IDENTITY)


## The seam's straight runs for a piece this big.
func seam(rect: Rect2) -> Array:
	var d: float = KINDS[kind][5] + 1.0
	var a := rect.position + Vector2(d, d)
	var b := rect.end - Vector2(d, d)
	var mid := rect.get_center()
	var p: PackedVector2Array = []
	match KINDS[kind][4]:
		"box": p = [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), a]
		"tag": p = [a, Vector2(b.x - 20.0, a.y), Vector2(b.x - 3.0, mid.y), Vector2(b.x - 20.0, b.y), Vector2(a.x, b.y), a]
		"tail": p = [Vector2(a.x + 8.0, a.y), Vector2(b.x, a.y), b, Vector2(a.x + 8.0, b.y), Vector2(a.x + 22.0, mid.y), Vector2(a.x + 8.0, a.y)]
		"ribbon": p = [Vector2(a.x, rect.position.y), Vector2(a.x, b.y - 7.0), Vector2(mid.x, b.y - 27.0), Vector2(b.x, b.y - 7.0), Vector2(b.x, rect.position.y)]
	var out := []
	for i in p.size() - 1:
		out.append([_mirror(p[i], rect), _mirror(p[i + 1], rect)])
	for y in sews:
		out.append([Vector2(a.x + 2.0, rect.position.y + y), Vector2(b.x - 2.0, rect.position.y + y)])
	return out


static func stitches(a: Vector2, b: Vector2) -> int:
	var n := maxi(1, roundi(a.distance_to(b) / STITCH))
	return n


func _mirror(p: Vector2, rect: Rect2) -> Vector2:
	return Vector2(rect.position.x + rect.end.x - p.x, p.y) if flip else p


func _sew(ci: RID, a: Vector2, b: Vector2) -> void:
	var n := stitches(a, b)
	var turn := (b - a).angle()
	for i in n:
		RenderingServer.canvas_item_add_set_transform(ci, Transform2D(turn, a.lerp(b, (i + 0.5) / n)))
		RenderingServer.canvas_item_add_texture_rect(ci, Rect2(-THREAD * 0.5, THREAD), _thread.get_rid(), false, tint)
