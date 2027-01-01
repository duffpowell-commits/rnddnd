extends SceneTree
## Rule tests, headless: godot --headless --path . --script tests/run_tests.gd
## Last line is "ALL PASS (N)" or "FAILED k of N". Add a test_* function for every rule.
## A new test only counts once you've seen it fail (break the code, watch it go red, restore).

const Config = preload("res://scripts/config.gd")
const UI = preload("res://scripts/ui.gd")
const Updater = preload("res://scripts/updater.gd")
const BugReport = preload("res://scripts/bug_report.gd")
const Rules = preload("res://scripts/rnd_rules.gd")
const Table = preload("res://scripts/rnd_table.gd")
const Client = preload("res://scripts/rnd_client.gd")
const Bot = preload("res://scripts/rnd_bot.gd")
const Narrator = preload("res://scripts/rnd_narrator.gd")
const Election = preload("res://scripts/rnd_election.gd")
const QR = preload("res://scripts/rnd_qr.gd")
const Net = preload("res://scripts/rnd_net.gd")
const Game = preload("res://scripts/game.gd")
const Relay = preload("res://scripts/rnd_relay.gd")
const Guest = preload("res://scripts/rnd_guest.gd")
const Title = preload("res://scripts/title.gd")

var n := 0
var bad := 0


func _initialize() -> void:
	await process_frame   # autoloads are ready after the first frame
	for m in get_method_list():
		if m.name.begins_with("test_"):
			n += 1
			var before := bad
			await call(m.name)
			print(("ok   " if bad == before else "FAIL ") + m.name)
	print("ALL PASS (%d)" % n if bad == 0 else "FAILED %d of %d" % [bad, n])
	quit(1 if bad > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  failed: " + what)


func test_save_roundtrip() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_run.json"
	save.clear()
	check(not save.exists(), "no save at start")
	check(save.write({"level": 3, "score": 27, "lives": 1}), "write ok")
	var d: Dictionary = save.read()
	check(int(d.get("level")) == 3 and int(d.get("score")) == 27, "same values back")
	check(int(d.get("_version")) == save.VERSION, "version stamped")
	save.clear()
	check(not save.exists(), "cleared")
	save.path = "user://run.json"


func test_corrupt_save_is_ignored() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_bad.json"
	var f := FileAccess.open(save.path, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	check(save.read().is_empty(), "garbage save reads as empty, no crash")
	save.clear()
	save.path = "user://run.json"


func test_settings_defaults_and_persist() -> void:
	var s: Node = root.get_node("Settings")
	s.reset_for_tests()
	for k in ["music", "sfx", "vibration", "gamma", "text_size", "invert_y", "sensitivity",
			"low_graphics", "left_handed", "subtitles", "high_contrast", "colorblind"]:
		check(s.DEFAULTS.has(k), "setting exists: " + k)
	s.set_value("music", 0.25)
	s.values["music"] = 0.9
	s.load_settings()
	check(absf(float(s.get_value("music")) - 0.25) < 0.001, "music volume saved to disk")
	var bus := AudioServer.get_bus_index("Music")
	check(bus > 0, "Music bus exists at boot")
	check(AudioServer.get_bus_index("SFX") > 0, "SFX bus exists at boot")
	check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.25)) < 0.1, "music slider moves the bus")
	s.reset_for_tests()
	s.save_settings()


func test_text_scale_steps() -> void:
	var s: Node = root.get_node("Settings")
	s.values["text_size"] = 3
	check(UI.font_size(20) > 20, "large text is larger")
	s.values["text_size"] = 1
	check(UI.font_size(20) == 20, "normal is unchanged")


func test_colorblind_swaps_key_colors() -> void:
	var s: Node = root.get_node("Settings")
	s.values["colorblind"] = false
	var a := UI.key("good")
	s.values["colorblind"] = true
	check(UI.key("good") != a, "colorblind palette differs")
	s.values["colorblind"] = false


func test_touch_targets() -> void:
	check(UI.MIN_TOUCH >= 62, "min touch >= 48dp (~62 base units)")
	var b := UI.button("X")
	check(b.custom_minimum_size.y >= UI.MIN_TOUCH, "buttons use the minimum")
	b.free()


func test_updater_compare() -> void:
	check(Updater.is_newer(5, 4), "newer build offered")
	check(not Updater.is_newer(4, 4), "same build not offered")
	check(not Updater.is_newer(9, 0), "editor build (0) never offered")
	check(Updater.should_offer(6, 4, 5), "build newer than the one put off is offered")
	check(not Updater.should_offer(5, 4, 5), "LATER holds for that build")
	check(Updater.should_offer(5, 4, 0), "nothing put off: newer build offered")


func test_config_paths() -> void:
	check(Config.apk_name().ends_with(".apk"), "apk name")
	check(Config.release_url().begins_with("https://github.com/") and Config.release_url().ends_with("/releases/download/dev/"), "release url")


## The game's name (Duff, Dec 31 2026: "Who Brought the Torch?"). It is written in two places Godot can't share.
func test_the_game_has_its_name() -> void:
	check(Config.game_title() == "Who Brought the Torch?", "the title, the browser tab and bug reports say it: " + Config.game_title())
	var presets := ConfigFile.new()
	check(presets.load("res://export_presets.cfg") == OK, "export presets read")
	check(str(presets.get_value("preset.0.options", "package/name", "")) == Config.game_title(), "the phone's home screen says it too")
	check("Who Brought the Torch?" in BugReport.report_text("it broke", self), "bug reports name the game")


## Duff, Dec 31 2026 ("Yes to both"): the one who runs the night is the GAME MASTER, GM for short. The old words belong to another
## game's maker. In the code the seat is still "dm" (saves, and phones on an older build, know it by that).
func test_players_read_game_master() -> void:
	var words := RegEx.create_from_string("(?i:dungeon[\\s_-]*master)|\\bDMs?\\b")
	var quoted := RegEx.create_from_string("\"(?:[^\"\\\\]|\\\\.)*\"")
	var strings := 0
	for file in DirAccess.get_files_at("res://scripts"):
		if not file.ends_with(".gd") or file == "autoplay.gd":           # the bot's own log isn't on any screen
			continue
		for line in FileAccess.get_file_as_string("res://scripts/" + file).split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			for q in quoted.search_all(line):
				strings += 1
				check(words.search(q.get_string()) == null, "%s still says it: %s" % [file, q.get_string()])
	check(strings > 1500, "read the game's words (%d strings)" % strings)
	for file in ["res://server/lib/prompt.mjs", "res://page_kit/description.md", "res://README.md"]:
		var text := FileAccess.get_file_as_string(file)
		var said := []
		for line in text.split("\n"):
			if not line.strip_edges().begins_with("//") and words.search(line) != null:
				said.append(line)
		check(text != "" and said.is_empty(), "%s: %s" % [file, said])


## The name changed; what an installed game is known by did not. A new package id would be a second app beside the old
## one, a new save folder would lose every hero in the browser and on a computer (the folder follows the game's name
## unless it is pinned), and a new word on the table card would hide old and new phones from each other.
func test_the_new_name_keeps_old_installs() -> void:
	var presets := ConfigFile.new()
	presets.load("res://export_presets.cfg")
	check(str(presets.get_value("preset.0.options", "package/unique_name", "")) == "com.studio3idfox.rnddnd", "an update still installs over the old game")
	check(OS.get_user_data_dir().ends_with("/app_userdata/rnddnd"), "saves stay in the old name's folder: " + OS.get_user_data_dir())


## The logo sits beside the menu on every phone shape, in both hands, at every text size, with a long CONTINUE button too.
func test_the_logo_stays_clear_of_the_menu() -> void:
	var st: Node = root.get_node("Settings")
	var was: Dictionary = st.values.duplicate()
	st.values["low_graphics"] = true                                 # no room behind the menu: only the layout matters here
	var save: Node = root.get_node("Save")
	for shape in [[Vector2i(1170, 540), 45.0], [Vector2i(1169, 540), 57.0], [Vector2i(960, 540), 0.0], [Vector2i(540, 960), 0.0]]:
		UI.cutout = shape[1]
		for n in 32:                                                 # 0-15 a new player, 16-31 a night waiting to be continued
			if n >= 16:
				save.write({"round": 100})
			else:
				save.clear()
			st.values["left_handed"] = n % 2 == 1
			st.values["text_size"] = (n / 2) % 4
			st.values["high_contrast"] = n % 16 >= 8
			var vp := SubViewport.new()
			vp.size = shape[0]
			root.add_child(vp)
			var title: Control = load("res://scenes/title.tscn").instantiate()
			vp.add_child(title)
			await process_frame
			await process_frame
			var where := "%s, text %d, %s-handed%s" % [shape[0], (n / 2) % 4, "left" if n % 2 == 1 else "right", (", high contrast" if n % 16 >= 8 else "") + (", saved night" if n >= 16 else "")]
			var game_name := title.find_child("GameName", true, false) as Control
			check(game_name != null and (game_name is TextureRect) == (n % 16 < 8), "the logo, or plain letters for high contrast: " + where)
			var more := title.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Continue  (round 100)")
			check(more.size() == (1 if n >= 16 else 0), "CONTINUE is there exactly when a night is saved: " + where)
			if game_name != null:
				var at := game_name.get_global_rect()
				check(at.size.x >= 400 and at.size.y >= 50 and Rect2(Vector2.ZERO, Vector2(shape[0])).encloses(at), "the whole name is on the screen: %s %s" % [where, at])
				for b in title.find_children("*", "Button", true, false):
					check(not at.intersects(b.get_global_rect()), "the name is clear of %s: %s" % [b.text, where])
					check(Rect2(Vector2.ZERO, Vector2(shape[0])).encloses(b.get_global_rect()), "%s is on the screen: %s %s" % [b.text, where, b.get_global_rect()])
				check(not at.intersects(title.get_node("Version").get_global_rect()), "and of the version number: " + where)
			vp.free()
	save.clear()
	UI.cutout = -1.0
	st.values = was


func test_bug_report_text() -> void:
	var t := BugReport.report_text("it broke", self)
	check(t.begins_with("it broke"), "note first")
	check("build:" in t and "device:" in t, "build + device added")
	check(BugReport.issue_url(t).contains("/issues/new?"), "issue link")


# ---------------------------------------------------------------- house standards (GROK_STANDARDS.md)

## 11. Every game action works on keyboard AND gamepad, and remaps survive a restart.
func test_controls_keyboard_and_pad() -> void:
	var c: Node = root.get_node("Controls")
	for a in c.ACTIONS:
		var has_key := false
		var has_pad := false
		for e in InputMap.action_get_events(a):
			has_key = has_key or e is InputEventKey
			has_pad = has_pad or c.is_pad(e)
		check(has_key and has_pad, a + " has a key and a pad input")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_G
	c.rebind("attack", k)
	var fresh: Node = load("res://scripts/controls.gd").new()
	fresh._load()
	check(fresh._custom.has("attack") and (fresh._custom.attack.key as InputEventKey).physical_keycode == KEY_G, "remap saved and loaded")
	fresh.free()
	c.reset()
	check(not InputMap.action_has_event("attack", k), "reset restores defaults")


## 9 + 12. Stats stay on the phone unless the player opts in AND an endpoint is set; a run that
## didn't close cleanly is spotted next launch.
func test_telemetry_offline_and_crash_flag() -> void:
	var t: Node = root.get_node("Telemetry")
	check(not t.allowed(), "nothing is sent by default")
	var before: int = t.events().size()
	t.event("unit_test", {"x": 1})
	check(t.events().size() == before + 1, "event kept locally")
	var f := FileAccess.open(t.RUN_FLAG, FileAccess.WRITE)
	f.store_string("Game v0.1.0")
	f = null
	var fresh: Node = load("res://scripts/telemetry.gd").new()
	root.add_child(fresh)
	check(fresh.crashed_last_run, "unclean exit detected")
	fresh.clean_exit()
	check(not FileAccess.file_exists(t.RUN_FLAG), "clean exit clears the flag")
	fresh.queue_free()
	var http := 0
	for n in root.find_children("*", "HTTPRequest", true, false):
		if t.is_ancestor_of(n):
			http += 1
	check(http == 0, "no network request without consent")


## 8. Portable assets: every model is glTF on the standard humanoid skeleton and listed in SOURCES.
func test_models_portable() -> void:
	var sources := FileAccess.get_file_as_string("res://assets/models/SOURCES.md")
	var d := DirAccess.open("res://assets/models")
	var count := 0
	for f in d.get_files():
		if f.ends_with(".import") or f.ends_with(".md"):
			continue
		count += 1
		check(f.ends_with(".glb") or f.ends_with(".gltf"), f + " is glTF")
		check(f in sources, f + " listed in SOURCES.md")
		var scene: Node = (load("res://assets/models/" + f) as PackedScene).instantiate()
		var sk := scene.find_children("*", "Skeleton3D", true, false)
		check(sk.size() == 1, f + " has one skeleton")
		if sk.size() == 1:
			for b in ["pelvis", "spine_01", "Head", "thigh_l", "calf_l", "foot_l", "upperarm_r", "hand_r"]:
				check((sk[0] as Skeleton3D).find_bone(b) >= 0, f + " has bone " + b)
			_check_model_scale(f, scene as Node3D, sk[0] as Skeleton3D)
		scene.free()
	check(count > 0, "models found")


## Normalised import: 1 unit = 1 m, root scale 1, feet on y = 0, same facing as the mannequin
## (glTF +Z forward; Character3D turns it). Catches 100x centimetre roots and floating feet.
func _check_model_scale(f: String, root: Node3D, sk: Skeleton3D) -> void:
	check(root.scale.is_equal_approx(Vector3.ONE), f + " root scale is 1")
	var xf := Transform3D.IDENTITY
	var n: Node = sk
	while n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var head := (xf * sk.get_bone_global_rest(sk.find_bone("Head"))).origin
	var foot := (xf * sk.get_bone_global_rest(sk.find_bone("foot_l"))).origin
	var toe_i := sk.find_bone("ball_l")
	var toe := (xf * sk.get_bone_global_rest(toe_i)).origin if toe_i >= 0 else foot
	check(head.y > 1.2 and head.y < 2.2, f + " is human height in metres (head at %.2f)" % head.y)
	check(minf(toe.y, foot.y) > -0.05 and minf(toe.y, foot.y) < 0.12, f + " feet on y = 0 (%.2f)" % minf(toe.y, foot.y))
	check(toe_i < 0 or toe.z > foot.z, f + " faces +Z like the mannequin")


## Texture imports are explicit: colour maps are sRGB and never normal maps; only *_n / *_normal
## files may be normal maps. (Godot's "detect" setting can flip a colour map to a normal map.)
func test_texture_imports_explicit() -> void:
	for path: String in _files("res://assets", [".png.import", ".jpg.import", ".jpeg.import", ".webp.import"]):
		var cfg := ConfigFile.new()
		if cfg.load(path) != OK:
			continue
		var base: String = path.get_file().get_basename().get_basename()
		var is_normal: bool = base.ends_with("_n") or base.ends_with("_normal")
		var nm: int = cfg.get_value("params", "compress/normal_map", 0)
		check(nm == (1 if is_normal else 2), "%s normal_map is %s (set it, don't detect)" % [path, "on" if is_normal else "off"])


func _files(dir: String, ends: Array) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		for e in ends:
			if f.ends_with(e):
				out.append(dir + "/" + f)
	for sub in d.get_directories():
		out.append_array(_files(dir + "/" + sub, ends))
	return out


## Phone textures: 3D textures import as ETC2/ASTC (the VRAM formats Android phones read directly).
func test_mobile_texture_compression() -> void:
	check(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false),
		"ETC2/ASTC texture compression is on for phones")


## Atlases: a sheet + json made by tools/pack_atlas.py hands back the right piece.
func test_atlas_regions() -> void:
	var Atlas = preload("res://scripts/atlas.gd")
	var t: AtlasTexture = Atlas.tex("res://tests/fixtures/atlas_demo", "coin")
	check(t != null and t.region == Rect2(26, 0, 16, 16), "coin region read from the json")
	if t != null:
		var c := t.atlas.get_image().get_pixel(26 + 8, 8)
		check(c.r > 0.85 and c.g > 0.7 and c.b < 0.3, "coin pixel is gold (%s)" % c)
	check(Atlas.names("res://tests/fixtures/atlas_demo").size() == 3, "three images in the sheet")
	check(Atlas.tex("res://tests/fixtures/atlas_demo", "coin") == t, "atlas pieces are cached")


## Quality tiers: LOW sets low graphics + a smaller 3D render, HIGH undoes it, the pick is saved.
func test_quality_tiers() -> void:
	var Q = preload("res://scripts/quality.gd")
	var st: Node = root.get_node_or_null("Settings")
	check(st != null, "Settings autoload present")
	if st == null:
		return
	Q.apply(self, 0)
	check(st.get_value("low_graphics") == true and st.get_value("tier") == 0 and is_equal_approx(root.scaling_3d_scale, 0.7), "LOW applies")
	Q.apply(self, 2)
	check(st.get_value("low_graphics") == false and st.get_value("tier") == 2 and is_equal_approx(root.scaling_3d_scale, 1.0), "HIGH applies")
	check(Q.NAMES.size() == 3 and Q.SCALE.size() == 3, "three tiers")


## The rulebook stays split: every standards/ file is listed in the GROK_STANDARDS.md index,
## every link in the index exists, and no topic file grows past 60 lines (load only what you need).
func test_standards_index() -> void:
	var index := FileAccess.get_file_as_string("res://GROK_STANDARDS.md")
	check(index.length() > 0, "GROK_STANDARDS.md index exists")
	var d := DirAccess.open("res://standards")
	check(d != null, "standards/ folder exists")
	if d == null:
		return
	var count := 0
	for f in d.get_files():
		if not f.ends_with(".md"):
			continue
		count += 1
		check(("standards/" + f) in index, f + " is listed in the index")
		var lines := FileAccess.get_file_as_string("res://standards/" + f).split("\n").size()
		check(lines <= 60, "%s is short (%d lines)" % [f, lines])
	check(count >= 10, "topic files present")
	for m in RegEx.create_from_string("\\((standards/[^)]+)\\)").search_all(index):
		check(FileAccess.file_exists("res://" + m.get_string(1)), m.get_string(1) + " exists")


## Your own music: GAME MUSIC off mutes only the Music bus; sound effects keep playing. On iPhone
## the game mixes with other apps' audio. (Android: Godot never grabs audio focus, so Spotify etc.
## keep playing; never add a plugin that does.)
func test_play_your_own_music() -> void:
	var s: Node = root.get_node("Settings")
	var music := AudioServer.get_bus_index("Music")
	var sfx := AudioServer.get_bus_index("SFX")
	s.set_value("game_music", false)
	check(AudioServer.is_bus_mute(music) and not AudioServer.is_bus_mute(sfx), "GAME MUSIC off mutes music only")
	s.set_value("game_music", true)
	check(not AudioServer.is_bus_mute(music), "GAME MUSIC on brings it back")
	check(ProjectSettings.get_setting("audio/general/ios/mix_with_others", false), "iPhone mixes with other apps' music")


## Battery saver: paused/menu/idle = 30 fps, background = 5 fps + low-processor, play = full speed.
func test_battery_saver_states() -> void:
	var b: Node = root.get_node("Battery")
	b.set_state("saver")
	check(Engine.max_fps == 30, "saver caps at 30 fps")
	b.set_state("background")
	check(Engine.max_fps == 5 and OS.low_processor_usage_mode, "background drops to 5 fps, low-processor mode")
	b.set_state("play")
	check(Engine.max_fps == 60 and not OS.low_processor_usage_mode, "play is full speed")


## 7. Coach hints are short (no text walls).
func test_coach_hints_short() -> void:
	var re := RegEx.create_from_string('Coach\\.teach\\([^,]+,\\s*"[^"]+",\\s*"([^"]+)"')
	for f in ["res://scripts/character_test.gd", "res://scripts/game.gd"]:
		if not FileAccess.file_exists(f):
			continue
		for m in re.search_all(FileAccess.get_file_as_string(f)):
			check(m.get_string(1).split(" ", false).size() <= 4, "hint '%s' is 4 words or fewer" % m.get_string(1))


func test_tune_saves_applies_and_reports() -> void:
	var Tune = preload("res://scripts/tune_panel.gd")
	var feel: Node = root.get_node("Feel")
	var dm: Node = root.get_node("DebugMenu")
	Tune.clear()
	check(feel.is_in_group("tunable") and "feel" in Tune.kinds(self), "Feel is tunable")
	check(dm.tune_defaults.get("feel.shake_scale") == 1.0, "code value remembered")
	Tune.save_value("feel", "shake_scale", 2.0)
	feel.shake_scale = 1.0
	Tune.apply(feel)
	check(is_equal_approx(feel.shake_scale, 2.0), "saved value applied")
	var lines: PackedStringArray = Tune.changed_lines(self, dm.tune_defaults)
	check("feel.shake_scale = 2.0 (code 1.0)" in lines, "changed value reported: %s" % [lines])
	check("labels=tuning" in Tune.share_url("x"), "share link files a tuning issue")
	Tune.clear()
	feel.shake_scale = 1.0
	check(Tune.saved("feel", "shake_scale") == null, "reset clears saved values")


## Real audio: a converted clip (.ogg/.mp3 from tools/audio_intake.py) beats the placeholder .wav of
## the same name, a missing name is silent, and music_* clips loop without touching their .import.
func test_audio_prefers_real_clips() -> void:
	var a: Node = root.get_node("Audio")
	var dir := "res://tests/fixtures/audio/"
	check(a.find_clip("pick", dir) == dir + "pick.ogg", "ogg beats the placeholder wav")
	check(a.find_clip("only", dir) == dir + "only.wav", "wav still plays when it's all there is")
	check(a.find_clip("nope", dir) == "", "a missing sound resolves to nothing")
	var m: AudioStream = a.load_clip("music_pick", dir)
	check(m is AudioStreamOggVorbis and m.loop, "music_* ogg loops")
	var s: AudioStream = a.load_clip("pick", dir)
	check(s is AudioStreamOggVorbis and not s.loop, "sound effects don't loop")
	a.sfx("no_such_sound")
	check(a.missing.has("no_such_sound"), "a sound with no clip is remembered as missing (autoplay AUDIO PASS)")
	a.step("lava")
	check(not a.missing.has("step_lava"), "an unknown footstep surface falls back to stone, not missing")
	a.missing.clear()


# ================================================================ rnddnd slice 1

## A table plus seats wired through JSON text, the way the network carries them (numbers arrive as
## floats, nothing is shared by reference). `online[peer] = false` cuts a seat's cable.
class Rig:
	var table: RefCounted
	var clients: Array = []
	var online: Dictionary = {}
	var persist_next := false                         # the next join keeps its seat key on "this device"

	func _init(game_seed: int, solo := false) -> void:
		table = Table.open(game_seed, {}, solo)
		table.outbox.connect(_deliver)

	func _deliver(peer: int, msg: Dictionary) -> void:
		if peer < clients.size() and online.get(peer, false):
			clients[peer].on_msg(JSON.parse_string(JSON.stringify(msg)))

	func join(role: String, who: String, token := "") -> RefCounted:
		var c: RefCounted = Client.new()
		c.persist = persist_next                          # only the seat under test writes its key to disk
		persist_next = false
		var peer := clients.size()
		c.role = role
		c.player_name = who
		c.token = token
		clients.append(c)
		online[peer] = true
		c.send.connect(func(m: Dictionary):
			if online.get(peer, false):
				table.handle(peer, JSON.parse_string(JSON.stringify(m))))
		c.hello()
		return c

	func cut(c: RefCounted) -> void:
		var peer := clients.find(c)
		online[peer] = false
		table.drop(peer)

	## Let every seat's bot act until the session ends (or `turns` actions were taken).
	func play(turns := 400, hands: Array = ["blade", "torch", "lockpick", "empty"]) -> int:
		var n := 0
		while table.state.phase != "ended" and n < turns:
			n += 1
			if Rules.mob_turn_due(table.state):
				table.tick(table.mob_delay + 0.1)
				continue
			var moved := false
			for i in clients.size():
				var a: Dictionary = Bot.next_action(clients[i].view, hands[i % hands.size()])
				if not a.is_empty():
					clients[i].act(a)
					moved = true
					break
			if not moved:
				break
		return n


func _strip(state: Dictionary) -> String:
	var d := state.duplicate(true)
	d.erase("log")
	d.erase("persona")
	d.erase("next_log")
	d.erase("done")                                             # action ids carry a per-phone random tag
	return JSON.stringify(d)


func test_rnd_room_is_sound() -> void:
	var s := Rules.new_state(7)
	for n in 4:
		check(Rules.find_tiles(str(n + 1)).size() == 1, "one start for hero %d" % (n + 1))
		Rules.add_hero(s, "s%d" % n, "")
	check(Rules.heroes(s).size() == 4 and Rules.add_hero(s, "s9", "") == "", "four heroes, a fifth is turned away")
	check(Rules.mobs(s).size() == 2, "two skeletons in the room")
	var lone := Rig.new(1, true)
	var only: RefCounted = lone.join("player", "Solo")
	only.act({"t": "start"})
	check(Rules.mobs(lone.table.state).size() == 1, "a lone hero meets one skeleton, not two (solo is not punished)")
	var hidden := true
	for h in Rules.heroes(s):
		for m in Rules.mobs(s):
			if Rules.can_see(s, s.actors[h], int(s.actors[m].x), int(s.actors[m].y)):
				hidden = false
	check(hidden, "no skeleton is in sight from the starting corner (the fight is found, not given)")
	var door: Vector2i = Rules.find_tiles("D")[0]
	check(not Rules.los(s, 5, 2, 9, 2) and not Rules.walkable(s, door.x, door.y), "shut door blocks sight and feet")
	s.flags.door = true
	check(Rules.los(s, 5, 2, 9, 2) and Rules.walkable(s, door.x, door.y), "open door lets both through")
	check(not Rules.los(s, 1, 2, 5, 2), "a pillar breaks line of sight (split-party views differ)")


func test_rnd_solo_session_finishes_and_replays_the_same() -> void:
	var texts: Array = []
	for run in 2:
		var rig := Rig.new(4242, true)
		var c: RefCounted = rig.join("player", "Duff")
		c.act({"t": "start"})
		check(rig.table.state.phase == "opening", "start deals the opening")
		check(str(c.view.actors[c.view.you].secret) != "", "the phone holds one private secret card")
		var n := rig.play()
		check(rig.table.state.phase == "ended" and str(rig.table.state.ending) in ["cleared", "slipped", "fallen"],
			"a lone hero reaches an ending (%s after %d actions)" % [rig.table.state.ending, n])
		check(bool(rig.table.state.flags.first_roll), "the first roll happened on the phone")
		texts.append(_strip(rig.table.state))
	check(texts[0] == texts[1], "same seed + same choices = the same session, die for die")


func test_rnd_personality_never_bends_the_dice() -> void:
	var states: Array = []
	var voices: Array = []
	for persona in ["enabler", "torch", "host"]:
		var rig := Rig.new(99, true)
		var c: RefCounted = rig.join("player", "Solo")
		c.act({"t": "persona", "persona": persona})
		c.act({"t": "start"})
		rig.play()
		states.append(_strip(rig.table.state))
		var said := ""
		for e in rig.table.state.log:
			if e.kind == "say":
				said += str(e.text)
		voices.append(said)
	check(states[0] == states[1] and states[1] == states[2], "three DMs, one outcome: positions, health, dice all equal")
	check(voices[0] != voices[1] and voices[1] != voices[2] and voices[0] != "", "the three DMs do sound different")


func test_rnd_narration_stays_short() -> void:
	var nar: RefCounted = Narrator.new()
	var tally := {"count": 0, "worst": 0}                      # lambdas copy plain locals: count in a Dictionary
	for persona in Narrator.PERSONAS:
		for beat in Narrator.Stub.LINES[persona]:
			for i in 3:
				nar.narrate(beat, {"who": "Barbarian", "target": "Skeleton Warrior", "dmg": 12, "hands": ["torch"]}, persona, func(lines: Array):
					tally.count += lines.size()
					check(lines.size() <= (3 if beat == "opening" else 2), "%s/%s is at most two lines" % [persona, beat])
					for l in lines:
						tally.worst = maxi(int(tally.worst), str(l).length()))
	check(int(tally.count) > 100 and int(tally.worst) <= 80, "every robot-DM line fits a phone (longest %d chars)" % int(tally.worst))
	var keys: Array = Narrator.Stub.LINES["torch"].keys()
	for persona in Narrator.PERSONAS:
		for k in keys:
			check(Narrator.Stub.LINES[persona].has(k), "%s has the beat %s" % [persona, k])


func test_rnd_action_ids_apply_once() -> void:
	var rig := Rig.new(5, true)
	var c: RefCounted = rig.join("player", "A")
	c.act({"t": "start"})
	c.act({"t": "hand", "item": "empty"})
	c.act({"t": "listen"})
	var st: Dictionary = rig.table.state
	var move := {"t": "move", "to": [3, 3], "id": "same-1"}
	check(Rules.apply(st, {"seat": c.seat, "role": "player"}, move).ok, "the move lands")
	var after_moves := int(st.moves)
	var rng_was: int = st.rng
	var again: Dictionary = Rules.apply(st, {"seat": c.seat, "role": "player"}, move)
	check(again.ok and again.dup and int(st.moves) == after_moves, "the same move id again changes nothing")
	# A resent attack must not roll a second die.
	st.actors["mob_minion"].x = int(st.actors["pc_1"].x) + 1
	st.actors["mob_minion"].y = int(st.actors["pc_1"].y)
	var hit := {"t": "attack", "target": "mob_minion", "id": "same-2"}
	Rules.apply(st, {"seat": c.seat, "role": "player"}, hit)
	rng_was = st.rng
	var hp_was := int(st.actors["mob_minion"].hp)
	var redo: Dictionary = Rules.apply(st, {"seat": c.seat, "role": "player"}, hit)
	check(redo.dup and st.rng == rng_was and int(st.actors["mob_minion"].hp) == hp_was, "a resent attack does not reroll")


