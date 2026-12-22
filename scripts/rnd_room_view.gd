extends Node3D
## Draws the room from a seat's view: KayKit Dungeon pieces on the rules grid, heroes and skeletons
## with their own clips, and two cameras: first person (through one hero's eyes) and the overhead
## table map. It only ever shows what the view holds, so a phone cannot draw what it may not know.
## Art: KayKit (Kay Lousberg), CC0, unpacked by tools/unpack_kaykit.py. Lighting and layout are
## slice-1 first pass (DECLARED PLACEHOLDER dressing; the bar is Duff's "Unity or Unreal?" look).

const Rules = preload("res://scripts/rnd_rules.gd")
const Town = preload("res://scripts/rnd_town.gd")

const MODEL := "res://assets/models/kaykit/rnddnd_%s_v1.glb"
const EYE := 1.9
const HIDE := ["1H_Sword_Offhand", "Badge_Shield", "Rectangle_Shield", "Spike_Shield", "2H_Sword",
	"Spellbook", "Spellbook_open", "1H_Wand", "Knife_Offhand", "1H_Crossbow", "2H_Crossbow",
	"Throwable", "1H_Axe_Offhand", "2H_Axe", "Mug"]
const CLIPS := {
	"knight": {"idle": "Idle", "walk": "Walking_A", "hit": "1H_Melee_Attack_Chop"},
	"barbarian": {"idle": "Idle", "walk": "Walking_A", "hit": "1H_Melee_Attack_Slice_Diagonal"},
	"rogue": {"idle": "Idle", "walk": "Walking_B", "hit": "1H_Melee_Attack_Stab"},
	"mage": {"idle": "Idle", "walk": "Walking_A", "hit": "Spellcast_Shoot"},
	"bard": {"idle": "Idle", "walk": "Walking_B", "hit": "1H_Melee_Attack_Stab"},
	"minion": {"idle": "Idle_Combat", "walk": "Walking_D_Skeletons", "hit": "Unarmed_Melee_Attack_Punch_A", "die": "Death_C_Skeletons"},
	"warrior": {"idle": "Idle_Combat", "walk": "Walking_D_Skeletons", "hit": "Unarmed_Melee_Attack_Punch_B", "die": "Death_C_Skeletons"},
}
## What each class holds in its right hand in first person, glove and sleeve included (town kit).
const WEAPON := {"knight": "hand_sword", "barbarian": "hand_axe", "rogue": "hand_knife", "mage": "hand_staff", "bard": "hand_rapier"}
## And the left hand, by the item in it. The same right-hand pieces, mirrored.
const LEFT := {"torch": "hand_lamp", "blade": "hand_knife", "lockpick": "hand_key"}
## The bard's own model is being made by the art thread (Duff's locked look, Dec 21 2026). Until it
## goes in, he wears the rogue's KayKit body. One line to change when the art lands.
const STAND_IN := {"bard": "rogue"}
## Where the hands sit in front of the eye (camera space: +X right, +Y up, -Z ahead), and how a
## swing moves the right hand: [time 0..1, offset, turn in degrees]. The blade's grip runs off the
## bottom of the screen, so the fist is below the frame (Lethemoor's hands-in-view, without a glove model).
const RIGHT_AT := Vector3(0.165, -0.4, -0.6)
const RIGHT_TURN := Vector3(-16.0, 16.0, 13.0)
const LEFT_AT := Vector3(-0.17, -0.37, -0.58)
const LEFT_TURN := Vector3(-6.0, -10.0, -9.0)
const HAND_SIZE := 0.62                 # the kit's hands are life size; this fits them to the lens
const HAND_RAISE := Vector3(0, 0.10, 0)
const HANDS_LAYER := 2                 # render layer of the things in your hands: your own torch must not white them out
const SWING := [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.22, Vector3(0.03, 0.09, 0.05), Vector3(38.0, 8.0, -16.0)],        # wind up: back and high
	[0.42, Vector3(-0.13, 0.0, -0.17), Vector3(-72.0, 26.0, 44.0)],       # the cut: down and across
	[0.6, Vector3(-0.16, -0.06, -0.13), Vector3(-80.0, 30.0, 52.0)],      # follow through
	[1.0, Vector3.ZERO, Vector3.ZERO],
]
## Numbers a game feels through: DEV MENU -> TUNE moves them live (standards/03).
const TUNE := {"walk_speed": [3.0, 20.0], "turn_speed": [2.0, 20.0], "torch_energy": [0.2, 4.0], "fp_fov": [50.0, 100.0],
	"swing_time": [0.2, 1.2], "shake": [0.0, 2.0], "lunge": [0.0, 2.0]}

var walk_speed := 9.0
var turn_speed := 9.0
var torch_energy := 2.1
var fp_fov := 74.0
var swing_time := 0.55                 # seconds a first-person swing takes
var shake := 1.0                       # how hard the view jolts when you are hit
var lunge := 1.0                       # how far a skeleton steps in when it swings (tiles x 0.3)

## Counters the autoplay bot reads: each part of the fight's look really fired.
var swings := 0
var lunges := 0
var floats := 0
var flashes := 0
var jolts := 0

