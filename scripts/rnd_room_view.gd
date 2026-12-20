extends Node3D
## Draws the room from a seat's view: KayKit Dungeon pieces on the rules grid, heroes and skeletons
## with their own clips, and two cameras: first person (through one hero's eyes) and the overhead
## table map. It only ever shows what the view holds, so a phone cannot draw what it may not know.
## Art: KayKit (Kay Lousberg), CC0, unpacked by tools/unpack_kaykit.py. Lighting and layout are
## slice-1 first pass (DECLARED PLACEHOLDER dressing; the bar is Duff's "Unity or Unreal?" look).

const Rules = preload("res://scripts/rnd_rules.gd")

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
	"minion": {"idle": "Idle_Combat", "walk": "Walking_D_Skeletons", "hit": "Unarmed_Melee_Attack_Punch_A", "die": "Death_C_Skeletons"},
	"warrior": {"idle": "Idle_Combat", "walk": "Walking_D_Skeletons", "hit": "Unarmed_Melee_Attack_Punch_B", "die": "Death_C_Skeletons"},
}
## Numbers a game feels through: DEV MENU -> TUNE moves them live (standards/03).
const TUNE := {"walk_speed": [3.0, 20.0], "turn_speed": [2.0, 20.0], "torch_energy": [0.2, 4.0], "fp_fov": [50.0, 100.0]}

var walk_speed := 9.0
var turn_speed := 9.0
var torch_energy := 1.7
var fp_fov := 74.0

var mode := "top"                       # "fp" or "top"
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