func test_rnd_each_screen_gets_only_its_truth() -> void:
	var rig := Rig.new(11)
	var ann: RefCounted = rig.join("player", "Ann")
	var bo: RefCounted = rig.join("player", "Bo")
	var dm: RefCounted = rig.join("dm", "Dee")
	var tv: RefCounted = rig.join("tv", "TV")
	check(rig.table.state.dm == "human", "a DM seat makes it a human-run table")
	check(rig.join("dm", "Second").seat == "", "a second DM is turned away")
	dm.act({"t": "start"})
	ann.act({"t": "hand", "item": "torch"})
	bo.act({"t": "hand", "item": "blade"})
	dm.act({"t": "whisper", "to": ann.seat, "text": "The red scarf is yours."})
	dm.act({"t": "dm_roll", "sides": 20, "public": false})
	dm.act({"t": "dm_roll", "sides": 20, "public": true})
	var tv_text := JSON.stringify(tv.view)
	var bo_text := JSON.stringify(bo.view)
	var ann_text := JSON.stringify(ann.view)
	check("red scarf is yours" in ann_text, "Ann gets her whisper")
	check(not "red scarf is yours" in bo_text and not "red scarf is yours" in tv_text, "Bo and the TV never see Ann's whisper")
	check("The GM rolls" in tv_text and not "behind the screen" in tv_text and not "behind the screen" in bo_text
		and "behind the screen" in JSON.stringify(dm.view), "the public roll is on the TV, the private one stays with the DM")
	check(not "\"secret\"" in tv_text and not "\"inv\"" in tv_text, "the TV carries no secrets or bags")
	check(str(ann.view.actors[ann.view.you].secret) != "" and not bo.view.actors[ann.view.you].has("secret"), "your secret card is yours alone")
	check(not tv.view.actors.has("mob_minion") and not ann.view.actors.has("mob_minion"), "unseen skeletons are not on the TV or the phones")
	check(dm.view.actors.has("mob_minion") and dm.view.actors["mob_minion"].has("hp"), "the DM phone sees everything")
	rig.table.state.actors["mob_minion"].seen = true
	dm.act({"t": "say", "text": "It rattles."})
	check(tv.view.actors.has("mob_minion") and not tv.view.actors["mob_minion"].has("hp"), "a seen skeleton shows, its health does not")
	dm.act({"t": "reveal", "target": "mob_minion"})
	check(tv.view.actors["mob_minion"].has("hp"), "the DM reveals health to the table when they choose")
	ann.act({"t": "set_hp", "target": "mob_minion", "hp": 1})
	check(int(rig.table.state.actors["mob_minion"].hp) > 1, "a player cannot make DM rulings")
	dm.act({"t": "set_hp", "target": ann.view.you, "hp": 5})
	check(int(ann.view.actors[ann.view.you].hp) == 5, "the human DM has the last word on a hero's health")
	var before := int(rig.table.state.rev)
	tv.act({"t": "end"})
	tv.act({"t": "start"})
	tv.act({"t": "persona", "persona": "enabler"})
	check(int(rig.table.state.rev) == before and str(rig.table.state.persona) == "torch", "the TV can only watch: its actions are refused")
	var lobby := Rig.new(12)
	lobby.join("player", "P")
	var screen: RefCounted = lobby.join("tv", "TV")
	screen.act({"t": "start"})
	check(lobby.table.state.phase == "lobby", "the TV cannot start the game either")
	for e in tv.view.log:
		check(str(e.vis) == "all", "TV log line is public: " + str(e.text))


func test_rnd_turns_pass_and_only_the_active_hero_acts() -> void:
	var rig := Rig.new(21)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "empty"})
	check(rig.table.state.phase == "opening", "waits until every hand is chosen")
	b.act({"t": "hand", "item": "torch"})
	check(rig.table.state.phase == "explore" and str(a.view.active) == str(a.view.you), "first seat goes first")
	var bx := int(b.view.actors[b.view.you].x)
	b.act({"t": "move", "to": [bx + 1, int(b.view.actors[b.view.you].y)]})
	check(int(b.view.actors[b.view.you].x) == bx, "B cannot move on A's turn")
	a.act({"t": "move", "to": [2, 2]})
	check(int(a.view.actors[a.view.you].x) == 1, "nobody moves before the first roll")
	a.act({"t": "listen"})
	check(int(a.view.moves) == 5, "empty hands move one tile further (4 + 1)")
	b.act({"t": "move", "to": [bx + 1, int(b.view.actors[b.view.you].y)]})
	b.act({"t": "end"})
	check(int(b.view.actors[b.view.you].x) == bx and str(a.view.active) == str(a.view.you), "B can neither walk nor end the turn while it is A's turn")
	a.act({"t": "move", "to": [2, 3]})
	check(int(b.view.actors[a.view.you].x) == 2 and int(b.view.actors[a.view.you].y) == 3, "B's phone follows A's hero (spectate data)")
	a.act({"t": "move", "to": [6, 6]})
	check(int(a.view.actors[a.view.you].x) == 2, "a move past the allowance is refused")
	a.act({"t": "end"})
	check(str(b.view.active) == str(b.view.you) and int(b.view.moves) == 4, "the turn passes to B with a fresh allowance")
	b.act({"t": "face", "f": 2})
	a.act({"t": "face", "f": 0})
	check(int(b.view.actors[a.view.you].f) == 0, "looking around is free, even off-turn")


func test_rnd_guest_rejoins_the_same_seat() -> void:
	var rig := Rig.new(33)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "lockpick"})
	b.act({"t": "hand", "item": "blade"})
	a.act({"t": "listen"})
	a.act({"t": "end"})
	var seat_was: String = b.seat
	var token_was: String = b.token
	check(not rig.join("player", "Stranger").seat != "", "a stranger cannot take a seat mid-game")
	rig.cut(b)
	# B taps a move while its phone is offline: the action waits, with its id.
	b.act({"t": "move", "to": [2, 3]})
	check(b.pending.size() == 1 and int(rig.table.state.actors["pc_2"].x) == 1, "the offline tap has not reached the host")
	var on_list := false
	for s in a.view.seats:
		if str(s.name) == "B":
			on_list = not bool(s.on)
	check(on_list, "the table shows B as away")
	# Same phone comes back: new connection, same token, and it resends what it owed.
	var b2: RefCounted = rig.join("player", "B", token_was)
	check(b2.seat == seat_was and str(b2.view.you) == "pc_2", "same token = same seat and hero")
	check(b2.view.actors["pc_2"].inv.has("Blade"), "the bag survived the drop")
	b2.pending = b.pending.duplicate(true)
	b2.on_msg({"t": "welcome", "seat": b2.seat, "token": b2.token, "role": "player", "session": b2.session})
	check(int(rig.table.state.actors["pc_2"].x) == 2 and b2.pending.is_empty(), "the owed move lands once after the rejoin")
	var moves := int(rig.table.state.moves)
	b2.send.emit({"t": "act", "a": {"t": "move", "to": [2, 3], "id": b.pending.keys()[0]}})
	check(int(rig.table.state.moves) == moves, "sending it a second time changes nothing")
	check(rig.join("player", "B", "not-the-token").seat == "", "a wrong token does not get the seat")


func test_rnd_seat_keys_are_not_guessable_from_the_dice() -> void:
	var one := Rig.new(555)
	var two := Rig.new(555)
	var a: RefCounted = one.join("player", "A")
	var b: RefCounted = two.join("player", "B")
	check(one.table.session != two.table.session and a.token != b.token and a.token.length() >= 16,
		"two tables with the same dice seed still have different sessions and seat keys")
	check(two.join("player", "Thief", a.token).seat != b.seat, "a key from one table opens nothing at another")


func test_rnd_host_restart_keeps_the_table() -> void:
	var rig := Rig.new(77)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "torch"})
	b.act({"t": "hand", "item": "blade"})
	a.act({"t": "listen"})
	a.act({"t": "move", "to": [2, 2]})
	var saved := JSON.stringify(JSON.from_native(rig.table.snapshot()))
	var want := _strip(rig.table.state)
	var next_die := Rules.roll(rig.table.state, 20)
	var back: RefCounted = Table.restore(JSON.to_native(JSON.parse_string(saved)))
	check(_strip(back.state) == want, "the table comes back exactly (positions, bags, turn, dice state)")
	check(Rules.roll(back.state, 20) == next_die, "the next die after a restart is the die it would have been")
	check(back.session == rig.table.session and str(back.seats[a.seat].token) == a.token, "same session, same seat keys")
	var got: Array = []
	back.outbox.connect(func(_p: int, m: Dictionary): got.append(m))
	back.handle(5, {"t": "hello", "name": "A", "role": "player", "token": a.token})
	check(got.size() > 0 and str(got[0].get("seat", "")) == a.seat, "a guest walks back into the restarted table with its old key")


func test_rnd_two_endings_plus_the_bad_one() -> void:
	for want in ["slipped", "cleared", "fallen"]:
		var rig := Rig.new(3, true)
		var c: RefCounted = rig.join("player", "A")
		c.act({"t": "start"})
		c.act({"t": "hand", "item": "blade"})
		c.act({"t": "listen"})
		var st: Dictionary = rig.table.state
		var out: Vector2i = Rules.find_tiles("x")[0]
		if want == "fallen":
			st.actors["pc_1"].hp = 1
			st.actors["mob_minion"].hit = 99
			st.actors["mob_minion"].x = 2
			st.actors["mob_minion"].y = int(st.actors["pc_1"].y)
			c.act({"t": "attack", "target": "mob_minion"})
			for i in 12:
				if st.phase == "ended":
					break
				if Rules.mob_turn_due(st):
					rig.table.tick(5.0)
				else:
					c.act({"t": "end"})
		else:
			if want == "cleared":
				for m in Rules.mobs(st):
					st.actors[m].alive = false
			st.actors["pc_1"].x = out.x
			st.actors["pc_1"].y = out.y
			c.act({"t": "leave"})
		check(st.phase == "ended" and str(st.ending) == want, "ending '%s' is reachable (got '%s')" % [want, st.ending])
		var card := ""
		for e in c.view.log:
			if e.kind == "say":
				card = str(e.text)
		check(card != "", "the '%s' ending gets an epilogue line" % want)


func test_rnd_strongest_phone_hosts() -> void:
	var tv := {"id": "a-tv", "can_host": false, "cores": 16, "ram_mb": 32000, "plugged": true, "battery": 100}
	var old := {"id": "b-old", "can_host": true, "cores": 4, "ram_mb": 3000, "plugged": false, "battery": 80}
	var s26 := {"id": "c-s26", "can_host": true, "cores": 8, "ram_mb": 12000, "plugged": false, "battery": 60}
	var dying := {"id": "d-dying", "can_host": true, "cores": 8, "ram_mb": 12000, "plugged": false, "battery": 9}
	check(Election.pick([tv, old, s26]) == "c-s26", "the strongest phone hosts, and the TV never does")
	check(Election.pick([s26, old, tv]) == Election.pick([tv, old, s26]), "every phone picks the same host from the same list")
	check(Election.pick([dying, s26]) == "c-s26", "a phone about to die is not the referee")
	check(Election.pick([tv]) == "", "a room of only screens has no host")
	var twin := s26.duplicate()
	twin.id = "b-twin"
	check(Election.pick([s26, twin]) == "b-twin" and Election.pick([twin, s26]) == "b-twin", "ties break the same way everywhere")


func test_rnd_qr_matches_reference() -> void:
	var ref: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/qr_ref.json"))
	for c in ref.cases:
		var mine := QR.rows(str(c.text), int(c.mask))
		var same: bool = mine.size() == c.rows.size()
		for i in mini(mine.size(), c.rows.size()):
			same = same and mine[i] == str(c.rows[i])
		check(same, "QR version %d matches the reference matrix" % int(c.version))
	check(QR.encode("z".repeat(400)).is_empty(), "text too long for the code is refused, not truncated")
	var auto := QR.encode("http://192.168.43.1:8377/?s=abc234&w=8378")
	check(auto.size() == 29, "the join link fits a 29x29 code (version 3)")

## Codex review 6431914765, blocker 1: a phone that held a private seat (player or DM) and joins
## again as the table screen must get a plain table-screen seat. Both ways in are closed: what the
## device stored for the TV role (nothing), and the private key shown while asking for TV.
func test_rnd_tv_rejoin_never_brings_back_a_private_seat() -> void:
	for was in ["player", "dm"]:
		var rig := Rig.new(41)
		var host: RefCounted = rig.join("player", "Host")
		var dm: RefCounted = null
		var kit: RefCounted = null
		rig.persist_next = true
		if was == "dm":
			kit = rig.join("dm", "Kit")
			dm = kit
		else:
			kit = rig.join("player", "Kit")
			dm = rig.join("dm", "Dee")
		host.act({"t": "start"})
		host.act({"t": "hand", "item": "torch"})
		if was == "player":
			kit.act({"t": "hand", "item": "blade"})
		dm.act({"t": "whisper", "to": host.seat if was == "dm" else kit.seat, "text": "Marrow knows your name."})
		dm.act({"t": "dm_roll", "sides": 20, "public": false})
		var sess: String = rig.table.session
		check(Client.recall(sess, was) == kit.token and kit.token != "", "%s: the seat key is kept under its own role" % was)
		check(Client.recall(sess, "tv") == "", "%s: nothing is kept for the table-screen role" % was)
		rig.cut(kit)
		var honest: RefCounted = rig.join("tv", "", Client.recall(sess, "tv"))
		var forced: RefCounted = rig.join("tv", "", kit.token)       # an old or hostile client shows the private key
		for t in [honest, forced]:
			var text := JSON.stringify(t.view)
			check(str(t.role) == "tv" and str(t.view.get("role", "")) == "tv" and t.seat != "" and t.seat != kit.seat,
				"%s -> TV: a new table-screen seat, not the old one" % was)
			check(str(t.view.get("you", "x")) == "" and not "\"secret\"" in text and not "\"inv\"" in text,
				"%s -> TV: no private card, no bag" % was)
			check(not "Marrow knows your name" in text and not "behind the screen" in text and not "\"hint\"" in text,
				"%s -> TV: no whisper, no DM roll, no prompt card" % was)
			check(not t.view.actors.has("mob_minion"), "%s -> TV: no unseen skeleton" % was)
			var before := _strip(rig.table.state)
			var rev := int(rig.table.state.rev)
			for a in [{"t": "end"}, {"t": "listen"}, {"t": "move", "to": [2, 2]}, {"t": "start"}, {"t": "skip"},
					{"t": "dm_roll", "sides": 20}, {"t": "whisper", "to": host.seat, "text": "x"}, {"t": "set_hp", "target": "pc_1", "hp": 1}]:
				t.act(a)
			check(_strip(rig.table.state) == before and int(rig.table.state.rev) == rev, "%s -> TV: no action rights at all" % was)
		check(int(rig.table.seats[kit.seat].peer) < 0 and str(rig.table.seats[kit.seat].role) == was, "%s: the private seat is still there, still away" % was)
		# The same phone coming back in the SAME role still gets its seat, with its private truth.
		var back: RefCounted = rig.join(was, "Kit", Client.recall(sess, was))
		var mine := JSON.stringify(back.view)
		check(back.seat == kit.seat and str(back.role) == was, "%s: same-role rejoin keeps the seat" % was)
		if was == "player":
			check(str(back.view.actors[back.view.you].secret) != "" and "Marrow knows your name" in mine, "player: card and whisper are back on the right phone")
		else:
			check("behind the screen" in mine and back.view.actors.has("mob_minion"), "dm: the DM's private roll and full map are back on the DM phone")
	# Last line of defence on the screen side: a welcome for another role is never adopted or shown.
	var c: RefCounted = Client.new()
	c.persist = false
	c.role = "tv"
	var said: Array = []
	c.refused.connect(func(why: String): said.append(why))
	c.on_msg({"t": "welcome", "seat": "s2", "token": "k", "role": "player", "session": "x"})
	c.on_msg({"t": "view", "v": {"role": "player", "you": "pc_2", "actors": {}}})
	check(c.view.is_empty() and c.seat == "" and c.token == "" and said.size() == 1, "a screen that asked to be the TV never adopts or draws a player seat")


## Codex review 6431914765, blocker 2: START belongs to the host phone's own seat or the DM seat.
func test_rnd_only_the_host_or_the_dm_starts_the_table() -> void:
	var rig := Rig.new(52)
	var host: RefCounted = rig.join("player", "Host")                # first seat = the host phone's own door
	var guest: RefCounted = rig.join("player", "Guest")
	var before := _strip(rig.table.state)
	var rev := int(rig.table.state.rev)
	guest.act({"t": "start"})
	guest.send.emit({"t": "act", "a": {"t": "start", "host": true, "id": "forged-1"}})   # a forged flag is just data
	var dealt := false
	for id in Rules.heroes(rig.table.state):
		dealt = dealt or str(rig.table.state.actors[id].secret) != ""
	check(rig.table.state.phase == "lobby" and _strip(rig.table.state) == before and int(rig.table.state.rev) == rev,
		"a guest's START changes nothing: phase, dice state and seats are as they were")
	check(not dealt and rig.table.state.log.is_empty(), "no secret cards were dealt")
	check(rig.join("player", "Late").seat != "", "the door is still open for a late player")
	host.act({"t": "start"})
	check(rig.table.state.phase == "opening" and Rules.heroes(rig.table.state).size() == 3, "the host phone's own seat starts the table")
	var two := Rig.new(53)
	two.join("player", "Host")
	var dm: RefCounted = two.join("dm", "Dee")                       # a guest phone, but it holds the DM seat
	dm.act({"t": "start"})
	check(two.table.state.phase == "opening", "the dungeon master's seat starts the table")
	var solo := Rig.new(54, true)
	var only: RefCounted = solo.join("player", "Solo")
	only.act({"t": "start"})
	check(solo.table.state.phase == "opening", "a solo player starts their own table")
	var raw := Rules.new_state(9)
	Rules.add_hero(raw, "s1", "A")
	check(not Rules.apply(raw, {"seat": "s1", "role": "player"}, {"t": "start"}).ok and raw.phase == "lobby",
		"the rules refuse START from a player seat that is not the host's")


# ---------------------------------------------------------------- the live robot DM (server/dm_server.mjs)

## A stand-in for Net's HTTP call. `mode`: "live" answers at once, "late" keeps every answer until
## flush(), "down" never gets through, "cap" is the server's "monthly cap reached", "junk" is a
## server that answers with things a table must not show.
class FakeDM:
	var mode := "live"
	var bodies: Array = []
	var waiting: Array = []

	func ask(body: Dictionary, done: Callable) -> void:
		bodies.append(body)
		match mode:
			"live":
				done.call(200, {"lines": ["(live) %s" % str(body.beat)]})
			"late":
				waiting.append(func(): done.call(200, {"lines": ["(live) %s" % str(body.beat)]}))
			"hang":                                                 # no answer until the phone's own timeout
				waiting.append(func(): done.call(0, {}))
			"down":
				done.call(0, {})
			"cap":
				done.call(402, {"error": "cap"})
			"junk":
				done.call(200, {"lines": ["You lose 99 health and find 40 gold.", 7, "", null]})

	## Deliver the kept answers, last one first: the worst order a network can manage.
	func flush() -> void:
		var all := waiting
		waiting = []
		all.reverse()
		for w in all:
			w.call()


func _live_rig(game_seed: int, fake: FakeDM) -> Rig:
	var rig := Rig.new(game_seed, true)
	var remote := Narrator.Remote.new()
	remote.transport = fake.ask
	remote.table = str(rig.table.session)
	rig.table.narrator.use(remote)
	return rig


func _solo_run(rig: Rig) -> RefCounted:
	var c: RefCounted = rig.join("player", "Solo")
	c.act({"t": "persona", "persona": "torch"})
	c.act({"t": "start"})
	rig.play()
	return c


func _said(state: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for e in state.log:
		if str(e.kind) in ["say", "whisper"]:
			out.append(str(e.text))
	return out


func test_rnd_live_dm_narrates_and_never_bends_the_dice() -> void:
	var plain := Rig.new(99, true)
	_solo_run(plain)
	var fake := FakeDM.new()
	var live := _live_rig(99, fake)
	var seat := _solo_run(live)
	check(live.table.state.phase == "ended", "a session with the live DM reaches its ending")
	check(_strip(live.table.state) == _strip(plain.table.state), "live DM or authored lines: the same dice, health, positions and ending")
	var said := _said(live.table.state)
	var from_server := 0
	for l in said:
		from_server += 1 if l.begins_with("(live) ") else 0
	check(said.size() > 5 and from_server == said.size(), "every spoken line came from the server (%d of %d)" % [from_server, said.size()])
	check(live.table.narrator.provider.live == fake.bodies.size() and live.table.narrator.provider.fell_back == 0, "no authored line was needed")
	check(bool(seat.view.get("live", false)), "the seat is told the robot DM is live")
	check(not bool(plain.clients[0].view.get("live", true)), "and told it is not, without a server")
	# A slow server: every answer arrives after the game is over. The dice were not waiting for it.
	var slow_fake := FakeDM.new()
	slow_fake.mode = "late"
	var slow := _live_rig(99, slow_fake)
	var slow_seat := _solo_run(slow)
	check(slow.table.state.phase == "ended" and _said(slow.table.state).is_empty(), "the table finished with every line still on its way")
	var no_rev := func(st: Dictionary) -> String:                 # `rev` only counts updates sent to seats
		var d: Dictionary = JSON.parse_string(_strip(st))
		d.erase("rev")
		return JSON.stringify(d)
	check(no_rev.call(slow.table.state) == no_rev.call(plain.table.state), "a slow DM changes nothing but when the words arrive")
	var rev_before := int(slow_seat.view.rev)
	slow_fake.flush()
	check(_said(slow.table.state) == said, "late lines are spoken in the order their beats happened, even when they arrive backwards")
	check(int(slow_seat.view.rev) > rev_before and str(slow_seat.view.log[-1].text) == str(slow.table.state.log[-1].text), "late lines are sent on to the seats")


func test_rnd_live_dm_falls_back_to_authored_lines() -> void:
	var plain := Rig.new(42, true)
	_solo_run(plain)
	var want := _said(plain.table.state)
	for mode in ["down", "cap", "junk"]:
		var fake := FakeDM.new()
		fake.mode = mode
		var rig := _live_rig(42, fake)
		_solo_run(rig)
		check(rig.table.state.phase == "ended", "%s: the table still finishes" % mode)
		check(_said(rig.table.state) == want, "%s: the authored lines cover every beat, word for word" % mode)
		check(fake.bodies.size() == 1, "%s: after one bad answer the phone stops asking for a while (asked %d times)" % [mode, fake.bodies.size()])
	# The rest ends: a cap answer rests longer than a dead line.
	var clock := {"ms": 1000}
	var fake2 := FakeDM.new()
	fake2.mode = "cap"
	var remote := Narrator.Remote.new()
	remote.transport = fake2.ask
	remote.now = func() -> int: return int(clock.ms)
	var got := {"n": 0}
	var ask := func(): remote.request("door", {"who": "Ann"}, "torch", func(lines: Array): got.n += lines.size())
	ask.call()
	clock.ms += remote.rest_error_ms + 1
	ask.call()
	check(fake2.bodies.size() == 1, "over the cap: still resting after the short rest")
	clock.ms += remote.rest_cap_ms
	fake2.mode = "live"
	ask.call()
	check(fake2.bodies.size() == 2 and remote.live == 1 and int(got.n) == 3, "after the long rest it asks again, and every beat got a line meanwhile")
	fake2.mode = "down"
	ask.call()
	clock.ms += remote.rest_error_ms + 1
	fake2.mode = "live"
	ask.call()
	check(fake2.bodies.size() == 4, "a dead line rests for the short rest only")
	# A transport that answers twice is heard once.
	var twice := Narrator.Remote.new()
	twice.transport = func(_b: Dictionary, done: Callable):
		done.call(200, {"lines": ["dust"]})
		done.call(200, {"lines": ["ash"]})
	var heard: Array = []
	twice.request("door", {}, "torch", func(lines: Array): heard.append_array(lines))
	check(heard == ["dust"], "one beat, one answer")


func _play_until(rig: Rig, stop_when: Callable) -> void:
	var guard := 0
	while not stop_when.call() and guard < 300:
		guard += 1
		rig.play(1)


func test_rnd_live_dm_dies_in_the_middle_of_a_fight() -> void:
	var plain := Rig.new(42, true)
	_solo_run(plain)
	var fake := FakeDM.new()
	var rig := _live_rig(42, fake)
	var c: RefCounted = rig.join("player", "Solo")
	c.act({"t": "persona", "persona": "torch"})
	c.act({"t": "start"})
	_play_until(rig, func(): return bool(rig.table.state.flags.fight))
	var before := _said(rig.table.state).size()
	fake.mode = "hang"                                          # the server is killed: questions go out, nothing comes back
	var dice := int(rig.table.state.rng)
	_play_until(rig, func(): return fake.waiting.size() >= 3)
	check(fake.waiting.size() >= 3 and int(rig.table.state.rng) != dice, "dice are rolled and the fight goes on while %d lines hang" % fake.waiting.size())
	check(_said(rig.table.state).size() == before, "nothing is said out of turn meanwhile")
	fake.flush()
	fake.mode = "down"
	check(rig.table.narrator.provider.fell_back >= 3 and _said(rig.table.state).size() >= before + 3, "each hung beat gets its built-in line when the wait runs out")
	rig.play()
	check(rig.table.state.phase == "ended", "the session plays to its end")
	var no_rev := func(st: Dictionary) -> String:                 # `rev` only counts updates sent to seats
		var d: Dictionary = JSON.parse_string(_strip(st))
		d.erase("rev")
		return JSON.stringify(d)
	check(no_rev.call(rig.table.state) == no_rev.call(plain.table.state), "same dice, health and ending as with no server at all")
	var remote: RefCounted = rig.table.narrator.provider
	check(_said(rig.table.state).size() == remote.live + remote.fell_back, "every beat was spoken once: %d from the server, %d built in, %d said" % [remote.live, remote.fell_back, _said(rig.table.state).size()])


func test_rnd_host_restart_keeps_lines_still_on_their_way() -> void:
	# Vig's review of 7d5ea58: a line asked for and not yet spoken was lost when the host app restarted.
	for turns in [1, 6, 14]:
		var plain := Rig.new(42, true)
		var fake := FakeDM.new()
		fake.mode = "late"
		var rig := _live_rig(42, fake)
		for r in [plain, rig]:
			var c: RefCounted = r.join("player", "Solo")
			c.act({"t": "persona", "persona": "torch"})
			c.act({"t": "start"})
			r.play(turns)
		check(_said(rig.table.state).is_empty() and fake.waiting.size() >= 1, "%d turns in, every line is still on its way (%d)" % [turns, fake.waiting.size()])
		var saved := JSON.stringify(JSON.from_native(rig.table.snapshot()))
		var back: RefCounted = Table.restore(JSON.to_native(JSON.parse_string(saved)))
		check(_said(back.state) == _said(plain.table.state), "%d turns in: after a restart each one is said once, in order, in the built-in words" % turns)
		var said := _said(back.state)
		fake.flush()
		check(_said(back.state) == said, "the old answers never reach the restarted table")
	# An answer that had arrived but was waiting its turn keeps its own words.
	var fake2 := FakeDM.new()
	fake2.mode = "late"
	var rig2 := _live_rig(42, fake2)
	var c2: RefCounted = rig2.join("player", "Solo")
	c2.act({"t": "start"})
	rig2.play(6)
	var last: Callable = fake2.waiting.pop_back()
	last.call()
	var back2: RefCounted = Table.restore(JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(rig2.table.snapshot())))))
	var words := _said(back2.state)
	check(words.size() >= 2 and words[-1].begins_with("(live) ") and not words[0].begins_with("(live) "), "a line that had already come back is kept as it was: %s" % str(words))


func test_rnd_an_answer_waiting_its_turn_is_on_the_saved_checkpoint() -> void:
	# The real path: the phone's own save file, written by Net, read back by CONTINUE.
	var net: Node = root.get_node("Net")
	var save: Node = root.get_node("Save")
	save.clear()
	var fake := FakeDM.new()
	fake.mode = "late"
	net.next_seed = 42
	net.start_solo("torch", "Solo")
	var remote := Narrator.Remote.new()
	remote.transport = fake.ask
	net.table.narrator.use(remote)
	net.client.act({"t": "start"})
	net.client.act({"t": "hand", "item": "blade"})
	check(fake.waiting.size() >= 2 and save.exists(), "two lines are on their way and the table is saved")
	var last: Callable = fake.waiting.pop_back()
	last.call()                                                 # the later one arrives first: it has to wait its turn
	check(_said(net.table.state).is_empty(), "nothing is spoken out of turn")
	check(net.resume(save.read()), "the app was closed and CONTINUE opens the table")
	var words := _said(net.table.state)
	check(words.size() >= 2 and words[-1].begins_with("(live) ") and not words[0].begins_with("(live) "), "the answer that had arrived kept its words, the other got the built-in line: %s" % str(words))
	net.stop()
	save.clear()