var mode := "top"                       # "fp", "top", or "show" (the title's backdrop: an empty room, a slow look around)
var show_cell := Vector2i(3, 5)
var show_yaw := -2.25
var watch := ""                         # actor id whose eyes the first-person camera uses
var cam: Camera3D
var view: Dictionary = {}

var _actors: Dictionary = {}            # id -> {node, anim, cls, path: Array[Vector3], yaw, alive, cell}
var _walls: Node3D
var _tall: Node3D
var _reach: Node3D
var _door: Node3D
var _lid: Node3D
var _torches: Array = []
var _hand_light: OmniLight3D
var _last_log := 0
var _t := 0.0
var _cam_yaw := 0.0
var _first_sync := true
var _env: Environment
var _moon: DirectionalLight3D
var _flames: Array = []                 # [node, phase] for every flame that flickers
var _dust: CPUParticles3D
var _vm: Node3D                         # what your hands hold, hung in front of the first-person camera
var _vm_key := ""
var _vm_right: Node3D
var _vm_left: Node3D
var _swing := 1.0                       # 0..1 through a swing; 1 = at rest
var _recoil := 0.0                      # 1 -> 0 after you are hit
var _trauma := 0.0
var _bob := 0.0
var _fx: Node3D
var _rough_done := {}
var _low := false                       # LOW graphics: no dust, no sparks off the flames


func _ready() -> void:
	add_to_group("tunable")
	add_to_group("camera_rig")              # Feel.impact shakes whatever is in this group
	var st: Node = get_node_or_null("/root/Settings")
	_low = st != null and bool(st.get_value("low_graphics"))
	_build_world()
	var dm: Node = get_node_or_null("/root/DebugMenu")
	if dm != null and dm.has_method("apply_tune"):
		dm.apply_tune(self)


func _piece(model: String, at: Vector3, yaw_deg := 0.0, parent: Node3D = null, s := 1.0) -> Node3D:
	var ps: PackedScene = load(MODEL % model)
	var n: Node3D = ps.instantiate()
	n.position = at
	n.rotation_degrees.y = yaw_deg
	n.scale = Vector3.ONE * s
	(parent if parent != null else self).add_child(n)
	if model.begins_with("dungeon_"):
		_matte(n)
	return n


