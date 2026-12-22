extends RefCounted
## The town kit: Duff's locked look for rnddnd (Dec 21 2026), handmade in code by tools/town/src.
## Hands out pieces of the room with their paint already on. One material per piece, shared by every
## copy. Phones that join through a browser get the light set (`town_lo`): same pieces, fewer
## triangles, half the paint.
## The kit is built in metres; the game's tile is 4 units and the kit's is 3.334 m, so SCALE is 1.2.

const SCALE := 1.2
const WALL := 4.0                       # a wall's height in game units

static var _mats := {}
static var _hemi := 0.22


static func dir() -> String:
	var lo := "res://assets/models/town_lo/"
	return lo if OS.has_feature("web") and DirAccess.dir_exists_absolute(lo) else "res://assets/models/town/"


static func has(piece_name: String) -> bool:
	return ResourceLoader.exists(dir() + piece_name + ".res")


static func paint(piece_name: String, shader := "town") -> ShaderMaterial:
	var key := piece_name + "|" + shader
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % shader)
		for k in ["col", "orm", "nrm"]:
			m.set_shader_parameter("t_" + k, load(dir() + piece_name + "_" + k + ".webp"))
		m.set_shader_parameter("hemi", _hemi)
		_mats[key] = m
	return _mats[key]


static func piece(piece_name: String, s := 1.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = load(dir() + piece_name + ".res")
	n.material_override = paint(piece_name)
	n.scale = Vector3.ONE * SCALE * s
	return n


## How much light every painted surface gives itself: low in the cellar, high on the table map.
static func set_fill(x: float) -> void:
	if is_equal_approx(x, _hemi):
		return
	_hemi = x
	for k in _mats:
		(_mats[k] as ShaderMaterial).set_shader_parameter("hemi", x)


## The soft bloom round a lamp or candle. size in game units.
static func glow(size: float, power: float, tone := Color(1.0, 0.66, 0.34)) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	n.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/town_glow.gdshader")
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("tone", tone)
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