func test_rnd_a_late_line_never_reaches_the_next_session() -> void:
	# Quit while a line is on its way, open another table: the old answer must land on nothing.
	var net: Node = load("res://scripts/rnd_net.gd").new()
	root.add_child(net)
	var fake := FakeDM.new()
	fake.mode = "late"
	net.next_seed = 42
	net.start_solo("torch", "Solo")
	var remote := Narrator.Remote.new()
	remote.transport = fake.ask
	net.table.narrator.use(remote)
	net.client.act({"t": "start"})
	net.client.act({"t": "hand", "item": "blade"})
	check(fake.waiting.size() >= 1, "a line is on its way")
	var old: RefCounted = net.table
	net.start_solo("host", "Next")
	var now := str(net.table.session)
	check(old != net.table and str(net.client.view.session) == now, "another session is open")
	fake.flush()
	check(str(net.client.view.session) == now and str(net.client.view.phase) == "lobby", "the old table's answer did not take the screen over")
	check(_said(old.state).is_empty(), "and it was not spoken anywhere")
	net.stop()
	net.queue_free()


func test_rnd_live_dm_lines_are_cleaned_on_the_phone() -> void:
	var R := Narrator.Remote
	var ctx := {"who": "Ann", "target": "Bo", "dmg": 4}
	check(R.clean(["Dust.", "", "Bone.", "Ash."], ctx, 2) == ["Dust.", "Bone."], "at most two lines")
	check(R.clean(["Dust.", "Bone.", "Ash.", "Smoke."], ctx, 3).size() == 3, "three for the opening")
	check(str(R.clean(["x".repeat(400)], ctx, 2)[0]).length() == Narrator.MAX_CHARS, "a long line is cut")
	check(R.clean(["Ann hits Bo for 4.", "Bo loses 12 teeth."], ctx, 2) == ["Ann hits Bo for 4."], "a number the dice did not give is dropped")
	check(R.clean(["You find 3 potions."], {"who": "Ann"}, 2).is_empty(), "no damage in the facts: no numbers at all")
	check(R.clean(["It\treels\nback."], ctx, 2) == ["It reels back."], "control characters become spaces")
	check(R.clean("not a list", ctx, 2).is_empty() and R.clean([7, null, {"a": 1}], ctx, 2).is_empty(), "odd shapes are ignored")


func test_rnd_one_number_once_and_only_the_damage() -> void:
	# Same cases as the server's (server/line_cases.json).
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://server/line_cases.json"))
	check(data.cases.size() >= 14, "the shared cases are there (%d)" % data.cases.size())
	for c in data.cases:
		var got: Array = Narrator.Remote.clean(c.text, {"who": c.who, "target": c.target, "dmg": int(c.dmg), "tone": c.tone}, 2)
		check(got == c.keep, "%s: got %s" % [c.why, str(got)])
	# A name is never read as a pattern, and never excuses a digit.
	check(Narrator.Remote.clean(["Rolls 7.", "Bones."], {"who": ".*", "target": "(", "dmg": 4}, 2) == ["Bones."], "a name full of pattern signs excuses nothing")


func test_rnd_live_dm_is_sent_the_beat_and_nothing_private() -> void:
	var fake := FakeDM.new()
	var rig := _live_rig(7, fake)
	_solo_run(rig)
	var token := str(rig.table.seats.values()[0].token)
	check(fake.bodies.size() > 5, "beats were sent (%d)" % fake.bodies.size())
	for b in fake.bodies:
		var keys: Array = b.keys()
		keys.sort()
		check(keys == ["beat", "ctx", "persona", "table", "tone"], "only beat, ctx, persona, table, tone go out: %s" % str(keys))
		check(str(b.tone) in ["family", "spooky", "grim"], "the tone is one of the three picks")
		for k in b.ctx:
			check(k in ["who", "target", "dmg", "hands"], "ctx carries only plain facts, not %s" % k)
		var text := JSON.stringify(b)
		check(text.length() < 300, "a beat is tiny (%d chars)" % text.length())
		check(not token in text and not "secret" in text and not "seed" in text, "no seat key, secret card or dice seed leaves the phone")
		check(str(b.table) == str(rig.table.session), "the table's public code names the table")


## Vig, playing build 60: "offline narration runs but no explicit offline indicator". Every seat is told whose words these are.
func test_rnd_seats_are_told_when_the_dm_is_offline() -> void:
	var plain := Rig.new(99, true)
	var alone: RefCounted = plain.join("player", "Solo")
	alone.act({"t": "start"})
	check(bool(alone.view.get("dm_off", false)), "no server: the robot DM is offline, and the seat is told")
	var fake := FakeDM.new()
	var rig := _live_rig(99, fake)
	var clock := {"ms": 0}
	rig.table.narrator.provider.now = func() -> int: return clock.ms
	var seat: RefCounted = rig.join("player", "Solo")
	check(not bool(seat.view.get("dm_off", true)), "a server that hasn't been asked yet isn't called offline")
	seat.act({"t": "start"})
	check(not bool(seat.view.get("dm_off", true)), "the server speaks: not offline")
	fake.mode = "down"
	seat.act({"t": "hand", "item": "torch"})
	check(bool(seat.view.get("dm_off", false)), "the server is gone and the built-in lines cover: offline")
	fake.mode = "live"
	clock.ms += 31000                                              # past the pause it takes after an error
	seat.act({"t": "listen"})
	check(not bool(seat.view.get("dm_off", true)), "it answers again: not offline")
	var human := Rig.new(11)
	var dm: RefCounted = human.join("dm", "Dee")
	human.join("player", "Ann")
	dm.act({"t": "start"})
	check(not bool(dm.view.get("dm_off", true)), "a person at the DM's seat is never offline")


func test_rnd_human_dm_table_never_calls_the_live_dm() -> void:
	var fake := FakeDM.new()
	var rig := Rig.new(11)
	var remote := Narrator.Remote.new()
	remote.transport = fake.ask
	rig.table.narrator.use(remote)
	var dm: RefCounted = rig.join("dm", "Dee")
	rig.join("player", "Ann")
	rig.join("player", "Bo")
	check(not bool(dm.view.get("live", true)), "a human DM's table does not show the robot as live")
	dm.act({"t": "start"})
	rig.play()
	var hints := 0
	for e in rig.table.state.log:
		hints += 1 if str(e.kind) == "hint" else 0
	check(rig.table.state.phase == "ended" and hints > 3, "the human DM still gets prompt cards (%d)" % hints)
	check(fake.bodies.is_empty(), "prompt cards never cost a call to the server (%d sent)" % fake.bodies.size())


# ================================================================ Claude provider + $5 budget notices (Dec 21)

func test_rnd_live_dm_only_from_an_exported_build() -> void:
	# The editor, these tests and the CI autoplay bot run from source: they must never reach the live
	# server (it spends Duff's $5), whatever the project setting says.
	var live := "https://rnddnd-dm.example.workers.dev"
	check(Net.url_for_build(live, false) == "", "from source: no live server, even with an address set")
	check(Net.url_for_build(live + " ", true) == live, "an exported build with an https address goes live")
	check(Net.url_for_build("http://plain.example", true) == "" and Net.url_for_build("", true) == "", "no https address: built-in lines")


func test_rnd_server_budget_reaches_the_table() -> void:
	var seen: Array = []
	var remote := Narrator.Remote.new()
	remote.on_budget = func(b: Dictionary): seen.append(b)
	remote.transport = func(_b: Dictionary, done: Callable):
		done.call(200, {"lines": ["Bone splinters."], "budget": {"percent": 81.0, "warn": true, "capped": false}})
	remote.request("door", {"who": "Ann"}, "torch", func(_l: Array): pass)
	var capped := Narrator.Remote.new()
	capped.on_budget = func(b: Dictionary): seen.append(b)
	capped.transport = func(_b: Dictionary, done: Callable):
		done.call(402, {"error": "cap", "budget": {"percent": 100.0, "warn": true, "capped": true}})
	var got := {"lines": []}
	capped.request("door", {"who": "Ann"}, "torch", func(l: Array): got.lines = l)
	check(seen.size() == 2 and bool(seen[0].warn) and bool(seen[1].capped), "the spend report on a line and on a cap refusal both reach the table")
	check(not got.lines.is_empty(), "capped: the built-in line still speaks")


func test_rnd_ai_budget_notices_are_said_once() -> void:
	var rig := Rig.new(13, true)
	var c: RefCounted = rig.join("player", "A")
	var t: RefCounted = rig.table
	var count := func(text: String) -> int:
		var k := 0
		for e in t.state.log:
			if str(e.text) == text and str(e.vis) == "all":
				k += 1
		return k
	t.on_ai_budget({"warn": false, "capped": false, "percent": 10.0})
	check(int(count.call(Table.AI_WARN_LINE)) == 0 and Game.ai_budget_note(c.view.get("ai", {})) == "", "nothing said under 80%")
	t.on_ai_budget({"warn": true, "capped": false, "percent": 81.0})
	t.on_ai_budget({"warn": true, "capped": false, "percent": 85.0})
	check(int(count.call(Table.AI_WARN_LINE)) == 1, "the 80% notice is said once")
	check(Game.ai_budget_note(c.view.get("ai", {})).contains("85%"), "the seat's lobby shows the percent used")
	t.on_ai_budget({"warn": true, "capped": true, "percent": 100.0, "resets_at": "2027-01-01T00:00:00.000Z"})
	t.on_ai_budget({"warn": true, "capped": true, "percent": 100.0, "resets_at": "2027-01-01T00:00:00.000Z"})
	check(int(count.call(Table.AI_CAPPED_LINE)) == 1, "the out-of-budget notice is said once")
	check(bool(c.view.get("ai", {}).get("capped", false)) and Game.ai_budget_note(c.view.get("ai", {})).contains("2027-01-01"), "every seat learns the cap and when it resets")


# ================================================================ table safety (Dec 21, Duff: "Add all three")

func test_rnd_tone_pick_reaches_the_ai_and_every_screen() -> void:
	var fake := FakeDM.new()
	var rig := _live_rig(21, fake)
	var p: RefCounted = rig.join("player", "A")
	var tv: RefCounted = rig.join("tv", "")
	check(str(p.view.get("tone", "")) == "spooky", "a new table starts on Spooky")
	tv.act({"t": "tone", "tone": "family"})
	check(str(rig.table.state.tone) == "spooky", "the table screen can't change the tone")
	p.act({"t": "tone", "tone": "nsfw"})
	check(str(rig.table.state.tone) == "spooky", "only the three tones exist")
	p.act({"t": "tone", "tone": "family"})
	check(str(p.view.tone) == "family" and str(tv.view.tone) == "family", "every screen sees the pick")
	p.act({"t": "start"})
	p.act({"t": "hand", "item": "torch"})
	check(fake.bodies.size() > 0 and fake.bodies.all(func(b): return str(b.tone) == "family"), "every AI request carries the table's tone: %s" % str(fake.bodies.map(func(b): return [b.beat, b.get("tone")])))
	var R = Narrator.Remote
	var ctx := {"who": "Ann", "target": "Skeleton", "dmg": 4, "tone": "family"}
	check(R.clean(["Blood sprays the stones.", "The Skeleton staggers."], ctx, 2) == ["The Skeleton staggers."], "the phone drops a line the tone rules out")
	ctx.tone = "grim"
	check(R.clean(["Blood sprays the stones."], ctx, 2).size() == 1, "Grim allows it")


func test_rnd_made_up_monsters_and_loot_are_cut_on_the_phone() -> void:
	var R = Narrator.Remote
	var ctx := {"who": "Ann", "target": "Skeleton", "dmg": 4, "tone": "spooky"}
	check(R.clean(["A goblin laughs in the dark.", "The Skeleton turns."], ctx, 2) == ["The Skeleton turns."], "a creature that isn't in the room is cut")
	check(R.clean(["Gold glints in the chest."], ctx, 2).is_empty() and R.clean(["A key hangs there."], ctx, 2).is_empty(), "loot that isn't there is cut")
	check(R.clean(["Ann raises her shield.", "Rattling bones."], ctx, 2).size() == 2, "a hero's gear and whole words only (rattling is not rat)")
	check(R.clean(["Wolf hits the Skeleton."], {"who": "Wolf", "target": "Skeleton", "dmg": 4}, 2).is_empty(), "a hero called Wolf gets the built-in line: the word can't be told from a wolf in the room")


func test_rnd_anyone_can_pull_the_robot_dms_last_line() -> void:
	var fake := FakeDM.new()
	var rig := _live_rig(22, fake)
	var p: RefCounted = rig.join("player", "A")
	var tv: RefCounted = rig.join("tv", "")
	p.act({"t": "start"})
	p.act({"t": "hand", "item": "torch"})
	var has_live := func(v: Dictionary, beat: String) -> bool:
		return v.get("log", []).any(func(e): return str(e.text) == "(live) " + beat)
	check(bool(has_live.call(p.view, "opening")), "the opening came from the live AI")
	var asked := fake.bodies.size()
	tv.act({"t": "pull_line"})
	check(bool(has_live.call(p.view, "opening")), "the table screen can't pull a line")
	p.act({"t": "pull_line"})
	check(not bool(has_live.call(p.view, "opening")) and not bool(has_live.call(tv.view, "opening")), "the pulled line leaves every screen")
	check(p.view.log.any(func(e): return str(e.text) == "A line was skipped."), "the table hears a line was skipped, not why")
	p.act({"t": "listen"})
	check(fake.bodies.size() == asked, "the next beats come from the book, not the AI")
	check(not p.view.log.filter(func(e): return str(e.kind) == "say").is_empty(), "the book still narrates them")
	check(int(rig.table.state.ai_rest) == Rules.AI_REST - 1, "the rest counts down per beat")


# ---------------------------------------------------------------- slice 2: remote play + host handoff

func test_rnd_remote_seats_join_only_in_the_lobby_with_invites_on() -> void:
	var rig := Rig.new(2101)
	var a: RefCounted = rig.join("player", "A")
	var relay: Node = Relay.new()
	relay.table = rig.table
	relay.invites = true
	check(relay.admits({"t": "hello", "role": "player", "token": ""}), "lobby + invites on: a friend far away may sit down")
	relay.invites = false
	check(not relay.admits({"t": "hello", "role": "player", "token": ""}), "invites off: no new seat from outside the room")
	check(relay.admits({"t": "hello", "role": "player", "token": a.token}), "invites off: a seat with its own key still comes back")
	relay.invites = true
	a.act({"t": "start"})
	check(not relay.admits({"t": "hello", "role": "tv", "token": ""}), "after START: no new seat from outside, not even a table screen")
	check(relay.admits({"t": "hello", "role": "player", "token": a.token}), "after START: a seat coming back with its key gets in")
	check(not relay.admits({"t": "hello", "role": "player", "token": "made-up"}), "a made-up key is a new seat, so it stays out")
	relay.free()


## PR #4 review (Dec 22): the relay let a known key in whatever role it asked for, while the table
## only gives a seat back to key AND role, so a mismatch sat down as a new seat at a closed table.
func test_rnd_a_key_shown_with_another_role_is_a_new_seat_at_both_doors() -> void:
	var rig := Rig.new(2106)
	var a: RefCounted = rig.join("player", "A")
	var relay: Node = Relay.new()
	relay.table = rig.table
	relay.invites = false
	var before: int = rig.table.seats.size()
	for role in ["tv", "dm"]:
		var hello := {"t": "hello", "role": role, "token": a.token}
		check(not relay.admits(hello), "invites off: a player's key asking for a %s seat stays out" % role)
		if relay.admits(hello):
			rig.table.handle(77, hello)
	check(rig.table.seats.size() == before, "and no new seat appeared at the closed table")
	check(relay.admits({"t": "hello", "token": a.token}), "a hello that names no role is a player's, as at the table")
	relay.invites = true
	a.act({"t": "start"})
	check(not relay.admits({"t": "hello", "role": "tv", "token": a.token}), "after START: the same")
	relay.free()


## PR #4 review (Dec 22): the checkpoint left the invite switch out, so a takeover (or the host
## app reopening its save) opened a table its host had closed.
func test_rnd_closed_invites_stay_closed_on_the_next_host() -> void:
	var rig := Rig.new(2107)
	rig.table.remote = {"code": "abc234", "heir": "heirkey"}
	var a: RefCounted = rig.join("player", "A")
	var relay: Node = Relay.new()
	relay.table = rig.table
	relay.invites = false
	var data := JSON.stringify(JSON.from_native(rig.table.snapshot()))
	var next: Node = Relay.new()
	next.table = Table.restore(JSON.to_native(JSON.parse_string(data)))
	check(not next.invites and not next.admits({"t": "hello", "role": "player", "token": ""}), "the host closed the table: the phone that takes it over keeps it closed")
	check(next.admits({"t": "hello", "role": "player", "token": a.token}), "and its seats still come back")
	relay.invites = true
	next.table = Table.restore(rig.table.snapshot())
	check(next.invites and next.admits({"t": "hello", "role": "player", "token": ""}), "an open table stays open")
	var old: Dictionary = rig.table.snapshot()
	old.erase("invites")
	check(Table.restore(old).get("invites") == true, "a save from before this switch was kept opens as it did then")
	next.free()
	relay.free()


## PR #4 review (Dec 22): a frozen host phone keeps its line open, so its seats never noticed.
func test_rnd_a_seat_notices_a_host_that_went_silent_with_the_line_open() -> void:
	var g: Node = Guest.new()
	for i in 200:
		g.listen_for(0.1)
	check(g.host_gone_for() == 0.0 and g._lost_at < 0, "a far seat doesn't time its host: its room does")
	# On the same Wi-Fi nobody else can tell it. A host may freeze before its first heartbeat, so the
	# wait starts with the line, not with a heartbeat (second review of PR #4).
	g.direct = true
	g.heard({"t": "welcome", "seat": "s2", "token": "k", "role": "player", "session": ""})
	for i in int(g.QUIET_AFTER / 0.1) + 2:
		g.listen_for(0.1)
	check(g._lost_at >= 0, "a host that froze before its first heartbeat counts as gone")
	g.heard({"t": "beat"})
	check(g._lost_at < 0, "until it speaks")
	for i in int(g.QUIET_AFTER / 0.1) - 2:
		g.listen_for(0.1)
	check(g._lost_at < 0, "a short silence is nothing")
	g.heard({"t": "beat"})
	for i in 5:
		g.listen_for(0.1)
	check(g._lost_at < 0, "each heartbeat starts the wait over")
	g.listen_for(120.0)
	check(g._lost_at < 0, "this phone's own sleep (one long frame) is not the host's silence")
	for i in int(g.QUIET_AFTER / 0.1) + 2:
		g.listen_for(0.1)
	check(g._lost_at >= 0, "a silent host counts as gone though its line is open")
	g.heard({"t": "beat"})
	check(g._lost_at < 0, "and as back when it speaks again")
	g.heard({"t": "host_away"})
	check(g._lost_at >= 0, "a far seat hears it from the room")
	g.heard({"t": "host_awake"})
	check(g._lost_at < 0, "and hears when the quiet host woke up")
	g.free()


## Second review of PR #4: a table nobody played for 30 minutes is hung up on, but its host may
## still be sitting there. The seats must stop knocking, and only a move at the host's table reopens it.
func test_rnd_a_sleeping_table_waits_for_its_host_to_play_on() -> void:
	var g: Node = Guest.new()
	g.hung_up(1006)
	check(g.status != "refused" and g._lost_at >= 0, "a line that just dropped keeps knocking")
	g.hung_up(4002)
	check(g.status == "refused" and g.refusal == g.ASLEEP and g._lost_at < 0, "a sleeping table: this seat stops knocking, says why, and never asks to take over")
	g.free()
	# Fourth review: a finished table, or a code with no table, is no lost host either.
	for code in [4001, 4004]:
		var over: Node = Guest.new()
		over.hung_up(code)
		check(over.status == "refused" and over.refusal != "" and over.refusal != over.ASLEEP and over._lost_at < 0, "close code %d: this seat stops knocking and says why" % code)
		over.free()
	var ended: Node = Guest.new()
	ended.client.persist = false
	ended.heard({"t": "view", "v": {"role": "player", "phase": "ended"}})
	ended.heard({"t": "over"})
	check(ended.status == "refused" and ended.refusal == ended.OVER and str(ended.client.view.phase) == "ended", "told the session is over: it keeps the ending on screen and hangs up")
	ended.free()
	var rig := Rig.new(2108)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "blade"})
	b.act({"t": "hand", "item": "torch"})
	var relay: Node = Relay.new()
	relay.watch(rig.table)
	relay.status = "asleep"
	rig.table.changed.emit()
	check(relay.status == "asleep", "the table passing a turn by itself wakes nothing")
	a.act({"t": "no-such-move"})
	check(relay.status == "asleep", "nor does a refused move")
	check(relay.who().wake == "", "a line that only redials (a dropped line, an app opened again) doesn't ask to wake the table")
	a.act({"t": "listen"})
	check(relay.status == "reconnecting" and relay.who().wake == "1", "somebody plays on: the host asks for its room again, and says so")
	relay.status = "online"
	relay.play_on()
	check(relay.status == "online", "a table that is awake has nothing to wake")
	relay.free()


## Third review of PR #4: a phone that joins again by the code starts with an empty screen, and with
## the host gone nobody tells it how to take the table over. It has to remember that itself.
func test_rnd_an_app_that_joins_again_still_knows_how_to_take_the_table_over() -> void:
	var c: RefCounted = Client.new()                              # a phone on the host's Wi-Fi: it never used the code
	c.role = "player"
	c.on_msg({"t": "welcome", "seat": "s2", "token": "mykey", "role": "player", "session": "wifi-session"})
	c.on_msg({"t": "view", "v": {"role": "player", "heir": {"code": "zz9zz9", "heir": "heirkey"}}})
	check(Client.recall("code:zz9zz9", "player") == "mykey", "a Wi-Fi player who later comes back by the code still has the key to its own seat")
	var net: Node = Net.new()
	net.my_role = "player"
	net.remote_code = "zz9zz9"
	net.client.token = "mykey"
	check(str(net.heir_card().get("heir", "")) == "heirkey" and str(net.heir_card().get("code", "")) == "zz9zz9", "joined again with no host to ask: this phone still has the takeover key it was given")
	# Fourth review: that key belongs to the seat it was given to, not to the phone.
	net.my_role = "dm"
	net.client.token = ""
	check(net.heir_card().is_empty(), "the same phone joining as the dungeon master holds no seat there, so it can't take the table")
	net.my_role = "player"
	check(net.heir_card().is_empty(), "nor can it as a player without its seat key")
	net.client.token = "someone-else"
	check(net.heir_card().is_empty(), "nor with another seat's key")
	net.client.token = "mykey"
	net.remote_code = "yy8yy8"
	check(net.heir_card().is_empty(), "and only for that table")
	net.remote_code = ""
	check(net.heir_card().is_empty(), "and not for a table on the Wi-Fi it knows nothing about")
	net.client = c
	check(str(net.heir_card().get("heir", "")) == "heirkey", "while the host answers, its own word counts")
	var bot: RefCounted = Client.new()
	bot.persist = false
	bot.role = "player"
	bot.token = "k2"
	bot.on_msg({"t": "view", "v": {"role": "player", "heir": {"code": "xx7xx7", "heir": "k"}}})
	net.client = Client.new()
	net.client.token = "k2"
	net.remote_code = "xx7xx7"
	check(net.heir_card().is_empty(), "a stand-in seat keeps nothing on the device")
	net.free()


## Fifth review: a new seat learned how to take the table over up to half a second before the room had
## a checkpoint with that seat in it. The room gets the checkpoint first now.
func test_rnd_a_new_seat_is_saved_before_it_hears_about_it() -> void:
	var rig := Rig.new(2110)
	rig.join("player", "A")
	var order: Array = []
	var snap := [{}]
	rig.table.sat.connect(func():
		order.append("save")
		snap[0] = rig.table.snapshot())
	rig.table.outbox.connect(func(_p: int, m: Dictionary): order.append(str(m.t)))
	var b: RefCounted = rig.join("player", "B")
	check(order.size() >= 2 and order[0] == "save" and order[1] == "welcome", "the save comes before the welcome")
	check(Table.restore(snap[0]).seat_by_key(b.token, "player") == b.seat, "and the new seat is in it")
	order.clear()
	b.hello()
	check(not "save" in order, "coming back to a seat the table already has saves nothing extra")


## Fourth review of PR #4: a phone handed a table it has no seat at must not become its host.
func test_rnd_a_phone_only_hosts_a_table_it_has_a_seat_at() -> void:
	var rig := Rig.new(2109)
	var a: RefCounted = rig.join("player", "A")
	var snap: Dictionary = JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(rig.table.snapshot()))))
	var net: Node = Net.new()
	check(net.table_for(snap, a.token, "player") != null, "its own key and role: this phone may host it")
	check(net.table_for(snap, a.token, "dm") == null, "its key in another role: no")
	check(net.table_for(snap, "", "player") == null and net.table_for(snap, "made-up", "player") == null, "no key, or one the table doesn't know: no")
	check(net.table_for({}, a.token, "player") == null and net.table_for(null, a.token, "player") == null, "a checkpoint that can't be read: no")
	net.free()


## Sixth review: the room must know who has a seat in the checkpoint without reading it, and without
## showing it to a phone that has none. The host sends a proof per seat that could host; a phone that
## asks sends its own.
func test_rnd_the_room_gets_a_proof_for_each_seat_that_could_host() -> void:
	var rig := Rig.new(2111)
	var a: RefCounted = rig.join("player", "A")
	var dm: RefCounted = rig.join("dm", "Dee")
	var tv: RefCounted = rig.join("tv", "")
	var web: RefCounted = Client.new()                        # a browser tab: it cannot host
	web.persist = false
	web.app = false
	web.role = "player"
	var peer := rig.clients.size()
	rig.clients.append(web)
	rig.online[peer] = true
	web.send.connect(func(m: Dictionary): rig.table.handle(peer, JSON.parse_string(JSON.stringify(m))))
	web.hello()
	var proofs: Array = rig.table.host_proofs()
	check(proofs.size() == 2 and Table.seat_proof("player", a.token) in proofs and Table.seat_proof("dm", dm.token) in proofs, "an app player and the DM phone: one each")
	check(not Table.seat_proof("tv", tv.token) in proofs and not Table.seat_proof("player", web.token) in proofs, "the table screen and a browser seat: none")
	check(not Table.seat_proof("dm", a.token) in proofs, "a key in another role proves nothing")
	var all := JSON.stringify(proofs)
	check(not a.token in all and not dm.token in all, "no seat key is in there")
	check(Table.seat_proof("player", "abc") == "4b9d6afca04952cb0cbbf9466a880b22d00921c300553fcf17d7a1fcb01fde95", "the same proof the server tests make")


func test_rnd_only_app_players_and_the_dm_learn_the_heir_key() -> void:
	var rig := Rig.new(2102)
	rig.table.remote = {"code": "abc234", "heir": "heirkey"}
	var dm: RefCounted = rig.join("dm", "Dee")
	var app: RefCounted = rig.join("player", "App")
	var tv: RefCounted = rig.join("tv", "")
	var web: RefCounted = Client.new()                        # a browser tab: it cannot host
	web.persist = false
	web.app = false
	web.role = "player"
	web.player_name = "Web"
	var peer := rig.clients.size()
	rig.clients.append(web)
	rig.online[peer] = true
	web.send.connect(func(m: Dictionary): rig.table.handle(peer, JSON.parse_string(JSON.stringify(m))))
	web.hello()
	check(str(app.view.get("heir", {}).get("heir", "")) == "heirkey" and str(dm.view.get("heir", {}).get("code", "")) == "abc234",
		"an app player and the DM phone are told how to take the table over")
	check(not tv.view.has("heir"), "the table screen is never told the heir key")
	check(not web.view.has("heir") and web.seat != "", "a browser seat plays but is never told the heir key")
	var plain := Rig.new(2103)
	var p: RefCounted = plain.join("player", "P")
	check(not p.view.has("heir"), "a table with no room on the server tells nobody anything")


func test_rnd_handoff_checkpoint_keeps_seats_keys_bags_and_whispers() -> void:
	var rig := Rig.new(2104)
	rig.table.remote = {"code": "abc234", "heir": "heirkey"}
	var dm: RefCounted = rig.join("dm", "Dee")
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	dm.act({"t": "start"})
	a.act({"t": "hand", "item": "lockpick"})
	b.act({"t": "hand", "item": "blade"})
	dm.act({"t": "whisper", "to": a.seat, "text": "The left stone is loose."})
	var want := _strip(rig.table.state)
	# What the relay sends the room, and what the phone that wins the takeover reads back.
	var data := JSON.stringify(JSON.from_native(rig.table.snapshot()))
	var back: RefCounted = Table.restore(JSON.to_native(JSON.parse_string(data)))
	check(_strip(back.state) == want, "the table comes back exactly after the handoff (turn, bags, dice state)")
	check(str(back.remote.get("heir", "")) == "heirkey", "the new host keeps the heir key, so it can hand the table on again")
	var views := {}
	back.outbox.connect(func(p: int, m: Dictionary):
		if str(m.get("t", "")) == "view":
			views[p] = m.v)
	back.handle(1, {"t": "hello", "role": "player", "token": a.token, "app": true})
	back.handle(2, {"t": "hello", "role": "player", "token": b.token, "app": true})
	var va: Dictionary = views.get(1, {})
	var vb: Dictionary = views.get(2, {})
	check(str(va.get("you", "")) != "" and str(va.get("you", "")) == str(a.view.you) and str(vb.get("you", "")) == str(b.view.you),
		"each phone gets its own seat and hero back by its key")
	check("The left stone is loose." in JSON.stringify(va.get("log", [])), "the whisper is still there for the phone it was for")
	check(not "The left stone is loose." in JSON.stringify(vb), "and still nowhere in anyone else's view")
	check(str(vb.get("heir", {}).get("heir", "")) == "heirkey", "app seats are told the heir key again by the new host")


