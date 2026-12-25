extends RefCounted
## The town kit: Duff's locked look for rnddnd (Dec 21 2026), handmade in code by tools/town/src.
## Hands out pieces of the room with their paint already on. One material per piece, shared by every
## copy. The light set (`town_lo`: same pieces, a third of the triangles, half the paint) goes to phones
## that join through a browser and to anyone who turns LOW graphics on.
## The kit is built in metres; the game's tile is 4 units and the kit's is 3.334 m, so SCALE is 1.2.

const SCALE := 1.2
const WALL := 4.0                       # a wall's height in game units

const Small = preload("res://scripts/small_paint.gd")
static var _mats := {}
static var _hemi := 0.22


static var light := OS.has_feature("web")   # the room sets this once, before it asks for its first piece


static func dir() -> String:
	return "res://assets/models/town_lo/" if light else "res://assets/models/town/"


## Files follow the studio's name contract: rnddnd_town_<name>_v1.<ext>
static func file(what: String, ext: String) -> String:
	return "%srnddnd_town_%s_v1.%s" % [dir(), what, ext]


static func has(piece_name: String) -> bool:
	return ResourceLoader.exists(file(piece_name, "res"))


static func paint(piece_name: String, shader := "town") -> ShaderMaterial:
	var key := ("lo|" if light else "") + piece_name + "|" + shader
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/%s.gdshader" % shader)
		for k in ["col", "orm", "nrm"]:
			var t := Small.open(file(piece_name + "_" + k, "webp"))
			m.set_shader_parameter("t_" + k, t if t != null else Small.plain(k))
		if not (m.get_shader_parameter("t_col") as Texture2D).has_alpha():      # Dec 24 2026: the engine says no for every phone-packed file, so nothing glows by its paint. That is the look Duff approved; a true yes turns the mage's green gem white
			m.set_shader_parameter("emit", 0.0)               # nothing on this piece glows, so its paint ships without that channel
		m.set_shader_parameter("hemi", _hemi * (BODY_FILL if shader == "town_body" else 1.0))
		_mats[key] = m
	return _mats[key]


static func piece(piece_name: String, s := 1.0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = load(file(piece_name, "res"))
	n.material_override = paint(piece_name)
	n.scale = Vector3.ONE * SCALE * s
	return n


## How much light every painted surface gives itself: low in the cellar, high on the table map.
static func set_fill(x: float) -> void:
	if is_equal_approx(x, _hemi):
		return
	_hemi = x
	for k in _mats:
		(_mats[k] as ShaderMaterial).set_shader_parameter("hemi", x * (BODY_FILL if str(k).ends_with("town_body") else 1.0))


static func is_glow(n: MeshInstance3D) -> bool:
	var m := n.material_override as ShaderMaterial
	return m != null and m.shader.resource_path.ends_with("town_glow.gdshader")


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


## What each body holds in its right hand.
const HOLDS := {"knight": "prop_sword", "mage": "prop_staff", "rogue": "prop_knife", "barbarian": "prop_axe",
	"bard": "prop_rapier", "guest": "", "footman": "prop_candela"}
## Where the middle of a held piece sits, from the right wrist, in the rest pose: under the knuckles, and as far below the palm as the
## piece is thick, so the palm rests on it and doesn't sink in. The fingers are closed to match by tools/town/grip.gd.
const GRIP_X := -0.068
const PALM := 0.016
const THICK := {"prop_axe": 0.016, "prop_rapier": 0.012, "prop_candela": 0.007}      # half a handle, where it isn't 14 mm; the footman's own palm is only bone
const SLIDE := {"prop_sword": 0.028, "prop_knife": 0.030, "prop_rapier": 0.030}      # held this far down from the guard, or the first finger is in it


static func grip_at(piece_name: String, s := 1.0) -> Vector3:
	return Vector3(GRIP_X, -PALM - float(THICK.get(piece_name, 0.014)) * s, float(SLIDE.get(piece_name, 0.0)) * s)


const SIZE := {"guest": 1.14, "footman": 1.24, "barbarian": 1.10, "rogue": 0.96}      # the dead stand over you
const BODY_FILL := 1.7                    # people give themselves more light than stone does, so they read in the dark
const BACK := {"bard": "prop_lute"}       # slung across the back


## Heroes grow (Duff, Dec 24 2026): three outfits on the same body. 1 = worn, 2 = seasoned (the plain name), 3 = grand.
## The guest and the footman have one each.
const HEROES := ["knight", "mage", "rogue", "barbarian", "bard"]

## The body, fist or picture a hero wears at that look: dressed("fist_knight", 3) -> "fist_knight3".
static func dressed(what: String, look: int) -> String:
	return what + ["1", "", "3"][clampi(look, 1, 3) - 1] if person(what).trim_prefix("fist_") in HEROES else what


## Who that is, whatever they wear: person("knight3") -> "knight".
static func person(body_name: String) -> String:
	return body_name.rstrip("13")


static func has_body(body_name: String) -> bool:
	return HOLDS.has(person(body_name)) and ResourceLoader.exists(file("body_" + body_name, "scn"))


## A whole person (or what's left of one), feet at the origin, facing +Z, in game units.
static func body(body_name: String) -> Node3D:
	var root := Node3D.new()
	var b: Node3D = (load(file("body_" + body_name, "scn")) as PackedScene).instantiate()
	var who := person(body_name)
	b.scale = Vector3.ONE * SCALE * float(SIZE.get(who, 1.0))
	root.add_child(b)
	(b.find_child("Mesh", true, false) as MeshInstance3D).material_override = paint("body_" + body_name, "town_body")
	if str(HOLDS[who]) != "":
		var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
		var rest := sk.get_bone_global_rest(sk.find_bone("hand_r"))
		var p := piece(str(HOLDS[who]), 1.0 / SCALE)
		# the kit's grips point up +Y; in the hand they point toward the thumb
		p.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), rest.origin + grip_at(str(HOLDS[who])))
		b.find_child("At_hand_r", true, false).add_child(p)
	if BACK.has(who):
		var sp: Skeleton3D = b.find_child("Skeleton3D", true, false)
		var chest := sp.get_bone_global_rest(sp.find_bone("spine_03"))
		var l := piece(str(BACK[who]), 1.0 / SCALE)
		l.transform = chest.affine_inverse() * Transform3D(Basis(Vector3.BACK, deg_to_rad(-32.0)) * Basis(Vector3.UP, PI), chest.origin + Vector3(0.03, 0.025, -0.215))
		b.find_child("At_spine_03", true, false).add_child(l)
	return root


