extends RefCounted
## One standing pose per hero, for the pick screen. Written as where the hips, feet and hands go; the arms and legs are
## solved to reach. pack_bodies.gd bakes each into its body as the looping clip "Pose" (a slow breath, hands and feet still).
## Space: the body's own, metres, feet on y = 0, facing +Z, the hero's right hand at -X. Angles in degrees.
## A hand is [palm centre, where the knuckles point, where the palm faces, which way the elbow goes, curl of fingers, of thumb].
## Or, for a hand on the piece: ["shaft" or "knob", height on the piece (its own metres, from the grip), knuckles, palm, elbow]. The hand
## is then turned square to the shaft, set down on it, and closed until its skin meets it (grip.gd).
const POSES := {
	"knight": {                                                      # a fist round the grip, the other hand over the pommel, weight on the right leg
		"hips": Vector3(-0.045, -0.022, 0.0), "hips_turn": Vector3(0, -8, 3.5),
		"back": Vector3(-0.5, 4, -3.0), "neck": Vector3(-1, 8, 0), "head": Vector3(0, 11, -4),
		"foot_r": [Vector3(-0.115, 0.082, -0.02), -14.0], "foot_l": [Vector3(0.150, 0.082, 0.110), 32.0],
		"hand_r": ["shaft", -0.022, Vector3(0.92, -0.10, 0.36), Vector3(0.36, 0.0, -0.92), Vector3(-1.0, -0.35, -0.35)],
		"hand_l": ["knob", 0.0, Vector3(-0.55, -0.22, 0.80), Vector3(0.0, -1.0, -0.2), Vector3(1.0, -0.25, -0.35)]},
	"mage": {                                                        # leans on the staff, offers the other hand
		"hips": Vector3(-0.035, -0.012, 0.0), "hips_turn": Vector3(0, 6, 3.0),
		"back": Vector3(-0.5, 3, 3.0), "neck": Vector3(-5, 4, -2), "head": Vector3(4, 6, -5),
		"foot_r": [Vector3(-0.110, 0.082, 0.03), -18.0], "foot_l": [Vector3(0.120, 0.082, -0.03), 24.0],
		"hand_r": ["shaft", 0.365, Vector3(0.10, 0.10, 0.95), Vector3(1, 0, -0.1), Vector3(-0.7, -0.8, -0.2)],
		"hand_l": [Vector3(0.330, 1.010, 0.290), Vector3(0.45, 0.10, 0.85), Vector3(0.05, 1.0, 0.1), Vector3(0.5, -0.9, -0.35), 16.0, 6.0]},
	"rogue": {                                                       # low and side-on, a hand to the mask, the knife out of sight
		"hips": Vector3(-0.030, -0.110, -0.03), "hips_turn": Vector3(5, -56, 0),
		"back": Vector3(4.5, 5, 1.0), "neck": Vector3(-6, 16, 0), "head": Vector3(-6, 20, -4),
		"foot_r": [Vector3(-0.130, 0.082, -0.170), -72.0], "foot_l": [Vector3(0.110, 0.082, 0.170), -6.0],
		"hand_l": ["head", Vector3(0.125, 0.165, 0.110), Vector3(-0.35, 0.95, 0.1), Vector3(-0.75, -0.1, -0.60), Vector3(0.7, -0.5, 0.5), 26.0, 14.0],
		"hand_r": [Vector3(-0.200, 0.900, -0.215), Vector3(0.45, -0.75, -0.3), Vector3(0.55, 0.2, 0.55), Vector3(-0.6, 0.1, -0.8), 82.0, 40.0]},
	"barbarian": {                                                   # the axe across the shoulders, a fist round the haft on either side
		"hips": Vector3(0.050, -0.015, 0.0), "hips_turn": Vector3(-3, 8, -4.0),
		"back": Vector3(1.5, -3, 2.5), "neck": Vector3(1, -6, 0), "head": Vector3(0, -8, 4),
		"foot_r": [Vector3(-0.215, 0.082, 0.090), -30.0], "foot_l": [Vector3(0.150, 0.082, -0.01), 18.0],
		"hand_r": ["shaft", -0.335, Vector3(0.10, 0.95, 0.20), Vector3(0.05, -0.20, 0.95), Vector3(-0.75, -0.80, 0.25)],
		"hand_l": ["shaft", 0.310, Vector3(-0.10, 0.95, 0.20), Vector3(-0.05, -0.20, 0.95), Vector3(0.75, -0.80, 0.25)]},
	"bard": {                                                        # hip out, the lute across the belly, head down to the strings
		"hips": Vector3(0.050, -0.022, 0.0), "hips_turn": Vector3(-2, 14, -5.0),
		"back": Vector3(2.0, -3, 3.5), "neck": Vector3(8, 6, -4), "head": Vector3(7, 10, -9),
		"foot_r": [Vector3(-0.160, 0.082, 0.130), -26.0], "foot_l": [Vector3(0.105, 0.082, -0.03), 20.0],
		"hand_r": ["lute", Vector3(0.0, -0.150, 0.035), Vector3(0.75, 0.10, 0.10), Vector3(0.0, 0.1, -1.0), Vector3(-0.9, -0.5, 0.1), 34.0, 10.0],
		"hand_l": ["lute", Vector3(0.012, 0.150, -0.012), Vector3(-0.75, 0.25, 0.55), Vector3(0.45, 0.1, 0.9), Vector3(0.6, -1.0, 0.1), 52.0, 8.0]},
}
const Town = preload("res://scripts/rnd_town.gd")
const Grip = preload("res://tools/town/grip.gd")
const BREATH := 3.6