func test_rnd_remote_link_opens_the_right_table() -> void:
	var far := Title.parse_table_link("rnddnd-dm.example.workers.dev", "https://rnddnd-dm.example.workers.dev", "t=ABC234")
	check(str(far.get("remote", "")) == "abc234" and str(far.get("base", "")) == "https://rnddnd-dm.example.workers.dev",
		"the server's link joins through the server by the table code")
	var near := Title.parse_table_link("192.168.43.1", "http://192.168.43.1:8377", "s=xyz789&w=8378")
	check(str(near.get("host", "")) == "192.168.43.1" and int(near.get("ws", 0)) == 8378 and not near.has("remote"),
		"the host phone's own Wi-Fi link still joins over the Wi-Fi")
	check(Title.parse_table_link("x", "https://x", "t=abc").is_empty(), "a short code is not a table")
	check(Relay.seat_url("https://a.example.dev/", "abc234") == "wss://a.example.dev/v1/table/abc234?as=seat"
		and Relay.play_url("https://a.example.dev", "abc234") == "https://a.example.dev/play/?t=abc234",
		"the seat line and the friend's link point at the same table room")


## Servers and proxies write URLs in their logs, so no key, proof or name may be in one.
func test_rnd_no_secret_is_in_a_url() -> void:
	var relay: Node = Relay.new()
	relay.base = "https://a.example.dev"
	relay.code = "abc234"
	relay.key = "hostsecret"
	relay._wake = true
	check(relay.host_url() == "wss://a.example.dev/v1/table/abc234?as=host", "the host's address is the table and nothing else: " + relay.host_url())
	check(relay.who() == {"t": "who", "key": "hostsecret", "wake": "1"}, "its key goes in the first message")
	relay.free()
	var net: Node = load("res://scripts/rnd_net.gd").new()
	net.my_role = "player"
	net.client.token = "seatsecret"
	net.client.player_name = "Bo"
	var url: String = net.claim_url("abc234")
	check(url.ends_with("/v1/table/abc234?as=claim"), "a claim's address is the table and nothing else: " + url)
	var who: Dictionary = net.claim_who({"code": "abc234", "heir": "heirsecret"}, 7)
	check(who.heir == "heirsecret" and who.seat == Table.seat_proof("player", "seatsecret") and int(who.score) == 7 and who.name == "Bo",
		"the takeover key and the seat proof go in the first message")
	check(not "seatsecret" in JSON.stringify(who), "and the seat key itself is never sent")
	net.free()


# ---------------------------------------------------------------- slice 2 fixes: a phone gone on its own turn

## Walk a 2-player robot-DM table to B's turn (A = peer 0, B = peer 1).
func _to_bs_turn(rig: RefCounted, a: RefCounted, b: RefCounted) -> void:
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "torch"})
	b.act({"t": "hand", "item": "blade"})
	a.act({"t": "listen"})
	a.act({"t": "end"})


func test_rnd_a_gone_phone_passes_its_turn_at_a_robot_table() -> void:
	var rig := Rig.new(2201)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	_to_bs_turn(rig, a, b)
	var bh: String = str(b.view.you)
	check(Rules.active(rig.table.state) == bh, "setup: it is B's turn")
	rig.cut(b)                                                 # B's phone dies on B's own turn
	rig.table.away_pass = 60.0
	for i in 59:
		rig.table.tick(1.0)
	check(Rules.active(rig.table.state) == bh, "the table waits for B's phone for a while first")
	rig.table.tick(1.5)
	check(Rules.active(rig.table.state) != bh, "after %d s the gone phone's turn passes" % int(rig.table.away_pass))
	var said := false
	for e in rig.table.state.log:
		if str(e.text) == Table.AWAY_LINE % "B":
			said = true
	check(said, "the table hears why the turn moved on")
	check(a.view.has("active") and str(a.view.active) != bh, "every screen sees the turn move on")
	# B comes back: same seat, same hero; their next turn is theirs again.
	var b2: RefCounted = rig.join("player", "B", b.token)
	check(b2.seat == b.seat and str(b2.view.you) == bh, "the phone that came back keeps its seat and hero")


func test_rnd_a_phone_back_in_time_keeps_its_turn() -> void:
	var rig := Rig.new(2202)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	_to_bs_turn(rig, a, b)
	var bh: String = str(b.view.you)
	rig.table.away_pass = 60.0
	rig.cut(b)
	for i in 50:
		rig.table.tick(1.0)
	var b2: RefCounted = rig.join("player", "B", b.token)     # a locked phone woke up in time
	for i in 30:
		rig.table.tick(1.0)
	check(Rules.active(rig.table.state) == bh and b2.seat == b.seat, "a phone that comes back in time keeps its turn")
	rig.cut(b2)
	for i in 50:
		rig.table.tick(1.0)
	check(Rules.active(rig.table.state) == bh, "the wait starts over each time the phone goes away")


func test_rnd_a_human_dm_table_never_passes_a_turn_by_itself() -> void:
	var rig := Rig.new(2203)
	var dm: RefCounted = rig.join("dm", "Dee")
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	dm.act({"t": "start"})
	a.act({"t": "hand", "item": "torch"})
	b.act({"t": "hand", "item": "blade"})
	a.act({"t": "listen"})
	a.act({"t": "end"})
	var bh: String = str(b.view.you)
	rig.table.away_pass = 60.0
	rig.cut(b)
	for i in 200:
		rig.table.tick(1.0)
	check(Rules.active(rig.table.state) == bh, "at a human DM's table the DM decides (SKIP), the table doesn't")


func test_rnd_a_phone_gone_before_choosing_hands_gets_empty_hands() -> void:
	var rig := Rig.new(2204)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "torch"})
	rig.cut(b)
	rig.table.away_pass = 60.0
	for i in 61:
		rig.table.tick(1.0)
	var bh: String = Rules.actor_of_seat(rig.table.state, b.seat)
	check(str(rig.table.state.phase) == "explore" and str(rig.table.state.actors[bh].hand) == "empty",
		"a phone gone in the opening doesn't hold the table: its hero goes down with empty hands")


# ---------------------------------------------------------------- the bard and the hero pick (Duff, Dec 21: "Add a fifth")

func test_rnd_five_heroes_four_seats_and_no_two_alike() -> void:
	var rig := Rig.new(2301)
	var ps: Array = []
	for n in ["A", "B", "C", "D"]:
		ps.append(rig.join("player", n))
	var clss: Array = []
	for p in ps:
		clss.append(str(rig.table.state.actors[str(p.view.you)].cls))
	check(clss == ["knight", "mage", "rogue", "barbarian"], "a phone that never picks keeps the first free hero, in order")
	check(Rules.HEROES.size() == 5 and str(Rules.HEROES[4].cls) == "bard", "the bard is the fifth hero")
	check(rig.join("player", "E").seat == "", "five heroes, still four seats")
	ps[1].act({"t": "pick", "cls": "bard"})
	check(str(rig.table.state.actors[str(ps[1].view.you)].cls) == "bard", "a player picks the free bard in the lobby")
	ps[2].act({"t": "pick", "cls": "bard"})
	check(str(rig.table.state.actors[str(ps[2].view.you)].cls) == "rogue", "two players can't both be the bard: the first pick holds")
	ps[2].act({"t": "pick", "cls": "mage"})
	check(str(rig.table.state.actors[str(ps[2].view.you)].cls) == "mage", "the hero someone left is free again")
	ps[0].act({"t": "start"})
	ps[0].act({"t": "pick", "cls": "rogue"})
	check(str(rig.table.state.actors[str(ps[0].view.you)].cls) == "knight", "no picking after START")
	var back: RefCounted = rig.join("player", "B", ps[1].token)
	check(str(rig.table.state.actors[str(back.view.you)].cls) == "bard", "a phone that rejoins mid-game is still its hero")


func test_rnd_the_table_screen_and_dm_cant_pick_a_hero() -> void:
	var rig := Rig.new(2302)
	var dm: RefCounted = rig.join("dm", "Dee")
	var tv: RefCounted = rig.join("tv", "")
	var a: RefCounted = rig.join("player", "A")
	dm.act({"t": "pick", "cls": "bard"})
	tv.act({"t": "pick", "cls": "bard"})
	check(Rules.heroes(rig.table.state).size() == 1 and str(rig.table.state.actors[str(a.view.you)].cls) == "knight",
		"only a player's own phone picks its hero")
	a.act({"t": "pick", "cls": "dragon"})
	check(str(rig.table.state.actors[str(a.view.you)].cls) == "knight", "only the five heroes can be picked")


## A started table with a bard and a knight, at the knight standing next to a skeleton in a fight.
func _bard_table(sd: int) -> Dictionary:
	var rig := Rig.new(sd)
	var k: RefCounted = rig.join("player", "K")
	var b: RefCounted = rig.join("player", "B")
	b.act({"t": "pick", "cls": "bard"})
	k.act({"t": "start"})
	k.act({"t": "hand", "item": "blade"})
	b.act({"t": "hand", "item": "torch"})
	return {"rig": rig, "k": k, "b": b}


func test_rnd_the_bards_song_gives_the_others_their_next_hit() -> void:
	var t := _bard_table(2303)
	var rig: RefCounted = t.rig
	var s: Dictionary = rig.table.state
	var kh: String = str(t.k.view.you)
	var bh: String = str(t.b.view.you)
	check(int(s.actors[bh].dn) == int(s.cfg.bard_dmg_sides) and int(s.actors[kh].dn) == int(s.cfg.pc_dmg_sides),
		"the bard hits with a lighter die than the others")
	t.k.act({"t": "listen"})
	t.k.act({"t": "end"})
	check(Rules.active(s) == bh, "setup: the bard's turn")
	s.flags.fight = true                                          # songs are for fights (Codex review of PR #5)
	t.b.act({"t": "song"})
	check(int(s.actors[kh].get("inspired", 0)) == int(s.cfg.song_hit_bonus) and int(s.actors[bh].get("inspired", 0)) == 0,
		"the song gives every other hero in sight +%d on their next attack, not the bard" % int(s.cfg.song_hit_bonus))
	check(bool(s.acted), "singing is the bard's action for the turn")
	t.b.act({"t": "song"})
	var sang := 0
	for e in s.log:
		if str(e.text).contains("plays a rousing song"):
			sang += 1
	check(sang == 1, "only one song a turn")
	# The knight's next attack carries the bonus once, then it's gone.
	var m: Dictionary = s.actors["mob_minion"]
	var ka: Dictionary = s.actors[kh]
	ka.x = int(m.x) - 1
	ka.y = int(m.y)
	s.flags.fight = true
	s.phase = "fight"
	s.order = [kh, bh, "mob_minion", "mob_warrior"]
	s.turn = 0
	s.acted = false
	t.k.act({"t": "attack", "target": "mob_minion"})
	var mod := -99
	for e in s.log:
		if e.get("roll", {}) is Dictionary and not e.roll.is_empty() and str(e.get("who", "")) == kh and str(e.roll.get("label", "")) != "LISTEN":
			mod = int(e.roll.mod)
	check(mod == int(ka.hit) + int(s.cfg.song_hit_bonus), "the inspired attack rolls with the song's bonus (+%d)" % int(s.cfg.song_hit_bonus))
	check(int(ka.get("inspired", 0)) == 0, "the bonus is used up by that one attack")


func test_rnd_only_the_bard_sings_and_only_to_someone() -> void:
	var t := _bard_table(2304)
	var s: Dictionary = t.rig.table.state
	t.k.act({"t": "listen"})
	s.flags.fight = true                                          # in a fight, where a song could go
	t.k.act({"t": "song"})
	check(not bool(s.acted) and int(s.actors[str(t.b.view.you)].get("inspired", 0)) == 0, "a knight can't sing")
	t.k.act({"t": "end"})
	s.actors[str(t.k.view.you)].alive = false
	t.b.act({"t": "song"})
	check(not bool(s.acted), "with nobody else standing, there's nobody to sing to")


# ---------------------------------------------------------------- the town kit (Duff's locked look)

const Town = preload("res://scripts/rnd_town.gd")
const RoomView = preload("res://scripts/rnd_room_view.gd")


func _town_names() -> Array[String]:
	var out: Array[String] = []
	var src := FileAccess.get_file_as_string("res://scripts/rnd_room_view.gd")
	var re := RegEx.create_from_string("(?:_town|Town\\.piece)\\(\"([a-z0-9_]+)\"")
	for m in re.search_all(src):
		out.append(m.get_string(1))
	out.append_array(["floor1", "wall1", "wall2", "pillar0"])      # picked by a condition, not a literal
	for d in [RoomView.FIST, RoomView.WEAPON, RoomView.LEFT, Town.HOLDS, Town.BACK]:
		for k in d:
			if str(d[k]) != "":
				out.append(str(d[k]))
	for k in RoomView.FIST:
		for look in [1, 3]:
			out.append(Town.dressed(RoomView.FIST[k], look))
	return out


func test_town_every_piece_has_its_mesh_and_paint() -> void:
	_town_pieces(false, 8000)


func test_town_the_light_set_is_whole_and_light() -> void:
	_town_pieces(true, 2600)


func _town_pieces(light: bool, limit: int) -> void:
	Town.light = light
	var names := _town_names()
	check(names.size() > 35, "the room asks for the whole kit (%d names)" % names.size())
	for p in names:
		if not Town.has(p):
			check(false, "no mesh for " + p)
			continue
		var tris := 0
		var m: Mesh = load(Town.file(p, "res"))
		for i in m.get_surface_count():
			tris += m.surface_get_array_index_len(i) / 3
		check(tris > 0 and tris <= limit, "%s is %d triangles (limit %d)" % [p, tris, limit])
		for k in ["col", "orm", "nrm"]:
			check(ResourceLoader.exists(Town.file("%s_%s" % [p, k], "webp")), "no %s paint for %s" % [k, p])
	Town.light = false


func test_town_bodies_can_play_every_move_the_room_asks_for() -> void:
	_town_bodies(false, 50000)
	_town_bodies(true, 16000)
	Town.light = false


func _town_bodies(light: bool, limit: int) -> void:
	Town.light = light
	for one in _town_dressed():
		var cls: String = one[0]
		var name: String = one[1]
		check(Town.has_body(name), "no body for " + name)
		if not Town.has_body(name):
			continue
		var b := Town.body(name)
		var ap: AnimationPlayer = b.find_child("AnimationPlayer", true, false)
		for what in ["idle", "walk", "hit", "hurt", "die", "dead"]:
			var clip := str(RoomView.CLIPS[cls].get(what, ""))
			check(ap.has_animation(clip), "%s has no clip %s for %s" % [name, clip, what])
		check(ap.get_animation(str(RoomView.CLIPS[cls].idle)).loop_mode == Animation.LOOP_LINEAR, name + "'s idle loops")
		var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
		check(sk != null and sk.find_bone("hand_r") >= 0, name + " has the house skeleton")
		var tris: int = (b.find_child("Mesh", true, false) as MeshInstance3D).mesh.surface_get_array_index_len(0) / 3
		check(tris <= limit, "%s is %d triangles (limit %d)" % [name, tris, limit])
		b.free()


## Everyone the room can show, in everything they can wear: [class, body].
func _town_dressed() -> Array:
	var out := []
	for cls in RoomView.BODY:
		var seen := {}
		for look in [1, 2, 3]:
			seen[Town.dressed(RoomView.BODY[cls], look)] = true
		for name in seen:
			out.append([cls, name])
	return out


## Where a clip puts every bone at time t, in the body's own space (no scene tree needed).
func _town_posed(b: Node3D, clip: String, t: float) -> Dictionary:
	var a: Animation = (b.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation(clip)
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var g: Array[Transform3D] = []
	var out := {}
	for i in sk.get_bone_count():
		var l := sk.get_bone_rest(i)
		var path := NodePath("Skeleton3D:" + sk.get_bone_name(i))
		var r := a.find_track(path, Animation.TYPE_ROTATION_3D)
		var o := a.find_track(path, Animation.TYPE_POSITION_3D)
		l = Transform3D(Basis(a.rotation_track_interpolate(r, t)) if r >= 0 else l.basis, a.position_track_interpolate(o, t) if o >= 0 else l.origin)
		g.append(l if sk.get_bone_parent(i) < 0 else g[sk.get_bone_parent(i)] * l)
		out[sk.get_bone_name(i)] = g[i]
	return out


## How wide a piece is across, at one height (cuts the triangles, so a missing row of points can't hide a gap).
func _town_width(v: PackedVector3Array, y: float) -> float:
	var lo := 9.0
	var hi := -9.0
	for t in range(0, v.size(), 3):
		for e in 3:
			var p := v[t + e]
			var q := v[t + (e + 1) % 3]
			if (p.y - y) * (q.y - y) < 0.0:
				var x := lerpf(p.x, q.x, (y - p.y) / (q.y - p.y)) + y * 0.10      # the kit's handles lean this much
				lo = minf(lo, x)
				hi = maxf(hi, x)
	return maxf(0.0, hi - lo)


func _town_faces(piece_name: String) -> PackedVector3Array:
	return (load(Town.file(piece_name, "res")) as Mesh).get_faces()


## Do two surfaces cut into each other (an edge of one goes through the other)? `near` keeps to the part of a hand that grips.
## Worked out in millimetres: the engine calls a hit on a triangle this small "zero" in metres.
func _town_cut(a: PackedVector3Array, b: PackedVector3Array, near := 9.0) -> bool:
	var mm := Transform3D(Basis.from_scale(Vector3.ONE * 1000.0), Vector3.ZERO)
	a = mm * a
	b = mm * b
	for pair in [[a, b], [b, a]]:
		var skin := TriangleMesh.new()
		skin.create_from_faces(pair[1])
		var v: PackedVector3Array = pair[0]
		for t in range(0, v.size(), 3):
			for e in 3:
				var hit := skin.intersect_segment(v[t + e], v[t + (e + 1) % 3])
				if not hit.is_empty() and absf((hit.position as Vector3).y) < near * 1000.0:
					return true
	return false


## A piece's loose parts as faces, by part.
func _town_loose(v: PackedVector3Array) -> Array[PackedVector3Array]:
	var parts := _town_parts(v)
	var by := {}
	for t in parts.of.size():
		if not by.has(parts.of[t]):
			by[parts.of[t]] = PackedVector3Array()
		by[parts.of[t]].append_array([v[t * 3], v[t * 3 + 1], v[t * 3 + 2]])
	var out: Array[PackedVector3Array] = []
	out.assign(by.values())
	return out


func _town_box(v: PackedVector3Array) -> AABB:
	var b := AABB(v[0], Vector3.ZERO)
	for p in v:
		b = b.expand(p)
	return b


## Which loose part is the handle (the thickest that crosses the middle of the grip) and which the blade (it reaches highest).
func _town_handle(loose: Array[PackedVector3Array]) -> int:
	var best := -1
	for i in loose.size():
		var b := _town_box(loose[i])
		if b.position.y < -0.02 and b.end.y > 0.0 and b.position.x < -0.005 and b.end.x > 0.005 and (best < 0 or b.size.z > _town_box(loose[best]).size.z):
			best = i
	return best


func _town_blade(loose: Array[PackedVector3Array]) -> int:
	var best := 0
	for i in loose.size():
		if _town_box(loose[i]).end.y > _town_box(loose[best]).end.y:
			best = i
	return best


## A blade sits in its guard: as good as full width where it leaves it, and really joined to the handle, part cutting into part, in
## all three directions (Codex on 930bfc9 and 150685e: a width alone can't see a blade standing in front of its guard).
func _town_blade_fault(v: PackedVector3Array, up: float) -> String:
	var base := _town_width(v, 0.075)
	var mid := _town_width(v, up)
	if base <= mid * 0.7:
		return "%.3f wide at the guard, %.3f further up" % [base, mid]
	var loose := _town_loose(v)
	var joined := {_town_handle(loose): true}
	var grew := true
	while grew:
		grew = false
		for i in loose.size():
			if joined.has(i):
				continue
			for j in joined.keys():
				if _town_box(loose[i]).grow(0.001).intersects(_town_box(loose[j])) and _town_cut(loose[i], loose[j]):
					joined[i] = true
					grew = true
					break
	return "" if joined.has(_town_blade(loose)) else "the blade isn't joined to the handle"


func _town_shift(v: PackedVector3Array, part: int, by: Vector3) -> PackedVector3Array:
	var out: PackedVector3Array = []
	var loose := _town_loose(v)
	for i in loose.size():
		for p in loose[i]:
			out.append(p + (by if i == part else Vector3.ZERO))
	return out


## Duff, Dec 22 2026, on his phone: blades that came to a point at the handle.
func test_town_blades_are_wide_where_they_meet_the_guard() -> void:
	for light in [false, true]:
		Town.light = light
		for w in [["prop_sword", 0.45], ["prop_rapier", 0.45], ["prop_knife", 0.20], ["prop_blade", 0.18]]:
			var v := _town_faces(w[0])
			check(_town_blade_fault(v, w[1]) == "", "%s: %s (light %s)" % [w[0], _town_blade_fault(v, w[1]), light])
			# The check must say no: the same piece with its blade moved off the guard (up, sideways, toward you), or with a point for a base.
			var blade := _town_blade(_town_loose(v))
			for by in [Vector3(0, 0.06, 0), Vector3(0.15, 0, 0), Vector3(0, 0, 0.06), Vector3(0, 0, -0.06)]:
				check(_town_blade_fault(_town_shift(v, blade, by), w[1]) != "", "%s with its blade %s off the guard is caught (light %s)" % [w[0], by, light])
			var thin := v.duplicate()
			for i in v.size():
				if v[i].y > 0.03 and v[i].y < 0.12:
					thin[i].x = -v[i].y * 0.10 + (v[i].x + v[i].y * 0.10) * 0.1
			check(_town_blade_fault(thin, w[1]) != "", "%s with a point for a base is caught (light %s)" % [w[0], light])
	Town.light = false


## What's wrong with the dirt under a built room's floor, "" when it is there, wide enough, and under every dip.
func _town_dirt_fault(rv: Node3D, low: float) -> String:
	var earth := rv.get_node_or_null("Earth") as MeshInstance3D
	if earth == null or earth.mesh == null or not earth.visible:
		return "no dirt under the floor"
	if earth.position.y >= low:
		return "the floor dips to %.3f, the dirt is at %.3f" % [low, earth.position.y]
	if earth.position.y < low - 0.12:
		return "the dirt is at %.3f, a hole under %.3f" % [earth.position.y, low]
	var under := earth.transform * earth.mesh.get_aabb()
	for y in Rules.room_size().y:
		for x in Rules.room_size().x:
			var c := Rules.cell_center(x, y)
			if Rules.tile(x, y) != "#" and not Rect2(under.position.x, under.position.z, under.size.x, under.size.z).encloses(Rect2(c.x, c.z, 0, 0).grow(Rules.CELL * 0.5 - 0.01)):
				return "no dirt under tile %d,%d" % [x, y]
	return ""


## Same note: flat brown patches on the floor were the dirt under the flagstones, poking up through the dips.
func test_town_the_dirt_stays_under_the_flagstones() -> void:
	var st: Node = root.get_node("Settings")
	var was: bool = bool(st.values.get("low_graphics", false))
	for light in [false, true]:
		st.values["low_graphics"] = light
		var rv: Node3D = RoomView.new()
		root.add_child(rv)
		check(Town.light == light, "the room took the set it was told to")
		var low := 9.0
		for f in ["floor0", "floor1"]:
			for v in _town_faces(f):
				low = minf(low, v.y * Town.SCALE)
		check(_town_dirt_fault(rv, low) == "", "%s (light %s)" % [_town_dirt_fault(rv, low), light])
		var earth := rv.get_node("Earth") as MeshInstance3D          # and it must say no: too high, too far down, too small, gone
		var at := earth.position
		for y in [low + 0.005, low - 0.5]:
			earth.position.y = y
			check(_town_dirt_fault(rv, low) != "", "dirt at %.3f is caught" % y)
		earth.position = at
		var ground := earth.mesh
		earth.mesh = PlaneMesh.new()
		check(_town_dirt_fault(rv, low) != "", "a scrap of dirt in the middle is caught")
		earth.mesh = ground
		earth.free()
		check(_town_dirt_fault(rv, low) != "", "no dirt is caught")
		rv.free()
	st.values["low_graphics"] = was
	Town.light = false


## A mesh's loose parts: the box round each, and which part every triangle belongs to.
func _town_parts(v: PackedVector3Array) -> Dictionary:
	var ids := {}
	var up: Array[int] = []
	var at: Array[int] = []
	var top := func(i: int) -> int:
		while up[i] != i:
			i = up[i]
		return i
	for p in v:
		var k := Vector3i((p * 5000.0).round())
		if not ids.has(k):
			ids[k] = up.size()
			up.append(up.size())
		at.append(ids[k])
	for t in range(0, at.size(), 3):
		up[top.call(at[t + 1])] = top.call(at[t])
		up[top.call(at[t + 2])] = top.call(at[t])
	var boxes := {}
	var of: Array[int] = []
	for t in range(0, v.size(), 3):
		var r: int = top.call(at[t])
		of.append(r)
		for e in 3:
			boxes[r] = (boxes[r] as AABB).expand(v[t + e]) if boxes.has(r) else AABB(v[t + e], Vector3.ZERO)
	return {"boxes": boxes, "of": of}


## What's wrong with the bottle alcove: eleven bottles as wide as bottles, and stone behind every one of them.
func _town_alcove_fault(v: PackedVector3Array) -> String:
	var parts := _town_parts(v)
	var bottles: Array = []
	var stone := -1
	for r in parts.boxes:
		var s: Vector3 = (parts.boxes[r] as AABB).size
		if s.y > 0.2 and s.y < 0.4 and minf(s.x, s.z) > 0.05 and maxf(s.x, s.z) < 0.15:
			bottles.append(r)
		if stone < 0 or s.x * s.y > (parts.boxes[stone] as AABB).size.x * (parts.boxes[stone] as AABB).size.y:
			stone = r
	if bottles.size() != 11:
		return "%d bottles, not 11" % bottles.size()
	var wall: PackedVector3Array = []
	for t in parts.of.size():
		if parts.of[t] == stone:
			wall.append_array([v[t * 3], v[t * 3 + 1], v[t * 3 + 2]])
	var solid := TriangleMesh.new()
	solid.create_from_faces(wall)
	var deep := 0
	for i in 29:
		for j in 45:                                                  # a hand past the alcove on every side, up over the top of its arch
			var x := lerpf(-0.60, 0.80, i / 28.0)
			var y := lerpf(0.85, 2.65, j / 44.0)
			var hit := solid.intersect_segment(Vector3(x, y, 2.0), Vector3(x, y, -2.0))
			if hit.is_empty():
				return "a hole in the alcove at %.2f, %.2f" % [x, y]
			if y > 2.1 and (hit.position as Vector3).z < -0.2:
				deep += 1
	return "" if deep > 40 else "the arch over the bottles is filled in"


## Duff's phone, Dec 22 2026: in the light set the alcove had no back and its bottles were splinters.
func test_town_the_built_room_has_its_alcoves() -> void:
	var st: Node = root.get_node("Settings")
	var was: bool = bool(st.values.get("low_graphics", false))
	for light in [false, true]:
		st.values["low_graphics"] = light
		var rv: Node3D = RoomView.new()
		root.add_child(rv)
		var want := "res://assets/models/%s/rnddnd_town_wall2_v1.res" % ("town_lo" if light else "town")
		var walls := rv.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.mesh != null and m.mesh.resource_path.contains("_wall2_"))
		check(walls.size() == RoomView.NICHES.size(), "%d alcoves stand in the room, want %d (light %s)" % [walls.size(), RoomView.NICHES.size(), light])
		for key: Vector3i in RoomView.NICHES:
			var tile := Rules.cell_center(key.x, key.y)
			var out := Rules.DIRS[key.z]
			var at := tile + Vector3(out.x, 0, out.y) * (Rules.CELL * 0.5)
			var here := walls.filter(func(m): return Vector2(m.global_position.x - at.x, m.global_position.z - at.z).length() < 0.05)
			if here.size() != 1:
				check(false, "%d alcoves at %s (light %s)" % [here.size(), key, light])
				continue
			var m: MeshInstance3D = here[0]
			check(m.mesh.resource_path == want and m.is_visible_in_tree() and (m.material_override != null or m.get_active_material(0) != null), "the right wall, painted, at %s: %s" % [key, m.mesh.resource_path])
			check((tile - m.global_position).normalized().dot(m.global_basis.z.normalized()) > 0.99 and absf(m.global_basis.get_scale().y - Town.SCALE) < 0.01, "it faces the room, full size, at %s" % key)
			check(_town_alcove_fault(m.mesh.get_faces()) == "", "%s at %s (light %s)" % [_town_alcove_fault(m.mesh.get_faces()), key, light])
		rv.free()
	st.values["low_graphics"] = was
	Town.light = false


