extends RefCounted
## Graphics quality tier: LOW / MEDIUM / HIGH. Picked once on first launch by a short GPU test
## (boot splash, ~0.5 s), saved in Settings "tier", changeable in Settings -> GRAPHICS.
## Games read Settings "low_graphics" (true on LOW) and may read "tier" for finer choices.
##   LOW    = low_graphics on (no shadows, particles trimmed, death clip instead of ragdoll), 3D at 70 %
##   MEDIUM = full effects, 3D at 85 %
##   HIGH   = full effects, 3D at 100 %

const NAMES := ["LOW", "MEDIUM", "HIGH"]
const SCALE := [0.7, 0.85, 1.0]        # 3D render scale per tier (UI always stays sharp)
const FAST_MS := 9.0                   # test frame under this = HIGH
const OK_MS := 18.0                    # under this = MEDIUM, else LOW
const CUBES := 300
const WARM := 8                        # frames thrown away first: shaders compile and the phone's clocks wake up
const TEST := 2                        # raise when the test itself changes: a phone the old test put on LOW is tried once more
const BUDGET_MS := 500.0               # warm-up and samples together: the test ends with the first frame past this
const TRIES := 3                       # launches that may end without two frames to judge before LOW is final
const BEAT_SLACK := 1.02               # a frame this much over the screen's own beat still keeps it (timer jitter, nothing more)

static var last_ms := 0.0              # the test's average frame time (shown in bug reports)


## Apply a tier now and save it.
static func apply(tree: SceneTree, tier: int) -> void:
	tier = clampi(tier, 0, 2)
	var s: Node = tree.root.get_node("Settings")
	s.set_value("tier", tier)
	s.set_value("low_graphics", tier == 0)
	tree.root.scaling_3d_scale = SCALE[tier]


## Re-apply the saved tier (boot does this every launch).
static func restore(tree: SceneTree) -> void:
	var t: int = tree.root.get_node("Settings").get_value("tier")
	if t >= 0:
		tree.root.scaling_3d_scale = SCALE[t]


## First launch: draw a small lit 3D scene off-screen for a few frames, time it, pick a tier.
## Returns the tier. Cheap phones with few cores are capped at MEDIUM.
static func pick(parent: Node) -> int:
	var tree := parent.get_tree()
	var vp := SubViewport.new()
	vp.size = Vector2i(270, 480)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	parent.add_child(vp)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6, 14)
	cam.rotation.x = -0.4
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation = Vector3(-0.9, 0.5, 0)
	vp.add_child(sun)
	var mm := MultiMeshInstance3D.new()
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = SphereMesh.new()
	m.instance_count = CUBES
	for i in CUBES:
		m.set_instance_transform(i, Transform3D(Basis(), Vector3((i % 20) - 10, 0, -(i / 20))))
	mm.multimesh = m
	vp.add_child(mm)
	var began := Time.get_ticks_usec()
	for i in WARM:
		await RenderingServer.frame_post_draw
		if Time.get_ticks_usec() - began > BUDGET_MS * 1000:
			break
	# Up to 20 frames, warm-up and all inside BUDGET_MS: boot must stay under 10 s (standard 7).
	var took: Array[float] = []
	while took.size() < 20 and Time.get_ticks_usec() - began < BUDGET_MS * 1000:
		var t1 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		took.append((Time.get_ticks_usec() - t1) / 1000.0)
	vp.queue_free()
	var tier := settle(tree.root.get_node("Settings"), took, DisplayServer.screen_get_refresh_rate(), OS.get_processor_count())
	apply(tree, tier)
	return tier


## What the frames say, and what to remember. Too few to judge (start-up ate the budget): LOW for now, and the next launch tries again.
static func settle(s: Node, took: Array[float], hz: float, cores: int) -> int:
	var was := int(s.get_value("tier"))
	if took.size() < 2:
		last_ms = BUDGET_MS
		var tries := int(s.get_value("tier_tries")) + 1
		s.set_value("tier_tries", tries)
		if tries >= TRIES:
			s.set_value("tier_test", TEST)
		return maxi(0, was)
	last_ms = middle(took)
	s.set_value("tier_test", TEST)
	return maxi(judge(last_ms, hz, cores), was)               # a second try can lift a phone, never lower a choice


## Does this phone still need the test? Never tried, or the older test (which one slow frame at start-up could fool)
## left it on LOW.
static func untested(s: Node) -> bool:
	var t := int(s.get_value("tier"))
	return t < 0 or (t == 0 and int(s.get_value("tier_test")) < TEST and not bool(s.get_value("tier_by_hand")))


## The middle frame time. The mean let a single hitch while the game was still loading call a fast phone slow.
static func middle(ms: Array[float]) -> float:
	var a := ms.duplicate()
	a.sort()
	return a[a.size() / 2]


static func judge(ms: float, hz: float, cores: int) -> int:
	var tier := 2 if ms < FAST_MS else (1 if ms < OK_MS else 0)
	if hz >= 85.0 and ms <= 1000.0 / hz * BEAT_SLACK:         # keeps up with a fast screen
		tier = 2
	return mini(tier, 1) if cores <= 4 else tier