## The pick screen's hero: the same person in their own standing pose (clip "Pose", made by tools/town/poses.gd), with
## what they hold set where the pose wants it. Face them at the camera; they breathe on their own.
static func pose(body_name: String) -> Node3D:
	var root := body(body_name)
	var p := pose_prop(body_name)
	if not p.is_empty():
		for at in ["At_hand_r", "At_spine_03"]:
			for c in root.find_child(at, true, false).get_children():
				c.visible = false
		var n := piece(str(p[0]), 1.0 / SCALE)
		n.name = "PoseProp"
		n.transform = p[1]
		root.get_child(0).add_child(n)
	var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
	if ap.has_animation("Pose"):
		ap.play("Pose")
	return root


## What stands on its own in a pose: [piece, where in the body's space]. Kit grips are at the origin and point up +Y.
static func pose_prop(body_name: String) -> Array:
	match person(body_name):
		"knight":                             # point on the floor, both hands on the pommel
			return ["prop_sword", Transform3D(Basis(Vector3.RIGHT, PI) * Basis(Vector3.UP, 0.25), Vector3(0.0, 0.868, 0.254))]
		"mage":
			return ["prop_staff", Transform3D(Basis(Vector3.BACK, 0.05).scaled(Vector3.ONE * 1.30), Vector3(-0.285, 0.545, 0.235))]
		"barbarian":                          # across the shoulders, edge up
			return ["prop_axe", Transform3D(Basis(Vector3.DOWN, Vector3.RIGHT, Vector3.BACK), Vector3(-0.06, 1.345, -0.075))]
		"bard":
			var neck := Vector3(0.80, 0.56, 0.10).normalized()
			var face := (Vector3(0.05, 0.16, 1.0) - neck * neck.dot(Vector3(0.05, 0.16, 1.0))).normalized()
			return ["prop_lute", Transform3D(Basis(neck.cross(face), neck, face), Vector3(0.0, 1.045, 0.250))]
	return []


## A hero's small picture, for buttons (tools/town/pick_pictures.gd). The same for phones and browsers.
static func portrait(cls: String, look := 2) -> String:
	return "res://assets/ui/rnddnd_ui_hero_%s_v1.webp" % dressed(cls, look)