func test_town_the_alcove_has_a_back_and_eleven_bottles() -> void:
	for light in [false, true]:
		Town.light = light
		var v := _town_faces("wall2")
		check(_town_alcove_fault(v) == "", "%s (light %s)" % [_town_alcove_fault(v), light])
		var open_back: PackedVector3Array = []                       # and it must say no: the back gone, a bottle squashed flat, a bottle gone
		for t in range(0, v.size(), 3):
			if maxf(v[t].z, maxf(v[t + 1].z, v[t + 2].z)) > -0.20:
				open_back.append_array([v[t], v[t + 1], v[t + 2]])
		check(_town_alcove_fault(open_back).contains("hole"), "an alcove with no back is caught: %s (light %s)" % [_town_alcove_fault(open_back), light])
		var open_arch: PackedVector3Array = []                       # only the top of the arch open
		var filled := v.duplicate()
		for t in range(0, v.size(), 3):
			if maxf(v[t].z, maxf(v[t + 1].z, v[t + 2].z)) > -0.20 or minf(v[t].y, minf(v[t + 1].y, v[t + 2].y)) < 2.05:
				open_arch.append_array([v[t], v[t + 1], v[t + 2]])
			for e in 3:
				if v[t + e].y > 2.05:
					filled[t + e].z = maxf(v[t + e].z, -0.05)
		check(_town_alcove_fault(open_arch).contains("hole"), "an open arch is caught: %s (light %s)" % [_town_alcove_fault(open_arch), light])
		check(_town_alcove_fault(filled).contains("filled"), "a filled arch is caught: %s (light %s)" % [_town_alcove_fault(filled), light])
		var parts := _town_parts(v)
		var one := -1
		for r in parts.boxes:
			var b: AABB = parts.boxes[r]
			if one < 0 and b.size.y > 0.2 and b.size.y < 0.4 and b.size.x < 0.15:
				one = r
		var flat := v.duplicate()
		var gone: PackedVector3Array = []
		for t in parts.of.size():
			for e in 3:
				if parts.of[t] == one:
					flat[t * 3 + e].x = (parts.boxes[one] as AABB).get_center().x + (v[t * 3 + e].x - (parts.boxes[one] as AABB).get_center().x) * 0.2
				else:
					gone.append(v[t * 3 + e])
		check(_town_alcove_fault(flat).contains("10 bottles") and _town_alcove_fault(gone).contains("10 bottles"), "a splinter for a bottle, or none, is caught (light %s)" % light)
	Town.light = false


func _no_frames() -> Array[float]:
	return []


## His phone holds 120 frames a second and was still being shown the simple art: one slow frame at start-up decided it.
func test_quality_one_hitch_does_not_make_a_fast_phone_slow() -> void:
	var Q = preload("res://scripts/quality.gd")
	var ms: Array[float] = [8.3, 8.4, 160.0, 8.3, 8.2, 8.3, 40.0, 8.4]
	check(is_equal_approx(Q.middle(ms), 8.4) or Q.middle(ms) < 8.5, "the middle frame, not the mean (%.1f)" % Q.middle(ms))
	check(Q.judge(Q.middle(ms), 120.0, 8) == 2, "a 120 Hz phone at 120 is HIGH")
	check(Q.judge(11.1, 90.0, 8) == 2, "a 90 Hz phone at 90 is HIGH")
	check(Q.judge(11.3, 90.0, 8) == 2 and Q.judge(11.6, 90.0, 8) == 1, "a 90 Hz screen's beat is 11.1 ms: 2 percent over still keeps it, 11.6 doesn't")
	check(Q.judge(12.7, 90.0, 8) == 1, "a 90 Hz phone that misses its beat is not")
	check(Q.judge(16.7, 60.0, 8) == 1, "a 60 Hz phone at 60 is MEDIUM: the screen hides how much is left")
	check(Q.judge(30.0, 60.0, 8) == 0 and Q.judge(8.3, 120.0, 4) == 1, "a slow phone is LOW, four cores stop at MEDIUM")
	var st: Node = preload("res://scripts/settings.gd").new()
	check(Q.untested(st), "a new phone takes the test")
	st.values["tier"] = 0
	check(Q.untested(st), "a phone the old test put on LOW takes it once more")
	st.values["tier_test"] = Q.TEST
	check(not Q.untested(st), "LOW after the new test stays LOW")
	st.values["tier"] = 1
	st.values["tier_test"] = 0
	check(not Q.untested(st), "MEDIUM and HIGH are left alone")
	st.values["tier"] = 0
	st.values["tier_by_hand"] = true
	check(not Q.untested(st), "LOW picked by the player is never tested away")
	st.free()
	# Start-up ate the whole budget: nothing to judge, so LOW for now, and only so many launches try again.
	st = preload("res://scripts/settings.gd").new()
	var one: Array[float] = [30.0]
	for none: Array[float] in [_no_frames(), one]:
		st.values["tier"] = -1
		st.values["tier_test"] = 0
		st.values["tier_tries"] = 0
		for i in Q.TRIES:
			check(Q.untested(st), "launch %d still tries" % (i + 1))
			st.values["tier"] = Q.settle(st, none, 120.0, 8)
			check(int(st.values["tier"]) == 0, "LOW while nothing is known")
		check(not Q.untested(st), "after %d launches LOW is final" % Q.TRIES)
	st.values["tier"] = 0
	st.values["tier_test"] = 0
	st.values["tier_tries"] = 1
	check(Q.settle(st, ms, 120.0, 8) == 2 and int(st.values["tier_test"]) == Q.TEST, "a later launch with frames to judge lifts it, once")
	st.values["tier"] = 2
	check(Q.settle(st, _no_frames(), 60.0, 8) == 2, "and a test that can't judge never lowers a phone")
	st.free()


## The pick screen (Duff's pick: five heroes): each stands their own way, on the floor, holding what they carry.
func test_town_every_hero_stands_their_own_way() -> void:
	for light in [false, true]:
		Town.light = light
		var stands := {}
		for h in Rules.HEROES:
			var b := Town.body(h.cls)
			if not (b.find_child("AnimationPlayer", true, false) as AnimationPlayer).has_animation("Pose"):
				check(false, "%s has no pose (light %s)" % [h.cls, light])
				b.free()
				continue
			var now := _town_posed(b, "Pose", 0.0)
			var later := _town_posed(b, "Pose", 1.8)
			for f in ["foot_r", "foot_l"]:
				check(absf(now[f].origin.y - 0.082) < 0.015, "%s's %s is on the floor (%.3f)" % [h.cls, f, now[f].origin.y])
				check(now[f].origin.distance_to(later[f].origin) < 0.004, "%s's %s stays put" % [h.cls, f])
			check(now.Head.origin.distance_to(later.Head.origin) > 0.0005, "%s breathes" % h.cls)
			var prop := Town.pose_prop(h.cls)
			if not prop.is_empty():
				check(Town.has(str(prop[0])), "%s's %s exists" % [h.cls, prop[0]])
				var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
				for s in ["r", "l"]:
					if h.cls == "mage" and s == "l":
						continue                                     # her other hand is open
					# Through the whole breath, and on the piece itself: its axis goes on for ever, the wood doesn't.
					var box := (load(Town.file(str(prop[0]), "res")) as Mesh).get_aabb()
					var long: float = (b.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation("Pose").length
					var held: Grip.Held = null if h.cls == "bard" else (Grip.pommel(prop[0]) if h.cls == "knight" and s == "l" else Grip.shaft(prop[0]))
					for k in 9:
						var hand: Transform3D = _town_posed(b, "Pose", long * k / 8.0)["hand_" + s]
						var palm := hand * (sk.get_bone_global_rest(sk.find_bone("hand_" + s)).basis.inverse() * Vector3(-0.078 if s == "r" else 0.078, -0.030, 0))
						var off := 9.0
						for q in [palm, hand.origin]:                # held in the palm, or hung over at the wrist
							var at: Vector3 = (prop[1] as Transform3D).affine_inverse() * q
							at.y -= clampf(at.y, box.position.y, box.end.y)      # 0 along the piece, else how far past its end
							off = minf(off, at.length())
						if held != null:                               # a shaft or a knob: from its own middle, and the palm alone
							var there: Vector3 = (prop[1] as Transform3D).affine_inverse() * palm
							off = there.distance_to(held.middle(there * Grip.MM) / Grip.MM) * (prop[1] as Transform3D).basis.get_scale().x
						check(off < (0.075 if h.cls == "bard" else 0.025), "%s's %s hand is on the %s at %.1f s (%.3f off)" % [h.cls, s, prop[0], long * k / 8.0, off])
			stands[h.cls] = [now.hand_r.origin, now.hand_l.origin, now.Head.origin, now.pelvis.origin, now.foot_r.origin, now.foot_l.origin]
			b.free()
		var names := stands.keys()
		for i in names.size():
			for j in range(i + 1, names.size()):
				var far := 0.0
				for k in 6:
					far += (stands[names[i]][k] as Vector3).distance_to(stands[names[j]][k])
				check(far > 0.45, "%s and %s stand differently (%.2f)" % [names[i], names[j], far])
	Town.light = false


func test_town_pose_puts_the_carried_thing_where_the_pose_wants_it() -> void:
	for h in Rules.HEROES:
		var b := Town.pose(h.cls)
		var own := not Town.pose_prop(h.cls).is_empty()
		check((b.find_child("PoseProp", true, false) != null) == own, "%s's own prop" % h.cls)
		var shown := 0
		for at in ["At_hand_r", "At_spine_03"]:
			for c in b.find_child(at, true, false).get_children():
				shown += 1 if c.visible else 0
		check(shown == (0 if own else 1), "%s doesn't carry it twice (%d)" % [h.cls, shown])
		b.free()


## The lobby's hero buttons show who you are picking.
func test_town_every_hero_has_a_picture_for_the_pick_screen() -> void:
	var seen := {}
	for one in Rules.HEROES.size() * 3:
		var h: Dictionary = Rules.HEROES[one / 3]
		var f: String = Town.portrait(h.cls, one % 3 + 1)
		check(ResourceLoader.exists(f), "no picture of the " + str(h.cls))
		if ResourceLoader.exists(f):
			var t: Texture2D = load(f)
			check(t.get_size() == Vector2(264, 300), "%s's picture is %s" % [h.cls, t.get_size()])
			check(not seen.has(t.get_image().get_data().hex_encode().md5_text()), "%s has their own picture" % h.cls)
			seen[t.get_image().get_data().hex_encode().md5_text()] = true


## Codex on b635acf: the things in your hands stayed on the room's render layer, so they missed their own soft light
## and the lamp beside them whited them out. Looks at the real meshes, every hero, every item, both sets.
func test_town_what_you_hold_draws_on_the_hands_layer() -> void:
	var st: Node = root.get_node("Settings")
	var was: bool = bool(st.values.get("low_graphics", false))
	for light in [false, true]:
		st.values["low_graphics"] = light                        # the room picks its set from Settings as it is built
		var rv: Node3D = RoomView.new()
		root.add_child(rv)
		check(Town.light == light, "LOW graphics picks the light set, everything else the full one (%s)" % light)
		rv.mode = "fp"
		rv.watch = "me"
		for cls in RoomView.WEAPON:
			for item in RoomView.LEFT:
				rv.view = {"actors": {"me": {"kind": "pc", "cls": cls, "x": 2, "y": 5, "f": 2, "alive": true, "hand": item}}}
				rv._build_hands(cls, item)
				var held := 0
				var blooms := 0
				for n in rv._vm.find_children("*", "MeshInstance3D", true, false):
					var mi := n as MeshInstance3D
					var bloom := Town.is_glow(mi)
					held += 0 if bloom else 1
					blooms += 1 if bloom else 0
					if not bloom:
						check(mi.mesh.resource_path.begins_with("res://assets/models/town_lo/" if light else "res://assets/models/town/"), "%s comes from the right set (light %s)" % [mi.mesh.resource_path, light])
					check(mi.layers == (1 if bloom else RoomView.HANDS_LAYER), "%s with %s: %s draws on layer %d (light %s)" % [cls, item, "the lamp's bloom" if bloom else mi.mesh.resource_path.get_file(), mi.layers, light])
				check(held >= 2, "%s holds something in both hands (%s)" % [cls, item])
				check(blooms == (1 if item == "torch" else 0), "only the lamp has a bloom (%s)" % item)
				var fills: Array = rv._vm.find_children("*", "OmniLight3D", true, false)
				check(fills.size() == 1 and (fills[0] as OmniLight3D).light_cull_mask == RoomView.HANDS_LAYER, "one soft light, for the hands only")
		check(rv._hand_light.light_cull_mask == 1, "your own lamp lights the room, and not the hand beside it (mask %d)" % rv._hand_light.light_cull_mask)
		rv.free()
	st.values["low_graphics"] = was
	Town.light = false


func test_town_no_kaykit_left_in_the_room() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/rnd_room_view.gd")
	check(not src.contains("kaykit/") and not src.contains("\"dungeon_") and not src.contains("monster_skeleton"), "the room, its heroes and its monsters are all ours")
	for h in Rules.HEROES:
		check(RoomView.BODY.has(h.cls) and RoomView.WEAPON.has(h.cls), "%s has a body and a weapon" % h.cls)



## Vig, Dec 22 2026: "awkward weapon grips", then on de8b10f: fingers 10 to 17 mm inside the axe and the sword, and a left hand that
## hung beside the pommel. So the hand's own skin is measured, bent as the game bends it, against the piece's own surface.
const Grip = preload("res://tools/town/grip.gd")
const SINKS := 3.0                                     # mm a finger may press in
const NEAR := 2.5                                      # mm it may stay off


## What's wrong with a hand on a piece. A shaft wants the palm and all five round it; a knob wants the palm on top, the thumb and the
## two middle fingers against it. at: the piece in the body's space; g: the bones.
func _town_hold_fault(b: Node3D, skin: Array, held: Grip.Held, at: Transform3D, g: Array[Transform3D]) -> String:
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var now := Grip.bent(skin, sk, g, at.affine_inverse())
	var mm := at.basis.get_scale().x                                  # a piece drawn bigger: its millimetres are bigger too
	var r := Grip.read(skin, now, held)
	var knob := held.knob != Vector3.INF
	for f: String in Grip.FINGERS + ["hand"]:
		if r[f] * mm < -SINKS:
			return "%s is %.1f mm inside it" % [f, -r[f] * mm]
		if r[f] * mm > NEAR and not (knob and f in ["index", "pinky"]):
			return "%s is %.1f mm off it" % [f, r[f] * mm]
	var folded := Grip.thumb_in_palm(b, "r" if str(skin[0][3]).ends_with("_r") else "l", g)
	if folded > 0:
		return "the thumb is folded into the palm (%d points)" % folded
	if r.round < (90 if knob else 150):
		return "the hand is only %d degrees round it" % r.round
	return ""


func test_town_every_hand_closes_on_what_it_holds() -> void:
	for light in [false, true]:
		Town.light = light
		var shafts := {}
		for one in _town_dressed():
			var cls: String = one[0]
			var name: String = one[1]
			var piece := str(Town.HOLDS.get(Town.person(name), ""))
			if piece == "":
				continue
			var b := Town.body(name)
			var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
			var right := Grip.skin_of(b, "r")
			var held := Grip.shaft(piece)
			shafts[piece] = held
			var on: Transform3D = (b.find_child("At_hand_r", true, false).get_child(0) as MeshInstance3D).transform
			var ap: AnimationPlayer = b.find_child("AnimationPlayer", true, false)
			for what in ["idle", "walk", "hit", "hurt"]:                # in play, every move
				var clip := str(RoomView.CLIPS[cls][what])
				for k in 2:
					var g := Grip.bones(b, clip, ap.get_animation(clip).length * (0.1 + 0.4 * k))
					var bad := _town_hold_fault(b, right, held, g[sk.find_bone("hand_r")] * on, g)
					check(bad == "", "%s, %s, %s: %s (light %s)" % [name, piece, what, bad, light])
			var g0 := Grip.bones(b, str(RoomView.CLIPS[cls].idle), 0.0)
			var hand: Transform3D = g0[sk.find_bone("hand_r")]
			var rest := sk.get_bone_global_rest(sk.find_bone("hand_r"))
			var old := rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), rest.origin + Vector3(-0.066, -0.021, 0.0))
			if name != "footman":                                      # his palm is bare bone: the old offset only grazed it
				check(_town_hold_fault(b, right, held, hand * old, g0) != "", "%s: the old offset, piece in the palm, is caught (light %s)" % [name, light])
			var through: Array[Transform3D] = g0.duplicate()           # the thumb swung across, through its own palm
			var root := sk.find_bone("thumb_01_r")
			var across := rest.basis.inverse() * Basis(Vector3.UP, deg_to_rad(-60.0)) * rest.basis
			for q in 3:
				var i := sk.find_bone("thumb_0%d_r" % (q + 1))
				through[i] = (hand * Transform3D(across, Vector3.ZERO) * sk.get_bone_rest(root)) if q == 0 else through[sk.find_bone("thumb_0%d_r" % q)] * sk.get_bone_rest(i)
			check(Grip.thumb_in_palm(b, "r", through) > 0, "%s: a thumb through the palm is caught (light %s)" % [name, light])
			for by in [Vector3(0, 0.010, 0), Vector3(0, -0.010, 0), Vector3(0.012, 0, 0), Vector3(-0.012, 0, 0)]:
				var moved := rest.affine_inverse() * Transform3D(Basis(), by) * rest * on
				check(_town_hold_fault(b, right, held, hand * moved, g0) != "", "%s with the piece moved %s in the hand is caught (light %s)" % [name, by, light])
			b.free()
		for one in Rules.HEROES.size() * 3:                            # and on the pick screen, through a whole breath, in every outfit
			var h: Dictionary = Rules.HEROES[one / 3]
			var prop := Town.pose_prop(h.cls)
			if h.cls == "bard":
				continue                                             # a lute isn't gripped
			var b := Town.pose(Town.dressed(h.cls, one % 3 + 1))
			var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
			var long: float = (b.find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation("Pose").length
			for side in {"knight": ["r", "l"], "barbarian": ["r", "l"]}.get(h.cls, ["r"]):
				var skin := Grip.skin_of(b, side)
				var held: Grip.Held = Grip.pommel(prop[0]) if h.cls == "knight" and side == "l" else shafts[str(Town.HOLDS[h.cls])]
				for k in 5:
					var g := Grip.bones(b, "Pose", long * k / 5.0)
					var at: Transform3D = prop[1] if not prop.is_empty() else g[sk.find_bone("hand_r")] * (b.find_child("At_hand_r", true, false).get_child(0) as MeshInstance3D).transform
					var bad := _town_hold_fault(b, skin, held, at, g)
					check(bad == "", "%s's %s hand at %.1f s of the pose: %s (light %s)" % [h.cls, side, long * k / 5.0, bad, light])
					if k == 2 and not prop.is_empty():                 # it must say no: the piece a finger's width off, either way
						for by in [Vector3(0, 0.012, 0), Vector3(0, -0.012, 0)] if held.knob != Vector3.INF else [Vector3(0, 0, 0.012), Vector3(0, 0, -0.012)]:
							check(_town_hold_fault(b, skin, held, at.translated(by), g) != "", "%s's %s hand with the piece %s away is caught (light %s)" % [h.cls, side, by, light])
						var flat: Array[Transform3D] = g.duplicate()       # and an open hand, laid along it
						for f in Grip.FINGERS:
							var up := sk.find_bone("hand_" + side)
							for q in 3:
								var i := sk.find_bone("%s_0%d_%s" % [f, q + 1, side])
								flat[i] = flat[up] * sk.get_bone_rest(i)
								up = i
						check(_town_hold_fault(b, skin, held, at, flat) != "", "%s's %s hand left open is caught (light %s)" % [h.cls, side, light])
			b.free()
	Town.light = false


## Codex on 12d1e0d: a taken hero's name was 3.4:1, high contrast didn't show which hero was yours, and big text ran out of
## the button. Every text size, both contrasts, three phone widths, with the longest name the table allows.
func test_hero_tiles_say_who_has_whom() -> void:
	var HeroTile = preload("res://scripts/hero_tile.gd")
	var st: Node = root.get_node("Settings")
	var was: Dictionary = st.values.duplicate()
	var long := "Bartholomew-Jo"
	check(long.length() == 14, "14 letters is what the table keeps")
	for hc in [false, true]:
		for ts in st.TEXT_SCALES.size():
			for w in [104.0, 146.0, 200.0]:
				st.values["high_contrast"] = hc
				st.values["text_size"] = ts
				var row := HFlowContainer.new()
				row.theme = UI.theme()
				row.size = Vector2(w * 5.0 + 60.0, 900.0)
				root.add_child(row)
				for h in Rules.HEROES:
					var b: Button = HeroTile.make(h, {"mage": long, "rogue": "WWWWWWWWWWWWWW", "knight": "You", "barbarian": "Free"}.get(h.cls, "") if hc or ts != 1 else {"mage": long, "rogue": "WWWWWWWWWWWWWW"}.get(h.cls, ""), h.cls == "bard", func(): pass)
					b.custom_minimum_size.x = w
					HeroTile.fit(b, w)
					row.add_child(b)
				await process_frame
				await process_frame
				for b: Button in row.get_children():
					for f in HeroTile.faults(b):
						check(false, "%s (text size %d, high contrast %s, %d wide)" % [f, ts, hc, w])
					if str(b.get_meta("holder")) == long and w >= 146.0:
						check((b.get_node("Col/Holder") as Label).get_line_count() == 1, "a 14-letter name isn't split on a phone's tile (text size %d, %d wide)" % [ts, w])
				check(row.get_child_count() == 5 and row.get_children().filter(func(b): return b.get_node("Col/Who").text == "You").size() == 1, "five heroes, one of them yours")
				if row.get_node("Hero_knight").disabled:              # two players who named themselves You and Free
					check(row.get_node("Hero_knight/Col/Who").text == "Taken" and row.get_node("Hero_knight/Col/Holder").text == "You"
						and row.get_node("Hero_barbarian/Col/Who").text == "Taken" and row.get_node("Hero_barbarian/Col/Holder").text == "Free", "a player's name never passes for the tile's own word")
				row.free()
	# Codex on 3ebf0a9: the check itself must say no. A guest called FREE (or YOU) whose tile was drawn as a free tile (or as yours).
	var h: Dictionary = Rules.HEROES[0]
	var none := func(): pass
	var cases := [["a guest called Free, drawn right", HeroTile.make(h, "Free", false, none), true, false, "Free", true],
		["a guest called Free, drawn as a free tile", HeroTile.make(h, "", false, none), true, false, "Free", false],
		["a guest called You, drawn as your own", HeroTile.make(h, "", true, none), true, false, "You", false],
		["yours, drawn right", HeroTile.make(h, "", true, none), true, true, "Duff", true],
		["yours, drawn as somebody called You", HeroTile.make(h, "You", false, none), true, true, "Duff", false],
		["free, drawn right", HeroTile.make(h, "", false, none), false, false, "", true],
		["free, drawn as held by somebody called Free", HeroTile.make(h, "Free", false, none), false, false, "", false],
		["the wrong name", HeroTile.make(h, "Cy", false, none), true, false, "Cyd", false]]
	for c in cases:
		var said: PackedStringArray = HeroTile.disagrees(c[1], c[2], c[3], c[4])
		check(said.is_empty() == c[5], "%s: %s" % [c[0], ", ".join(said) if not said.is_empty() else "nothing said"])
		c[1].free()
	var open_tile: Button = HeroTile.make(h, "Free", false, none)
	open_tile.disabled = false
	check(not HeroTile.disagrees(open_tile, true, false, "Free").is_empty(), "a taken tile that can still be pressed")
	open_tile.free()
	st.values = was


## Codex on 930bfc9 and 150685e: the lockpick's thin stem floated inside every fist. The part of a piece that runs through the grip must
## cut into the hand's own skin there. A thick part somewhere else doesn't count. Fist and piece ride on one node, so what touches at
## rest touches in a swing.
func _town_touches(held: PackedVector3Array, fist: PackedVector3Array) -> bool:
	var loose := _town_loose(held)
	var grip := _town_handle(loose)
	return grip >= 0 and _town_cut(loose[grip], fist, 0.05)


func test_town_every_fist_touches_what_it_holds() -> void:
	for light in [false, true]:
		Town.light = light
		for one in RoomView.FIST.size() * 3:
			var cls: String = RoomView.FIST.keys()[one / 3]
			var fist: Mesh = load(Town.file(Town.dressed(RoomView.FIST[cls], one % 3 + 1), "res"))
			for what in [RoomView.WEAPON[cls]] + RoomView.LEFT.values():
				check(_town_touches(_town_faces(what), fist.get_faces()), "%s touches the %s's hand (light %s)" % [what, cls, light])
			var stem := CylinderMesh.new()                       # the old key's stem: it must not pass
			stem.top_radius = 0.006
			stem.bottom_radius = 0.006
			stem.height = 0.16
			check(not _town_touches(stem.get_faces(), fist.get_faces()), "a 12 mm stem rattles in the %s's fist, and the test says so" % cls)
			var key := _town_faces("prop_key")                      # the real key, its handle moved out of the hand, the rest left in it
			for by in [Vector3(0, 0, 0.12), Vector3(0.14, 0, 0)]:
				check(not _town_touches(_town_shift(key, _town_handle(_town_loose(key)), by), fist.get_faces()), "a key whose handle is %s off isn't held by the %s" % [by, cls])
	Town.light = false
	var st: Node = root.get_node("Settings")
	var was: bool = bool(st.values.get("low_graphics", false))
	for light in [false, true]:                                      # and in the room: the right fist and piece, each hand, one node
		st.values["low_graphics"] = light
		var dir := "res://assets/models/town_lo/" if light else "res://assets/models/town/"
		var rv: Node3D = RoomView.new()
		root.add_child(rv)
		for cls in RoomView.FIST:
			for item in RoomView.LEFT:
				rv._build_hands(cls, item)
				for side in [[rv._vm_right, RoomView.WEAPON[cls]], [rv._vm_left, RoomView.LEFT[item]]]:
					var held := (side[0] as Node).get_child(0) as MeshInstance3D
					var fist := (side[0] as Node).get_child(1) as MeshInstance3D
					check(held.mesh.resource_path == dir + "rnddnd_town_%s_v1.res" % side[1] and fist.mesh.resource_path == dir + "rnddnd_town_%s_v1.res" % RoomView.FIST[cls]
						and held.transform == fist.transform, "%s with %s: %s in %s (light %s)" % [cls, item, held.mesh.resource_path.get_file(), fist.mesh.resource_path.get_file(), light])
		rv.free()
	st.values["low_graphics"] = was


## Heroes grow: what you've earned is what everyone sees, on the body, on your own hands, in the lobby and on the night's card.
## Dec 24 2026: fifteen painted bodies made the app 160 MB bigger, so a build carries its paint squeezed (scripts/small_paint.gd).
## Not a pixel may change, nor what glows, and a broken file is no picture.
func test_town_paint_is_small_and_unchanged() -> void:
	const Small = preload("res://scripts/small_paint.gd")
	for one: String in ["body_mage3_col", "body_mage3_nrm", "fist_knight1_col", "wall0_col"]:
		var path := "res://assets/models/town/rnddnd_town_%s_v1.webp" % one
		var was := (load(path) as Texture2D).get_image()
		var b := Small.pack(was)
		var now := Small.unpack(b)
		check(now != null, "%s opens again" % one)
		if now == null:
			continue
		check(now.get_data() == was.get_data() and now.get_size() == was.get_size() and now.get_format() == was.get_format() and now.has_mipmaps() and was.has_mipmaps(), "%s comes back the same" % one)
		check(b.size() < was.get_data_size() * 0.85, "%s is smaller: %d of %d" % [one, b.size(), was.get_data_size()])
		check(ImageTexture.create_from_image(now).has_alpha() == (load(path) as Texture2D).has_alpha(), "%s glows as much as it did (Town.paint)" % one)
		check(Small.open(path) == load(path), "nothing squeezed here: the ordinary file")
	var src0 := (load("res://assets/models/town/rnddnd_town_fist_mage_col_v1.webp") as Texture2D).get_image()
	var good := Small.pack(src0)
	check(Small.bytes_for(src0.get_width(), src0.get_height(), src0.get_format()) == src0.get_data_size(), "it knows how big a picture is before opening it")
	for no in [["three bytes", func(b: PackedByteArray): return b.slice(0, 3)], ["only a header", func(b: PackedByteArray): return b.slice(0, 16)],
			["cut off", func(b: PackedByteArray): return b.slice(0, b.size() / 2)], ["a width of nothing", func(b: PackedByteArray): b.encode_u32(0, 0); return b],
			["too wide", func(b: PackedByteArray): b.encode_u32(0, 65536); return b], ["an odd width", func(b: PackedByteArray): b.encode_u32(0, 1000); return b],
			["another size", func(b: PackedByteArray): b.encode_u32(4, 512); return b], ["a format we don't ship", func(b: PackedByteArray): b.encode_u32(8, 9999); return b],
			["a length that would eat the phone", func(b: PackedByteArray): b.encode_u32(12, 0x7fffffff); return b], ["no squeezed data", func(b: PackedByteArray): b[16] = 0; return b]]:
		var hurt: PackedByteArray = (no[1] as Callable).call(good.duplicate())
		check(Small.unpack(hurt) == null, "%s is no picture" % no[0])
	var f := FileAccess.open("user://t.webp" + Small.EXT, FileAccess.WRITE)
	var src := (load("res://assets/models/town/rnddnd_town_fist_mage_col_v1.webp") as Texture2D).get_image()
	f.store_buffer(Small.pack(src))
	f.close()
	var opened := Small.open("user://t.webp")
	check(opened != null and opened.get_image() != null and opened.get_image().get_data() == src.get_data(), "and a squeezed one opens by its ordinary name")
	DirAccess.remove_absolute("user://t.webp" + Small.EXT)
	check(str(ProjectSettings.get_setting("editor_plugins/enabled", [])).contains("small_paint"), "the squeezer is on for exports")
	# Vig on 1a56878: a missing or damaged file must not stop the game. The piece turns plain grey and the game goes on.
	var hurt := FileAccess.open("user://t.webp" + Small.EXT, FileAccess.WRITE)
	hurt.store_buffer(good.slice(0, 900))
	hurt.close()
	check(Small.open("user://t.webp") == null and Small.open("user://nowhere.webp") == null, "damaged and missing both say so")
	hurt = FileAccess.open("user://t.webp" + Small.EXT, FileAccess.WRITE)
	hurt.store_buffer(good)
	hurt.seek(Small.TOO_BIG)
	hurt.store_8(0)
	hurt.close()
	check(Small._read("user://t.webp" + Small.EXT).is_empty() and Small.open("user://t.webp") == null, "a file bigger than any of ours isn't even read")
	check(Small.bytes_for(Small.MOST, Small.MOST, Image.FORMAT_ETC2_RGBA8) + 16 <= Small.TOO_BIG, "and the biggest real one fits")
	DirAccess.remove_absolute("user://t.webp" + Small.EXT)
	Town._mats.erase("no_such_piece|town")
	var m := Town.paint("no_such_piece")
	check(m != null, "a piece with no paint at all is still made")
	for k in ["col", "orm", "nrm"] if m != null else []:
		check(m.get_shader_parameter("t_" + k) is Texture2D, "a piece with no paint still gets a plain %s" % k)
	Town._mats.erase("no_such_piece|town")
	# and what checks a finished build says no to a picture that opens but isn't the right one
	const Opened = preload("res://tools/town/open_paint.gd")
	for one in [["fist_mage_col", ""], ["fist_mage_nrm", "is not the same picture"]]:
		var c := ConfigFile.new()
		c.load("res://assets/models/town/rnddnd_town_%s_v1.webp.import" % one[0])
		var t := CompressedTexture2D.new()
		t.load(c.get_value("remap", "path.etc2"))
		check(Opened.fault("res://assets/models/town/rnddnd_town_fist_mage_col_v1.webp", Small.pack(t.get_image())) == one[1], "%s as the mage's sleeve: %s" % [one[0], one[1]])
	check(Opened.fault("res://assets/models/town/rnddnd_town_fist_mage_col_v1.webp", good.slice(0, 900)) == "can't be opened", "nor to a damaged one")


## Vig, Dec 24 2026, took the empty marks (tall thin frames) for letters the font didn't have. They are rings now, and the three kinds
## differ in shape, not only in colour: an empty ring, a filled one, tonight's filled and bigger.
func test_grow_empty_marks_do_not_look_like_missing_letters() -> void:
	const Marks = preload("res://scripts/hero_growth.gd").Marks
	for big in [Vector2(150, 22), Vector2(92, 22), Vector2(320, 22), Vector2(430, 18)]:
		var last := 0.0
		for i in Growth.TOP:
			var todo := Marks.cell(i, "todo", big)
			var fresh := Marks.cell(i, "new", big)
			check(is_equal_approx(todo.size.x, todo.size.y) and todo.size.x >= 3.5 and fresh.size.x >= todo.size.x * 1.3, "mark %d is round, and tonight's is bigger: %s %s" % [i, todo, fresh])
			check(fresh.position.x >= last - 0.01 and Rect2(Vector2.ZERO, big).grow(0.01).encloses(fresh), "each in its own place, inside the row: %s in %s" % [fresh, big])
			if i in Growth.RANK_AT:
				check(fresh.position.x - last > fresh.size.x * 0.6, "a wider step where rank %d begins" % (Growth.RANK_AT.find(i) + 2))
			last = fresh.end.x
	var m := Marks.new(3, 5)
	m.shown = 4.0
	check([m.what(2), m.what(3), m.what(4), m.what(5)] == ["old", "new", "todo", "todo"], "old, tonight's as they count up, and the rest")
	m.free()


## The saves for a play tester (tools/play_saves.gd): earned looks, and a fight one tap from a blow.
func test_play_saves_still_open() -> void:
	for one in [["seasoned", 2, "mage"], ["grand", 3, "knight"]]:
		var dir := "res://docs/play_saves/%s/" % one[0]
		var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "profile.json"))
		var all := Growth.clean(profile.heroes, Growth.MOVES.keys())
		for h in Rules.HEROES:
			check(Growth.look(all.get(h.cls, {})) == one[1], "the %s %s has look %d (else run tools/play_saves.gd again)" % [one[0], h.cls, one[1]])
		var net := Net.new()
		root.add_child(net)
		check(net.resume(JSON.parse_string(FileAccess.get_file_as_string(dir + "run.json"))), "%s run opens" % one[0])
		var me: Dictionary = net.table.state.actors.pc_1
		check(str(me.cls) == one[2] and Growth.look_of(me) == one[1] and str(net.table.state.phase) == "fight", "%s: the %s in a fight" % [one[0], one[2]])
		check(str(Bot.next_action(net.client.view, str(me.hand)).get("t", "")) == "attack", "with a skeleton in reach")
		net.stop()
		net.free()


