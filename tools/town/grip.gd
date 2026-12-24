extends RefCounted
## How a hand really holds a piece: its skin, bent the way the game bends it, measured against the piece's own surface.
## Used by fit_grips.gd (which finds the finger bends) and by the rule tests (which hold them to it). Never shipped.
const Town = preload("res://scripts/rnd_town.gd")
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]
const MM := 1000.0                                     # the engine's ray test gives up on triangles this small in metres


## The part of a piece a hand closes on, as something that can be asked "how far is this point from your surface?"
## A shaft is asked outward from its middle line, a knob (the sword's pommel) outward from its centre.
class Held:
	var skin := TriangleMesh.new()
	var line: PackedVector3Array = []                  # the middle of the shaft, bottom to top, millimetres
	var knob := Vector3.INF
	var others: Array = []                             # the piece's other parts (see rest_of): a finger may not end up in those

	func _init(faces: PackedVector3Array, as_knob := false) -> void:
		var v: PackedVector3Array = Transform3D(Basis.from_scale(Vector3.ONE * MM), Vector3.ZERO) * faces
		skin.create_from_faces(v)
		var box := AABB(v[0], Vector3.ZERO)
		for p in v:
			box = box.expand(p)
		if as_knob:
			knob = box.get_center()
			return
		var n := maxi(2, int(box.size.y / 12.0))
		for i in n + 1:
			var y := lerpf(box.position.y + 1.0, box.end.y - 1.0, float(i) / n)
			var lo := Vector2.ONE * 9e9
			var hi := -lo
			for t in range(0, v.size(), 3):
				for e in 3:
					var p := v[t + e]
					var q := v[t + (e + 1) % 3]
					if (p.y - y) * (q.y - y) < 0.0:
						var x := p.lerp(q, (y - p.y) / (q.y - p.y))
						lo = lo.min(Vector2(x.x, x.z))
						hi = hi.max(Vector2(x.x, x.z))
			if hi.x >= lo.x:
				line.append(Vector3((lo.x + hi.x) * 0.5, y, (lo.y + hi.y) * 0.5))

	func middle(p: Vector3) -> Vector3:
		if knob != Vector3.INF:
			return knob
		if p.y <= line[0].y:
			return line[0]
		for i in line.size() - 1:
			if p.y <= line[i + 1].y:
				return line[i].lerp(line[i + 1], (p.y - line[i].y) / (line[i + 1].y - line[i].y))
		return line[-1]

	## Millimetres from the surface: below zero is inside. p in the piece's own metres.
	func gap(p: Vector3) -> float:
		if not others.is_empty() and load("res://tools/town/grip.gd").inside(others, PackedVector3Array([p])) > 0:
			return -50.0
		p *= MM
		var c := middle(p)
		var out := p - c
		if out.length() < 0.01:
			return -99.0
		var d := out.normalized()
		var hit := skin.intersect_segment(c + d * 200.0, c)      # from outside in: the outermost surface that way
		return out.length() - ((hit.position as Vector3) - c).length() if not hit.is_empty() else out.length()


## The loose parts of a mesh, as faces.
static func loose(v: PackedVector3Array) -> Array[PackedVector3Array]:
	var ids := {}
	var up: Array[int] = []
	var at: Array[int] = []
	for p in v:
		var k := Vector3i((p * 5000.0).round())
		if not ids.has(k):
			ids[k] = up.size()
			up.append(up.size())
		at.append(ids[k])
	var top := func(i: int) -> int:
		while up[i] != i:
			i = up[i]
		return i
	for t in range(0, at.size(), 3):
		up[top.call(at[t + 1])] = top.call(at[t])
		up[top.call(at[t + 2])] = top.call(at[t])
	var by := {}
	for t in range(0, v.size(), 3):
		var r: int = top.call(at[t])
		if not by.has(r):
			by[r] = PackedVector3Array()
		by[r].append_array([v[t], v[t + 1], v[t + 2]])
	var out: Array[PackedVector3Array] = []
	out.assign(by.values())
	return out