## The pack's materials ship half-glossy, so a torch draws a plastic shine on stone and wood.
## Stone is matte. Each material is shared by every copy of a piece, so it is changed once.
func _matte(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (m as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as BaseMaterial3D
			if mat != null and not _rough_done.has(mat):
				_rough_done[mat] = true
				mat.roughness = 0.92
				mat.metallic_specular = 0.25


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("040407")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("46507c")              # only reaches pieces that aren't from the town kit
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.tonemap_white = 3.2
	env.fog_enabled = true
	env.fog_light_color = Color("1c3036")                  # marsh air: blue-green, only at the far end of a hall
	env.fog_density = 0.013
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_env = env
	_moon = DirectionalLight3D.new()
	_moon.rotation_degrees = Vector3(-62, 25, 0)
	_moon.light_color = Color("ffe3bd")
	_moon.light_energy = 0.0
	add_child(_moon)
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = 700.0
	add_child(cam)
	cam.make_current()
	_hand_light = OmniLight3D.new()
	_hand_light.light_color = Color("ffc486")
	_hand_light.omni_range = 15.0
	_hand_light.omni_attenuation = 1.0
	_hand_light.light_cull_mask = 1
	add_child(_hand_light)
	_fx = Node3D.new()
	add_child(_fx)
	# Dust in the torchlight: a few slow motes around the eye, first person only.
	_dust = CPUParticles3D.new()
	_dust.amount = 30
	_dust.lifetime = 7.0
	_dust.preprocess = 7.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(4.0, 1.6, 4.0)
	_dust.direction = Vector3(0.3, 0.2, 0.1)
	_dust.spread = 180.0
	_dust.gravity = Vector3.ZERO
	_dust.initial_velocity_min = 0.03
	_dust.initial_velocity_max = 0.12
	var mote := QuadMesh.new()
	mote.size = Vector2(0.014, 0.014)
	var mote_mat := StandardMaterial3D.new()
	mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mote_mat.albedo_color = Color(1.0, 0.78, 0.5, 0.3)
	mote_mat.albedo_texture = _soft_dot()
	mote.material = mote_mat
	_dust.mesh = mote
	add_child(_dust)
	_walls = Node3D.new()
	add_child(_walls)
	_tall = Node3D.new()
	add_child(_tall)
	_reach = Node3D.new()
	add_child(_reach)
	var size := Rules.room_size()
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color("1b1d26")
	rock.roughness = 1.0
	for y in size.y:
		for x in size.x:
			var c := Rules.cell_center(x, y)
			var t := Rules.tile(x, y)
			if t == "#":
				if _near_floor(x, y):
					var cap := MeshInstance3D.new()
					var box := BoxMesh.new()
					box.size = Vector3(Rules.CELL, 0.3, Rules.CELL)
					cap.mesh = box
					cap.material_override = rock
					cap.position = c + Vector3(0, 4.0, 0)
					_walls.add_child(cap)
				continue
			var closet := x > 7 and y < 3
			_town("floor1" if closet else "floor0", c, 90.0 * ((x + y * 3) % 4))
			_town("ceiling", c + Vector3(0, Town.WALL, 0), 90.0 if x > 7 and y > 3 else 0.0, _tall)
			for i in 4:
				var d: Vector2i = Rules.DIRS[i]
				if Rules.tile(x + d.x, y + d.y) != "#" or (t == "x" and i == 1):
					continue
				_wall(x, y, i)
			match t:
				"P":
					_town("pillar1" if (x + y) % 2 == 0 else "pillar0", c, 0.0, _walls)
				"D":
					_door = _town("doorway", c, 90.0, _walls)
					var leaf := Town.piece("door", 1.0 / Town.SCALE)
					leaf.name = "wall_doorway_door"
					leaf.position = Vector3(-0.5, 0, 0)
					_door.add_child(leaf)
				"c":
					var chest := _town("trunk", c + Vector3(0, 0, -0.4), 0.0)
					_lid = Town.piece("trunk_lid", 1.0 / Town.SCALE)
					_lid.position = Vector3(0, 0.40, -0.30)
					chest.add_child(_lid)
					_town("tokens", c + Vector3(1.2, 0.02, 0.8), 30.0)
				"b":
					_town("barrels", c + Vector3(0.9, 0, -0.9), 0.0, _tall)
					_town("barrelstack", c + Vector3(-0.7, 0, 0.75), 200.0, _tall, 0.9)
				"x":
					_way_out(x, y, c)
	# Dressing against the walls (never in the middle of a tile: heroes stand there).
	_torch(1, 1, 0)
	_torch(5, 6, 2)
	_torch(10, 1, 0)
	_torch(12, 6, 1)
	_torch(8, 5, 3)
	_torch(1, 4, 3)
	_town("banner", Rules.cell_center(3, 1) + Vector3(0, 0, -1.9), 0.0, _tall)
	_town("table", Rules.cell_center(5, 1) + Vector3(0.6, 0, -0.9), 20.0, _tall)
	_town("stool", Rules.cell_center(4, 1) + Vector3(1.0, 0, -0.8), 0.0, _tall)
	_town("rubble", Rules.cell_center(1, 6) + Vector3(-0.8, 0, 1.0), 40.0, _tall)
	_town("crates", Rules.cell_center(6, 6) + Vector3(1.0, 0, 1.0), 195.0, _tall, 0.9)
	_town("keg", Rules.cell_center(11, 1) + Vector3(0.3, 0, -1.15), 0.0, _tall)
	_town("shelves", Rules.cell_center(10, 2) + Vector3(0, 0, 1.4), 180.0, _tall)
	_town("lutecase", Rules.cell_center(9, 1) + Vector3(0.6, 0, -1.3), 8.0, _tall)
	_town("oars", Rules.cell_center(12, 6) + Vector3(-0.6, 2.2, 1.9), 180.0, _tall)
	_town("candles", Rules.cell_center(8, 6) + Vector3(-1.2, 0.02, 1.2), 0.0, _tall)
	_glow(Rules.cell_center(8, 6) + Vector3(-1.2, 0.36, 1.2), 1.3, 0.5)
	_town("grate", Rules.cell_center(3, 6) + Vector3(0, 0.03, 0), 0.0)
	_town("curtain", Rules.cell_center(10, 4) + Vector3(0, 0, -1.9), 0.0, _tall)
	_town("rubble", Rules.cell_center(6, 1) + Vector3(1.0, 0, -1.0), -60.0, _tall, 0.8)
	_town("crates", Rules.cell_center(9, 6) + Vector3(0.9, 0, 1.1), 160.0, _tall, 0.75)
	_town("keyring", Rules.cell_center(6, 3) + Vector3(1.72, 1.9, 0), -90.0, _tall)


## Which face each wall wears. Cell x, y and side (0 north, 1 east, 2 south, 3 west); the rest are plain.
const NICHES := [Vector3i(2, 6, 2), Vector3i(1, 3, 3), Vector3i(11, 6, 2), Vector3i(12, 1, 1)]
const CRACKS := [Vector3i(2, 1, 0), Vector3i(1, 5, 3), Vector3i(6, 4, 1), Vector3i(8, 4, 0), Vector3i(12, 5, 1), Vector3i(4, 6, 2), Vector3i(9, 2, 2)]


## A piece of the town kit. Pieces face +Z at yaw 0.
func _town(piece_name: String, at: Vector3, yaw_deg := 0.0, parent: Node3D = null, s := 1.0) -> Node3D:
	var n := Town.piece(piece_name, s)
	n.position = at
	n.rotation_degrees.y = yaw_deg
	(parent if parent != null else self).add_child(n)
	return n


## A wall stands on the edge of its tile and faces into the room.
func _wall(x: int, y: int, side: int) -> void:
	var d: Vector2i = Rules.DIRS[side]
	var key := Vector3i(x, y, side)
	_town("wall2" if key in NICHES else ("wall1" if key in CRACKS else "wall0"),
		Rules.cell_center(x, y) + Vector3(d.x, 0, d.y) * (Rules.CELL * 0.5), [0.0, -90.0, 180.0, 90.0][side], _walls)


func _glow(at: Vector3, size: float, power: float, tone := Color(1.0, 0.66, 0.34)) -> void:
	var g := Town.glow(size, power, tone)
	g.position = at
	_tall.add_child(g)


## The way out: wet steps climbing east between two walls into blue night air.
func _way_out(x: int, y: int, c: Vector3) -> void:
	_town("stairs", c + Vector3(0.55, 0, 0), -90.0, _tall)
	for side in [0, 2]:
		_wall(x + 1, y, side)
	_glow(c + Vector3(4.6, 3.4, 0), 6.5, 0.55, Color("7fb0c8"))
	var sky := OmniLight3D.new()
	sky.light_color = Color("9cc4d8")
	sky.light_energy = 1.6
	sky.omni_range = 11.0
	sky.position = c + Vector3(4.2, 3.9, 0)
	add_child(sky)


func _near_floor(x: int, y: int) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if Rules.tile(x + dx, y + dy) != "#":
				return true
	return false


## A lit lantern on one wall of a cell. side: 0 north, 1 east, 2 south, 3 west.
func _torch(x: int, y: int, side: int) -> void:
	var d := Vector3(Rules.DIRS[side].x, 0, Rules.DIRS[side].y)
	var wall := Rules.cell_center(x, y) + d * (Rules.CELL * 0.5 - 0.16) + Vector3(0, 2.15, 0)
	_town("lamp", wall, [0.0, -90.0, 180.0, 90.0][side], _tall)
	var glass := wall - d * 0.36 * Town.SCALE + Vector3(0, 0.16 * Town.SCALE, 0)
	_glow(glass - d * 0.05, 1.9, 0.42)
	_glow(glass, 5.0, 0.10, Color(1.0, 0.58, 0.28))
	var l := OmniLight3D.new()
	l.light_color = Color("ffa650")
	l.omni_range = 13.0
	l.omni_attenuation = 0.95
	l.position = glass - d * 0.35 + Vector3(0, -0.05, 0)
	add_child(l)
	_torches.append(l)


## A flame: a bright teardrop that flickers, with sparks rising off it. No light of its own.
func _flame(parent: Node3D, at: Vector3, size: float) -> Node3D:
	var root := Node3D.new()
	root.position = at
	parent.add_child(root)
	for layer in 2:
		var body := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = (0.17 if layer == 0 else 0.09) * size
		ball.height = (0.62 if layer == 0 else 0.36) * size
		ball.radial_segments = 10
		ball.rings = 6
		body.mesh = ball
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(1.0, 0.42, 0.1, 0.75) if layer == 0 else Color(1.0, 0.9, 0.55, 0.95)
		body.material_override = mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.position.y = (0.1 if layer == 0 else 0.02) * size
		root.add_child(body)
	var sparks := CPUParticles3D.new()
	sparks.visible = not _low
	sparks.amount = 7
	sparks.lifetime = 1.1
	sparks.direction = Vector3.UP
	sparks.spread = 22.0
	sparks.gravity = Vector3(0, 0.6, 0)
	sparks.initial_velocity_min = 0.35 * size
	sparks.initial_velocity_max = 0.9 * size
	sparks.scale_amount_min = 0.4
	sparks.scale_amount_max = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07) * size
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.albedo_color = Color(1.0, 0.6, 0.2, 0.9)
	sm.albedo_texture = _soft_dot()
	q.material = sm
	sparks.mesh = q
	sparks.position.y = 0.2 * size
	root.add_child(sparks)
	_flames.append([root, randf() * 10.0])
	return root


# ---------------------------------------------------------------- view -> scene

func sync(v: Dictionary) -> void:
	view = v
	var seen := {}
	for id in v.get("actors", {}):
		var a: Dictionary = v.actors[id]
		seen[id] = true
		if not _actors.has(id):
			_spawn(id, a)
		var e: Dictionary = _actors[id]
		var cell := Vector2i(int(a.x), int(a.y))
		if cell != e.cell:
			if _first_sync or not bool(e.alive):
				e.node.position = Rules.cell_center(cell.x, cell.y)
			else:
				for p in _route(e.cell, cell):
					e.path.append(Rules.cell_center(p.x, p.y))
			e.cell = cell
		var dir: Vector2i = Rules.DIRS[int(a.f)]
		e.yaw = atan2(dir.x, dir.y)
		if bool(e.alive) and not bool(a.alive):
			_play(e, "die", false)
		e.alive = bool(a.alive)
	for id in _actors.keys():
		if not seen.has(id):
			_actors[id].node.queue_free()
			_actors.erase(id)
	for entry in v.get("log", []):
		var n := int(entry.n)
		if n <= _last_log:
			continue
		_last_log = n
		var die: Dictionary = entry.get("roll", {})
		if not _first_sync and die.has("target") and _actors.has(str(entry.who)):
			_play(_actors[str(entry.who)], "hit", false)
			var tid := str(die.target)
			if bool(die.ok) and _actors.has(tid) and bool(_actors[tid].alive):
				_play(_actors[tid], "hurt", false)
			_strike_fx(str(entry.who), tid, die)
	_first_sync = false


func _spawn(id: String, a: Dictionary) -> void:
	var cls := str(a.cls)
	var file := ("monster_skeleton_%s" % cls) if a.kind == "mob" else ("hero_%s" % STAND_IN.get(cls, cls))
	var node := _piece(file, Rules.cell_center(int(a.x), int(a.y)))
	for h in HIDE:
		var m := node.find_child(h, true, false)
		if m != null:
			m.visible = false
	var anim: AnimationPlayer = node.find_child("AnimationPlayer", true, false)
	var e := {"node": node, "anim": anim, "cls": cls, "path": [], "yaw": 0.0, "alive": bool(a.alive),
		"cell": Vector2i(int(a.x), int(a.y)), "busy": 0.0, "now": "", "lunge": 0.0, "lunge_dir": Vector3.ZERO, "flash": 0.0, "meshes": []}
	for m in node.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).visible:
			e.meshes.append(m)
	var dir: Vector2i = Rules.DIRS[int(a.f)]
	e.yaw = atan2(dir.x, dir.y)
	node.rotation.y = e.yaw
	_actors[id] = e
	if anim != null:
		for clip in ["idle", "walk"]:
			var nm := _clip(e, clip)
			if anim.has_animation(nm):
				anim.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
	if bool(a.alive):
		_play(e, "idle", true)
	else:
		_play(e, "dead", true)