## Dec 24 2026: thinned for browsers, a boot came apart and its sole stood alone on the floor. From the sole to the shin there must be a
## leg at every height, both feet: how wide it is there, in metres, smallest first.
func _town_thinnest_leg(b: Node3D, side: String) -> float:
	var sk: Skeleton3D = b.find_child("Skeleton3D", true, false)
	var mesh := b.find_child("Mesh", true, false) as MeshInstance3D
	var foot := sk.get_bone_global_rest(sk.find_bone("foot_" + side)).origin
	var faces := mesh.mesh.get_faces()
	var least := 9.0
	for k in 8:
		var y := 0.045 + 0.025 * k
		var lo := Vector2.ONE * 9.0
		var hi := -lo
		for t in range(0, faces.size(), 3):
			for e in 3:
				var p := faces[t + e]
				var q := faces[t + (e + 1) % 3]
				if (p.y - y) * (q.y - y) >= 0.0:
					continue
				var c := p.lerp(q, (y - p.y) / (q.y - p.y))
				if Vector2(c.x - foot.x, c.z - foot.z).length() < 0.10:
					lo = lo.min(Vector2(c.x, c.z))
					hi = hi.max(Vector2(c.x, c.z))
		least = minf(least, minf(hi.x - lo.x, hi.y - lo.y))
	return least


func test_town_every_hero_stands_in_whole_boots() -> void:
	for light in [false, true]:
		Town.light = light
		for h in Rules.HEROES:
			for look in [1, 2, 3]:
				var b := Town.body(Town.dressed(h.cls, look))
				for side in ["r", "l"]:
					var wide := _town_thinnest_leg(b, side)
					check(wide > 0.05, "%s's %s boot is %.0f mm wide at its thinnest (light %s)" % [Town.dressed(h.cls, look), side, wide * 1000.0, light])
				b.free()
	Town.light = false


func test_grow_the_outfit_follows_the_look() -> void:
	check(Town.dressed("knight", 1) == "knight1" and Town.dressed("knight", 2) == "knight" and Town.dressed("fist_bard", 3) == "fist_bard3" and Town.dressed("guest", 3) == "guest",
		"worn, today's, grand; the dead have one outfit")
	for odd in [[0, "mage1"], [-4, "mage1"], [9, "mage3"]]:
		check(Town.dressed("mage", odd[0]) == odd[1], "a look of %d is still an outfit: %s" % [odd[0], Town.dressed("mage", odd[0])])
	check(Town.person("fist_rogue3") == "fist_rogue" and Town.person("barbarian1") == "barbarian", "and who it is, whatever they wear")
	var st: Node = root.get_node("Settings")
	var was: bool = bool(st.values.get("low_graphics", false))
	for light in [false, true]:
		st.values["low_graphics"] = light
		var rv: Node3D = RoomView.new()
		root.add_child(rv)
		for h in Rules.HEROES:
			for rec in [[{}, 1, "1"], [{"blade": 8}, 2, ""], [{"blade": 15, "torch": 8}, 3, "3"]]:
				var s := Rules.new_state(5)
				Rules.add_hero(s, "s1", "", {h.cls: rec[0]})
				Rules.apply(s, {"seat": "s1", "role": "player"}, {"t": "pick", "cls": h.cls})
				var v := Rules.view_for(s, "player", "s1")
				rv.watch = "pc_1"
				rv.sync(v)                                                  # the same seat, the same class, another look: the body changes too
				var body: Node3D = rv._actors.pc_1.node
				var paint: ShaderMaterial = (body.find_child("Mesh", true, false) as MeshInstance3D).material_override
				var dir := "town_lo" if light else "town"
				check((paint.get_shader_parameter("t_col") as Texture2D).resource_path == "res://assets/models/%s/rnddnd_town_body_%s%s_col_v1.webp" % [dir, h.cls, rec[2]],
					"%s at look %d wears it (light %s): %s" % [h.cls, rec[1], light, (paint.get_shader_parameter("t_col") as Texture2D).resource_path.get_file()])
				rv.mode = "fp"
				rv._hands(0.0)
				var fist := rv._vm_right.get_child(1) as MeshInstance3D
				check(fist.mesh.resource_path.get_file() == "rnddnd_town_fist_%s%s_v1.res" % [h.cls, rec[2]], "and on their own hands: " + fist.mesh.resource_path.get_file())
				check(RoomView.WEAPON[h.cls] in (rv._vm_right.get_child(0) as MeshInstance3D).mesh.resource_path, "with the same weapon")
				check(Town.pose_prop(h.cls + rec[2]) == Town.pose_prop(h.cls), "and the same pose")
		rv.free()
	st.values["low_graphics"] = was
	var night := Growth.settle({"cls": "mage", "hand": "torch", "rec": {"torch": 7}, "learn": {"torch": 3}}, 0, false)
	var card: Control = load("res://scripts/hero_growth.gd").night_card(night, true)
	var pic := card.find_children("*", "TextureRect", true, false)[0] as TextureRect
	check(pic.texture.resource_path == Town.portrait("mage", 2) and int(night.look_from) == 1, "the card shows the outfit the night earned: " + pic.texture.resource_path.get_file())
	card.free()
	var tile: Button = load("res://scripts/hero_tile.gd").make(Rules.HEROES[0], "", true, func(): pass, 3)
	check((tile.find_child("Picture", true, false) as TextureRect).texture.resource_path == Town.portrait(Rules.HEROES[0].cls, 3), "and the lobby's button too")
	tile.free()


## Codex on bba71ad: a hero could carry one weapon on the body and another in first person. hand_axe and prop_axe are the same axe.
func test_town_every_hero_carries_one_weapon_everywhere() -> void:
	var want := {"knight": "sword", "barbarian": "axe", "rogue": "knife", "mage": "staff", "bard": "rapier"}
	check(want.size() == Rules.HEROES.size(), "every hero in the rules is on this list")
	var st: Node = root.get_node("Settings")
	var was: bool = bool(st.values.get("low_graphics", false))
	for light in [false, true]:                                      # first person: the piece really built, from the right set
		st.values["low_graphics"] = light
		var rv: Node3D = RoomView.new()
		root.add_child(rv)
		for h in Rules.HEROES:
			rv._build_hands(h.cls, "torch")
			var got: PackedStringArray = []
			for n in rv._vm_right.find_children("*", "MeshInstance3D", true, false):
				got.append((n as MeshInstance3D).mesh.resource_path)
			var dir := "res://assets/models/town_lo/" if light else "res://assets/models/town/"
			check(got.size() == 2 and got[0].begins_with(dir) and got[1].begins_with(dir) and got[0].contains("_prop_%s_" % want[h.cls]) and got[1].contains("_fist_%s_" % h.cls),
				"%s sees %s in the right hand (light %s)" % [h.cls, got, light])
		rv.free()
	st.values["low_graphics"] = was
	for h in Rules.HEROES:
		var held := str(Town.HOLDS.get(RoomView.BODY.get(h.cls, ""), "")).get_slice("_", 1)
		var seen := str(RoomView.WEAPON.get(h.cls, "")).get_slice("_", 1)
		check(held == want.get(h.cls) and seen == want.get(h.cls), "%s: %s on the body, %s in first person, want %s" % [h.cls, held, seen, want.get(h.cls)])
		for light in [false, true]:
			Town.light = light
			var b := Town.body(RoomView.BODY[h.cls])
			var at := b.find_child("At_hand_r", true, false)
			var got := "" if at == null or at.get_child_count() == 0 else (at.get_child(0) as MeshInstance3D).mesh.resource_path
			var piece := "res://assets/models/%s/rnddnd_town_prop_%s_v1.res" % ["town_lo" if light else "town", want[h.cls]]
			check(got == piece, "%s's right hand really holds %s, want %s" % [h.cls, got, piece])
			b.free()
	Town.light = false


# ---------------------------------------------------------------- Codex review of PR #5 (82e4ffc)

func test_rnd_the_song_never_costs_a_live_dm_call() -> void:
	var fake := FakeDM.new()
	var t := _bard_table(2401)
	var remote := Narrator.Remote.new()
	remote.transport = fake.ask
	t.rig.table.narrator.use(remote)
	var s: Dictionary = t.rig.table.state
	t.k.act({"t": "listen"})
	t.k.act({"t": "end"})
	s.flags.fight = true
	s.phase = "fight"
	var before := fake.bodies.size()
	var logs: int = s.log.size()
	t.b.act({"t": "song"})
	var beats: Array = []
	for body in fake.bodies.slice(before):
		beats.append(str(body.get("beat", "")))
	check(bool(s.acted) and not "song" in beats, "the song is told from the built-in lines: no call to the paid server (%s)" % [beats])
	var told := false
	for e in s.log.slice(logs):
		if str(e.kind) == "say" and not str(e.text).begins_with("(live)"):
			told = true
	check(told, "the table still hears a built-in line for the song")


func test_rnd_the_song_is_for_fights_and_for_someone_who_needs_it() -> void:
	var t := _bard_table(2402)
	var s: Dictionary = t.rig.table.state
	t.k.act({"t": "listen"})
	t.k.act({"t": "end"})
	var logs: int = s.log.size()
	t.b.act({"t": "song"})                                       # exploring, no fight
	check(not bool(s.acted) and s.log.size() == logs and s.beats.is_empty() and int(s.actors[str(t.k.view.you)].get("inspired", 0)) == 0,
		"out of a fight the host refuses the song: no action spent, no log, no narration")
	s.flags.fight = true
	s.phase = "fight"
	s.actors[str(t.k.view.you)].inspired = int(s.cfg.song_hit_bonus)
	logs = s.log.size()
	t.b.act({"t": "song"})
	check(not bool(s.acted) and s.log.size() == logs, "a song for someone already inspired is refused, nothing spent")
	s.actors[str(t.k.view.you)].inspired = 0
	t.b.act({"t": "song"})
	check(bool(s.acted), "in a fight, with someone who needs it, the song goes")
	check(Rules.context_action(t.b.view) != "song", "and the SING button goes dark with it (host and phone agree)")


func test_rnd_a_typed_name_that_matches_a_class_is_kept() -> void:
	var rig := Rig.new(2403)
	var a: RefCounted = rig.join("player", "Knight")            # a player who typed "Knight" as their name
	var b: RefCounted = rig.join("player", "")
	a.act({"t": "pick", "cls": "bard"})
	b.act({"t": "pick", "cls": "rogue"})
	check(str(rig.table.state.actors[str(a.view.you)].name) == "Knight", "a name the player typed stays, even if it is a hero's name")
	check(str(rig.table.state.actors[str(b.view.you)].name) == "Rogue", "a name the game filled in follows the hero")


func test_rnd_two_phones_tap_the_bard_at_once() -> void:
	var rig := Rig.new(2404)
	var a: RefCounted = rig.join("player", "A")
	var b: RefCounted = rig.join("player", "B")
	var acks: Array = []
	rig.table.outbox.connect(func(p: int, m: Dictionary):
		if str(m.get("t", "")) == "ack":
			acks.append([p, bool(m.ok)]))
	# Both taps reach the host before either phone hears back: nothing is delivered to the phones
	# until both have been handled (the acks are only collected here).
	rig.online[0] = false
	rig.online[1] = false
	rig.table.handle(1, {"t": "act", "a": {"t": "pick", "cls": "bard", "id": "b-1"}})
	rig.table.handle(0, {"t": "act", "a": {"t": "pick", "cls": "bard", "id": "a-1"}})
	rig.online[0] = true
	rig.online[1] = true
	var bards := 0
	for id in Rules.heroes(rig.table.state):
		bards += 1 if str(rig.table.state.actors[id].cls) == "bard" else 0
	check(bards == 1 and str(rig.table.state.actors[str(b.view.you)].cls) == "bard", "the first tap to reach the host wins; there is one bard")
	var wins := 0
	var nos := 0
	for k in acks:
		wins += 1 if bool(k[1]) else 0
		nos += 0 if bool(k[1]) else 1
	check(acks.size() == 2 and wins == 1 and nos == 1 and acks[0] == [1, true] and acks[1] == [0, false],
		"one winner, one refusal, in the order the taps arrived (%s)" % [acks])


func test_rnd_a_missed_swing_still_uses_up_the_song() -> void:
	var t := _bard_table(2405)
	var s: Dictionary = t.rig.table.state
	var kh: String = str(t.k.view.you)
	var m: Dictionary = s.actors["mob_minion"]
	m.ac = 999                                                    # only a natural 20 could hit
	var ka: Dictionary = s.actors[kh]
	ka.x = int(m.x) - 1
	ka.y = int(m.y)
	ka.inspired = int(s.cfg.song_hit_bonus)
	s.flags.first_roll = true
	s.flags.fight = true
	s.phase = "fight"
	s.order = [kh, str(t.b.view.you), "mob_minion", "mob_warrior"]
	s.turn = 0
	s.acted = false
	t.k.act({"t": "attack", "target": "mob_minion"})
	var swings: Array = []
	for e in s.log:
		if e.get("roll", {}) is Dictionary and str(e.get("who", "")) == kh and str(e.roll.get("label", "")) != "LISTEN":
			swings.append(e.roll)
	check(swings.size() == 1 and str(swings[0].label) == "MISS" and int(swings[0].mod) == int(ka.hit) + int(s.cfg.song_hit_bonus),
		"the inspired swing misses with the song's bonus in its roll (%s)" % [swings])
	check(int(ka.get("inspired", -1)) == 0, "the song's bonus is spent by the miss")
	s.acted = false                                               # the next swing (a later turn) has no bonus
	t.k.act({"t": "attack", "target": "mob_minion"})
	var later: Array = []
	for e in s.log:
		if e.get("roll", {}) is Dictionary and str(e.get("who", "")) == kh and str(e.roll.get("label", "")) != "LISTEN":
			later.append(e.roll)
	check(later.size() == 2 and int(later[1].mod) == int(ka.hit), "the next attack rolls without it (%s)" % [later])


func test_rnd_a_hero_who_changes_class_changes_body() -> void:
	var RoomView = load("res://scripts/rnd_room_view.gd")
	var rv: Node3D = RoomView.new()
	root.add_child(rv)
	await process_frame
	var rig := Rig.new(2406)
	var a: RefCounted = rig.join("player", "A")
	rv.sync(a.view)
	var me := str(a.view.you)
	var first: Node = rv._actors[me].node
	a.act({"t": "pick", "cls": "bard"})
	rv.sync(a.view)
	check(str(rv._actors[me].cls) == "bard" and rv._actors[me].node != first, "a pick in the lobby swaps the body on every screen")
	var second: Node = rv._actors[me].node
	a.act({"t": "pick", "cls": "knight"})
	rv.sync(a.view)
	check(str(rv._actors[me].cls) == "knight" and rv._actors[me].node != second, "and back again (knight, bard, knight)")
	rv.queue_free()
	await process_frame


# ---------------------------------------------------------------- widescreen (Duff, Dec 22 2026: "This should be widescreen")

func test_wide_the_game_is_told_to_stay_sideways() -> void:
	check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == DisplayServer.SCREEN_SENSOR_LANDSCAPE,
		"sideways either way up, by the phone's own sensor, whatever auto-rotate says")
	var w := int(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var h := int(ProjectSettings.get_setting("display/window/size/viewport_height"))
	check(w == 960 and h == 540, "the base canvas is wide (%dx%d)" % [w, h])


class FakeActivity:
	var asked: Array = []
	func setRequestedOrientation(how: int) -> void:
		asked.append(how)


class FakeRuntime:
	var app: FakeActivity = null
	func getActivity() -> FakeActivity:
		return app


## With auto-rotate off, Godot's own landscape won't turn end for end; the game asks Android for the one that does, first thing.
func test_wide_the_phone_is_asked_for_both_ways_up() -> void:
	var Sideways = preload("res://scripts/sideways.gd")
	var phone := FakeRuntime.new()
	check(not Sideways.ask(null) and not Sideways.ask(phone), "nothing to ask off a phone, or before there is an app")
	phone.app = FakeActivity.new()
	check(Sideways.ask(phone) and phone.app.asked == [6], "sensorLandscape: %s" % str(phone.app.asked))
	check(FileAccess.get_file_as_string("res://scripts/boot.gd").contains("sideways.gd\").ask(Engine.get_singleton(\"AndroidRuntime\")"), "the boot screen asks")


## An iPhone's browser can't be told to turn, so the page turns the game. The preset must carry the script unchanged.
func test_wide_an_upright_browser_gets_the_game_turned() -> void:
	var cfg := ConfigFile.new()
	check(cfg.load("res://export_presets.cfg") == OK, "export presets load")
	var js := FileAccess.get_file_as_string("res://web/portrait_rotate.js")
	check(js.length() > 2000, "the script is there")
	for sec in cfg.get_sections():
		if str(cfg.get_value(sec, "platform", "")) == "Web":
			check(str(cfg.get_value(sec + ".options", "html/head_include", "")).contains(js), "the page carries web/portrait_rotate.js, unchanged")
			check(int(cfg.get_value(sec + ".options", "html/canvas_resize_policy", -1)) == 2, "the canvas follows the window, whose sides the script swaps")


## Pairs of buttons side by side, a slider kept with its name, nothing lost and nothing out of order.
func test_wide_sheets_pair_up_their_buttons() -> void:
	var box := VBoxContainer.new()
	root.add_child(box)
	box.add_child(UI.label("TITLE"))
	var made: Array = []
	for t in ["A", "B", "C"]:
		made.append(UI.button(t))
		box.add_child(made[-1])
	box.add_child(UI.label("LOUDNESS"))
	var s := HSlider.new()
	box.add_child(s)
	UI.two_up(box)
	check(made[0].get_parent() == made[1].get_parent() and made[0].get_parent() != box, "A and B share a row")
	check(made[2].get_parent() != box and s.get_parent().get_parent() == made[2].get_parent() and (s.get_parent().get_child(0) as Label).text == "LOUDNESS", "C sits beside the slider, and the slider keeps its name")
	check(box.get_child_count() == 3 and box.get_child(1) == made[0].get_parent(), "the title, then two rows, in order (%d)" % box.get_child_count())
	box.free()


## The bot's look at the room (autoplay.gd WIDE VIEW) must catch what it is there for. The bad ones are real: the story card of
## 3faa55d at the largest text, and a sword pushed off the end of the screen.
func test_wide_the_view_check_catches_a_covered_or_missing_sword() -> void:
	var Bot = preload("res://scripts/autoplay.gd")
	var screen := Rect2(0, 0, 1170, 540)
	var sword: PackedVector2Array = [Vector2(705, 58), Vector2(714, 120), Vector2(733, 200), Vector2(750, 280), Vector2(768, 350)]
	var lamp: PackedVector2Array = [Vector2(340, 260), Vector2(460, 220), Vector2(400, 400)]
	var held := {"the weapon": sword, "the other hand": lamp}
	var tile: PackedVector2Array = [Vector2(585, 445), Vector2(460, 445), Vector2(712, 445), Vector2(585, 392), Vector2(585, 504)]
	var fine := {"the story card": Rect2(783, 94, 336, 180), "the button END TURN": Rect2(835, 354, 284, 64), "the roll": Rect2(213, 14, 422, 110)}
	check(Bot.view_faults(held, tile, fine, screen).is_empty(), "today's layout is clear: %s" % str(Bot.view_faults(held, tile, fine, screen)))
	var old := Bot.view_faults(held, tile, {"the story card": Rect2(255, 92, 660, 146)}, screen)
	check(old.size() == 2 and "the weapon is 40% under the story card" in old, "the old card over the blade and the lantern's hook: %s" % str(old))
	check("the tile ahead is 80% under the roll" in Bot.view_faults(held, tile, {"the roll": Rect2(359, 420, 452, 106)}, screen), "a roll over the tile ahead")
	var pushed: PackedVector2Array = []
	for p in sword:
		pushed.append(p + Vector2(420, 0))
	check("the weapon is 40% off the screen" in Bot.view_faults({"the weapon": pushed, "the other hand": lamp}, tile, {}, screen), "a sword off the end")
	check("the tile ahead is 100% off the screen" in Bot.view_faults(held, [Vector2(585, 560), Vector2(500, 545)], {}, screen), "a tile below the bottom edge")
	check("the tile ahead is 20% under a corner" in Bot.view_faults(held, tile, {"a corner": Rect2(705, 420, 200, 100)}, screen), "a panel on the ring's rim alone")
	check("the tile ahead is 20% off the screen" in Bot.view_faults(held, tile, {}, Rect2(0, 0, 1170, 500)), "the ring's near edge off the bottom")
	var blade: PackedVector2Array = [Vector2(700, 60), Vector2(724, 60), Vector2(768, 350)]      # one long triangle: a corner at each end, nothing between
	var strip := {"a strip across the middle": Rect2(600, 200, 300, 8)}
	check(Bot.view_faults({"the weapon": blade, "the other hand": lamp}, tile, strip, screen).is_empty(), "its corners alone miss a strip across the middle")
	check(Bot.view_faults({"the weapon": Bot.filled(blade, 400.0, Bot.GRID), "the other hand": lamp}, tile, strip, screen).size() == 1, "filled in, it is caught")
	check("the other hand isn't there" in Bot.view_faults({"the weapon": sword, "the other hand": PackedVector2Array()}, tile, {}, screen), "an empty hand that should hold something")


## The seam on a piece of cloth: more stitches on a wider button, never longer ones, and every one of them on the cloth.
func test_ui_wider_cloth_gets_more_stitches() -> void:
	const Piece = preload("res://scripts/ui_piece.gd")
	for kind in Piece.KINDS:
		var p: StyleBox = Piece.of(kind)
		check(p._tex != null, "%s has its picture" % kind)
		if Piece.KINDS[kind][4] == "":
			continue
		for flip in [false, true]:
			p.flip = flip
			var counts := []
			for box in [Rect2(10, 20, 100, 72), Rect2(10, 20, 240, 72), Rect2(10, 20, 800, 90)]:
				var n := 0
				for line in p.seam(box):
					var long: float = (line[0] as Vector2).distance_to(line[1])
					var here: int = Piece.stitches(line[0], line[1])
					n += here
					check(long / here >= Piece.THREAD.x or here == 1, "%s: stitches don't run together (%.1f each)" % [kind, long / here])
					check(long / here <= Piece.STITCH * 1.5, "%s: nor spread out (%.1f)" % [kind, long / here])
					check(box.has_point(line[0]) and box.has_point(line[1]), "%s: the seam stays on the cloth: %s in %s" % [kind, line, box])
				counts.append(n)
			check(counts[0] < counts[1] and counts[1] < counts[2], "%s: wider is more stitches: %s" % [kind, counts])


## Words read on whatever they stand on: 4.5 to 1 or better for every kind of word on the room's cloth, on paper and on something lit,
## in both sets of colours; and the same for what a button says.
func test_ui_words_read_on_cloth_paper_and_light() -> void:
	const HeroTile = preload("res://scripts/hero_tile.gd")
	var st: Node = root.get_node("Settings")
	var was: Dictionary = st.values.duplicate()
	st.values["high_contrast"] = false
	for cb in [false, true]:
		st.values["colorblind"] = cb
		for on in [["cloth", ["cloth", "tail", "tag", "ribbon"]], ["paper", ["paper", "sheet"]], ["lit", ["row"]]]:
			var t := UI.theme(on[0])
			for kind in on[1]:
				var back := UI.tone(UI.piece(kind))
				for word in ["Label", "Heading", "Quiet", "Good", "Bad", "Info", "Warn"]:
					var c := HeroTile.contrast(t.get_color("font_color", word), back)
					check(c >= 4.5, "%s words on %s: %.1f to 1%s" % [word, kind, c, " (colourblind set)" if cb else ""])
		var any := UI.theme()
		for say in [["Button", "normal", "font_color"], ["Button", "pressed", "font_pressed_color"], ["Lit", "normal", "font_color"], ["Lit", "pressed", "font_pressed_color"]]:
			var c := HeroTile.contrast(any.get_color(say[2], say[0]), UI.tone(any.get_stylebox(say[1], say[0])))
			check(c >= 4.5, "a %s %s button's words: %.1f to 1" % [say[1], say[0], c])
	st.values = was


## The colours the check above goes by are the ones in the pictures.
func test_ui_piece_tones_are_the_pictures() -> void:
	const Piece = preload("res://scripts/ui_piece.gd")
	for kind in Piece.KINDS:
		var img: Image = (load("res://assets/ui/rnddnd_ui_%s_v1.webp" % kind) as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		var sum := Vector3.ZERO
		var n := 0
		for x in range(int(img.get_width() * 0.3), int(img.get_width() * 0.7), 5):
			for y in range(int(img.get_height() * 0.3), int(img.get_height() * 0.7), 5):
				var c := img.get_pixel(x, y)
				sum += Vector3(c.r, c.g, c.b)
				n += 1
		var mean := sum / n
		var said: Color = Piece.of(kind).tone()
		check((mean - Vector3(said.r, said.g, said.b)).length() < 0.07, "%s is %s in the picture, %s in the list" % [kind, Color(mean.x, mean.y, mean.z).to_html(false), said.to_html(false)])


## Everything the seal and the ribbon over it can say fits on them, unbroken, at every text size, and stays big enough to read at
## arm's length: 20 units is about 2.5 mm of letter on a phone held sideways.
func test_ui_the_seal_holds_every_word() -> void:
	var st: Node = root.get_node("Settings")
	var was: Dictionary = st.values.duplicate()
	for ts in st.TEXT_SCALES.size():
		st.values["text_size"] = ts
		for say in [["Roll d20", "to listen"], ["Attack", "Skeleton Warrior"], ["Spark", "Skeleton Minion"], ["Shut", "the door"], ["Open", ""], ["Leave", "by the stairs"],
				["Drink", "the draught"], ["Sing", "+4 to the others"], ["Tap a", "lit tile"], ["Nothing", "in reach"], ["Watching", "Bartholomew-Jo"], ["Skeleton Warrior", "strikes"], ["Watching", "WWWWWWWWWWWWWW"]]:
			var b := UI.button("", Callable(), 175)
			b.custom_minimum_size.x = 165
			UI.words(b, say[0], say[1], 36, 25, 124.0, 92.0)
			var tall := 0.0
			for n in ["Main", "Sub"]:
				var l := b.get_node("Words/" + n) as Label
				var px := l.get_theme_font_size("font_size")
				if l.text == "":
					continue
				tall += UI.head().get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, 124.0, px).y
				for word in l.text.split(" "):
					check(UI.head().get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= 124.0 or word.begins_with("WWW"), "'%s' isn't split on the seal (text %d)" % [word, ts])
				if ts > 0 and not l.text.begins_with("WWW") and not l.text.begins_with("Barth"):
					check(px >= (20 if n == "Main" else 17), "'%s' is %d, big enough (text %d)" % [l.text, px, ts])
			check(tall <= 92.5 or "WWW" in say[1], "%s fits the wax (%.0f tall, text %d)" % [say, tall, ts])
			check(UI.says(b) == (say[0] + " " + say[1]).strip_edges(), "and a screen reader hears it: " + UI.says(b))
			b.free()
	st.values = was


## Numbers stand as tall as capitals (the fonts' own default hangs them like a bookkeeper's: "d20" read as "d2o").
func test_ui_numbers_stand_up() -> void:
	for f: Font in [UI.head(), UI.body(), UI.italic(), UI.fancy()]:
		var line := TextLine.new()
		line.add_string("3H", f, 200)
		var tops := []
		for g in TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid()):
			tops.append(TextServerManager.get_primary_interface().font_get_glyph_offset(g.font_rid, Vector2i(200, 0), g.index).y)
		check(tops.size() == 2 and absf(tops[0] - tops[1]) < 14.0, "%s: a 3 is as tall as an H: %s" % [f.resource_path.get_file(), tops])