func _ready() -> void:
	add_to_group("tunable")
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
	return n


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("07080c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("5b6690")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("0b0d14")
	env.fog_density = 0.018
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_env = env
	_moon = DirectionalLight3D.new()
	_moon.rotation_degrees = Vector3(-62, 25, 0)
	_moon.light_color = Color("aab8e8")
	_moon.light_energy = 0.0
	add_child(_moon)
	cam = Camera3D.new()
	cam.near = 0.2
	cam.far = 700.0
	add_child(cam)
	cam.make_current()
	_hand_light = OmniLight3D.new()
	_hand_light.light_color = Color("ffb36b")
	_hand_light.omni_range = 13.0
	_hand_light.omni_attenuation = 1.4
	add_child(_hand_light)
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
			_piece("dungeon_floor_dirt_large" if closet else "dungeon_floor_tile_large", c, 90.0 * ((x + y * 3) % 4))
			for i in 4:
				var d: Vector2i = Rules.DIRS[i]
				if Rules.tile(x + d.x, y + d.y) != "#" or (t == "x" and i == 1):
					continue
				var w := _piece("dungeon_wall_cracked" if (x * 5 + y * 11 + i) % 7 == 0 else "dungeon_wall",
					c + Vector3(d.x, 0, d.y) * (Rules.CELL * 0.5), 0.0 if d.x == 0 else 90.0, _walls)
				if d.x != 0:
					w.scale.y = 1.002                               # no flicker where two wall tops overlap
			match t:
				"P":
					_piece("dungeon_pillar_decorated" if (x + y) % 2 == 0 else "dungeon_pillar", c, 0.0, _walls)
				"D":
					_door = _piece("dungeon_wall_doorway", c, 90.0, _walls)
				"c":
					var chest := _piece("dungeon_chest", c + Vector3(0, 0, -0.4), 0.0)
					_lid = chest.find_child("chest_lid", true, false)
					_piece("dungeon_coin_stack_small", c + Vector3(1.3, 0, 0.9), 30.0)
				"b":
					_piece("dungeon_barrel_large", c + Vector3(0.7, 0, -0.7), 0.0, _tall)
					_piece("dungeon_barrel_small_stack", c + Vector3(-0.9, 0, 0.6), 40.0, _tall)
				"x":
					_piece("dungeon_stairs", c + Vector3(Rules.CELL * 0.5, 0, 0), 90.0, _tall, 0.78)
					var sky := OmniLight3D.new()
					sky.light_color = Color("a9c4ff")
					sky.light_energy = 1.4
					sky.omni_range = 12.0
					sky.position = c + Vector3(4.5, 5.0, 0)
					add_child(sky)
	# A low stone ceiling for first person (lifted off for the overhead map).
	var roof := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(size.x * Rules.CELL, 0.4, size.y * Rules.CELL)
	roof.mesh = slab
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color("2a2c38")
	roof_mat.roughness = 1.0
	roof.material_override = roof_mat
	roof.position = Vector3(size.x * Rules.CELL * 0.5, 4.2, size.y * Rules.CELL * 0.5)
	_tall.add_child(roof)
	# Dressing against the walls (never in the middle of a tile: heroes stand there).
	_torch(1, 1, 0)
	_torch(5, 6, 2)
	_torch(10, 1, 0)
	_torch(12, 6, 1)
	_torch(8, 5, 3)
	_piece("dungeon_banner_patterna_red", Rules.cell_center(3, 1) + Vector3(0, 0, -1.9), 0.0, _tall)
	_piece("dungeon_table_medium_broken", Rules.cell_center(5, 1) + Vector3(0.6, 0, -0.8), 20.0, _tall)
	_piece("dungeon_stool", Rules.cell_center(4, 1) + Vector3(1.2, 0, -1.0), 0.0, _tall)
	_piece("dungeon_rubble_half", Rules.cell_center(1, 6) + Vector3(-0.6, 0, 1.0), 0.0, _tall, 0.7)
	_piece("dungeon_crates_stacked", Rules.cell_center(6, 6) + Vector3(1.0, 0, 1.1), 15.0, _tall, 0.6)
	_piece("dungeon_keg", Rules.cell_center(11, 1) + Vector3(0, 0, -1.2), 0.0, _tall)
	_piece("dungeon_shelves", Rules.cell_center(10, 2) + Vector3(0, 0, 1.45), 180.0, _tall)
	_piece("dungeon_trunk_small_a", Rules.cell_center(9, 1) + Vector3(0.4, 0, -1.2), 10.0, _tall)
	_piece("dungeon_sword_shield", Rules.cell_center(12, 6) + Vector3(0.3, 2.0, 1.45), 180.0, _tall)
	_piece("dungeon_candle_triple", Rules.cell_center(8, 6) + Vector3(-1.2, 0, 1.2), 0.0, _tall)
	_piece("dungeon_floor_tile_big_grate", Rules.cell_center(3, 6) + Vector3(0, 0.02, 0), 0.0)


func _near_floor(x: int, y: int) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if Rules.tile(x + dx, y + dy) != "#":
				return true
	return false


## A lit torch on one wall of a cell. side: 0 north, 1 east, 2 south, 3 west.
func _torch(x: int, y: int, side: int) -> void:
	var d: Vector2i = Rules.DIRS[side]
	var at := Rules.cell_center(x, y) + Vector3(d.x, 0, d.y) * (Rules.CELL * 0.5 - 0.5) + Vector3(0, 2.3, 0)
	_piece("dungeon_torch_mounted", at, [0.0, -90.0, 180.0, 90.0][side], _tall)
	var l := OmniLight3D.new()
	l.light_color = Color("ff9a4a")
	l.omni_range = 12.0
	l.omni_attenuation = 1.3
	l.position = at - Vector3(d.x, 0, d.y) * 0.7 + Vector3(0, 0.6, 0)
	add_child(l)
	_torches.append(l)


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
	_first_sync = false


func _spawn(id: String, a: Dictionary) -> void:
	var cls := str(a.cls)
	var file := ("monster_skeleton_%s" % cls) if a.kind == "mob" else ("hero_%s" % cls)
	var node := _piece(file, Rules.cell_center(int(a.x), int(a.y)))
	for h in HIDE:
		var m := node.find_child(h, true, false)
		if m != null:
			m.visible = false
	var anim: AnimationPlayer = node.find_child("AnimationPlayer", true, false)
	var e := {"node": node, "anim": anim, "cls": cls, "path": [], "yaw": 0.0, "alive": bool(a.alive),
		"cell": Vector2i(int(a.x), int(a.y)), "busy": 0.0, "now": ""}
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
		l.light_energy = torch_energy * (0.86 + 0.14 * sin(_t * (7.0 + i)) * sin(_t * (3.1 + i * 0.7)))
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
	_moon.light_energy = 0.9 if top else 0.0
	_env.ambient_light_energy = 1.5 if top else 0.8
	_env.fog_enabled = not top
	for id in _actors:
		_actors[id].node.scale = Vector3.ONE * (1.7 if top else 1.0)
	_update_camera(dt)


func _update_camera(dt: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	if mode == "fp" and _actors.has(watch):
		var e: Dictionary = _actors[watch]
		var eye: Vector3 = e.node.position + Vector3(0, EYE, 0)
		var want := float(e.yaw) + PI                           # the model faces +Z, a camera looks down -Z
		if not e.path.is_empty():
			var to: Vector3 = e.path[0] - e.node.position
			if to.length() > 0.05:
				want = atan2(to.x, to.z) + PI
		_cam_yaw = lerp_angle(_cam_yaw, want, minf(1.0, turn_speed * dt))
		cam.fov = fp_fov
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		cam.position = cam.position.lerp(eye, minf(1.0, 14.0 * dt)) if cam.position.distance_to(eye) < 12.0 else eye
		cam.rotation = Vector3(deg_to_rad(-6.0), _cam_yaw, 0)
		_hand_light.position = cam.position + Vector3(0, 0.3, 0)
		var a: Dictionary = view.get("actors", {}).get(watch, {})
		_hand_light.light_energy = (1.9 if str(a.get("hand", "")) == "torch" else 1.05) * (0.92 + 0.08 * sin(_t * 9.0))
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
	cam.fov = 38.0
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


var top_margin := 1.12                  # breathing room around the map
## Screen edges the HUD covers, in canvas units: position = (left, top), size = (right, bottom).
var inset := Rect2(0, 0, 0, 0)


# ---------------------------------------------------------------- taps and highlights

## The grid cell under a screen point (or (-1,-1) when the tap misses the floor).
func cell_at(screen: Vector2) -> Vector2i:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var t := -from.y / dir.y
	if t <= 0.0 or t > 200.0:
		return Vector2i(-1, -1)
	var p := from + dir * t
	var c := Vector2i(int(floor(p.x / Rules.CELL)), int(floor(p.z / Rules.CELL)))
	return c if Rules.is_floor(c.x, c.y) else Vector2i(-1, -1)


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
		mat.albedo_color = Color(color, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.material_override = mat
		m.scale = Vector3(1, 0.12, 1)
		m.position = Rules.cell_center(c.x, c.y) + Vector3(0, 0.12, 0)
		_reach.add_child(m)