func _clip(e: Dictionary, what: String) -> String:
	var set: Dictionary = CLIPS.get(e.cls, CLIPS["knight"])
	match what:
		"hurt": return "Hit_A"
		"die": return str(set.get("die", "Death_A"))
		"dead": return "Death_C_Pose" if set.has("die") else "Death_A_Pose"
	return str(set.get(what, "Idle"))


func _play(e: Dictionary, what: String, quiet: bool) -> void:
	var anim: AnimationPlayer = e.anim
	if anim == null:
		return
	var nm := _clip(e, what)
	if not anim.has_animation(nm) or (quiet and e.now == what):
		return
	e.now = what
	anim.play(nm, 0.15)
	if what in ["hit", "hurt", "die"]:
		e.busy = anim.get_animation(nm).length if what != "die" else 9999.0


## Walkable route between two cells for the walk animation (bodies ignored: the host already said yes).
func _route(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var came := {from: from}
	var q: Array[Vector2i] = [from]
	while not q.is_empty() and not came.has(to):
		var c: Vector2i = q.pop_front()
		for d in Rules.DIRS:
			var n := c + d
			var t := Rules.tile(n.x, n.y)
			if came.has(n) or t in ["#", "P", "c", "b"]:
				continue
			came[n] = c
			q.append(n)
	var out: Array[Vector2i] = []
	if not came.has(to):
		return [to]
	var c2 := to
	while c2 != from:
		out.push_front(c2)
		c2 = came[c2]
	return out


func _process(dt: float) -> void:
	_t += dt
	for i in _torches.size():
		var l: OmniLight3D = _torches[i]
		l.light_energy = torch_energy * (0.84 + 0.16 * sin(_t * (7.0 + i)) * sin(_t * (3.1 + i * 0.7)))
	for f in _flames:
		var fl: Node3D = f[0]
		if is_instance_valid(fl):
			var ph: float = f[1]
			fl.scale = Vector3(1.0 + 0.1 * sin(_t * 11.0 + ph), 1.0 + 0.2 * sin(_t * 8.3 + ph * 2.0) * sin(_t * 5.1 + ph), 1.0 + 0.1 * cos(_t * 9.7 + ph))
	_fx_tick(dt)
	for id in _actors:
		var e: Dictionary = _actors[id]
		var node: Node3D = e.node
		e.busy = maxf(0.0, float(e.busy) - dt)
		if not e.path.is_empty():
			var goal: Vector3 = e.path[0]
			var to := goal - node.position
			var step := walk_speed * dt
			if to.length() <= step:
				node.position = goal
				e.path.pop_front()
			else:
				node.position += to.normalized() * step
				node.rotation.y = lerp_angle(node.rotation.y, atan2(to.x, to.z), minf(1.0, turn_speed * dt))
			if bool(e.alive):
				_play(e, "walk", true)
		else:
			node.rotation.y = lerp_angle(node.rotation.y, float(e.yaw), minf(1.0, turn_speed * dt))
			if bool(e.alive) and float(e.busy) <= 0.0:
				_play(e, "idle", true)
			# A swing steps into its target and back out (the rules never see this).
			if float(e.lunge) > 0.0:
				e.lunge = maxf(0.0, float(e.lunge) - dt / 0.42)
				var home := Rules.cell_center(e.cell.x, e.cell.y)
				node.position = home + (e.lunge_dir as Vector3) * sin((1.0 - float(e.lunge)) * PI) * Rules.CELL * 0.3 * lunge
		if float(e.flash) > 0.0:
			e.flash = maxf(0.0, float(e.flash) - dt / 0.22)
			_tint(e)
		node.visible = not (mode == "fp" and id == watch)
	if _door != null:
		var leaf: Node3D = _door.find_child("wall_doorway_door", true, false)
		if leaf != null:
			leaf.rotation.y = lerp_angle(leaf.rotation.y, deg_to_rad(-105.0) if bool(view.get("door", false)) else 0.0, minf(1.0, 6.0 * dt))
	if _lid != null:
		_lid.rotation.x = lerp_angle(_lid.rotation.x, deg_to_rad(-70.0) if bool(view.get("chest", false)) else 0.0, minf(1.0, 6.0 * dt))
	var top := mode == "top"
	_walls.scale.y = lerpf(_walls.scale.y, 0.32 if top else 1.0, minf(1.0, 8.0 * dt))
	_tall.visible = not top
	# The table map is read from across a room: lift the light and the tokens. First person stays dim.
	# A candle-lit model on a table, not a blueprint: warm key light, soft neutral fill.
	_moon.light_energy = 0.85 if top else 0.0
	_env.ambient_light_energy = 1.25 if top else 0.42
	_env.ambient_light_color = Color("9a8f86") if top else Color("46507c")
	_env.fog_enabled = not top
	Town.set_fill(1.15 if top else (0.42 if mode == "show" else 0.36))
	for id in _actors:
		_actors[id].node.scale = Vector3.ONE * (1.7 if top else 1.0)
	_update_camera(dt)
	_hands(dt)
	_dust.visible = not top and not _low
	_dust.global_position = cam.global_position
	hurt = maxf(0.0, hurt - dt * 1.6)


func _update_camera(dt: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	if mode == "show":
		# The title's backdrop: standing in the hall, looking slowly from side to side. Nobody home yet.
		cam.set_perspective(70.0, cam.near, cam.far)
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		cam.position = Rules.cell_center(show_cell.x, show_cell.y) + Vector3(0, EYE, 0)
		cam.rotation = Vector3(deg_to_rad(-4.0), show_yaw + sin(_t * 0.13) * 0.42, 0)
		_hand_light.position = cam.position + Vector3(0, 0.4, 0)
		_hand_light.light_energy = 3.2 * (0.9 + 0.1 * sin(_t * 9.0) * sin(_t * 4.3))
		_env.ambient_light_energy = 0.7
		return
	if mode == "fp" and _actors.has(watch):
		var e: Dictionary = _actors[watch]
		var eye: Vector3 = e.node.position + Vector3(0, EYE, 0)
		var want := float(e.yaw) + PI                           # the model faces +Z, a camera looks down -Z
		if not e.path.is_empty():
			var to: Vector3 = e.path[0] - e.node.position
			if to.length() > 0.05:
				want = atan2(to.x, to.z) + PI
		_cam_yaw = lerp_angle(_cam_yaw, want, minf(1.0, turn_speed * dt))
		# Off-axis view: the eye line sits in the middle of the screen ABOVE the control deck, not
		# behind it. Same field of view; the picture is only slid up by half the deck's height.
		var near_h := 2.0 * cam.near * tan(deg_to_rad(fp_fov) * 0.5)
		cam.set_frustum(near_h, Vector2(0, -near_h * deck * 0.5), cam.near, cam.far)
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		cam.position = cam.position.lerp(eye, minf(1.0, 14.0 * dt)) if cam.position.distance_to(eye) < 12.0 else eye
		cam.rotation = Vector3(deg_to_rad(-6.0), _cam_yaw, 0)
		# A hit jolts the view; it settles in well under a second.
		_trauma = maxf(0.0, _trauma - dt * 2.2)
		var j := _trauma * _trauma * 0.06 * shake
		cam.rotation += Vector3(sin(_t * 61.0), sin(_t * 53.0 + 1.3), sin(_t * 47.0 + 2.1) * 0.6) * j
		var a: Dictionary = view.get("actors", {}).get(watch, {})
		var torch := str(a.get("hand", "")) == "torch"
		# The torch in your left hand is the light; without one, a dim glow from where you stand.
		_hand_light.position = cam.global_transform * Vector3(-0.25, 0.25, 0.1) if torch else cam.position + Vector3(0, 0.3, 0)
		_hand_light.light_energy = (2.9 if torch else 1.5) * (0.9 + 0.1 * sin(_t * 9.0) * sin(_t * 4.3))
		return
	# Overhead table map: fit the whole room into the part of the screen the HUD leaves free
	# (`inset`), long side along the screen's long side, so every tile can be tapped.
	var size := Rules.room_size()
	var w := size.x * Rules.CELL
	var h := size.y * Rules.CELL
	var centre := Vector3(w * 0.5, 0, h * 0.5)
	var free := Vector2(maxf(vp.x - inset.position.x - inset.size.x, 120.0), maxf(vp.y - inset.position.y - inset.size.y, 120.0))
	var portrait := free.y > free.x
	var yaw := PI * 0.5 if portrait else 0.0
	var across := h if portrait else w
	var down := w if portrait else h
	cam.set_perspective(38.0, cam.near, cam.far)
	var half := tan(deg_to_rad(cam.fov * 0.5))
	var pitch := deg_to_rad(68.0)
	var world_per_px := 2.0 * half / maxf(vp.y, 1.0)              # per unit of distance
	var dist := maxf(down * sin(pitch) / (free.y * world_per_px), across / (free.x * world_per_px)) * top_margin
	var back := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, yaw)
	cam.position = centre + back * dist
	cam.look_at(centre, Vector3.UP)
	# Slide the picture so the room sits in the middle of the free area.
	cam.h_offset = -(inset.position.x - inset.size.x) * 0.5 * world_per_px * dist
	cam.v_offset = (inset.position.y - inset.size.y) * 0.5 * world_per_px * dist
	_hand_light.light_energy = 0.0
	_cam_yaw = cam.rotation.y


# ---------------------------------------------------------------- the fight you can feel

var hurt := 0.0                          # 1 -> 0 after the watched hero is hit (the screen reads it for its red edge)
var deck := 0.0                          # share of the screen's height the phone's control deck covers (0..1)


## Feel.impact and the room itself call this: 0..1, how hard the view jolts.
func add_trauma(x: float) -> void:
	_trauma = minf(1.0, _trauma + x)


## One attack roll, shown: the attacker steps in, the target flashes, a number floats up, sparks
## fly, and in first person your own weapon swings or your view takes the blow. Look only: the
## roll was made by the rules before any of this runs.
func _strike_fx(who: String, target: String, die: Dictionary) -> void:
	var hit := bool(die.get("ok", false))
	var crit := str(die.get("label", "")) == "CRIT"
	var from: Dictionary = _actors[who]
	if mode == "fp" and who == watch:
		_swing = 0.0
		swings += 1
	elif _actors.has(target):
		var to_target: Vector3 = (_actors[target].node.position - from.node.position)
		to_target.y = 0.0
		if to_target.length() > 0.1:
			from.lunge = 1.0
			from.lunge_dir = to_target.normalized()
			lunges += 1
	if not _actors.has(target):
		return
	var t: Dictionary = _actors[target]
	var chest: Vector3 = t.node.position + Vector3(0, 1.3, 0)
	var mine := mode == "fp" and target == watch
	if hit:
		t.flash = 1.0
		flashes += 1
		var feel: Node = get_node_or_null("/root/Feel")
		if feel != null and not mine:
			feel.burst(chest, 1.0 if crit else 0.5, _fx)
		if mine:
			_recoil = 1.0
			hurt = 1.0
			add_trauma(1.0 if crit else 0.75)
			jolts += 1
		else:
			add_trauma(0.45 if crit else 0.25)
	if not mine:
		var dmg := int(die.get("dmg", 0))
		_float(chest + Vector3(0, 0.15, 0), ("CRIT  -%d" % dmg) if crit else (("-%d" % dmg) if hit else "MISS"),
			Color("ffd24a") if crit else (Color("ff5a4d") if hit else Color("c9d2e3")), 1.35 if crit else 1.0)


## A word that rises off a body and fades: damage, MISS, CRIT. Shape and word carry it, not colour alone.
func _float(at: Vector3, text: String, color: Color, big := 1.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.outline_size = 28
	l.modulate = color
	l.outline_modulate = Color(0.04, 0.03, 0.05)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011 * big
	l.render_priority = 5
	var s: Node = get_node_or_null("/root/Settings")
	if s != null and s.has_method("text_scale"):
		l.pixel_size *= s.text_scale()
	l.position = at
	l.set_meta("age", 0.0)
	_fx.add_child(l)
	floats += 1


func _fx_tick(dt: float) -> void:
	for c in _fx.get_children():
		if not c is Label3D:
			continue
		var age: float = float(c.get_meta("age")) + dt
		c.set_meta("age", age)
		c.position.y += dt * (1.4 - age) * 0.55
		c.modulate.a = clampf(1.6 - age * 1.3, 0.0, 1.0)
		c.outline_modulate.a = c.modulate.a
		if age > 1.25:
			c.queue_free()


## White-hot for a blink when a blow lands.
func _tint(e: Dictionary) -> void:
	var k := float(e.flash)
	for m in e.meshes:
		var mi := m as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		if k <= 0.0:
			mi.material_overlay = null
			continue
		var mat := mi.material_overlay as StandardMaterial3D
		if mat == null:
			mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mi.material_overlay = mat
		mat.albedo_color = Color(1.0, 0.86, 0.7, 0.85 * k)


# ---------------------------------------------------------------- first-person hands

func _build_hands(cls: String, hand: String) -> void:
	if _vm != null:
		for f in _flames.duplicate():
			if not is_instance_valid(f[0]) or _vm.is_ancestor_of(f[0]):
				_flames.erase(f)
		_vm.queue_free()
		_vm = null
	if cls == "":
		return
	_vm = Node3D.new()
	cam.add_child(_vm)
	_vm_right = Node3D.new()
	_vm.add_child(_vm_right)
	var weapon := Town.piece(str(WEAPON.get(cls, WEAPON["knight"])), HAND_SIZE / Town.SCALE)
	weapon.position = HAND_RAISE
	_vm_right.add_child(weapon)
	var fill := OmniLight3D.new()                              # soft light of their own, so they read without glare
	fill.light_color = Color("ffc48a")
	fill.light_energy = 0.55
	fill.omni_range = 2.0
	fill.light_cull_mask = HANDS_LAYER
	fill.position = Vector3(0, 0.15, -0.2)
	_vm.add_child(fill)
	_vm_left = Node3D.new()
	_vm.add_child(_vm_left)
	if LEFT.has(hand):
		var held := Town.piece(str(LEFT[hand]), HAND_SIZE / Town.SCALE)
		held.position = HAND_RAISE
		held.scale.x = -held.scale.x
		_vm_left.add_child(held)
		if hand == "torch":
			var g := Town.glow(0.5, 0.5)
			g.position = HAND_RAISE + Vector3(0.0, 0.17, 0.0)
			_vm_left.add_child(g)
	_hands_layer(_vm)


## Everything in your hands draws on its own layer, casts no shadow and stays matte.
func _hands_layer(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.material_override == null:                           # flames keep their own glow
			mi.layers = HANDS_LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A small round glow for sparks and dust, so a particle is a point of light and not a square.
static var _dot: GradientTexture2D
static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.width = 32
		_dot.height = 32
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		_dot.gradient = g
	return _dot


## Where a swing has the right hand at time t (0..1): [offset, turn in degrees], eased between keys.
static func swing_pose(t: float) -> Array:
	for i in range(1, SWING.size()):
		if t <= float(SWING[i][0]):
			var a: Array = SWING[i - 1]
			var b: Array = SWING[i]
			var k := smoothstep(0.0, 1.0, (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
			return [(a[1] as Vector3).lerp(b[1], k), (a[2] as Vector3).lerp(b[2], k)]
	return [Vector3.ZERO, Vector3.ZERO]


func _hands(dt: float) -> void:
	var a: Dictionary = view.get("actors", {}).get(watch, {})
	var show := mode == "fp" and _actors.has(watch) and bool(a.get("alive", false))
	var key := ("%s|%s" % [a.get("cls", ""), a.get("hand", "")]) if show else ""
	if key != _vm_key:
		_vm_key = key
		_build_hands(str(a.get("cls", "")) if show else "", str(a.get("hand", "")))
	if _vm == null:
		return
	_swing = minf(1.0, _swing + dt / maxf(swing_time, 0.05))
	_recoil = maxf(0.0, _recoil - dt * 2.6)
	var walking: bool = not _actors[watch].path.is_empty()
	_bob += dt * (10.0 if walking else 1.7)
	var sway := Vector3(sin(_bob * 0.5) * (0.014 if walking else 0.004), absf(sin(_bob)) * (0.022 if walking else 0.006), 0)
	var k := swing_pose(_swing)
	var flinch := Vector3(0, -0.13, 0.07) * _recoil
	_vm_right.position = RIGHT_AT + sway + (k[0] as Vector3) + flinch
	_vm_right.rotation_degrees = RIGHT_TURN + (k[1] as Vector3) + Vector3(12, 0, -9) * _recoil
	_vm_left.position = LEFT_AT + Vector3(-sway.x, sway.y * 0.8, 0) + flinch
	_vm_left.rotation_degrees = LEFT_TURN + Vector3(8, 0, 7) * _recoil


var top_margin := 1.12                  # breathing room around the map

## Screen edges the HUD covers, in canvas units: position = (left, top), size = (right, bottom).
var inset := Rect2(0, 0, 0, 0)


# ---------------------------------------------------------------- taps and highlights

## The grid cell under a screen point (or (-1,-1) when the tap misses the floor).
func cell_at(screen: Vector2) -> Vector2i:
	var from := cam.global_position if cam.projection == Camera3D.PROJECTION_FRUSTUM else cam.project_ray_origin(screen)
	var dir := ray_through(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var t := -from.y / dir.y
	if t <= 0.0 or t > 200.0:
		return Vector2i(-1, -1)
	var p := from + dir * t
	var c := Vector2i(int(floor(p.x / Rules.CELL)), int(floor(p.z / Rules.CELL)))
	return c if Rules.is_floor(c.x, c.y) else Vector2i(-1, -1)


## The direction a screen point looks along. First person uses an off-axis view (the picture is
## slid up above the control deck), and the engine's own project_ray_normal leaves that slide out,
## so a tap would land a tile short. This puts it back in.
func ray_through(screen: Vector2) -> Vector3:
	if cam.projection != Camera3D.PROJECTION_FRUSTUM:
		return cam.project_ray_normal(screen)
	var vp := get_viewport().get_visible_rect().size
	var half_h := cam.size * 0.5
	var half_w := half_h * vp.x / maxf(vp.y, 1.0)
	var local := Vector3((screen.x / vp.x * 2.0 - 1.0) * half_w + cam.frustum_offset.x,
		(1.0 - screen.y / vp.y * 2.0) * half_h + cam.frustum_offset.y, -cam.near)
	return (cam.global_transform.basis * local).normalized()


## Where a cell or a hero is on screen (for name tags and for the bot's real taps).
func screen_of_cell(c: Vector2i, up := 0.0) -> Vector2:
	return cam.unproject_position(Rules.cell_center(c.x, c.y) + Vector3(0, up, 0))


func screen_of_actor(id: String, up := 2.6) -> Vector2:
	if not _actors.has(id):
		return Vector2(-999, -999)
	var p: Vector3 = _actors[id].node.position + Vector3(0, up * (0.6 if mode == "top" else 1.0), 0)
	if cam.is_position_behind(p):
		return Vector2(-999, -999)
	return cam.unproject_position(p)


func moving() -> bool:
	for id in _actors:
		if not _actors[id].path.is_empty():
			return true
	return false


## Light up the tiles the active hero can walk to this turn. Shape cue: a ring, not only a colour.
func show_reach(cells: Dictionary, color: Color) -> void:
	for c in _reach.get_children():
		c.queue_free()
	for c in cells:
		if int(cells[c]) == 0:
			continue
		var m := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.85
		ring.outer_radius = 1.02
		ring.rings = 20
		ring.ring_segments = 4
		m.mesh = ring
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color, 0.85 if mode == "top" else 0.4)   # loud on the map, a hint underfoot
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material_override = mat
		m.scale = Vector3(1, 0.12, 1)
		m.position = Rules.cell_center(c.x, c.y) + Vector3(0, 0.12, 0)
		_reach.add_child(m)