## A button's words are fitted before the button is in the scene, when its theme is still Godot's own: SHEET split at the largest text.
func test_wide_fitted_buttons_never_split_a_word() -> void:
	var b := UI.button("SHEET")
	UI.fit_button(b, 34, 96.0, 64.0)
	check(UI.head().get_string_size("SHEET", HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x <= 96.0 - 32.0, "SHEET fits a 96-wide button in the buttons' own font and margins")
	b.free()


func test_wide_the_camera_hole_moves_both_ends_in() -> void:
	UI.cutout = 57.0
	check(UI.edge(root) == 63.0, "controls clear the hole at either end, however the phone was turned")
	UI.cutout = 0.0
	check(UI.edge(root) == 20.0, "and a screen without one keeps a thumb's margin")
	UI.cutout = -1.0


# ---------------------------------------------------------------- the browser's save (Vig's play test, Dec 23)

## Stands in for the browser's own store (save_game.gd BOX_JS): keeps what it is given, or loses it
## while saying it took it, as an aborted transaction does.
class FakeBox:
	extends RefCounted
	var kept := {}
	var aborts := false
	func how() -> String:
		return "ready"
	func text(name: String) -> String:
		return str(kept.get(name, ""))
	func seq(name: String) -> int:
		var d: Variant = JSON.parse_string(text(name)) if text(name).begins_with("{\"") else null
		return int(d.get("_seq", 0)) if d is Dictionary else 0
	func put(name: String, t: String) -> bool:
		if not aborts:
			kept[name] = t
		return true


const BROWSER_RUN := "test_browser_run.json"


## A page opened on what the browser has: its store `box`, and the file its slower copy left ("" = none).
func _browser_page(box: RefCounted, file: String) -> Node:
	var save: Node = load("res://scripts/save_game.gd").new()
	save.path = "user://" + BROWSER_RUN
	save.profile_path = "user://test_browser_profile.json"
	save._box = box
	if FileAccess.file_exists(save.path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path))
	if file != "":
		save._put_file(save.path, file)
	save.settle()
	return save


func _browser_file() -> String:
	return FileAccess.get_file_as_string("user://" + BROWSER_RUN)


func test_rnd_a_browser_save_survives_losing_its_file() -> void:
	var box := FakeBox.new()
	var save: Node = _browser_page(box, "")
	save.write({"rev": 1})
	var old_file := _browser_file()
	save.write({"rev": 2})
	check("\"rev\":2" in box.text(BROWSER_RUN), "every save goes to the browser's own store in the same call")
	save.free()
	save = _browser_page(box, old_file)                            # killed before the browser copied the second file
	check(int(save.read().get("rev", 0)) == 2, "the newer save wins at start-up")
	save.free()
	save = _browser_page(box, "")
	check(int(save.read().get("rev", 0)) == 2, "also when no file was copied at all")
	save.clear()
	save.free()


func test_rnd_a_browser_save_doesnt_trust_the_clock() -> void:
	var box := FakeBox.new()
	var save: Node = _browser_page(box, "")
	save.write({"rev": 1})
	var d: Dictionary = JSON.parse_string(_browser_file())
	save.write({"rev": 2})
	var now := float(JSON.parse_string(_browser_file())._saved_at)
	save.free()
	for clock in [["set back an hour after the first save", now + 3600.0], ["standing still", now]]:
		d["_saved_at"] = clock[1]
		save = _browser_page(box, JSON.stringify(d))
		check(int(save.read().get("rev", 0)) == 2, "the later save wins with the clock " + str(clock[0]))
		save.free()
	# The other way round: the store lost the second save, and its first one looks an hour newer.
	save = _browser_page(FakeBox.new(), "")
	save.write({"rev": 1})
	var old := FakeBox.new()
	d = JSON.parse_string(_browser_file())
	d["_saved_at"] = now + 3600.0
	old.kept[BROWSER_RUN] = JSON.stringify(d)
	save.write({"rev": 2})
	var file := _browser_file()
	save.free()
	save = _browser_page(old, file)
	check(int(save.read().get("rev", 0)) == 2 and "\"rev\":2" in old.text(BROWSER_RUN), "the later file wins too, and the store catches up")
	save.write({"rev": 3})
	check(int(JSON.parse_string(_browser_file())._seq) == 3, "and counting goes on from there")
	save.clear()
	save.free()


func test_rnd_saves_from_before_the_counter_still_go_by_their_time() -> void:
	var early := JSON.stringify({"rev": 1, "_version": 1, "_saved_at": 1000.0})       # what build 78 wrote
	var late := JSON.stringify({"rev": 2, "_version": 1, "_saved_at": 2000.0})
	var cleared := JSON.stringify({"_cleared": true, "_saved_at": 1500.0})
	for c in [["the later file, not the store's stale save", early, late, 2], ["the later file, not the store's stale clear", cleared, late, 2],
			["the store's later save", late, early, 2], ["the store's later clear", cleared, early, 0],
			["the store on the same second", late.replace("2000", "1000"), early, 2]]:
		var box := FakeBox.new()
		box.kept[BROWSER_RUN] = c[1]
		var save: Node = _browser_page(box, c[2])
		check(int(save.read().get("rev", 0)) == int(c[3]) and save.exists() == (int(c[3]) > 0), "first start after the update: " + str(c[0]))
		check(box.text(BROWSER_RUN) == _browser_file(), "both copies agree after it: " + str(c[0]))
		save.write({"rev": 9})
		check(int(JSON.parse_string(_browser_file())._seq) == 1, "and the counter starts with the next save")
		save.free()
		var now_file := _browser_file()
		box.kept[BROWSER_RUN] = late.replace("2000", "9000000000")
		save = _browser_page(box, now_file)
		check(int(save.read().get("rev", 0)) == 9, "a counted save beats an uncounted one, whatever its time says")
		save.free()


func test_rnd_a_cleared_browser_save_stays_cleared() -> void:
	var box := FakeBox.new()
	var save: Node = _browser_page(box, "")
	save.write({"rev": 7})
	var old_file := _browser_file()
	save.clear()
	check(not save.exists() and save.read().is_empty(), "cleared at once")
	var note := _browser_file()
	save.free()
	save = _browser_page(box, old_file)                            # killed before the file's note was copied
	check(not save.exists() and save.read().is_empty(), "a finished run doesn't come back from the file")
	save.free()
	var lost := FakeBox.new()                                      # the store never took the clear: it still has the run
	lost.kept[BROWSER_RUN] = old_file
	save = _browser_page(lost, note)
	check(not save.exists() and save.read().is_empty(), "nor from the store, when the browser aborted the clear there")
	check("_cleared" in lost.text(BROWSER_RUN), "and the store is told again")
	save.write({"rev": 8})
	var next := _browser_file()
	save.free()
	save = _browser_page(lost, note)
	check(int(save.read().get("rev", 0)) == 8, "the next run is newer than the note")
	save.free()
	save = _browser_page(box, next)
	check(int(save.read().get("rev", 0)) == 8, "in both copies")
	save.clear()
	save.free()


func test_rnd_a_browser_that_takes_no_save_still_has_the_file() -> void:
	var box := FakeBox.new()
	var save: Node = _browser_page(box, "")
	save.write({"rev": 1})
	box.aborts = true
	save.write({"rev": 2})
	var file := _browser_file()
	save.free()
	save = _browser_page(box, file)
	check(int(save.read().get("rev", 0)) == 2, "the save the store lost is read from the file")
	save.clear()
	file = _browser_file()
	save.free()
	save = _browser_page(box, file)
	check(not save.exists(), "and so is the clear")
	save.free()


func test_rnd_a_bad_browser_copy_changes_nothing() -> void:
	var box := FakeBox.new()
	var save: Node = _browser_page(box, "")
	save.write({"rev": 3})
	var file := _browser_file()
	save.free()
	for bad in ["", "{", "[1]", JSON.stringify({"rev": 1, "_saved_at": 9e9}), JSON.stringify({"_cleared": true})]:
		box.kept[BROWSER_RUN] = bad
		save = _browser_page(box, file)
		check(int(save.read().get("rev", 0)) == 3, "the file stands against: " + bad)
		save.free()
	box.kept.clear()
	save = _browser_page(box, "{ half a fi")
	check(not save.exists() or save.read().is_empty(), "two bad copies are no save")
	save.free()


func test_rnd_the_apps_clear_still_removes_the_file() -> void:
	var save: Node = load("res://scripts/save_game.gd").new()
	save.path = "user://test_app_run.json"
	save.write({"rev": 1})
	check(save.exists() and int(save.read().rev) == 1, "saved")
	save.clear()
	check(not FileAccess.file_exists(save.path) and not save.exists(), "and gone")
	save.free()


## Found by playing 805d354 (Dec 23 2026): beside the open door the button still said OPEN, and a tap shut it. Then Vig's
## review of c1c060f: with a friend standing in the doorway it offered SHUT THE DOOR, and the host refused. So from every
## tile, with a friend in the doorway or not, what the phone offers is what the host does.
func test_wide_the_door_button_offers_what_the_host_will_do() -> void:
	var s := Rules.new_state(7)
	var me := Rules.add_hero(s, "s1", "A")
	var pal := Rules.add_hero(s, "s2", "B")
	for id in Rules.mobs(s):
		s.actors[id].alive = false
	s.phase = "explore"
	s.order = [me, pal]
	s.turn = 0
	s.flags.first_roll = true
	var seen := {}
	var wrong: Array = []
	for y in 8:
		for x in 14:
			if not Rules.tile(x, y) in [".", "D", "x"]:
				continue
			for bits in 16:
				var there := bool(bits & 8)
				if there and Rules.tile(x, y) == "D":
					continue
				s.actors[me].x = x
				s.actors[me].y = y
				s.actors[pal].x = 7 if there else 1                       # the doorway, or far away
				s.actors[pal].y = 2 if there else 6
				s.flags.door = there or bool(bits & 1)                     # nobody stands in a shut door
				s.flags.chest = bool(bits & 2)
				s.acted = bool(bits & 4)
				var v := Rules.view_for(s, "player", "s1")
				var offers: bool = Rules.context_action(v) == "open"
				var shuts: bool = offers and Rules.would_shut(v)
				var t: Dictionary = s.duplicate(true)
				var did: bool = Rules._interact(t, me) == ""
				var shut: bool = did and bool(s.flags.door) and not bool(t.flags.door)
				if offers != did or shuts != shut:
					wrong.append([x, y, bits, offers, did, shuts, shut])
				seen["%s %s" % ["offered" if offers else "not offered", "shut" if shut else ("friend in the doorway" if there else "")]] = true
	check(wrong.is_empty(), "the button and the host agree everywhere: %s" % str(wrong.slice(0, 4)))
	check(seen.has("offered shut") and seen.has("not offered friend in the doorway") and seen.has("offered friend in the doorway"), "all kinds were met: %s" % str(seen.keys()))
	# The two by the door, by hand.
	s.actors[me].x = 6
	s.actors[me].y = 2
	s.actors[pal].x = 7
	s.actors[pal].y = 2
	s.flags.door = true
	s.flags.chest = false
	s.acted = false
	check(Rules.context_action(Rules.view_for(s, "player", "s1")) == "" and Rules._interact(s, me) != "" and bool(s.flags.door), "a friend in the doorway: nothing in reach, and the door stays")
	s.actors[me].x = 8
	var v8 := Rules.view_for(s, "player", "s1")
	check(Rules.context_action(v8) == "open" and not Rules.would_shut(v8), "from inside, the button is about the chest")


## Vig's review of c1c060f: a whisper stayed on the story card under every later public line.
func test_wide_a_whisper_leaves_the_card_with_the_next_public_line() -> void:
	var rig := Rig.new(11)
	var ann: RefCounted = rig.join("player", "Ann")
	var bo: RefCounted = rig.join("player", "Bo")
	var dm: RefCounted = rig.join("dm", "Dee")
	var tv: RefCounted = rig.join("tv", "TV")
	var mine := func(c: RefCounted) -> String: return str(Rules.card_lines(c.view.log).mine)
	var said := func(c: RefCounted) -> String: return str(Rules.card_lines(c.view.log).said)
	dm.act({"t": "start"})
	ann.act({"t": "hand", "item": "torch"})
	bo.act({"t": "hand", "item": "blade"})
	dm.act({"t": "say", "text": "The stairs creak."})
	dm.act({"t": "whisper", "to": ann.seat, "text": "The red scarf is yours."})
	check(mine.call(ann) == "Whisper: The red scarf is yours." and said.call(ann) == "The stairs creak.", "Ann reads it under the line it came after")
	check(mine.call(bo) == "" and mine.call(tv) == "", "Bo's card and the TV's show no whisper")
	dm.act({"t": "say", "text": "Something drips."})
	check(mine.call(ann) == "" and said.call(ann) == "Something drips.", "the next public line takes its place")
	check("The red scarf is yours." in JSON.stringify(ann.view.log), "Ann's log still has it")
	for c in [bo, tv]:
		check(said.call(c) == "Something drips." and mine.call(c) == "" and not "red scarf is yours" in JSON.stringify(c.view.log), "and the others never had it")
	dm.act({"t": "whisper", "to": bo.seat, "text": "Not you."})
	check(mine.call(bo) == "Whisper: Not you." and mine.call(ann) == "" and mine.call(tv) == "", "a new whisper is Bo's alone, and Ann's old one doesn't come back")
	var card: Dictionary = Rules.card_lines([{"kind": "hint", "vis": "dm", "text": "Say this"}, {"kind": "say", "vis": "all", "text": "Said"}])
	check(str(card.mine) == "Prompt: Say this", "a human DM's prompt card is not a whisper and stays")


# ---------------------------------------------------------------- heroes that grow (Duff, Dec 24: "Use your picks")

const Growth = preload("res://scripts/rnd_growth.gd")
const HeroGrowth = preload("res://scripts/hero_growth.gd")


## A fight in the east chamber: heroes [[class, hand, marks in that thing, marks in the rest], ...] and one
## skeleton at (10, 5). Everyone stands where the test puts them; the first hero is up.
func _grown_fight(who: Array, at: Array) -> Dictionary:
	var s := Rules.new_state(31)
	for i in who.size():
		var rec := {}
		for k in Growth.SKILLS:
			rec[k] = int(who[i][2]) if k == who[i][1] else int(who[i][3])
		Rules.add_hero(s, "s%d" % (i + 1), "", {who[i][0]: rec})
		Rules.apply(s, {"seat": "s%d" % (i + 1), "role": "player"}, {"t": "pick", "cls": who[i][0]})
	for i in who.size():                                              # again: the class may have been taken a moment ago
		Rules.apply(s, {"seat": "s%d" % (i + 1), "role": "player"}, {"t": "pick", "cls": who[i][0]})
	s.actors.erase("mob_warrior")
	s.cfg.tough_hp_pct = 0
	Rules.apply(s, {"seat": "s1", "role": "player", "host": true}, {"t": "start"})
	for i in who.size():
		Rules.apply(s, {"seat": "s%d" % (i + 1), "role": "player"}, {"t": "hand", "item": who[i][1]})
	s.flags.first_roll = true
	s.flags.fight = true
	s.phase = "fight"
	var m: Dictionary = s.actors.mob_minion
	m.seen = true
	m.x = 10
	m.y = 5
	m.hp = 40
	m.hpm = 40
	for i in at.size():
		s.actors["pc_%d" % (i + 1)].x = at[i][0]
		s.actors["pc_%d" % (i + 1)].y = at[i][1]
	s.order = Rules.heroes(s) + ["mob_minion"]
	s.turn = 0
	Rules._start_turn(s)
	return s


## Turn the table's dice so the next d20 shows `raw`.
func _load_d20(s: Dictionary, raw: int) -> void:
	for i in 4000:
		var t := {"rng": i * 7919 + 13}
		if Rules.roll(t, 20) == raw:
			s.rng = i * 7919 + 13
			return


func _do(s: Dictionary, seat: String, a: Dictionary) -> Dictionary:
	return Rules.apply(s, {"seat": seat, "role": "player"}, a)


func _last_roll(s: Dictionary) -> Dictionary:
	return s.log.filter(func(e): return str(e.kind) == "roll")[-1].roll


func test_grow_only_possible_marks_get_in() -> void:
	var all: Array = Rules.HEROES.map(func(h): return h.cls)
	var got := Growth.clean({"knight": {"blade": 99, "torch": -4, "lockpick": "15", "empty": 2.0, "gold": 7}, "lamplighter": {"blade": 3}, "mage": "no"}, all)
	check(got == {"knight": {"blade": 15, "torch": 0, "lockpick": 0, "empty": 2}, "mage": Growth.fresh()}, "too high, negative, words and unknown heroes: %s" % [got])
	for junk in [null, 7, "x", [], {"knight": null}]:
		var s := Rules.new_state(1)
		check(Rules.add_hero(s, "s1", "", junk) != "" and Growth.total(s.actors.pc_1.rec) == 0, "a phone that says %s sits down as a new hero" % [junk])
	check(Growth.MOVES.size() == 5 and all.all(func(c): return Growth.MOVES.has(c)), "every hero has a move of their own")


func test_grow_ranks_and_looks() -> void:
	var want := {0: 0, 2: 0, 3: 1, 7: 1, 8: 2, 14: 2, 15: 3}
	for n in want:
		check(Growth.rank(n) == want[n], "%d marks are rank %d" % [n, want[n]])
	check(Growth.look({"blade": 3}) == 1 and Growth.look({"blade": 8}) == 2 and Growth.look({"blade": 3, "torch": 3}) == 2, "two ranks make a hero seasoned")
	check(Growth.look({"blade": 15, "torch": 3}) == 2 and Growth.look({"blade": 15, "torch": 8}) == 3, "five make a hero grand")


func test_grow_what_you_carry_teaches_most() -> void:
	var a := {"kind": "pc", "hand": "torch"}
	for i in 9:
		Growth.learn(a, "torch")
		Growth.learn(a, "blade")
	check(a.learn == {"torch": 3, "blade": 1}, "three marks for the torch in hand, one for the rest: %s" % [a.learn])
	check(not Growth.learn({"kind": "mob", "hand": "blade"}, "blade"), "skeletons learn nothing")


func test_grow_the_end_of_a_night() -> void:
	var a := {"cls": "knight", "hand": "blade", "rec": {"blade": 6, "torch": 2}, "learn": {"blade": 3, "torch": 1}}
	var n := Growth.settle(a, 8, false)
	check(n.after.blade == 9 and n.after.torch == 3 and n.up == [["blade", 2], ["torch", 1]] and n.look_from == 1 and n.look_to == 2 and not n.doubled,
		"marks add up, two new ranks, seasoned")
	n = Growth.settle(a, 8, true)
	check(n.after.blade == 8 and n.after.torch == 3 and n.halved, "everyone fell: half of 3 is 2, half of 1 is 1 (rounded up)")
	check(Growth.settle({"cls": "mage", "hand": "torch", "rec": {"torch": 5}}, 5, true).after.torch == 5, "a night that taught nothing takes nothing")
	a.rec = {}
	n = Growth.settle(a, 30, false)
	check(n.doubled and n.after.blade == 6 and n.after.torch == 2, "next to a grown hero, a new one learns twice as fast")
	n = Growth.settle(a, 5, false)
	check(Growth.total(n.after) == 5, "but only until they catch up: %s" % [n.after])
	n = Growth.settle(a, 2, false)
	check(Growth.total(n.after) == 4, "and never less than what they earned")
	a.rec = {"blade": 14}
	check(Growth.settle(a, 60, false).after.blade == 15, "15 is the top")
	a.rec = {}
	a["dm_mark"] = "blade"
	check(Growth.settle(a, 0, false).after.blade == 4, "the DM's mark comes on top")
	check(Growth.merge({"blade": 9, "torch": 1}, {"blade": 7, "torch": 3}) == {"blade": 9, "torch": 3, "lockpick": 0, "empty": 0}, "marks only go up")


func test_grow_the_hero_comes_along_and_is_frozen_at_start() -> void:
	var rig := Rig.new(3101)
	var a: RefCounted = rig.join("player", "Ann")
	var b: RefCounted = rig.join("player", "Bo")
	var tv: RefCounted = rig.join("tv", "TV")
	b.heroes = {"bard": {"torch": 8, "blade": 3}}
	rig.cut(b)
	rig.online[1] = true
	b.hello()                                                         # back in the lobby, and now it says what its heroes know
	b.act({"t": "pick", "cls": "bard"})
	var bh := str(b.view.you)
	check(int(b.view.actors[bh].g.torch) == 2 and int(b.view.actors[bh].g.look) == 2 and int(b.view.actors[bh].rec.torch) == 8, "Bo's bard sits down seasoned")
	check(int(a.view.actors[bh].g.torch) == 2 and not a.view.actors[bh].has("rec") and not tv.view.actors[bh].has("rec"), "the others see his ranks, not his marks")
	b.act({"t": "pick", "cls": "rogue"})
	check(int(b.view.actors[bh].g.look) == 1, "his rogue is still new")
	b.act({"t": "pick", "cls": "bard"})
	a.act({"t": "start"})
	b.heroes = {"bard": {"torch": 15, "blade": 15, "lockpick": 15, "empty": 15}}
	rig.cut(b)
	rig.online[1] = true
	b.hello()
	check(int(b.view.actors[bh].rec.torch) == 8, "after START a phone can't bring a better hero back")


func test_grow_the_blade() -> void:
	var s := _grown_fight([["knight", "blade", 15, 0]], [[9, 5]])
	var k: Dictionary = s.actors.pc_1
	check(int(k.hit) == 4 + 1 + 1 and int(k.db) == 2 + 1, "+1 to hit and +1 damage on top of the blade's own")
	_load_d20(s, 19)
	_do(s, "s1", {"t": "attack", "target": "mob_minion"})
	check(_last_roll(s).label == "CRIT", "a 19 is a big hit at rank 3")
	s = _grown_fight([["knight", "torch", 0, 15]], [[9, 5]])
	check(int(s.actors.pc_1.hit) == 4 and int(s.actors.pc_1.db) == 2, "none of it without the blade in hand")
	_load_d20(s, 19)
	_do(s, "s1", {"t": "attack", "target": "mob_minion"})
	check(_last_roll(s).label == "HIT", "and a 19 is just a hit")


func test_grow_the_torch() -> void:
	var s := _grown_fight([["knight", "torch", 15, 0], ["rogue", "blade", 0, 0]], [[1, 5], [2, 5]])
	check(Rules.sight_of(s, s.actors.pc_1) == 9 + 3 + 1, "sees one tile further than the torch alone")
	check(Rules.sight_of(s, s.actors.pc_2) == 9 + 3, "and lights the hero beside it")
	s.actors.pc_2.x = 3
	check(Rules.sight_of(s, s.actors.pc_2) == 9, "but not one two tiles away")
	s.actors.pc_2.x = 2
	s.actors.pc_1.alive = false
	check(Rules.sight_of(s, s.actors.pc_2) == 9, "nor once its light is out")
	s = Rules.new_state(5)
	Rules.add_hero(s, "s1", "", {"knight": {"torch": 8}})
	Rules.apply(s, {"seat": "s1", "role": "player", "host": true}, {"t": "start"})
	_do(s, "s1", {"t": "hand", "item": "torch"})
	_load_d20(s, 8)
	_do(s, "s1", {"t": "listen"})
	check(bool(_last_roll(s).ok) and int(_last_roll(s).total) == 10, "+2 when you listen turns an 8 into a 10")
	check(int(s.actors.pc_1.learn.torch) == 1, "hearing something teaches the torch")


func test_grow_the_lockpick() -> void:
	var s := _grown_fight([["rogue", "lockpick", 15, 0], ["knight", "blade", 0, 0]], [[8, 2], [8, 3]])
	s.actors.mob_minion.x = 12
	check(Rules.ROOM[1][8] == "c", "setup: the chest is at (8, 1)")
	_do(s, "s1", {"t": "interact"})
	check(bool(s.flags.chest) and s.actors.pc_1.inv.count("Healing draught") == 2, "one more draught in the chest")
	check(not bool(s.acted), "and it didn't use up the action")
	check(int(s.actors.pc_1.learn.lockpick) == 1, "the chest teaches the lockpick")
	s.actors.pc_1.x = 6
	s.flags.door = true
	_do(s, "s1", {"t": "interact"})
	check(not bool(s.flags.door) and bool(s.flags.jam), "rank 3 jams the door it shuts")
	_do(s, "s1", {"t": "interact"})
	check(bool(s.flags.door) and not bool(s.flags.jam), "a hero can still open it")


func test_grow_empty_hands() -> void:
	var s := _grown_fight([["barbarian", "empty", 15, 0]], [[9, 5]])
	check(int(s.moves) == 4 + 1 + 1, "one more step than empty hands alone")
	s.actors.pc_1.x = 9
	s.actors.pc_1.y = 6
	s.actors.mob_minion.x = 10
	s.actors.mob_minion.y = 6
	var r := Rules.reach(s, "pc_1", 6)
	check(not r.has(Vector2i(10, 6)) and int(r.get(Vector2i(11, 6), 0)) == 2, "slips past the skeleton, never onto it")
	var v := Rules.view_for(s, "player", "s1")
	check(Rules.view_reach(v).keys().size() == r.keys().size() - 1 and Rules.view_reach(v).has(Vector2i(11, 6)), "the phone lights the same tiles the host allows")
	check(_do(s, "s1", {"t": "move", "to": [10, 6]}).ok == false and _do(s, "s1", {"t": "move", "to": [11, 6]}).ok, "and the host walks it")
	s.flags.fight = false
	check(int(Rules.reach(s, "pc_1", 2).get(Vector2i(9, 6), 99)) == 99, "only in a fight")
	s.flags.fight = true
	var hp := int(s.actors.pc_1.hp)
	_load_d20(s, 20)
	Rules._strike(s, "mob_minion", "pc_1")
	check(int(s.actors.pc_1.hp) == hp and _last_roll(s).label == "DODGED" and not bool(_last_roll(s).ok), "the first blow of the night is dodged, whatever the roll")
	_load_d20(s, 20)
	Rules._strike(s, "mob_minion", "pc_1")
	check(int(s.actors.pc_1.hp) < hp, "the second one lands")


func test_grow_guard() -> void:
	for look in [1, 2, 3]:
		var marks: int = [0, 8, 15][look - 1]
		var s := _grown_fight([["mage", "torch", 0, 0], ["knight", "blade", marks, 8 if look == 3 else 0]], [[9, 5], [9, 6]])
		s.actors.mob_minion.dn = 1
		s.actors.mob_minion.db = 7                                     # every hit is 8
		_load_d20(s, 18)
		Rules._strike(s, "mob_minion", "pc_1")
		var lost := [12 - int(s.actors.pc_1.hp), 12 - int(s.actors.pc_2.hp)]
		check(lost == [[8, 0], [4, 4], [4, 2]][look - 1], "look %d: a blow of 8 on the mage costs mage and knight %s" % [look, lost])
		s.actors.pc_2.hp = 2
		s.actors.pc_1.hp = 12
		_load_d20(s, 18)
		Rules._strike(s, "mob_minion", "pc_1")
		check(int(s.actors.pc_2.hp) >= 1 and (look == 3 or 12 - int(s.actors.pc_1.hp) == 8), "guarding never drops her: too much for her, and the mage takes it all")
		s.actors.pc_2.hp = 12
		s.actors.pc_2.y = 7
		s.actors.pc_2.x = 1
		s.actors.pc_1.hp = 12
		_load_d20(s, 18)
		Rules._strike(s, "mob_minion", "pc_1")
		check(int(s.actors.pc_1.hp) == 4 and int(s.actors.pc_2.hp) == 12, "from across the room she can't")