static func box(v: PackedVector3Array) -> AABB:
	var b := AABB(v[0], Vector3.ZERO)
	for p in v:
		b = b.expand(p)
	return b


## The shaft of a piece: the thickest part that runs through the middle of its grip.
static func shaft(piece: String) -> Held:
	var h := Held.new(_shaft_faces(piece))
	h.others = rest_of(piece)
	return h


static func _shaft_faces(piece: String) -> PackedVector3Array:
	var best: PackedVector3Array = []
	for p in loose((load(Town.file(piece, "res")) as Mesh).get_faces()):
		var b := box(p)
		if b.position.y < -0.02 and b.end.y > 0.0 and b.position.x < -0.005 and b.end.x > 0.005 and (best.is_empty() or b.size.z > box(best).size.z):
			best = p
	return best


## The knob at the bottom end of a sword.
static func pommel(piece: String) -> Held:
	var h := Held.new(_pommel_faces(piece), true)
	h.others = rest_of(piece, true)
	return h


static func _pommel_faces(piece: String) -> PackedVector3Array:
	var best: PackedVector3Array = []
	for p in loose((load(Town.file(piece, "res")) as Mesh).get_faces()):
		if best.is_empty() or box(p).position.y < box(best).position.y:
			best = p
	return best


## Everything on a piece but its shaft: guard, collar, rings, pommel. Each closed, so a point is inside or it isn't.
static func rest_of(piece: String, but_pommel := false) -> Array:
	var out := []
	var handle := box(_pommel_faces(piece) if but_pommel else _shaft_faces(piece))
	for p in loose((load(Town.file(piece, "res")) as Mesh).get_faces()):
		if box(p).is_equal_approx(handle):
			continue
		var v: PackedVector3Array = Transform3D(Basis.from_scale(Vector3.ONE * MM), Vector3.ZERO) * p
		var t := TriangleMesh.new()
		t.create_from_faces(v)
		out.append([box(v), t])
	return out


## How many of these points are inside any of those parts, more than skin gives.
static func inside(parts: Array, at: PackedVector3Array) -> int:
	var n := 0
	for p in at:
		var q := p * MM
		for part in parts:
			if not (part[0] as AABB).grow(-PRESS).has_point(q):
				continue
			var way := Vector3(0.31, 0.27, 0.91).normalized()
			var from := q
			var walls := 0
			for i in 12:
				var hit := (part[1] as TriangleMesh).intersect_segment(from, q + way * 900.0)
				if hit.is_empty():
					break
				walls += 1
				from = (hit.position as Vector3) + way * 0.02
			if walls % 2 == 1:
				n += 1
				break
	return n