## Adds the clip to a body's library. sk is at rest.
static func add(cls: String, sk: Skeleton3D, lib: AnimationLibrary) -> void:
	if not POSES.has(Town.person(cls)):
		return
	var a := Animation.new()
	a.length = BREATH
	a.loop_mode = Animation.LOOP_LINEAR
	var keys := 8
	var holds := _holds(cls, sk)
	for k in keys + 1:
		var t := BREATH * k / keys
		var got := solve(cls, sk, 0.5 - 0.5 * cos(TAU * k / keys), holds)
		for i in sk.get_bone_count():
			var p := NodePath("Skeleton3D:" + sk.get_bone_name(i))
			if sk.get_bone_name(i) == "pelvis":
				var tp := a.find_track(p, Animation.TYPE_POSITION_3D)
				if tp < 0:
					tp = a.add_track(Animation.TYPE_POSITION_3D)
					a.track_set_path(tp, p)
				a.position_track_insert_key(tp, t, (got[i] as Transform3D).origin)
			if sk.get_bone_name(i) == "root":
				continue
			var tr := a.find_track(p, Animation.TYPE_ROTATION_3D)
			if tr < 0:
				tr = a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(tr, p)
			a.rotation_track_insert_key(tr, t, (got[i] as Transform3D).basis.get_rotation_quaternion())
	lib.add_animation("Pose", a)


## Closes the hand that carries something, in every clip that isn't a pose: the walk and idle clips were made for empty
## hands, so a staff or an axe hung beside open fingers (Vig's review, Dec 22 2026: "awkward weapon grips").
## Each body, in each set, is closed on its own piece: the skin and the handle differ a little between the two.
static func close_grip(cls: String, sk: Skeleton3D, lib: AnimationLibrary) -> void:
	var piece := str(Town.HOLDS.get(Town.person(cls), ""))
	if piece == "":
		return
	var turns := {}
	var bends := _carry(piece, sk)
	for f: String in bends:
		for q in 3:
			turns["%s_0%d_r" % [f, q + 1]] = Grip.joint(f, q, bends[f], 1.0)
	for clip in lib.get_animation_list():
		if clip == "Pose":
			continue
		var a := lib.get_animation(clip)
		for n: String in turns:
			var i := sk.find_bone(n)
			var up := sk.get_bone_global_rest(sk.get_bone_parent(i)).basis
			var path := NodePath("Skeleton3D:" + n)
			var t := a.find_track(path, Animation.TYPE_ROTATION_3D)
			if t >= 0:
				a.remove_track(t)
			t = a.add_track(Animation.TYPE_ROTATION_3D)
			a.track_set_path(t, path)
			a.rotation_track_insert_key(t, 0.0, (up.inverse() * (turns[n] as Basis) * sk.get_bone_global_rest(i).basis).get_rotation_quaternion())


## The bends of a right hand round the piece it carries.
static func _carry(piece: String, sk: Skeleton3D) -> Dictionary:
	var at := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), sk.get_bone_global_rest(sk.find_bone("hand_r")).origin + Town.grip_at(piece))
	return Grip.close(sk.get_parent(), "r", Grip.shaft(piece), at)