## Codex on PR #15: a full skill used up the doubling and then threw it away.
func test_grow_catching_up_past_a_full_skill() -> void:
	var a := {"cls": "knight", "hand": "blade", "rec": {"blade": 15}, "learn": {"blade": 1, "torch": 1}}
	var n := Growth.settle(a, 18, false)
	check(int(n.after.blade) == 15 and int(n.after.torch) == 2 and n.got == {"torch": 2} and bool(n.doubled), "the full skill doesn't eat the torch's double: %s" % [n.got])
	n = Growth.settle({"cls": "knight", "hand": "blade", "rec": {"blade": 15}, "learn": {"blade": 3}}, 40, false)
	check(n.got.is_empty() and not bool(n.doubled) and n.after == n.before, "nothing gained, so nothing was doubled")
	n = Growth.settle({"cls": "knight", "hand": "blade", "rec": {"blade": 14}, "learn": {"blade": 2, "torch": 1}}, 17, false)
	check(int(n.after.blade) == 15 and int(n.after.torch) == 2, "nearly full: one mark fits, and the double goes to the torch: %s" % [n.got])


func test_grow_spark() -> void:
	var s := _grown_fight([["mage", "torch", 8, 0]], [[10, 4]])
	s.actors.mob_minion.x = 10
	s.actors.mob_minion.y = 6
	var v := Rules.view_for(s, "player", "s1")
	check(Rules.context_action(v) == "spark:mob_minion", "the button offers the spark: %s" % Rules.context_action(v))
	s.actors.pc_1.db = 50                                             # a blow up close would show it
	_load_d20(s, 18)
	check(_do(s, "s1", {"t": "attack", "target": "mob_minion"}).ok, "and the host throws it")
	check(bool(_last_roll(s).get("far", false)) and int(_last_roll(s).dmg) in range(1, 7), "a d6, nothing added: %d" % int(_last_roll(s).dmg))
	check(_do(s, "s1", {"t": "attack", "target": "mob_minion"}).ok == false, "one a turn")
	for bad in [["a new mage", "mage", 0, [10, 4], [10, 6]], ["a knight", "knight", 8, [10, 4], [10, 6]], ["four tiles", "mage", 8, [8, 6], [12, 6]],
			["through the wall", "mage", 8, [6, 5], [8, 5]]]:
		s = _grown_fight([[bad[1], "torch", bad[2], 0]], [bad[3]])
		s.actors.mob_minion.x = bad[4][0]
		s.actors.mob_minion.y = bad[4][1]
		check(not Rules.context_action(Rules.view_for(s, "player", "s1")).begins_with("spark") and not _do(s, "s1", {"t": "attack", "target": "mob_minion"}).ok,
			"no spark: " + str(bad[0]))
	s = _grown_fight([["mage", "torch", 15, 8]], [[10, 4]])
	s.actors.mob_minion.y = 6
	_load_d20(s, 18)
	_do(s, "s1", {"t": "attack", "target": "mob_minion"})
	check(int(_last_roll(s).dmg) >= 3, "grand: as hard as a blow (d8 + 2)")


## Codex on PR #15: the phone asked this with its own view, which keeps the door in another place than the host does.
func test_grow_spark_through_the_door() -> void:
	var door: Vector2i = Rules.find_tiles("D")[0]
	for open in [true, false]:
		var s := _grown_fight([["mage", "torch", 8, 0]], [[door.x - 1, door.y]])
		s.actors.mob_minion.x = door.x + 1
		s.actors.mob_minion.y = door.y
		s.actors.mob_minion.seen = true
		s.flags.door = open
		var v := Rules.view_for(s, "player", "s1")
		if not v.actors.has("mob_minion"):                            # remembered from before the door shut
			v.actors["mob_minion"] = s.actors.mob_minion.duplicate(true)
		var says := Rules.hit_from(v, "pc_1", "mob_minion")
		check(says == ("far" if open else "") and says == Rules.hit_from(s, "pc_1", "mob_minion"),
			"door %s: the phone and the host agree: '%s'" % ["open" if open else "shut", says])


func test_grow_backstab() -> void:
	var worth := {}
	for look in [1, 2, 3]:
		for friend in [false, true]:
			var sum := 0
			for i in 60:
				var s := _grown_fight([["rogue", "torch", [0, 8, 15][look - 1], 8 if look == 3 else 0], ["mage", "torch", 0, 0]], [[9, 5], [10, 6] if friend else [1, 1]])
				s.rng = i * 104729
				s.actors.pc_1.hit = 100
				_do(s, "s1", {"t": "attack", "target": "mob_minion"})
				sum += int(_last_roll(s).dmg)
				if bool(_last_roll(s).ok):
					check(bool(_last_roll(s).get("backstab", false)) == (friend and look >= 2), "backstab only with a friend beside it, once seasoned")
			worth[[look, friend]] = sum
	check(worth[[1, true]] == worth[[1, false]] and worth[[2, true]] > worth[[2, false]] and worth[[3, true]] > worth[[2, true]], "harder with a friend, harder still when grand: %s" % [worth])


func test_grow_follow_through() -> void:
	var s := _grown_fight([["barbarian", "torch", 8, 0]], [[9, 5]])
	var other: Dictionary = s.actors.mob_minion.duplicate(true)
	other.id = "mob_two"
	other.x = 9
	other.y = 6
	s.actors["mob_two"] = other
	s.actors.mob_minion.hp = 1
	_load_d20(s, 18)
	_do(s, "s1", {"t": "attack", "target": "mob_minion"})
	check(not bool(s.actors.mob_minion.alive) and Rules.context_action(Rules.view_for(s, "player", "s1")) == "attack:mob_two", "a kill gives one more swing, and the button says so")
	var third: Dictionary = other.duplicate(true)
	third.id = "mob_three"
	third.x = 8
	third.y = 5
	s.actors["mob_three"] = third
	other.hp = 1
	_load_d20(s, 18)
	_do(s, "s1", {"t": "attack", "target": "mob_two"})
	check(not bool(other.alive) and not _do(s, "s1", {"t": "attack", "target": "mob_three"}).ok and bool(third.alive), "once a turn")
	for look in [2, 3]:
		s = _grown_fight([["barbarian", "torch", [8, 15][look - 2], 8 if look == 3 else 0]], [[9, 5]])
		_load_d20(s, 20)
		_do(s, "s1", {"t": "attack", "target": "mob_minion"})
		check(_do(s, "s1", {"t": "attack", "target": "mob_minion"}).ok == (look == 3), "a big hit gives it too, but only when grand (look %d)" % look)


## Codex on PR #15: the extra swing gave the whole action back, so a kill also bought a drink or another try at the chest.
func test_grow_follow_through_is_only_a_swing() -> void:
	for what in ["drink", "chest", "swing", "after a walk"]:
		var s := _grown_fight([["barbarian", "torch", 8, 0]], [[9, 5]])
		var far: Dictionary = s.actors.mob_minion.duplicate(true)
		far.id = "mob_two"
		far.x = 12
		far.y = 5
		s.actors["mob_two"] = far
		s.actors.mob_minion.hp = 1
		s.actors.pc_1.hp = 3
		s.actors.pc_1.inv.append("Healing draught")
		_load_d20(s, 18)
		_do(s, "s1", {"t": "attack", "target": "mob_minion"})
		check(not bool(s.actors.mob_minion.alive), what + ": the kill")
		var v := Rules.view_for(s, "player", "s1")
		match what:
			"drink":
				check(Rules.context_action(v) != "use", "the button doesn't offer a drink")
				check(not _do(s, "s1", {"t": "use"}).ok and int(s.actors.pc_1.hp) == 3 and s.actors.pc_1.inv.has("Healing draught"), "no drink with the extra swing")
			"chest":
				var chest: Vector2i = Rules.find_tiles("c")[0]
				for d in Rules.DIRS:
					if Rules.walkable(s, chest.x + d.x, chest.y + d.y):
						s.actors.pc_1.x = chest.x + d.x
						s.actors.pc_1.y = chest.y + d.y
				check(Rules.context_action(Rules.view_for(s, "player", "s1")) != "open", "the button doesn't offer the chest")
				check(not _do(s, "s1", {"t": "open"}).ok and not bool(s.flags.chest), "nor the chest")
			_:
				if what == "after a walk":
					s = JSON.parse_string(JSON.stringify(s))               # a table put to sleep between the two swings
				s.actors.mob_two.x = 10
				_load_d20(s, 18)
				check(_do(s, "s1", {"t": "attack", "target": "mob_two"}).ok, "a second blow is still his")
				check(not _do(s, "s1", {"t": "attack", "target": "mob_two"}).ok, "and it's used up")
	var t := _grown_fight([["barbarian", "torch", 8, 0], ["knight", "blade", 0, 0]], [[9, 5], [8, 6]])
	var left: Dictionary = t.actors.mob_minion.duplicate(true)
	left.id = "mob_two"
	left.x = 12
	t.actors["mob_two"] = left
	t.actors.mob_minion.hp = 1
	_load_d20(t, 18)
	_do(t, "s1", {"t": "attack", "target": "mob_minion"})
	_do(t, "s1", {"t": "end"})
	t.actors.mob_two.x = 9
	t.actors.mob_two.y = 6
	t.actors.pc_2.hp = 3
	t.actors.pc_2.inv.append("Healing draught")
	check(_do(t, "s2", {"t": "use"}).ok, "the next hero drinks")
	check(not _do(t, "s2", {"t": "attack", "target": "mob_two"}).ok, "a swing he didn't take isn't handed to the next hero")


func test_grow_second_verse() -> void:
	for look in [1, 2, 3]:
		var s := _grown_fight([["bard", "torch", [0, 8, 15][look - 1], 8 if look == 3 else 0], ["knight", "blade", 0, 0]], [[8, 6], [9, 6]])
		s.actors.mob_minion.x = 12
		_do(s, "s1", {"t": "song"})
		check(int(s.actors.pc_2.inspired) == (3 if look == 3 else 2), "look %d: +%d" % [look, int(s.actors.pc_2.inspired)])
		_do(s, "s1", {"t": "end"})
		check(int(s.moves) == (4 if look == 1 else 5), "look %d: the knight's next turn has %d steps" % [look, int(s.moves)])
		_do(s, "s2", {"t": "end"})
		Rules.mob_step(s)
		_do(s, "s1", {"t": "end"})
		check(int(s.moves) == 4, "one turn only")


func test_grow_the_cellar_answers() -> void:
	var hp := {}
	for marks in [0, 15]:
		var s := Rules.new_state(9)
		for i in 2:
			Rules.add_hero(s, "s%d" % (i + 1), "", {"knight": {"blade": marks, "torch": marks}, "mage": {"blade": marks, "torch": marks}})
		Rules.apply(s, {"seat": "s1", "role": "player", "host": true}, {"t": "start"})
		check(int(s.actors.mob_minion.hp) == 7, "nothing changes until everyone has chosen what to carry")
		for i in 2:
			_do(s, "s%d" % (i + 1), {"t": "hand", "item": "blade"})
		hp[marks] = [int(s.actors.mob_minion.hp), int(s.actors.mob_warrior.hp)]
		check((int(s.tough) > 0) == (marks > 0), "tough: %d" % int(s.tough))
	check(hp[0] == [7, 12] and hp[15][0] > 7 and hp[15][1] > 12, "new heroes meet today's skeletons, grown ones tougher ones: %s" % [hp])


func test_grow_a_shut_door_and_a_jam() -> void:
	for t in [[0, false, false], [3, false, true], [3, true, false]]:
		var s := _grown_fight([["rogue", "lockpick", 0, 0]], [[3, 2]])
		s.tough = t[0]
		s.flags.jam = t[1]
		s.actors.mob_minion.x = 9
		s.actors.mob_minion.y = 2
		s.turn = 1
		Rules.mob_step(s)
		check(bool(s.flags.door) == t[2], "toughness %d, jammed %s: the skeleton %s the door" % [t[0], t[1], "opens" if t[2] else "stops at"])
		check(int(s.actors.pc_1.hp) == 12 and Rules.active(s) == "pc_1", "and that was its turn")


func test_grow_one_mark_from_a_human_dm() -> void:
	var rig := Rig.new(3107)
	var dm: RefCounted = rig.join("dm", "Dee")
	var a: RefCounted = rig.join("player", "Ann")
	var b: RefCounted = rig.join("player", "Bo")
	dm.act({"t": "mark", "to": a.seat})
	check(not bool(rig.table.state.get("dm_marked", false)), "not in the lobby")
	dm.act({"t": "start"})
	a.act({"t": "hand", "item": "lockpick"})
	b.act({"t": "hand", "item": "blade"})
	b.act({"t": "mark", "to": b.seat})
	check(not bool(rig.table.state.get("dm_marked", false)), "a player can't")
	dm.act({"t": "mark", "to": a.seat})
	dm.act({"t": "mark", "to": b.seat})
	check(bool(dm.view.dm_marked) and str(rig.table.state.actors[str(a.view.you)].dm_mark) == "lockpick" and str(rig.table.state.actors[str(b.view.you)].get("dm_mark", "")) == "",
		"one a night, for what that hero carries")


## Whole nights through the phones: each phone keeps its own hero, hears about nobody else's, and sits down
## with it the next night.
func test_grow_night_after_night() -> void:
	var kept := [{}, {}]
	var looks := 0
	for n in 12:
		var rig := Rig.new(500 + n * 3)
		var cs := []
		for i in 2:
			var c: RefCounted = Client.new()
			c.persist = false
			c.heroes = kept[i].duplicate(true)
			c.grew.connect(func(cls: String, rec: Dictionary): kept[i][cls] = Growth.merge(kept[i].get(cls, {}), rec))
			c.role = "player"
			c.player_name = ["Ann", "Bo"][i]
			rig.clients.append(c)
			rig.online[i] = true
			c.send.connect(func(m: Dictionary): rig.table.handle(i, JSON.parse_string(JSON.stringify(m))))
			c.hello()
			cs.append(c)
		var had: Array = kept.map(func(k): return Growth.total(k.values()[0]) if not k.is_empty() else 0)
		cs[0].act({"t": "start"})
		rig.play()
		check(str(rig.table.state.phase) == "ended", "night %d ends" % (n + 1))
		for i in 2:
			check(kept[i].size() == 1 and Growth.total(kept[i].values()[0]) >= had[i], "phone %d keeps one hero, never with less" % i)
			check(str(cs[i].view.grow.get("cls", "")) == str(kept[i].keys()[0]), "and its card is its own")
			looks = maxi(looks, Growth.look(kept[i].values()[0]))
	check(looks >= 2, "a dozen nights make a seasoned hero")


func test_grow_lasts_through_a_handoff_and_an_old_table() -> void:
	var rig := Rig.new(3110)
	var a: RefCounted = rig.join("player", "Ann")
	a.act({"t": "start"})
	a.act({"t": "hand", "item": "blade"})
	rig.table.state.actors[str(a.view.you)].learn = {"blade": 2, "torch": 1}
	var back: RefCounted = Table.restore(JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(rig.table.snapshot())))))
	check(back.state.actors[str(a.view.you)].learn == {"blade": 2, "torch": 1}, "tonight's marks move to the new host")
	var old: Dictionary = back.state                                  # a night saved by a build from before growth
	for k in ["recs", "tough", "growth", "again"]:
		old.erase(k)
	for id in old.actors:
		for k in ["rec", "g", "learn", "step_up"]:
			old.actors[id].erase(k)
	for k in ["spark_range", "spark_sides", "backstab_sides", "backstab_sides_grand", "guard_less", "tough_hp_pct", "door_at"]:
		old.cfg.erase(k)
	var r2 := Rig.new(1)
	r2.table = back
	r2.table.outbox.connect(r2._deliver)
	var again: RefCounted = r2.join("player", "Ann", a.token)
	r2.play()
	check(str(back.state.phase) == "ended" and again.view.grow.has("after"), "it plays on to its end, and that night counts")


func test_grow_the_phone_keeps_heroes_in_its_profile() -> void:
	var save: Node = load("res://scripts/save_game.gd").new()
	save.name = "Save"
	save.path = "user://test_grow_run.json"
	save.profile_path = "user://test_grow_profile.json"
	var had := root.get_node_or_null("Save")
	if had != null:
		had.name = "SaveAway"
	root.add_child(save)
	save.write_profile({"stars": 3})
	var net: Node = Net.new()
	root.add_child(net)
	net.keep_hero("mage", {"torch": 4})
	net.keep_hero("mage", {"torch": 2, "blade": 1})
	net.keep_hero("lamplighter", {"torch": 4})
	var p: Dictionary = save.read_profile()
	check(int(p.get("stars", 0)) == 3 and Growth.clean(p.heroes, ["mage", "lamplighter"]) == {"mage": {"blade": 1, "torch": 4, "lockpick": 0, "empty": 0}}, "kept beside what was there: %s" % [p.get("heroes")])
	save.clear()
	net._own_heroes(net.client)
	check(int(net.client.heroes.mage.torch) == 4, "a finished run clears the run, not the heroes")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.profile_path))
	net.free()
	save.free()
	if had != null:
		had.name = "Save"


func test_grow_the_card_says_it() -> void:
	var n := Growth.settle({"cls": "knight", "hand": "blade", "rec": {"blade": 6, "torch": 2}, "learn": {"blade": 3, "torch": 1}}, 8, false)
	var news := HeroGrowth.news(n)
	check(news.size() == 3 and news[0].begins_with("New move, GUARD:") and news[1] == "Blade rank 2: +1 damage." and news[2].begins_with("Torch rank 1:"), "the move first, then the ranks: %s" % [news])
	check("keep half" in HeroGrowth.notes(Growth.settle({"cls": "mage", "hand": "torch", "learn": {"torch": 2}}, 0, true)), "a lost night says you keep half")
	check("twice as fast" in HeroGrowth.notes(Growth.settle({"cls": "mage", "hand": "torch", "learn": {"torch": 2}}, 9, false)), "a newer hero is told why")
	check(HeroGrowth.lobby_line(Rules.hero_info("knight"), Growth.shown({})) == "Plate and a sword. Grows into GUARD.", "the lobby says what a new hero can become")
	check(HeroGrowth.lobby_line(Rules.hero_info("mage"), Growth.shown({"torch": 8})) == "Robe and staff. SEASONED: Torch 2. SPARK.", "and what a grown one is: " + HeroGrowth.lobby_line(Rules.hero_info("mage"), Growth.shown({"torch": 8})))
	for cls in Growth.MOVES:
		for w in Growth.MOVES[cls]:
			check(not "\u2014" in w and w.length() < 90, "short words: " + w)


func test_rnd_host_serves_imported_browser_splash() -> void:
	# Android exports the splash as an imported texture, without the original PNG.
	var http := preload("res://scripts/rnd_http.gd").new()
	http.root = "res://tests/virtual_webclient"
	var image := Image.create(3, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.CORAL)
	var texture := ImageTexture.create_from_image(image)
	texture.take_over_path(http.root + "/index.png")
	var reply: PackedByteArray = http._respond("GET /index.png HTTP/1.1\r\n\r\n")
	var header: PackedByteArray = http._respond("HEAD /index.png HTTP/1.1\r\n\r\n")
	check(header.get_string_from_ascii().begins_with("HTTP/1.1 200 OK\r\nContent-Type: image/png"), "Android guest splash is available")
	var decoded := Image.new()
	check(reply.size() > header.size() and decoded.load_png_from_buffer(reply.slice(header.size())) == OK and decoded.get_size() == image.get_size(), "GET contains the PNG described by HEAD")
	check(http._respond("GET /../index.png HTTP/1.1").get_string_from_ascii().begins_with("HTTP/1.1 400"), "an invalid path stays invalid")


func test_rnd_local_links_are_bound_to_their_table() -> void:
	var table := Table.open(55)
	table.session = "new234"
	var guest := Client.new()
	guest.persist = false
	guest.session = "old234"
	guest.token = "old-seat"
	guest.act({"t": "pick", "cls": "mage"})
	var sent := []
	var replies := []
	guest.send.connect(func(msg: Dictionary): sent.append(msg))
	table.outbox.connect(func(_peer: int, msg: Dictionary): replies.append(msg))
	guest.hello()
	table.handle(1, sent[0])
	check(replies[0].t == "refused" and table.seats.is_empty(), "an old QR cannot seat a player at a new table on the same port")
	# A guest may reconnect to an older build that does not check the session.
	guest.on_msg({"t": "welcome", "session": table.session, "seat": "s1", "token": "other", "role": "player"})
	guest.on_msg({"t": "view", "v": {"role": "player", "you": "pc_1"}})
	check(guest.token == "old-seat" and guest.view.is_empty() and sent.size() == 1, "a mismatched welcome cannot replace the key, reveal a view or replay an action")
	var current: Dictionary = sent[0].duplicate()
	current["session"] = table.session
	table.handle(2, current)
	check(table.seat_of(2) != "", "a current link joins normally")
	current.erase("session")
	current.role = "tv"
	table.handle(3, current)
	check(table.seat_of(3) != "", "older clients without a session can still join")


func test_rnd_local_link_requires_both_listeners() -> void:
	var net := Net.new()
	net.lan_ip_override = "192.168.43.1"
	net.table = Table.open(56)
	net.host = Net.Host.new()
	net.host.http.port = 8377
	check(net.join_url().is_empty(), "no QR without a socket listener")
	net.host.ws_port = 8378
	check(net.join_url() == "http://192.168.43.1:8377/?s=%s&w=8378" % net.table.session, "the QR names the actual table and both listeners")
	net.host.http.port = 0
	check(net.join_url().is_empty(), "no QR without the browser server")
	net.host.free()
	net.free()


func test_rnd_local_join_sends_scanned_session() -> void:
	# Read the first hello on the wire, before any welcome can supply a session.
	var listener := TCPServer.new()
	if listener.listen(0, "127.0.0.1") != OK:
		check(false, "loopback listener for local join")
		return
	var net := Net.new()
	root.add_child(net)
	net.join("127.0.0.1", listener.get_local_port(), "player", "Guest", "old234")
	net.client.persist = false
	var ws := WebSocketPeer.new()
	var hello := {}
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		await process_frame
		if listener.is_connection_available():
			if ws.accept_stream(listener.take_connection()) != OK:
				break
		ws.poll()
		if ws.get_available_packet_count() > 0:
			hello = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			break
	check(hello.get("t") == "hello" and hello.get("session") == "old234", "Net.join sends the scanned session on the first hello")
	var replacement := Table.open(4)
	replacement.session = "new234"
	replacement.handle(1, hello)
	check(replacement.seats.is_empty(), "the scanned link cannot leave a ghost seat at the new table")
	net.stop()
	net.free()
	ws.close()
	listener.stop()


func test_rnd_replacement_keeps_guest_ending_and_marks() -> void:
	await _check_replacement(true)


func test_rnd_replacement_blocks_unfinished_guest() -> void:
	await _check_replacement(false)


func _check_replacement(finished: bool) -> void:
	var net: Node = root.get_node("Net")
	var rig := Rig.new(3)
	net.mode = "guest"
	net.my_role = "player"
	net.client = rig.join("player", "Guest")
	net.client.act({"t": "start"})
	net.client.act({"t": "hand", "item": "torch"})
	net.client.act({"t": "listen"})
	if finished:
		net.client.view.phase = "ended"
		net.client.view.ending = "fallen"
		net.client.view.grow = Growth.settle({"cls": "mage", "hand": "torch", "learn": {"torch": 2}}, 0, true)
	var game := Game.new()
	game.size = Vector2(1170, 540)
	root.add_child(game)
	if not finished:
		check(game.view.phase == "explore", "the guest is still playing")
		game.pause()
	var old: Control = game.sheet_box.get_meta("sheet")
	var marks := old.find_child("Night", true, false)
	if finished:
		net.status = "refused"
		net.refusal = Guest.OVER
		net.status_changed.emit()
		await process_frame
		check(is_instance_valid(old) and old.is_visible_in_tree(), "ordinary table closure keeps the ending")
	var replacement := Table.open(4)
	replacement.outbox.connect(func(_peer: int, msg: Dictionary): net.client.on_msg(msg))
	net.client.refused.connect(func(why: String):
		net.status = "refused"
		net.refusal = why
		net.status_changed.emit())
	replacement.handle(1, {"t": "hello", "session": "expired"})
	net.status_changed.emit()
	await process_frame
	await process_frame
	var front: Control = game.sheet_box.get_meta("sheet")
	var notices := 0
	for label in front.find_children("*", "Label", true, false):
		if label.text == net.refusal and label.text.contains("Scan") and label.is_visible_in_tree():
			notices += 1
	if finished:
		check(is_instance_valid(old) and front == old, "PLAY AGAIN keeps the guest ending sheet")
		check(is_instance_valid(marks) and marks.is_visible_in_tree() and front.is_ancestor_of(marks), "earned marks remain on the same card")
	else:
		check(not is_instance_valid(old) and game.over, "a stale in-play seat gets a blocking sheet instead of resume")
	check(notices == 1 and get_nodes_in_group("sheet").size() == 1, "one rescan line even after another status signal")
	check(front == game.get_child(-1) and front.mouse_filter == Control.MOUSE_FILTER_STOP, "notice above the old table")
	var buttons := front.find_children("*", "Button", true, false)
	check(buttons.size() == 1 and buttons[0].text == "Title" and net.status == "refused" and replacement.seats.is_empty(), "only an exit, no automatic rejoin")
	game.free()
	net.stop()
	for voice in root.get_node("Audio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
	await create_timer(0.1).timeout


## The two projected heads in the 844 x 390 spectator capture, in the game's canvas units.
class SpectatorRoom extends Node3D:
	var mode := "fp"
	var watch := "host"
	var hurt := 0.0
	var deck := 0.0
	var inset := Rect2()
	var points := {"one": Vector2(693, 204), "two": Vector2(737, 204)}

	func screen_of_actor(id: String) -> Vector2:
		return points[id]


func test_rnd_spectator_can_read_both_skeleton_names() -> void:
	var net: Node = root.get_node("Net")
	net.mode = "guest"
	net.my_role = "player"
	var game := Game.new()
	game.size = Vector2(1170, 540)
	root.add_child(game)
	game.set_process(false)
	var room := SpectatorRoom.new()
	game.rv = room
	game.view = {"phase": "fight", "active": "host", "you": "guest", "actors": {
		"one": {"kind": "mob", "name": "Skeleton", "alive": true},
		"two": {"kind": "mob", "name": "Skeleton Warrior", "alive": true}}}
	game._refresh_tags()
	await process_frame
	var a: Label = game._tags.one
	var b: Label = game._tags.two
	game._process(0.0)
	check(a.visible and b.visible and not a.get_rect().grow(6).intersects(b.get_rect().grow(6)), "both skeleton labels and outlines clear")
	check(a.mouse_filter == Control.MOUSE_FILTER_IGNORE and b.mouse_filter == Control.MOUSE_FILTER_IGNORE, "labels cannot take a tap")
	room.watch = "guest"
	game._process(0.0)
	check(b.position.is_equal_approx(room.points.two - Vector2(b.size.x * 0.5, b.size.y)), "on-turn projection unchanged")
	room.watch = "host"
	room.points.two = Vector2(940, 204)
	game._process(0.0)
	check(b.position.is_equal_approx(room.points.two - Vector2(b.size.x * 0.5, b.size.y)), "separated label returns to its actor")
	room.points.one = Vector2(-999, -999)
	game._process(0.0)
	check(not a.visible, "behind the spectator stays hidden")
	game.free()
	room.free()
	net.stop()
	for voice in root.get_node("Audio").get_children():
		if voice is AudioStreamPlayer:
			voice.stop()
	await create_timer(0.1).timeout


## The phone's home screen shows the game's own picture (Duff, Jan 1 2027, from the icon sheet: "2, 7 and 10"). Leave one of these out
## and the export quietly cuts up the square project icon, and ships the engine's robot as the one-colour version.
func test_the_app_has_its_own_icon() -> void:
	var presets := ConfigFile.new()
	check(presets.load("res://export_presets.cfg") == OK, "export presets open")
	var art := {}
	for want in [["main_192x192", 192], ["adaptive_foreground_432x432", 432], ["adaptive_background_432x432", 432], ["adaptive_monochrome_432x432", 432]]:
		var path := str(presets.get_value("preset.0.options", "launcher_icons/" + want[0], ""))
		var image := Image.new()
		var read := path != "" and image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK
		check(read, "%s has a picture: '%s'" % [want[0], path])
		if not read: continue
		check(image.get_size() == Vector2i(want[1], want[1]), "%s is %s" % [want[0], image.get_size()])
		art[want[0]] = image
	check(str(ProjectSettings.get_setting("application/config/icon")) == str(presets.get_value("preset.0.options", "launcher_icons/main_192x192", "none")), "the browser tab shows the same one")
	if art.size() < 4: return
	check(art["adaptive_background_432x432"].detect_alpha() == Image.ALPHA_NONE, "the back layer fills the whole shape")
	# Phones show the middle two thirds, in a shape of their own. A blank or solid one-colour layer shows up as a plain disc.
	for layer in ["adaptive_foreground_432x432", "adaptive_monochrome_432x432"]:
		var solid := 0
		for y in range(72, 360, 4):
			for x in range(72, 360, 4):
				if art[layer].get_pixel(x, y).a > 0.5: solid += 1
		var part := solid / 5184.0
		check(part > 0.10 and part < 0.90, "%s draws something: %.0f%% of what shows is solid" % [layer, part * 100.0])