## The skin of one hand: [finger, vertex at rest, [[bone, weight], ...]] for every corner that a finger moves most.
static func skin_of(b: Node3D, side: String) -> Array:
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var a := ((b.find_child("Mesh", true, false) as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / v.size()
	var out := []
	for i in v.size():
		var most := 0
		for k in per:
			if w[i * per + k] > w[i * per + most]:
				most = k
		var n := sk.get_bone_name(bones[i * per + most])
		if not n.ends_with("_" + side) or not n.get_slice("_", 0) in FINGERS + ["hand"]:
			continue
		var by := []
		for k in per:
			if w[i * per + k] > 0.001:
				by.append([bones[i * per + k], w[i * per + k]])
		out.append([n.get_slice("_", 0), v[i], by, n])
	return out


## Where those corners are now. g: every bone's place in the body's space (see bones()).
static func bent(skin: Array, sk: Skeleton3D, g: Array[Transform3D], undo: Transform3D) -> PackedVector3Array:
	var m: Array[Transform3D] = []
	for i in g.size():
		m.append(undo * g[i] * sk.get_bone_global_rest(i).affine_inverse())
	var out: PackedVector3Array = []
	for c in skin:
		var p := Vector3.ZERO
		var sum := 0.0
		for k in c[2]:
			p += (m[k[0]] * (c[1] as Vector3)) * float(k[1])
			sum += float(k[1])
		out.append(p / sum)
	return out


## Every bone's place at time t of a clip.
static func bones(b: Node3D, clip: String, t: float) -> Array[Transform3D]:
	var a: Animation = (b.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation(clip)
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var g: Array[Transform3D] = []
	for i in sk.get_bone_count():
		var l := sk.get_bone_rest(i)
		var path := NodePath("Skeleton3D:" + sk.get_bone_name(i))
		var r := a.find_track(path, Animation.TYPE_ROTATION_3D)
		var o := a.find_track(path, Animation.TYPE_POSITION_3D)
		l = Transform3D(Basis(a.rotation_track_interpolate(r, t)) if r >= 0 else l.basis, a.position_track_interpolate(o, t) if o >= 0 else l.origin)
		g.append(l if sk.get_bone_parent(i) < 0 else g[sk.get_bone_parent(i)] * l)
	return g


## Finger by finger: the deepest any of its skin goes into the piece and the nearest it comes, in millimetres; and how far round the
## piece the skin that touches it (within 4 mm) reaches, in degrees.
static func read(skin: Array, at: PackedVector3Array, held: Held) -> Dictionary:
	var out := {}
	var round := {}
	for i in skin.size():
		var f: String = skin[i][0]
		var d := held.gap(at[i])
		if not out.has(f) or d < out[f]:
			out[f] = d
		if d < 4.0:
			var c := held.middle(at[i] * MM) / MM
			round[int(rad_to_deg(atan2(at[i].x - c.x, at[i].z - c.z)) + 180.0) / 10] = true
	out["round"] = round.size() * 10
	return out


# ---------------------------------------------------------------- closing a hand

const PRESS := 1.5                                     # how far skin gives: a finger closes until this much of it is in the piece, mm
const LIMIT := [92.0, 104.0, 82.0]                     # as far as a finger's three joints go
const STEP := 2.0


## One joint of a finger turned by this many degrees, in the hand's own space. side: 1 right, -1 left.
## The thumb is written another way: [x, z, bend, bend] = where its first bone points (y is down, away from the palm), then two bends
## back over the fingers. So it goes round the near side of a piece while the fingers go round the far side.
const THUMB := Vector3(-0.805, -0.144, 0.575)          # where a right thumb's first bone points at rest
static func joint(f: String, q: int, bend: Array, side: float) -> Basis:
	if f != "thumb":
		return Basis(Vector3.BACK, deg_to_rad(side * bend[q]))
	if q == 0:
		return Basis(Quaternion((THUMB * Vector3(side, 1, 1)).normalized(), Vector3(side * bend[0], -1.0, bend[1]).normalized()))
	return Basis(Vector3.BACK, deg_to_rad(side * -bend[q + 1]))


## Every bone of the hand at rest with these bends on (see joint).
static func posed(sk: Skeleton3D, side: String, bends: Dictionary) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	for i in sk.get_bone_count():
		g.append(sk.get_bone_global_rest(i))
	var sign := 1.0 if side == "r" else -1.0
	for f: String in bends:
		var turn := Basis()
		var up := sk.find_bone("hand_" + side)
		for q in 3:
			var i := sk.find_bone("%s_0%d_%s" % [f, q + 1, side])
			var rest := sk.get_bone_global_rest(i)
			var o: Vector3 = g[up].origin + turn * (rest.origin - sk.get_bone_global_rest(up).origin)
			turn = turn * joint(f, q, bends[f], sign)
			g[i] = Transform3D(turn * rest.basis, o)
			up = i
	return g


static func least(part: Array, sk: Skeleton3D, side: String, f: String, bend: Array, held: Held, undo: Transform3D, enough := PRESS * 3.0) -> float:
	var low := 99.0
	for p in bent(part, sk, posed(sk, side, {f: bend}), undo):
		low = minf(low, held.gap(p))
		if low < -enough:
			break
	return low


## How far the open hand is from the piece: its palm and the roots of its fingers.
static func palm_gap(b: Node3D, side: String, held: Held, at: Transform3D) -> float:
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var part := skin_of(b, side).filter(func(c): return c[0] == "hand" or (c[0] != "thumb" and str(c[3]).contains("_01_")))
	var low := 99.0
	for p in bent(part, sk, posed(sk, side, {}), at.affine_inverse()):
		low = minf(low, held.gap(p))
	return low


## The bends that close a hand on a piece: joint by joint from the knuckle out, each goes on until its skin meets the surface.
## at: where the piece is when the hand is at rest. Returns {finger: bends}.
static func close(b: Node3D, side: String, held: Held, at: Transform3D) -> Dictionary:
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var skin := skin_of(b, side)
	var undo := at.affine_inverse()
	var out := {}
	for f: String in ["index", "middle", "ring", "pinky", "thumb"]:      # the thumb last: it lies over the others
		var bits := [[], [], []]
		for c in skin:
			if c[0] == f:
				bits[int(str(c[3]).get_slice("_", 1)) - 1].append(c)
		if f == "thumb":
			out[f] = _thumb(b, skin, side, held, undo, out)
			continue
		var bend := [0.0, 0.0, 0.0]
		for pass_ in 2:
			for q in 3:
				var to := 0.0
				while to < LIMIT[q]:
					var next := bend.duplicate()
					next[q] = to + STEP
					if least(bits[q], sk, side, f, next, held, undo) < -PRESS:
						break
					to += STEP
				bend[q] = to
		# Skin between two joints moves with both, so the finger as a whole can still be in: open it where that helps most.
		var all: Array = bits[0] + bits[1] + bits[2]
		var low := least(all, sk, side, f, bend, held, undo, 99.0)
		while low < -PRESS - 0.3:
			var better := bend
			var best := low
			for q in 3:
				var next := bend.duplicate()
				next[q] = maxf(0.0, next[q] - STEP)
				var now := least(all, sk, side, f, next, held, undo, 99.0)
				if now > best:
					best = now
					better = next
			if better == bend:
				if low > -20.0 or bend == [0.0, 0.0, 0.0]:
					break
				better = bend.map(func(d): return maxf(0.0, d - STEP))      # in another part of the piece: every joint gives a little
				best = least(all, sk, side, f, better, held, undo, 99.0)
			bend = better
			low = best
		out[f] = bend
	# A finger that has nothing under it (either side of a pommel) lies beside its neighbour and doesn't ball up on its own.
	for pair in [["index", "middle"], ["pinky", "ring"]]:
		var part := skin.filter(func(c): return c[0] == pair[0])
		if least(part, sk, side, pair[0], out[pair[0]], held, undo, 99.0) > 1.0:
			var next: Array = out[pair[1]].duplicate()
			while least(part, sk, side, pair[0], next, held, undo, 99.0) < -PRESS and next != [0.0, 0.0, 0.0]:
				next = next.map(func(d): return maxf(0.0, d - STEP))
			out[pair[0]] = next
	return out


## The thumb can come at a piece from many sides: try them all, keep the one that lies along the most of it. It may not go into the
## piece, into the palm, or into the fingers that are there already.
static func _thumb(b_: Node3D, skin: Array, side: String, held: Held, undo: Transform3D, fingers: Dictionary) -> Array:
	var sk: Skeleton3D = b_.find_child("Skeleton3D", true, false)
	var thumbs := {}
	for q in 3:
		thumbs[sk.find_bone("thumb_0%d_%s" % [q + 1, side])] = true
	var own := skin.filter(func(c): return c[0] == "thumb")
	var web := skin.filter(func(c): return c[0] != "thumb" and c[2].any(func(k): return thumbs.has(k[0])))      # moves with it: the skin between
	var there := []
	for f in ["index", "middle", "ring"]:
		there += _along(sk, posed(sk, side, {f: fingers[f]}), f, side)
	var best := [-0.4, 0.4, 0.0, 0.0]
	var most := -1e9
	var tries := []
	for x in [-0.8, -0.6, -0.4, -0.2, 0.0, 0.2, 0.4]:
		for z in [-0.4, -0.2, 0.0, 0.2, 0.4, 0.6, 0.8]:
			for one in range(0, 61, 15):
				for two in range(0, 76, 15):
					tries.append([x, z, float(one), float(two)])
	for finer in 3:
		for b: Array in tries:
			var bends := fingers.duplicate()
			bends["thumb"] = b
			var g := posed(sk, side, bends)
			var close_ := 99.0
			for p in _along(sk, g, "thumb", side).slice(4):
				for q in there:
					close_ = minf(close_, (p as Vector3).distance_to(q))
			var far := rad_to_deg(THUMB.normalized().angle_to(Vector3(b[0], -1.0, b[1]).normalized()))      # a root swung far creases the skin
			var score: float = -maxf(0.0, FINGER - close_ * MM) * 12.0 - (b[2] + b[3]) * 0.02 - far * 0.6
			score -= maxf(0.0, held.gap(undo * (_along(sk, g, "thumb", side)[-1] as Vector3)) - 9.0) * 2.0      # its tip lies on the piece, not out in the air
			if score + 60.0 < most:
				continue
			var low := 99.0
			var touch := 0
			for p in bent(own, sk, g, undo):
				var d := held.gap(p)
				low = minf(low, d)
				touch += 1 if d < 3.0 else 0
			var tight := 0.0
			for p in bent(web, sk, g, undo):
				tight = maxf(tight, -held.gap(p) - PRESS)
			score -= tight * 40.0
			score += 60.0 * touch / own.size() - maxf(0.0, -low - PRESS) * 40.0 - maxf(0.0, low) * 20.0
			if score > most:
				most = score
				best = b
		tries = []                                               # again round the best one, half the step
		var s := 0.1 / (1 + finer)
		for x in [-s, 0.0, s]:
			for z in [-s, 0.0, s]:
				for one in [-7.0 / (1 + finer), 0.0, 7.0 / (1 + finer)]:
					for two in [-7.0 / (1 + finer), 0.0, 7.0 / (1 + finer)]:
						tries.append([best[0] + x, best[1] + z, maxf(0.0, best[2] + one), maxf(0.0, best[3] + two)])
	return best


const FINGER := 17.0                                   # two fingers side by side, middle to middle, mm


## Points down the middle of a finger, root to tip.
static func _along(sk: Skeleton3D, g: Array[Transform3D], f: String, side: String) -> Array:
	var o: Array[Vector3] = []
	for q in 3:
		o.append(g[sk.find_bone("%s_0%d_%s" % [f, q + 1, side])].origin)
	o.append(o[2] + (g[sk.find_bone("%s_03_%s" % [f, side])].basis * sk.get_bone_global_rest(sk.find_bone("%s_03_%s" % [f, side])).basis.inverse() * ((sk.get_bone_global_rest(sk.find_bone("%s_03_%s" % [f, side])).origin - sk.get_bone_global_rest(sk.find_bone("%s_02_%s" % [f, side])).origin).normalized() * 0.018)))
	var out := []
	for i in 3:
		for k in 4:
			out.append(o[i].lerp(o[i + 1], k / 4.0))
	out.append(o[3])
	return out


## How much of the thumb's middle line, past its root, runs inside the palm it belongs to (above the palm's skin, between the hand's edges).
static func thumb_in_palm(b: Node3D, side: String, g: Array[Transform3D]) -> int:
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var h := sk.find_bone("hand_" + side)
	var home := Transform3D(sk.get_bone_global_rest(h).basis, Vector3.ZERO) * g[h].affine_inverse()      # as a hand at rest, wrist at zero
	var n := 0
	for p: Vector3 in _along(sk, g, "thumb", side).slice(5):
		var q := (home * p) * MM
		q.x = absf(q.x)
		if q.x > 30.0 and q.x < 78.0 and q.z < 24.0 and q.z > -34.0 and q.y > -22.0:
			n += 1
	return n