## Where each hand that is on the pose's piece goes, and its bends: {side: [turn, wrist, bends]}. Neither moves with the breath.
static func _holds(cls: String, sk: Skeleton3D) -> Dictionary:
	var out := {}
	var prop := Town.pose_prop(cls)
	for sd in ["r", "l"]:
		var h: Array = POSES[Town.person(cls)]["hand_" + sd]
		var outward := Vector3(-1, 0, 0) if sd == "r" else Vector3(1, 0, 0)
		if not (h[0] is String and h[0] in ["shaft", "knob"]):
			if prop.is_empty() and sd == "r":                        # he carries it as he does in play
				out[sd] = [null, null, _carry(str(Town.HOLDS[Town.person(cls)]), sk)]
			continue
		var at: Transform3D = prop[1]
		var scale := at.basis.get_scale().x
		var held: Grip.Held = Grip.shaft(prop[0]) if h[0] == "shaft" else Grip.pommel(prop[0])
		var hand := _pair(outward, Vector3.DOWN, h[2], h[3])
		var mid: Vector3
		var off: Vector3
		if h[0] == "shaft":
			var y: float = h[1] * Grip.MM
			mid = at * (held.middle(Vector3(0, y, 0)) / Grip.MM)
			var along: Vector3 = (at * (held.middle(Vector3(0, y + 40.0, 0)) / Grip.MM) - at * (held.middle(Vector3(0, y - 40.0, 0)) / Grip.MM)).normalized()
			if along.dot(hand * Vector3.BACK) < 0.0:                 # toward the thumb
				along = -along
			var palm: Vector3 = ((h[3] as Vector3) - along * along.dot(h[3])).normalized()
			hand = Basis(along.cross(palm), palm, along) * Basis(Vector3.BACK.cross(Vector3.DOWN), Vector3.DOWN, Vector3.BACK).inverse()
			off = Town.grip_at(prop[0], scale)
			off.z = 0.0                                              # how far along the shaft is the pose's own choice
		else:
			mid = at * (held.knob / Grip.MM)
			off = Vector3(KNOB_X, -KNOB, 0)
		off.x *= -outward.x
		var rest := sk.get_bone_global_rest(sk.find_bone("hand_" + sd))
		var wrist: Vector3
		var there: Transform3D                                       # the piece, seen from a hand at rest
		for i in 4:                                                  # set the open palm down on it: no deeper than skin gives, no higher
			wrist = mid - hand * off
			there = Transform3D(Basis(), rest.origin) * Transform3D(hand, wrist).affine_inverse() * at
			off.y -= (-1.0 - Grip.palm_gap(sk.get_parent(), sd, held, there)) / Grip.MM
		out[sd] = [hand, wrist, Grip.close(sk.get_parent(), sd, held, there)]
	return out


const KNOB_X := -0.084                                # under the roots of the fingers, so they go round it and not past it
const KNOB := 0.036                                   # the palm on top of a pommel: half of it, and the palm's own thickness


## How far one joint of a finger or the thumb turns past the one before it. sign: 1 right hand, -1 left.
static func finger(f: String, q: int, curl: float, sign: float) -> Basis:
	var more: float = {"index": 0.86, "middle": 1.0, "ring": 1.08, "pinky": 1.14}[f]
	return Basis(Vector3.BACK, deg_to_rad(sign * curl * more * [0.85, 1.05, 0.8][q]))


static func thumb(q: int, curl: float, sign: float) -> Basis:
	return _e(Vector3(curl * [0.6, 0.3, 0.2][q], sign * curl * [-0.5, -0.9, -0.9][q], 0))


static func _e(d: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(d.x), deg_to_rad(d.y), deg_to_rad(d.z)))


## The turn that takes the pair (a0 exactly, b0 as near as it can) onto (a, b).
static func _pair(a0: Vector3, b0: Vector3, a: Vector3, b: Vector3) -> Basis:
	return _frame(a, b) * _frame(a0, b0).inverse()


static func _frame(a: Vector3, b: Vector3) -> Basis:
	var x := a.normalized()
	var y := (b - x * b.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## Local transforms for every bone. breath 0..1.
static func solve(cls: String, sk: Skeleton3D, breath: float, holds: Dictionary) -> Array:
	var s: Dictionary = POSES[Town.person(cls)]
	var rest: Array[Transform3D] = []
	for i in sk.get_bone_count():
		rest.append(sk.get_bone_global_rest(i))
	var turn: Array[Basis] = []                                      # each bone's turn away from rest, in body space
	turn.resize(rest.size())
	var g: Array[Transform3D] = []
	g.resize(rest.size())
	var id := func(n: String) -> int: return sk.find_bone(n)
	var place := func(i: int, t: Basis) -> void:
		turn[i] = t
		var p := sk.get_bone_parent(i)
		var o: Vector3 = rest[i].origin if p < 0 else g[p].origin + turn[p] * (rest[i].origin - rest[p].origin)
		if sk.get_bone_name(i) == "pelvis":
			o += s.hips + Vector3(0, 0.002 * breath, 0)
		g[i] = Transform3D(t * rest[i].basis, o)
	place.call(id.call("root"), Basis())
	var hips := _e(s.hips_turn)
	place.call(id.call("pelvis"), hips)
	var back := hips
	var air := _e(Vector3(-0.9 * breath, 0, 0))
	for n in ["spine_01", "spine_02", "spine_03"]:
		back = back * _e(s.back) * (air if n != "spine_01" else Basis())
		place.call(id.call(n), back)
	place.call(id.call("neck_01"), back * _e(s.neck) * _e(Vector3(1.0 * breath, 0, 0)))
	place.call(id.call("Head"), turn[id.call("neck_01")] * _e(s.head))
	for sd in ["r", "l"]:
		var out := Vector3(-1, 0, 0) if sd == "r" else Vector3(1, 0, 0)
		place.call(id.call("clavicle_" + sd), back * _e(Vector3(0, 0, (-1.2 if sd == "r" else 1.2) * breath)))
		var h: Array = s["hand_" + sd]
		var fr := Transform3D()
		var k := 0
		var on: bool = holds.has(sd) and holds[sd][0] != null
		if on:
			k = 1
		elif h[0] is String:                                         # measured from the head or from the lute, not from the floor
			k = 1
			if h[0] == "head":
				var hd: int = id.call("Head")
				fr = Transform3D(turn[hd], g[hd].origin)
			else:
				fr = Town.pose_prop(cls)[1]
		var knuckles: Vector3 = (h[k + 1] as Vector3).normalized()
		var palm: Vector3 = h[k + 2]
		if k == 1 and h[0] == "head":
			knuckles = fr.basis * knuckles
			palm = fr.basis * palm
		var hand: Basis = holds[sd][0] if on else _pair(out, Vector3.DOWN, knuckles, palm)
		var iu: int = id.call("upperarm_" + sd)
		var il: int = id.call("lowerarm_" + sd)
		var ih: int = id.call("hand_" + sd)
		place.call(iu, back)
		var a: Vector3 = g[iu].origin
		var w: Vector3 = holds[sd][1] if on else fr * (h[k] as Vector3) - hand * (out * 0.078 + Vector3.DOWN * 0.030)
		var j := _joint(a, w, (rest[il].origin - rest[iu].origin).length(), (rest[ih].origin - rest[il].origin).length(), h[k + 3])
		if on and w.distance_to(j[1]) > 0.0005:
			push_error("%s's %s arm is %.0f mm short of what it holds" % [cls, sd, w.distance_to(j[1]) * 1000.0])
		w = j[1]
		var fore: Vector3 = (w - j[0]).normalized()
		place.call(iu, _pair(out, Vector3.BACK, j[0] - a, fore))
		# the forearm shares the wrist's twist, so the sleeve doesn't wring
		var thumb := hand * Vector3.BACK
		var calm: Basis = _pair(out, Vector3.BACK, fore, turn[iu] * Vector3.BACK)
		var wrung: Basis = _pair(out, Vector3.BACK, fore, thumb)
		place.call(il, Basis(calm.get_rotation_quaternion().slerp(wrung.get_rotation_quaternion(), 0.55)))
		place.call(ih, hand)
		var sign := 1.0 if sd == "r" else -1.0
		for f in Grip.FINGERS:
			var b := hand
			for q in 3:
				if holds.has(sd):
					b = b * Grip.joint(f, q, holds[sd][2][f], sign)
				else:
					b = b * (thumb(q, h[k + 5], sign) if f == "thumb" else finger(f, q, h[k + 4], sign))
				place.call(id.call("%s_0%d_%s" % [f, q + 1, sd]), b)
		var ft: Array = s["foot_" + sd]
		var it: int = id.call("thigh_" + sd)
		var ic: int = id.call("calf_" + sd)
		var ia: int = id.call("foot_" + sd)
		var yaw := Basis(Vector3.UP, deg_to_rad(ft[1]))
		place.call(it, hips)
		var fwd: Vector3 = (yaw * Vector3.BACK + hips * Vector3.BACK).normalized()
		var kn := _joint(g[it].origin, ft[0], (rest[ic].origin - rest[it].origin).length(), (rest[ia].origin - rest[ic].origin).length(), fwd)
		place.call(it, _pair(rest[ic].origin - rest[it].origin, Vector3.BACK, kn[0] - g[it].origin, fwd))
		place.call(ic, _pair(rest[ia].origin - rest[ic].origin, Vector3.BACK, kn[1] - kn[0], fwd))
		place.call(ia, yaw)
		place.call(id.call("ball_" + sd), yaw)
	var loc := []
	for i in rest.size():
		var p := sk.get_bone_parent(i)
		loc.append(g[i] if p < 0 else g[p].affine_inverse() * g[i])
	return loc


## Elbow or knee: where it goes, and the far end (pulled in if it was out of reach).
static func _joint(a: Vector3, w: Vector3, l1: float, l2: float, side: Vector3) -> Array:
	var d := w - a
	var n := clampf(d.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.998)
	d = d.normalized()
	var x := (l1 * l1 - l2 * l2 + n * n) / (2.0 * n)
	var up := (side - d * side.dot(d)).normalized()
	return [a + d * x + up * sqrt(maxf(0.0, l1 * l1 - x * x)), a + d * n]
