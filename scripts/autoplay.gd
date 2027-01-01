extends Node
## Autoload "Autoplay": a bot that plays the whole flow with real taps and saves screenshots.
## Off unless the game is started with `-- --autoplay`. Run it (needs a screen, so xvfb):
##   tools/autoplay.sh            -> docs/renders/flow_*.png, prints one PASS line per check
## It ends with "AUTOPLAY PASS" or "AUTOPLAY FAIL <step>"; CI fails without the PASS or on any FAIL line.
## Uses its own settings/save folder (XDG_DATA_HOME in the script), never the player's.
##
## When the game grows, extend `_run()`: drive the real game the way a player would, and add a
## PASS line for each thing that must keep working.

var shots := ""
var clip := ""                          # --clip=DIR: save a gameplay clip's frames there
const CLIP_SECS := 15.0                 # widescreen, like the game
var failed := false
const HeroTile = preload("res://scripts/hero_tile.gd")
const UI = preload("res://scripts/ui.gd")
const Rules = preload("res://scripts/rnd_rules.gd")
const Growth = preload("res://scripts/rnd_growth.gd")
const Bot = preload("res://scripts/rnd_bot.gd")
const Table = preload("res://scripts/rnd_table.gd")
const Host = preload("res://scripts/rnd_host.gd")
const Guest = preload("res://scripts/rnd_guest.gd")
const Client = preload("res://scripts/rnd_client.gd")
const NetScript = preload("res://scripts/rnd_net.gd")
const Relay = preload("res://scripts/rnd_relay.gd")
var _start_ms := 0                      # when game code first runs (engine/driver start-up excluded)


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	if not "--autoplay" in OS.get_cmdline_user_args():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--cold-"):                              # tools/web_cold_close.py
				get_parent().add_child.call_deferred(load("res://scripts/cold_close.gd").new())
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
		if a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	# 900 s: the painted room takes a software renderer (CI, sandboxes) about 90 ms a frame where the KayKit room took 32, and remote play adds its own checks.
	get_tree().create_timer(900.0).timeout.connect(func(): _fail("timeout"))
	_run.call_deferred()


# ---------------------------------------------------------------- the run

func _run() -> void:
	await _wait_scene("Boot")
	# Disable the timer in this run so only the tap can dismiss the card.
	get_tree().current_scene.get_node("StudioSplash/DisplayTimer").stop()
	await _shot("studio_splash")
	await _click("Skip splash")
	_check(_find("Skip splash") == null, "STUDIO SPLASH PASS (Skip splash dismisses the publisher card)")
	await _wait_scene("Intro")
	var intro_ms := Time.get_ticks_msec()
	await _frames(10)
	_shot("intro")
	var skip_ms := Time.get_ticks_msec()
	await _click("SKIP")
	await _wait_scene("Title")
	# Game start -> intro on screen, plus SKIP -> title. Driver start-up (10 s of ALSA/llvmpipe on a CI
	# box, not a phone) and the bot's own frames and screenshot don't count.
	var boot_ms := (intro_ms - _start_ms) + (Time.get_ticks_msec() - skip_ms)
	_check(boot_ms < 10000, "BOOT PASS (title ready %.1f s after game start)" % (boot_ms / 1000.0))
	# Quality tier: picked on first launch and saved; LOW really lowers; then HIGH for the checks below.
	var Q = preload("res://scripts/quality.gd")
	var st: Node = get_node("/root/Settings")
	var picked: int = st.get_value("tier")
	Q.apply(get_tree(), 0)
	var low_ok: bool = st.get_value("low_graphics") and is_equal_approx(get_tree().root.scaling_3d_scale, 0.7)
	Q.apply(get_tree(), 2)
	var high_ok: bool = not st.get_value("low_graphics") and is_equal_approx(get_tree().root.scaling_3d_scale, 1.0)
	_check(picked >= 0 and Q.last_ms > 0.0 and low_ok and high_ok,
		"TIER PASS (first launch picked %s, test frame %.1f ms; LOW and HIGH apply)" % [Q.NAMES[maxi(picked, 0)], Q.last_ms])
	await _frames(10)
	_shot("title")
	_check(_find("CONTINUE") == null, "TITLE PASS (no save yet)")
	var backdrop := get_tree().current_scene.get_node_or_null("Backdrop") as Node3D
	var yaw0: float = backdrop.cam.rotation.y if backdrop != null else 0.0
	await _frames(20)
	_check(backdrop != null and backdrop.mode == "show" and backdrop._torches.size() >= 5 and absf(backdrop.cam.rotation.y - yaw0) > 0.0001
		and _find("PLAY SOLO") != null and _find("PLAY SOLO").get_global_rect().position.x > get_tree().current_scene.size.x * 0.5,
		"TITLE ROOM PASS (the cellar is behind the menu: %d lanterns lit, the view drifting, the menu under the right thumb)" % (backdrop._torches.size() if backdrop != null else 0))
	var logo := get_tree().current_scene.find_child("GameName", true, false) as TextureRect
	_check(logo != null and logo.is_visible_in_tree() and logo.texture != null and preload("res://scripts/config.gd").game_title() == "Who Brought the Torch?",
		"LOGO PASS (%s: its logo is on the title, %d x %d)" % [preload("res://scripts/config.gd").game_title(), logo.size.x if logo != null else 0.0, logo.size.y if logo != null else 0.0])
	if "--only-remote" in OS.get_cmdline_user_args():              # dev shortcut: just the slice-2 checks
		await _remote_checks()
		print("REMOTE CHECKS DONE" if not failed else "REMOTE CHECKS FAILED")
		get_tree().quit(1 if failed else 0)
		return
	if "--only-moves" in OS.get_cmdline_user_args():               # dev shortcut: just the 3D character checks
		await _character_checks()
		print("MOVE CHECKS DONE" if not failed else "MOVE CHECKS FAILED")
		get_tree().quit(1 if failed else 0)
		return
	if "--only-table" in OS.get_cmdline_user_args():               # dev shortcut: just the table checks
		await _table_checks()
		print("TABLE CHECKS DONE" if not failed else "TABLE CHECKS FAILED")
		get_tree().quit(1 if failed else 0)
		return
	await _click("SETTINGS")
	await _click("CREDITS")
	_check(_has_label("Published by 3 Eyed Fox Studios"), "PUBLISHER CREDITS PASS")
	await _click("DONE")
	await _click("DONE")
	# ---- SOLO: one phone, robot dungeon master, no network at all.
	get_node("/root/Net").next_seed = 20261220                    # a repeatable table for the bot's run
	await _click("PLAY SOLO")
	await _frames(5)
	_shot("solo_pick_dm")
	await _click("WHISPERING TORCH")
	# Why (Nov 24 review): Game loads in the background with the title still current; that counts as play.
	var upd: Node = get_node("/root/Updater")
	var mid_load: bool = not get_node("/root/Loader").busy() or upd._in_play()
	await _wait_scene("Game")
	var game := get_tree().current_scene
	var net: Node = get_node("/root/Net")
	# Why (Nov 23 review): the open-app update poll must never cover live play.
	var mine: int = upd.my_code
	upd.my_code = 4
	upd._on_version(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"code": 5}'.to_utf8_buffer())
	var quiet: bool = upd._in_play() and upd.box == null
	# Close the offer the way Android back does (free the sheet): the build must stay put off.
	upd.new_code = 5
	upd._offer()
	var opened: bool = upd.box != null
	upd.UI.close_sheet(upd.box)
	await get_tree().process_frame
	var held: bool = opened and upd.box == null and upd.dismissed == 5 \
		and not upd.should_offer(5, 4, upd.dismissed) and upd.should_offer(6, 4, upd.dismissed)
	# A sheet already up when Game enters is withdrawn, without counting as LATER.
	upd.dismissed = 0
	upd._offer()
	upd._on_scene_changed()
	await get_tree().process_frame
	var withdrawn: bool = upd.box == null and upd.dismissed == 0
	upd.my_code = mine
	upd.new_code = 0
	upd.dismissed = 0
	_check(quiet and held and mid_load and withdrawn, "UPDATER QUIET PASS (no sheet mid-load or mid-play; one already up leaves when Game enters; back on the offer holds that build)")
	var ld: Node = get_node("/root/Loader")
	_check(ld.loads >= 2 and not ld.busy(), "LOAD PASS (%d scenes loaded in the background, %d frames drawn meanwhile)" % [ld.loads, ld.frames_while_loading])
	_check(net.mode == "solo" and net.host == null and net.guest == null,
		"SOLO OFFLINE PASS (the table runs inside the app: no server, no socket, no account)")
	await _frames(15)
	if "--only-wide" in OS.get_cmdline_user_args():                # dev shortcut: just the widescreen checks
		await _click("START")
		await _frames(10)
		await _click("TORCH")
		await _frames(15)
		await _click("ROLL d20")
		await _until(func(): return game._dice_left <= 0.0, 6.0)
		if "--touch-only" in OS.get_cmdline_user_args():
			get_node("/root/Net").table.state.moves = 0            # as the full run leaves it
			await _touch_checks(game)
			print("TOUCH CHECKS DONE" if not failed else "TOUCH CHECKS FAILED")
			get_tree().quit(1 if failed else 0)
			return
		await _wide_checks(game)
		await _touch_checks(game)
		print("WIDE CHECKS DONE" if not failed else "WIDE CHECKS FAILED")
		get_tree().quit(1 if failed else 0)
		return
	_shot("solo_lobby")
	await _click("START")
	await _frames(10)
	var me: String = game.me()
	var secret := game.find_child("Secret", true, false) as Label
	_check(str(game.view.phase) == "opening" and secret != null and secret.text.length() > 10,
		"SECRET CARD PASS (one private line on the phone before turn 1)")
	_shot("opening_hand")
	await _click("TORCH")
	await _frames(15)
	var said := 0
	var longest := 0
	for e in game.view.log:
		if str(e.kind) == "say":
			said += 1
			longest = maxi(longest, str(e.text).length())
	_check(str(game.view.phase) == "explore" and said == 3 and longest <= 90 and str(game.view.actors[me].hand) == "torch",
		"OPENING PASS (hand picked; the robot DM opens with %d short lines, longest %d characters)" % [said, longest])
	_check(_offline_shown(game) and not bool(game.view.live), "OFFLINE DM PASS (no server on this phone: the story card says whose words these are)")
	_check(game.rv.mode == "fp" and game.rv.watch == me, "FIRST PERSON PASS (the view is through your own hero's eyes)")
	var whispered: bool = game.aside.is_visible_in_tree() and game.aside_label.text == "Whispered to you" and game.whisper_label.text != ""
	await _click("ROLL d20")
	await _frames(10)
	_check(whispered and game.letter.is_visible_in_tree() and not game.whisper_label.is_visible_in_tree() and "\"kind\":\"whisper\"" in JSON.stringify(game.view.log),
		"WHISPER GONE PASS (the opening whisper leaves the story card with the next public line, and stays in this phone's log)")
	_check(bool(game.view.first_roll) and game.dice_box.visible, "FIRST ROLL PASS (a live d20 on the phone before any walking)")
	var rolled := 0
	for e in game.view.log:
		if not e.roll.is_empty():
			rolled = int(e.roll.raw)
	await _until(func(): return game._die_spin <= 0.0, 2.0)
	_check(rolled > 0 and game.die_face.text == str(rolled) and game.dice_label.text.contains("LISTEN"),
		"DICE PASS (the die face tumbled and landed on the %d the host rolled; the strip says what it meant)" % rolled)
	_shot("first_roll")
	# First person, held sideways: your sword and lantern are in view between the thumbs, and the room fills the screen.
	var hands: Node3D = game.rv._vm
	var ahead_px: Vector2 = game.rv.screen_of_cell(Vector2i(int(game.view.actors[me].x), int(game.view.actors[me].y)) + Rules.DIRS[int(game.view.actors[me].f)])
	_check(hands != null and game.rv._vm_right.get_child_count() == 2 and (game.rv._vm_right.get_child(0) as MeshInstance3D).mesh != null
		and (game.rv._vm_right.get_child(1) as MeshInstance3D).mesh.resource_path.contains("fist_knight") and game.rv._vm_left.get_child_count() >= 3,
		"HANDS PASS (first person shows what you hold: the knight's own fist round the sword, and round a lit lantern on the left)")
	var blade_px: Vector2 = game.rv.cam.unproject_position(game.rv._vm_right.global_transform * Vector3(0, 0.2, 0))
	var lamp_px: Vector2 = game.rv.cam.unproject_position(game.rv._vm_left.global_transform * Vector3(0, 0.1, 0))
	var clear: bool = game.corners.size() == 2
	var reach_in := 0.0
	for c: Control in game.corners:
		var r := c.get_global_rect()
		for p in [ahead_px, blade_px, lamp_px]:
			clear = clear and not r.grow(4.0).has_point(p)
		reach_in = maxf(reach_in, minf(r.end.x, game.size.x - r.position.x))
		clear = clear and r.position.y > game.size.y * 0.5 and r.end.y <= game.size.y
	_check(clear and reach_in < game.size.x * 0.34 and game.rv.deck == 0.0,
		"THUMBS PASS (the controls sit in the two lower corners, %d units in at most of %d; the tile ahead, the blade and the lantern are clear of them)" % [int(reach_in), int(game.size.x)])
	# A tap must land on the tile it is drawn on.
	var back: Vector2i = game.rv.cell_at(ahead_px)
	_check(back == Vector2i(int(game.view.actors[me].x), int(game.view.actors[me].y)) + Rules.DIRS[int(game.view.actors[me].f)],
		"TAP AIM PASS (a tap on the tile ahead reads back as that tile: %s)" % str(back))
	# Tap-to-move in first person: tap the lit tile straight ahead.
	var hero: Dictionary = game.view.actors[me]
	var steps0: int = int(game.view.moves)
	var ahead := Vector2i(int(hero.x) + 1, int(hero.y))
	await _tap_at(game.rv.screen_of_cell(ahead))
	await _settle(game)
	_check(int(game.view.actors[me].x) == ahead.x and int(game.view.moves) == steps0 - 1,
		"TAP MOVE PASS (tapped the tile ahead in first person: hero walked 1 step, %d left)" % int(game.view.moves))
	_shot("first_person")
	# One tap to the overhead squad map, and walking from there.
	await _click("MAP")
	await _frames(20)
	_check(game.rv.mode == "top" and game.map_open, "MAP PASS (one tap flips to the overhead squad map)")
	var reach: Dictionary = Rules.view_reach(game.view)
	var far := Vector2i(-1, -1)
	for c in reach:
		if far.x < 0 or int(reach[c]) > int(reach[far]):
			far = c
	_shot("squad_map")
	await _tap_at(game.rv.screen_of_cell(far))
	await _settle(game)
	_check(far.x >= 0 and Vector2i(int(game.view.actors[me].x), int(game.view.actors[me].y)) == far,
		"MAP MOVE PASS (tapped a lit tile on the map: hero walked there)")
	await _click("EYES")
	await _frames(10)
	await _click("SHEET")
	await _frames(5)
	_check(_has_label(str(game.view.actors[me].secret)) and _fact(game, "Bag") == "Torch", "SHEET PASS (own health, bag and secret card)")
	_shot("sheet")
	await _click("CLOSE")
	await _wide_checks(game)
	await _touch_checks(game)
	# Sound: play made noise, and nothing the game asked for was missing (placeholder .wav or real .ogg/.mp3).
	var aud: Node = get_node("/root/Audio")
	_check(aud.played.size() > 0 and aud.missing.is_empty(),
		"AUDIO PASS (%d sounds played, none missing%s)" % [aud.played.size(), "" if aud.missing.is_empty() else ": " + ", ".join(aud.missing)])
	var bat: Node = get_node("/root/Battery")
	var playing_full: bool = bat.state == "play" and Engine.max_fps == 60

	# Checkpoint: every change at the table is saved, so a closed app comes back to the same turn.
	await _click("END TURN")
	await _frames(5)
	var save: Node = get_node("/root/Save")
	save.profile_path = "user://autoplay_profile.json"
	var wrote_profile: bool = save.write_profile({"stars": 1}) and save.write_profile({"stars": 2})
	var saved: Dictionary = save.read()
	var spot := Vector2i(int(game.view.actors[me].x), int(game.view.actors[me].y))
	_check(str(saved.get("mode", "")) == "solo" and int(saved.get("round", 0)) == 2, "AUTOSAVE PASS (table saved at round 2)")

	# Phone interruption: the app loses focus -> pause + save.
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(10)
	_check(game.paused and _find("RESUME") != null, "INTERRUPT PASS (paused on focus loss)")
	var bg_low: bool = bat.state == "background" and Engine.max_fps == 5
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames(3)
	_check(playing_full and bg_low and bat.state == "saver" and Engine.max_fps == 30,
		"BATTERY PASS (play 60 fps, background 5 fps, paused 30 fps)")
	bat.idle_secs = INF                         # the bot plays without input events: don't treat it as idle
	_shot("pause")

	# Settings from the pause menu: bigger text, colorblind, left-handed.
	await _click("SETTINGS")
	await _frames(10)
	await _shot("settings")
	var master := get_tree().root.find_child("master", true, false) as HSlider
	var ui_bus := AudioServer.get_bus_index("UI")
	if master != null:
		await _click_node(master)
		st.reset_for_tests()
		st.load_settings()
	_check(master != null and is_equal_approx(float(st.get_value("master")), 0.5)
		and is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.5))
		and ui_bus >= 0 and AudioServer.get_bus_send(ui_bus) == &"SFX", "MASTER VOLUME PASS (saved, UI through SFX)")
	if master != null:
		master.value = 1.0
	var tsb := _find("TEXT SIZE")                                    # Vig, playing build 61: changing it threw the list back to the top
	(tsb.get_parent().get_parent().get_parent() as ScrollContainer).ensure_control_visible(tsb)
	await _frames(4)
	var y0: float = tsb.get_global_rect().get_center().y
	await _tap_at(tsb.get_global_rect().get_center())
	await _frames(6)
	var y1: float = _find("TEXT SIZE").get_global_rect().get_center().y
	_check(absf(y1 - y0) < 48.0, "SETTINGS STAYS PUT PASS (a new text size rebuilds the list, and TEXT SIZE is still under your finger: %d, then %d)" % [int(y0), int(y1)])
	await _click("COLORBLIND")
	await _click("LEFT-HANDED")
	await _frames(10)
	_shot("settings_changed")
	var s: Node = get_node("/root/Settings")
	_check(s.get_value("colorblind") and s.get_value("left_handed") and int(s.get_value("text_size")) == 2,
		"SETTINGS PASS (saved)")
	await _click("DONE")
	await _frames(5)

	# Quit to title, CONTINUE, back where we were.
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	await _frames(10)
	_shot("title_continue")
	await _click("CONTINUE")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _frames(10)
	me = game.me()
	_check(me != "" and int(game.view.round) == 2 and Vector2i(int(game.view.actors[me].x), int(game.view.actors[me].y)) == spot
		and str(game.view.actors[me].hand) == "torch", "RESUME PASS (continued at round %d, same tile, same bag)" % int(game.view.round))
	_shot("game_lefthanded")

	# Android back = pause, back again = resume.
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	_check(game.paused, "BACK PASS (back button pauses)")
	await _click("RESUME")
	await _frames(5)

	# Play the session out the way a player would: walk on the map, fight in first person.
	var rolls0 := 0
	Engine.time_scale = 3.0
	await _play_out(game, "fight_first_person")
	Engine.time_scale = 1.0
	await _frames(20)
	var fights := 0
	for e in net.table.state.log:
		if e.roll.has("target"):
			fights += 1
	await _shot("ending")
	_check(game.turn_waits >= 1, "TURN AFTER BLOW PASS (in the bot's own fight your turn waited %d times for a blow to finish)" % game.turn_waits)
	_check(fights > rolls0 and game.fight_seen_fp, "FIGHT PASS (one first-person fight: %d attack rolls, all rolled by the host engine)" % fights)
	var rv: Node3D = game.rv
	# The blow HURT FEEL drives by hand is taken off: every number here comes from a roll the host made.
	var real := {"lunges": rv.lunges - int(_staged.lunges), "flashes": rv.flashes - int(_staged.flashes), "jolts": rv.jolts - int(_staged.jolts)}
	_check(rv.swings >= 1 and int(real.lunges) >= 1 and rv.floats >= 1 and int(real.flashes) >= 1 and int(real.jolts) >= 1,
		"FIGHT FEEL PASS (rolled by the host, the staged blow not counted: your weapon swung %d times, skeletons stepped in %d times, %d damage/MISS words rose, %d hit flashes, %d blows jolted your view)" % [rv.swings, real.lunges, rv.floats, real.flashes, real.jolts])
	var epilogue := game.find_child("Epilogue", true, false) as Label
	_check(game.over and _find("PLAY AGAIN") != null and epilogue != null and epilogue.text != "" and not save.exists(),
		"ENDING PASS (ending '%s' with an epilogue line; save cleared)" % str(game.view.ending))
	var profile: Dictionary = save.read_profile()
	_check(wrote_profile and int(profile.get("stars", 0)) == 2 and int(profile.get("_version", 0)) == save.PROFILE_VERSION,
		"PROFILE PASS (updated progress survives game over)")
	await _growth_checks(game)
	await _click("TITLE")
	await _wait_scene("Title")
	await _frames(5)
	_check(_find("CONTINUE") == null, "FLOW PASS (back at title, no stale CONTINUE)")

	await _live_dm_checks()
	await _table_checks()
	await _remote_checks()

	# Bug report sheet carries the build line.
	await _click("REPORT A BUG")
	await _frames(10)
	_shot("bug_report")
	var txt: String = preload("res://scripts/bug_report.gd").report_text("test", get_tree())
	_check("build:" in txt and "device:" in txt, "BUGREPORT PASS")
	await _click("CLOSE")

	await _character_checks()

	if not failed:
		print("AUTOPLAY PASS")
	get_tree().quit(1 if failed else 0)


## The dev menu and the 3D character test, from the title.
func _character_checks() -> void:
	get_node("/root/Settings").set_value("left_handed", true)      # the harder side: the buttons share it with BACK
	await _frames(5)
	# Debug menu (dev builds): 5 taps on the version number.
	for i in 5:
		await _click_node(get_tree().current_scene.find_child("Version", true, false))
	await _frames(10)
	_check(_find("GOD MODE") != null, "DEBUG PASS (dev menu opens)")
	_shot("debug_menu")

	# 3D character standard (docs/MOVEMENT_3D.md): full range of movement, every system proven.
	await _click("3D CHARACTER TEST")
	await _wait_scene("CharacterTest")
	await _frames(20)
	var over: PackedStringArray = []                                  # a tap on one button must never be a tap on another (BACK leaves the scene)
	var keys := get_tree().current_scene.find_children("*", "Button", true, false).filter(func(k): return k.is_visible_in_tree())
	for i in keys.size():
		for j in i:
			if keys[i].get_global_rect().intersects(keys[j].get_global_rect()):
				over.append("%s on %s" % [keys[i].text, keys[j].text])
	_check(over.is_empty(), "BUTTONS APART PASS (3D test: %d buttons, none on another%s)" % [keys.size(), "" if over.is_empty() else ": " + ", ".join(over)])
	var coach_was: bool = get_tree().current_scene.has_node("UI/Root/Coach_move")
	await _movement_checks(get_tree().current_scene)
	await _standards_checks(get_tree().current_scene, coach_was)
	await _tune_checks(get_tree().current_scene)
	if clip != "":
		await _record_clip(get_tree().current_scene)


# ---------------------------------------------------------------- 3D movement checks

var _bones := {}


func _snap_bones(sk: Skeleton3D) -> void:
	var d := {}
	for b in ["foot_l", "foot_r", "pelvis", "Head"]:
		d[b] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin
	d["head_fwd"] = (sk.global_transform.basis * sk.get_bone_global_pose(sk.find_bone("Head")).basis.z).normalized()
	_bones[sk.get_instance_id()] = d


## Bone positions as drawn (after animation, IK and ragdoll), not before the modifiers ran.
func _bone(c: Node, b: String) -> Variant:
	var sk: Skeleton3D = c.skeleton
	if not sk.skeleton_updated.is_connected(_snap_bones.bind(sk)):
		sk.skeleton_updated.connect(_snap_bones.bind(sk))
		await _frames(2)
	await _frames(1)
	return _bones[sk.get_instance_id()][b]


func _place(c: Node, p: Vector3, h: float) -> void:
	c.global_position = p
	c.velocity = Vector3.ZERO
	c.heading = h
	c.model.rotation.y = h
	var sc := get_tree().current_scene
	if sc.has_method("snap_camera") and c == sc.get("hero"):
		sc.snap_camera()                       # cut, don't pan, after a teleport


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ground_gap(c: Node, foot: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(foot + Vector3.UP, foot + Vector3.DOWN * 2.0, 2)
	var r: Dictionary = c.get_world_3d().direct_space_state.intersect_ray(q)
	return foot.y - float(r.position.y) if not r.is_empty() else 99.0


func _movement_checks(ct: Node) -> void:
	var hero: Node = ct.hero
	var dummy: Node = ct.dummy
	# 360 degrees of movement with real limb animation.
	var top_speed := 0.0
	var foot_travel := 0.0
	var last_foot: Vector3 = await _bone(hero, "foot_l")
	var ang := 0.0
	while ang < TAU * 1.15:
		ct.bot_stick = Vector2(cos(ang), sin(ang))
		await _frames(1)
		ang += 0.06
		top_speed = maxf(top_speed, hero.speed())
		var f: Vector3 = _bones[hero.skeleton.get_instance_id()]["foot_l"] - hero.global_position
		foot_travel += f.distance_to(last_foot)
		last_foot = f
		if absf(ang - PI) < 0.03:
			_shot("char_run")
	ct.bot_stick = Vector2.ZERO
	_check(hero.turned > 5.6 and top_speed > 4.0,
		"MOVE360 PASS (turned %.1f rad, top speed %.1f m/s)" % [hero.turned, top_speed])
	_check(foot_travel > 2.0, "LIMBS PASS (left foot travelled %.1f m against the hips: real animation)" % foot_travel)
	# The drawn body follows the skeleton (a stale import can leave a T-pose mesh over a live rig).
	var bound := 0
	var skinned := 0
	for c in [ct.hero, ct.dummy]:
		for m in c.model.find_children("*", "MeshInstance3D", true, false):
			if (m as MeshInstance3D).skin != null:
				skinned += 1
				if m.get_node_or_null(m.skeleton) == c.skeleton:
					bound += 1
	_check(skinned > 0 and bound == skinned, "SKIN PASS (%d of %d body meshes follow their skeleton)" % [bound, skinned])
	# Feet planted on a slope and on stairs (foot IK): both ankles at ankle height over the ground.
	for spot in [["SLOPE", Vector3(5, 1.5, -3), PI], ["STAIRS", Vector3(-3.5, 1.2, 3), -PI / 2]]:
		_place(hero, spot[1], spot[2])
		await _physics(50)
		var gl := _ground_gap(hero, await _bone(hero, "foot_l"))
		var gr := _ground_gap(hero, _bones[hero.skeleton.get_instance_id()]["foot_r"])
		_check(absf(gl - gr) < 0.04 and gl < 0.16 and gr < 0.16,
			"FOOTIK %s PASS (feet %.2f / %.2f m over the ground)" % [spot[0], gl, gr])
		if spot[0] == "STAIRS":
			_shot("char_stairs")
	# Jump: take-off, fall, land.
	_place(hero, Vector3(0, 0.05, 0), 0.0)
	await _physics(10)
	hero.jump()
	var peak := 0.0
	var phases := {}
	for i in 90:
		await _physics(1)
		peak = maxf(peak, hero.global_position.y)
		phases[hero.air_phase] = true
		if i == 20:
			_shot("char_jump")
	_check(peak > 0.6 and phases.has("start") and phases.has("fall") and phases.has("land") and hero.mode == "ground",
		"JUMP PASS (peak %.2f m, start/fall/land)" % peak)
	# Crouch walk.
	ct.toggle_crouch()
	ct.bot_stick = Vector2(1, 0)
	await _physics(30)
	_check(hero.mode == "crouch" and hero.speed() < 2.0 and hero._cap.height < 1.3, "CROUCH PASS (speed %.1f)" % hero.speed())
	_shot("char_crouch")
	ct.bot_stick = Vector2.ZERO
	ct.toggle_crouch()
	# Aim: turn in place, strafe (chest on target, legs sideways), backpedal, head looks at it.
	_place(hero, Vector3(0, 0.05, 2), 0.0)
	await _physics(5)
	var turned0: float = hero.turned
	await _click("AIM")
	await _physics(60)
	var start_pos: Vector3 = hero.global_position
	var to_d: Vector3 = (dummy.global_position - hero.global_position).normalized()
	_check(hero.turned - turned0 > 1.0 and start_pos.distance_to(Vector3(0, 0, 2)) < 0.2, "TURN PASS (turned on the spot)")
	var head_fwd: Vector3 = await _bone(hero, "head_fwd")
	_check(Vector2(head_fwd.x, head_fwd.z).normalized().dot(Vector2(to_d.x, to_d.z)) > 0.85, "LOOKAT PASS (head on target)")
	ct.bot_stick = Vector2(1, 0)
	await _physics(25)
	_check(absf(hero.twist.yaw) > 0.5 and hero.speed() > 3.0, "STRAFE PASS (chest twisted %.0f deg)" % rad_to_deg(hero.twist.yaw))
	_shot("char_strafe")
	_place(hero, Vector3(0, 0.05, 1), PI)
	ct.bot_stick = Vector2(0, 1)
	await _physics(25)
	_check(hero.backpedal and hero.speed() > 3.0, "BACKPEDAL PASS")
	ct.bot_stick = Vector2.ZERO
	await _click("AIM")
	# Punch combo: jab, cross, hook (a real tap, then the same function the button calls); the hook
	# knocks the dummy back (root motion).
	_place(hero, dummy.global_position + Vector3(0, 0.05, 1.0), PI)
	await _physics(5)
	await _click("PUNCH")
	await _physics(4)
	_check(hero.is_acting("punch") and dummy.is_acting("hit_chest"), "ACTION PASS (punch lands, dummy flinches)")
	_shot("char_punch")
	await _physics(20)
	ct.punch()
	await _physics(25)
	var d0: Vector3 = dummy.global_position
	_place(hero, dummy.global_position + Vector3(0, 0.05, 1.0), PI)
	ct.punch()
	await _physics(60)
	_check(ct.combo == 3 and dummy.global_position.distance_to(d0) > 0.6, "KNOCKBACK PASS (combo hook threw the dummy %.1f m)" % dummy.global_position.distance_to(d0))
	await _click("DODGE")
	await _physics(4)
	_check(hero.is_acting("dodge"), "DODGE PASS")
	await _physics(60)
	# Climb a 1 m ledge, vault a 0.8 m wall, swim, climb out of the water.
	_place(hero, Vector3(0, 0.05, -6.4), PI)
	await _physics(10)
	await _click("JUMP")
	await _physics(12)
	_shot("char_climb")
	await _physics(60)
	_check(hero.global_position.y > 0.9 and hero.mode == "ground", "CLIMB PASS (on the ledge at %.2f m)" % hero.global_position.y)
	_place(hero, Vector3(9.25, 0.05, 0.9), 0.0)
	await _physics(10)
	await _click("JUMP")
	await _physics(80)
	_check(hero.global_position.z > 2.0 and hero.global_position.y < 0.2, "VAULT PASS (over the wall)")
	_place(hero, Vector3(-6.5, 0.5, -7.5), 0.0)
	await _physics(90)
	_check(hero.mode == "swim", "SWIM PASS")
	_shot("char_swim")
	_place(hero, Vector3(-6.5, -1.6, -5.8), 0.0)
	await _physics(5)
	await _click("JUMP")
	await _physics(90)
	_check(hero.mode == "ground" and hero.global_position.y > -0.1, "SWIMOUT PASS (climbed out of the pool)")
	# Ragdoll death: the body falls under physics, the pelvis ends near the floor.
	ct.reset_dummy()
	_place(hero, Vector3(2, 0.05, 0), 0.0)
	await _physics(10)
	dummy.die(Vector3(0, 3, -8))
	await _physics(150)
	var pel: Vector3 = await _bone(dummy, "pelvis")
	_check(dummy.is_ragdoll() and pel.y < 0.4, "RAGDOLL PASS (pelvis down to %.2f m)" % pel.y)
	_shot("char_ragdoll")
	var inked := true
	for m in hero.model.find_children("*", "MeshInstance3D", true, false):
		for i in (m as MeshInstance3D).mesh.get_surface_count():
			var mat := (m as MeshInstance3D).get_surface_override_material(i) as ShaderMaterial
			inked = inked and mat != null and mat.next_pass != null
	_check(inked, "INK PASS (toon + outline on every surface)")


# ---------------------------------------------------------------- house standards (GROK_STANDARDS.md)

func _contrast(img: Image, cam: Camera3D, c: Node) -> float:
	var scale := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	var lum := func(p: Vector2) -> float:
		var tot := 0.0
		for dx in range(-3, 4, 3):
			for dy in range(-3, 4, 3):
				var q := Vector2i((p * scale) + Vector2(dx, dy))
				q = q.clamp(Vector2i.ZERO, img.get_size() - Vector2i.ONE)
				tot += img.get_pixelv(q).get_luminance()
		return tot / 9.0
	var chest: Vector2 = cam.unproject_position(c.global_position + Vector3(0, 1.15, 0))
	var feet: Vector2 = cam.unproject_position(c.global_position + Vector3(0, 0.05, 0))
	var hips: Vector2 = cam.unproject_position(c.global_position + Vector3(0, 0.95, 0))
	var hero_l: float = (lum.call(chest) + lum.call(hips)) / 2.0
	var floor_l := 0.0
	for o in [Vector2(-90, 0), Vector2(90, 0), Vector2(-90, 40), Vector2(90, 40)]:
		floor_l += lum.call(feet + o) / 4.0
	return (maxf(hero_l, floor_l) + 0.05) / (minf(hero_l, floor_l) + 0.05)


func _standards_checks(ct: Node, coach_was: bool) -> void:
	var hero: Node = ct.hero
	var dummy: Node = ct.dummy
	var feel: Node = get_node("/root/Feel")
	var audio: Node = get_node("/root/Audio")
	var controls: Node = get_node("/root/Controls")
	# 7. First 60 seconds: the move hint showed, and went away once the player moved.
	_check(coach_was and not ct.has_node("UI/Root/Coach_move") and preload("res://scripts/coach.gd").seen("move"),
		"COACH PASS (DRAG TO MOVE shown, learned by doing)")
	# 1 + 10. Game feel: the punches earlier fired every part.
	_check(feel.shakes >= 3 and feel.bursts >= 3 and feel.buzzes >= 3 and feel.sounds >= 3,
		"FEEL PASS (hit-stop, shake x%d, sparks x%d, sound, buzz x%d)" % [feel.shakes, feel.bursts, feel.buzzes])
	# 2. Camera: smooth, never through a wall, frames the target.
	ct.reset_dummy()
	_place(hero, Vector3(0, 0.05, 0), 0.0)
	await _physics(10)
	var last: Vector3 = ct.rig.cam.global_position
	var fastest := 0.0
	ct.bot_stick = Vector2(1, 0)
	for i in 50:
		await _frames(1)
		# Smooth = the camera glides: never faster than twice the hero's top speed (no jump cuts).
		fastest = maxf(fastest, ct.rig.cam.global_position.distance_to(last) / maxf(get_process_delta_time(), 0.001))
		last = ct.rig.cam.global_position
	ct.bot_stick = Vector2.ZERO
	_check(fastest < hero.max_speed * 2.0, "CAMERA SMOOTH PASS (camera top speed %.1f m/s)" % fastest)
	_place(hero, Vector3(-12, 0.05, 2.2), 0.0)
	await _physics(30)
	var cam: Camera3D = ct.rig.cam
	var see: Dictionary = get_tree().current_scene.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(cam.global_position, hero.global_position + Vector3(0, 1.2, 0), 1, [hero.get_rid()]))
	_check(ct.rig.blocked and see.is_empty(), "CAMERA WALL PASS (camera came in front of the wall)")
	_shot("std_camera_wall")
	_place(hero, Vector3(0, 0.05, 4), PI)
	dummy.global_position = Vector3(0, 0, -5)
	ct.toggle_aim()
	await _physics(120)
	var vp := get_viewport().get_visible_rect()
	var both: bool = vp.has_point(cam.unproject_position(hero.global_position + Vector3(0, 1, 0))) \
		and vp.has_point(cam.unproject_position(dummy.global_position + Vector3(0, 1, 0))) \
		and not cam.is_position_behind(dummy.global_position)
	_check(both, "CAMERA FRAME PASS (hero and target both on screen)")
	_shot("std_camera_frame")
	# 6. Music shifts to the combat layer when fighting.
	_check(audio.intensity > 0.9, "MUSIC PASS (combat layer at %d%%)" % int(audio.intensity * 100))
	ct.toggle_aim()
	ct.reset_dummy()
	# 6. Footsteps per surface: stone floor, wooden ramp, grass.
	hero.steps.clear()
	for spot in [[Vector3(-2, 0.05, -1), Vector2(1, 0)], [Vector3(5, 0.05, 0.5), Vector2(0, -1)], [Vector3(-2, 0.1, 8), Vector2(1, 0)]]:
		_place(hero, spot[0], 0.0)
		ct.bot_stick = spot[1] * 0.5
		await _physics(70)
	ct.bot_stick = Vector2.ZERO
	_check(hero.steps.has("stone") and hero.steps.has("wood") and hero.steps.has("grass"),
		"STEPS PASS (%s)" % str(hero.steps))
	# 6. Ducking: a heavy hit dips the music.
	feel.impact(hero.global_position, 0.8, ct)
	await _frames(8)
	_check(audio.duck_db < -4.0, "DUCK PASS (music dipped %.0f dB)" % audio.duck_db)
	# 4. Responsive: input buffer, coyote time, dodge cancels anything.
	_place(hero, Vector3(0, 0.05, 2), 0.0)
	await _physics(10)
	hero.jump()
	var buffered := false
	var takeoffs := 0
	var prev_vy := 0.0
	for i in 120:
		await _physics(1)
		if hero.velocity.y > 3.0 and prev_vy <= 3.0:
			takeoffs += 1
		prev_vy = hero.velocity.y
		if not buffered and hero.velocity.y < -2.0 and hero.global_position.y < 0.35:
			hero.jump()                         # pressed before landing: must still jump
			buffered = true
	_check(takeoffs >= 2, "BUFFER PASS (jump pressed in the air fired on landing)")
	_place(hero, Vector3(0, 1.05, -8.0), 0.0)
	await _physics(10)
	ct.bot_stick = Vector2(0, 1)
	var coyote_ok := false
	for i in 90:
		await _physics(1)
		if not hero.is_on_floor() and hero.velocity.y <= 0.0 and hero.global_position.y < 0.98:
			await _physics(2)
			hero.jump()
			await _physics(1)
			coyote_ok = hero.velocity.y > 3.0
			break
	ct.bot_stick = Vector2.ZERO
	_check(coyote_ok, "COYOTE PASS (jumped just after leaving the edge)")
	await _physics(60)
	hero.act("punch")
	await _physics(3)
	hero.act("dodge")
	await _physics(3)
	_check(hero.is_acting("dodge") and not hero.is_acting("punch"), "CANCEL PASS (punch cancelled into a dodge)")
	await _physics(110)
	# 11. Gamepad + remapping, through the real input system.
	_place(hero, Vector3(0, 0.05, 2), 0.0)
	ct.bot_stick = Vector2.INF                # hand control back to the real inputs
	await _physics(5)
	var m := InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_LEFT_X
	m.axis_value = 1.0
	Input.parse_input_event(m)
	await _physics(30)
	var pad_speed: float = hero.velocity.x
	m.axis_value = 0.0
	Input.parse_input_event(m)
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_A
	b.pressed = true
	await _physics(20)
	Input.parse_input_event(b)
	await _frames(3)                           # parsed input is delivered on the next frame
	var pad_jump: bool = hero.mode == "air" or hero.velocity.y > 1.0
	b.pressed = false
	Input.parse_input_event(b)
	_check(pad_speed > 3.0 and pad_jump, "PAD PASS (stick moves %.1f m/s, A jumps)" % pad_speed)
	await _physics(80)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_T
	controls.rebind("jump", k)
	var press := InputEventKey.new()
	press.physical_keycode = KEY_T
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(3)
	var remap_ok: bool = (hero.mode == "air" or hero.velocity.y > 1.0) and FileAccess.file_exists("user://controls.cfg")
	press.pressed = false
	Input.parse_input_event(press)
	controls.reset()
	_check(remap_ok,
		"REMAP PASS (jump moved to T, saved, reset)")
	await _physics(80)
	# Controls legend: hidden for touch players, shows on the first key/pad press, follows remaps,
	# and the Settings toggle hides it.
	var lg: PanelContainer = preload("res://scripts/controls_legend.gd").make(["jump", "pause"])
	lg.top = 420                              # below the scene's own legend
	ct.ui.add_child(lg)
	await _frames(2)
	var hidden_touch := not lg.visible
	var kp := InputEventKey.new()
	kp.physical_keycode = KEY_Z
	kp.pressed = true
	Input.parse_input_event(kp)
	kp.pressed = false
	Input.parse_input_event(kp)
	await _frames(3)
	var shown := lg.visible
	await _frames(2)
	_shot("legend")
	var kt := InputEventKey.new()
	kt.physical_keycode = KEY_T
	controls.rebind("jump", kt)
	lg.refresh()
	var follows: bool = "T" in lg._label.text.split("\n")[0]
	controls.reset()
	var settings: Node = get_node("/root/Settings")
	settings.set_value("show_legend", false)
	var off := not lg.visible
	settings.set_value("show_legend", true)
	_check(hidden_touch and shown and follows and off and ct.legend != null,
		"LEGEND PASS (hidden on touch, shows on key, follows remap, toggle hides)")
	lg.queue_free()
	# 5. The hero reads against the floor, in normal light and in the dark.
	_place(hero, Vector3(-2, 0.05, 0.5), 0.0)
	await _physics(20)
	await RenderingServer.frame_post_draw
	var c1: float = _contrast(get_viewport().get_texture().get_image(), cam, hero)
	ct.sun.light_energy = 0.08
	await _frames(3)
	await RenderingServer.frame_post_draw
	var c2: float = _contrast(get_viewport().get_texture().get_image(), cam, hero)
	_shot("std_dark")
	ct.sun.light_energy = 1.2
	_check(c1 >= 2.0 and c2 >= 2.0, "READ PASS (hero vs floor contrast %.1f lit, %.1f dark)" % [c1, c2])
	# 3. Frame budget: draw calls, triangles, code time with 6 characters running.
	var r: Dictionary = await ct.perf_test(3.0, false)
	_check(r.budget_ok, "PERF PASS (%d draw calls, %dk tris, %.1f ms code; budget %s)" % [
		r.draw_calls, r.primitives / 1000.0, r.cpu_ms, str(ct.BUDGET)])
	# 9. Telemetry stays on the phone unless allowed.
	var tel: Node = get_node("/root/Telemetry")
	_check(not tel.allowed() and tel.events().size() > 0, "TELEMETRY PASS (%d events kept on the phone, nothing sent)" % tel.events().size())


# ---------------------------------------------------------------- 15 s gameplay clip (vertical)

## Plays a 15 s scripted fight (run, jump, punch combo, dodge, knockback) and saves every drawn
## frame as JPG in `clip` + fps.txt (frames / real seconds). tools/autoplay.sh turns it into
## gameplay.mp4; CI attaches it to the build. Watch it to see a build without installing it.
func _record_clip(ct: Node) -> void:
	DirAccess.make_dir_recursive_absolute(clip)
	var hero: Node = ct.hero
	var dummy: Node = ct.dummy
	ct.reset_dummy()
	ct.legend.visible = false                   # the clip shows the game, not the key list
	ct.legend.set_process_input(false)
	_place(hero, Vector3(1.5, 0.05, 1.0), PI)
	ct.bot_stick = Vector2.ZERO
	await _physics(10)
	var frames := 0
	var t0 := Time.get_ticks_msec()
	var beats := [   # [seconds from start, what]
		[0.0, "run_circle"], [1.4, "toward"], [1.5, "aim"], [3.0, "punch"], [3.5, "punch"], [4.0, "punch"],
		[4.8, "jump"], [5.6, "dodge"], [6.2, "toward"], [7.2, "punch"], [7.7, "punch"], [8.2, "punch"],
		[9.0, "strafe"], [11.0, "dodge"], [11.6, "toward"], [12.4, "punch"], [12.9, "punch"], [13.4, "punch"],
		[14.2, "back"]]
	var next := 0
	var mode := "stop"
	while true:
		var t := (Time.get_ticks_msec() - t0) / 1000.0
		if t >= CLIP_SECS:
			break
		while next < beats.size() and t >= beats[next][0]:
			var what: String = beats[next][1]
			next += 1
			match what:
				"punch": ct.punch()
				"jump": hero.jump()
				"dodge": hero.act("dodge")
				"aim": hero.aim_at(dummy)
				_: mode = what
		var to_dummy: Vector3 = dummy.global_position - hero.global_position
		match mode:
			"run_circle": ct.bot_stick = Vector2(cos(t * 1.6), sin(t * 1.6)) * 0.9
			"toward": ct.bot_stick = Vector2(to_dummy.x, to_dummy.z).normalized() * 0.8 if Vector2(to_dummy.x, to_dummy.z).length() > 1.1 else Vector2.ZERO
			"back": ct.bot_stick = -Vector2(to_dummy.x, to_dummy.z).normalized() * 0.5
			"strafe": ct.bot_stick = Vector2(-to_dummy.z, to_dummy.x).normalized() * 0.7
			_: ct.bot_stick = Vector2.ZERO
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.resize(img.get_width() / 2 * 2, img.get_height() / 2 * 2)   # even size for video
		img.save_jpg(clip.path_join("f%04d.jpg" % frames), 0.85)
		frames += 1
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	ct.bot_stick = Vector2.INF
	hero.aim_at(null)
	var f := FileAccess.open(clip.path_join("fps.txt"), FileAccess.WRITE)
	f.store_string("%.3f" % (frames / secs))
	f.close()
	_check(frames >= 60 and secs >= CLIP_SECS, "CLIP PASS (%d frames over %.1f s saved for the build video)" % [frames, secs])


# ---------------------------------------------------------------- helpers

## Live tuning (DEV MENU -> TUNE): a slider moves every live node of its kind, and the value sticks.
func _tune_checks(ct: Node) -> void:
	var dm: Node = get_node("/root/DebugMenu")
	var Tune = preload("res://scripts/tune_panel.gd")
	dm.open()
	await _frames(5)
	await _click("TUNE")
	await _frames(10)
	var panel: Node = dm.tune_panel
	var sl: HSlider = panel.find_child("character3d__max_speed", true, false) if panel != null else null
	var cam_sl: HSlider = panel.find_child("camera_rig__distance", true, false) if panel != null else null
	var feel_sl: HSlider = panel.find_child("feel__stop_scale", true, false) if panel != null else null
	var was: float = ct.hero.max_speed
	if sl != null:
		sl.value = was + 1.5
	await _frames(3)
	_shot("tune_panel")
	var moved: bool = sl != null and absf(ct.hero.max_speed - (was + 1.5)) < 0.02
	var kept: bool = Tune.saved("character3d", "max_speed") != null
	var all_kinds: bool = cam_sl != null and feel_sl != null
	var shared: bool = "character3d.max_speed" in "\n".join(Tune.changed_lines(get_tree(), dm.tune_defaults))
	await _click("RESET TO CODE VALUES")
	await _frames(3)
	_check(moved and kept and shared and all_kinds and dm.tune_panel == null
		and is_equal_approx(ct.hero.max_speed, was) and Tune.saved("character3d", "max_speed") == null,
		"TUNE PASS (live sliders for hero, camera, feel; saved, shared, reset)")


func _check(ok: bool, line: String) -> void:
	if ok:
		print(line)
	else:
		failed = true
		print("FAIL: " + line)


func _fail(step: String) -> void:
	print("AUTOPLAY FAIL " + step)
	get_tree().quit(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait_scene(node_name: String) -> void:
	for i in 600:
		var s := get_tree().current_scene
		if s != null and s.name == node_name:
			await _frames(2)
			return
		await _frames(1)
	_fail("scene " + node_name)


func _shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join("flow_%s.png" % name))


## The visible, enabled button whose text starts with `prefix` (topmost sheet wins).
## Heroes that grow: the night's card, the phone keeping it, and the next night starting with it.
func _growth_checks(game: Control) -> void:
	var save: Node = get_node("/root/Save")
	var net: Node = get_node("/root/Net")
	var night: Dictionary = game.view.get("grow", {})
	var worn: String = (game.rv._actors[game.me()].node.find_child("Mesh", true, false) as MeshInstance3D).material_override.get_shader_parameter("t_col").resource_path.get_file()
	var card := game.find_child("Night", true, false) as Control
	var cls := str(night.get("cls", ""))
	var kept: Dictionary = save.read_profile().get("heroes", {}).get(cls, {})
	_check(card != null and card.is_visible_in_tree() and not night.get("got", {}).is_empty() and Growth.clean_record(kept) == Growth.clean_record(night.get("after")),
		"NIGHT LEARNED PASS (the ending shows what the %s learned, %s, and the phone kept it)" % [cls, night.get("got", {})])
	var fits := card != null
	if card != null:
		for l in card.find_children("*", "Label", true, false):
			fits = fits and card.get_global_rect().grow(2.0).encloses((l as Label).get_global_rect())
	_check(fits, "NIGHT FITS PASS (every word on the card is inside it)")
	# A dozen nights later: a seasoned mage at the next table.
	net.keep_hero("mage", {"blade": 3, "torch": 8})
	net.start_solo("torch", "")
	net.client.act({"t": "pick", "cls": "mage"})
	var st: Dictionary = net.table.state
	var me: Dictionary = st.actors[str(net.client.view.you)]
	_check(str(me.cls) == "mage" and int(me.g.torch) == 2 and int(me.g.look) == 2, "GROWN HERO PASS (the mage sits down at the next table with torch %d and SPARK)" % int(me.g.torch))
	net.client.act({"t": "start"})
	net.client.act({"t": "hand", "item": "torch"})
	net.client.act({"t": "listen"})
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _frames(10)
	var wears: String = (game.rv._actors[str(net.client.view.you)].node.find_child("Mesh", true, false) as MeshInstance3D).material_override.get_shader_parameter("t_col").resource_path.get_file()
	var sleeve: String = (game.rv._vm_right.get_child(1) as MeshInstance3D).mesh.resource_path.get_file()
	_check(worn.contains("knight1") and wears.contains("body_mage_col") and sleeve == "rnddnd_town_fist_mage_v1.res", "OUTFIT PASS (the new knight wore the worn one, the grown mage wears the seasoned one, on the body and on your own hands: %s, %s, %s)" % [worn, wears, sleeve])
	var m: Dictionary = st.actors.mob_minion                         # two tiles down the hall, in plain sight
	m.merge({"x": int(me.x) + 2, "y": int(me.y), "hp": 30, "hpm": 30, "seen": true}, true)
	st.flags.fight = true
	st.phase = "fight"
	st.order = [str(net.client.view.you), "mob_minion"]
	st.turn = 0
	st.acted = false
	net.table.refresh()
	await _frames(10)
	var spark := _find("SPARK")
	var before: int = game.rv.sparks
	if spark != null:
		Engine.time_scale = 0.12                                   # slow enough to look at it in the air
		await _click("SPARK")
		await _until(func(): return game.rv.sparks > before, 3.0)
	var flew: PackedVector2Array = []                              # where it was on the screen, look by look
	for i in 400:
		var it: Node3D = game.rv._fx.get_node_or_null("Spark")
		if it == null:
			break
		if it.visible and it.has_meta("at"):
			var p: Vector2 = game.rv.cam.unproject_position(it.get_meta("at"))
			if flew.is_empty() or flew[-1].distance_to(p) > 1.0:
				flew.append(p)
			if flew.size() == 3:
				await _shot("spark")
		await get_tree().process_frame
	Engine.time_scale = 1.0
	var view_box := get_viewport().get_visible_rect()
	_check(spark != null and game.rv.sparks == before + 1 and bool(st.acted) and flew.size() >= 3 and Array(flew).all(func(p): return view_box.has_point(p)),
		"SPARK PASS (the button says SPARK, one tap throws it, and it crosses the screen from the staff to the skeleton: seen in %d places)" % flew.size())
	await _until(func(): return not game.rv.blow_showing() and game._dice_left <= 0.0, 8.0)
	# The same spark by a tap on the skeleton itself, through a doorway: Codex found the phone tripping over its own view here.
	var gate: Vector2i = Rules.find_tiles("D")[0]
	var home := Vector2i(int(me.x), int(me.y))
	var tapped := {}
	for open in [false, true]:
		me.merge({"x": gate.x - 1, "y": gate.y, "f": Rules.DIRS.find(Vector2i(1, 0))}, true)
		m.merge({"x": gate.x + 1, "y": gate.y, "hp": 30, "seen": true, "alive": true}, true)
		st.flags.door = open
		st.acted = false
		net.table.refresh()
		game.map_open = true
		game._on_view()
		await _settle(game)
		await _frames(20)
		var thrown: int = game.rv.sparks
		game.tap(game.rv.screen_of_cell(Vector2i(int(m.x), int(m.y))))
		await _frames(12)
		tapped[open] = game.rv.sparks - thrown
		await _until(func(): return not game.rv.blow_showing() and game._dice_left <= 0.0, 8.0)
	_check(tapped == {false: 0, true: 1}, "SPARK TAP PASS (a tap on the skeleton past the door throws a spark when it's open, and nothing when it's shut: %s)" % tapped)
	me.merge({"x": home.x, "y": home.y}, true)
	game.map_open = false
	st.flags.door = false
	net.table.refresh()
	game._on_view()
	await _frames(10)
	game._sheet()
	await _frames(10)
	var rows := game.find_child("Skills", true, false) as Control
	_check(rows != null and rows.is_visible_in_tree() and rows.get_node("Skill_torch").find_child("Name", true, false).text.begins_with("Torch 2"), "SHEET GROWTH PASS (the YOU sheet shows your ranks)")
	await _shot("grown_sheet")
	for sh in get_tree().get_nodes_in_group("sheet"):
		sh.queue_free()
	await _frames(2)
	var small: int = get_node("/root/Settings").get_value("text_size")
	get_node("/root/Settings").set_value("text_size", 3)
	game._sheet()
	await _frames(10)
	var shut := _find("CLOSE")
	var seen := shut != null and get_viewport().get_visible_rect().encloses(shut.get_global_rect())
	if shut != null:
		await _finger(shut.get_global_rect().get_center())
		await _frames(5)
	_check(seen and get_tree().get_nodes_in_group("sheet").is_empty(), "GROWN SHEET SHUTS PASS (largest text, a move to read: CLOSE is on the screen and one touch closes it)")
	get_node("/root/Settings").set_value("text_size", small)
	await _frames(4)
	st.ending = "slipped"                                            # and home, so the rest of the run starts where it did
	net.client.act({"t": "face", "f": 1})
	await _until(func(): return game.over, 8.0)
	save.write_profile({"stars": 2})                                 # new heroes again: the checks after this count on them
	await _frames(10)


func _find(prefix: String) -> Button:
	var found: Button = null
	for b in get_tree().root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and not b.disabled and UI.says(b).to_lower().begins_with(prefix.to_lower()) and not b.is_queued_for_deletion():
			found = b
	return found


## Whose turn it is, as this screen says it: on the seal and the ribbon of a phone held sideways, in the banner everywhere else.
func _turn_says(game: Node) -> String:
	if game.banner.visible or game.act_btn == null:
		return game.banner.text.replace("\n", " ")
	return UI.says(game.act_btn) + " / " + UI.says(game.end_btn)


func _click(prefix: String) -> void:
	var b := _find(prefix)
	for i in 120:                                                    # the seal tells of a blow before it offers the next thing to do
		if b != null:
			break
		await _frames(1)
		b = _find(prefix)
	if b == null:
		_fail("no button " + prefix)
		return
	await _click_node(b)


func _click_node(c: Control) -> void:
	if c == null:
		_fail("no node")
		return
	var sc := c.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc != null:
		(sc as ScrollContainer).ensure_control_visible(c)
		await _frames(3)
	await _tap_at(c.get_global_rect().get_center())


## A real tap at a canvas point: converted to window pixels and sent through Input.
func _tap_at(p: Vector2) -> void:
	var w := get_viewport().get_final_transform() * p
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = w
		e.global_position = w
		Input.parse_input_event(e)
		await _frames(2)



func _has_label(text: String) -> bool:
	for label in get_tree().root.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.replace("\u00a0", " ").to_lower() == text.to_lower():
			return true
	return false


## What the character sheet says beside a word: _fact(game, "Bag") is "Torch".
func _fact(game: Node, what: String) -> String:
	for l in game.find_children("*", "Label", true, false):
		if l.is_visible_in_tree() and l.text == what and l.get_parent().get_child_count() > 1:
			return str(l.get_parent().get_child(1).text)
	return ""


# ---------------------------------------------------------------- rnddnd: the table

## Wait for the walk to finish and the view to land.
func _settle(game: Node) -> void:
	await _frames(6)
	for i in 400:
		if not game.rv.moving():
			break
		await _frames(1)
	await _frames(4)


## Finish the session through the real controls: walk by tapping the map, fight in first person.
var sings := 0                          # SING taps the bot made in _play_out (the bard's song)


func _play_out(game: Node, fight_shot: String) -> void:
	var guard := 0
	while str(game.view.phase) != "ended" and guard < 2500:
		guard += 1
		if not game.my_turn() or game.rv.moving() or game.paused:
			await _frames(2)
			continue
		var a: Dictionary = Bot.next_action(game.view, "torch")
		match str(a.get("t", "")):
			"move":
				if not game.map_open:
					await _click("MAP")
					await _frames(8)
				await _tap_at(game.rv.screen_of_cell(Vector2i(int(a.to[0]), int(a.to[1]))))
			"attack":
				if game.map_open:
					await _click("EYES")
					await _frames(25)
				if not game.fight_seen_fp:
					game.fight_seen_fp = game.rv.mode == "fp"
					await _shot(fight_shot)
					if fight_shot == "fight_first_person":
						await _hurt_check(game, str(a.target))
						await _real_blow_check(game)
						continue
				await _click("ATTACK")
			"listen":
				await _click("ROLL d20")
			"leave":
				await _click("LEAVE")
			"use":
				await _click("DRINK")
			"song":
				sings += 1
				await _click("SING")
			_:
				await _click("END TURN")
		await _settle(game)


## A blow on your own hero in first person, shown directly: the bot's own fight may be watched on
## the map, so the look of being hit is driven here, once, with a skeleton that is really there.
var _staged := {"lunges": 0, "flashes": 0, "jolts": 0}      # what HURT FEEL added by hand (not a real roll)

func _hurt_check(game: Node, mob: String) -> void:
	var rv: Node3D = game.rv
	var was := {"lunges": rv.lunges, "flashes": rv.flashes, "jolts": rv.jolts}
	var scale_was := Engine.time_scale
	Engine.time_scale = 1.0
	var jolts0: int = rv.jolts
	var ready: bool = rv.mode == "fp" and rv._actors.has(mob)
	if ready:
		rv._strike_fx(mob, game.me(), {"ok": true, "label": "HIT", "dmg": 3})
		for k in was:
			_staged[k] = int(rv.get(k)) - int(was[k])
	# Read at once (a slow build box draws few frames a second, and all three fade fast).
	var struck: bool = ready and rv.jolts >= jolts0 + 1 and rv.hurt > 0.9 and rv._trauma > 0.5 and rv._recoil > 0.9
	await _frames(2)                                               # two: this may be resumed after a draw, before any _process
	var edge := float((game.vignette.material as ShaderMaterial).get_shader_parameter("hurt"))
	_check(struck and edge > 0.0,
		"HURT FEEL PASS (a blow on you in first person: the view jolts, a red edge closes in, your hands flinch; look only, driven directly by the bot)")
	_shot("hurt_first_person")
	# Vig, playing build 60: "Your Turn appears during impact". The turn is announced when the blow has landed, not on top of it.
	game._turn_told = ""                                           # as if the turn had just come round with that blow
	rv._strike_fx(mob, game.me(), {"ok": true, "label": "HIT", "dmg": 3})
	game._refresh()
	var during := _turn_says(game)
	await _until(func(): return not rv.blow_showing(), 2.0)
	await _frames(3)
	_check(ready and during.contains("strikes") and not during.contains("left") and _turn_says(game).contains("left") and not _turn_says(game).contains("strikes"),
		"TURN WAITS PASS (\"%s\" while the blow shows, then \"%s\")" % [during, _turn_says(game)])
	await _until(func(): return rv.hurt <= 0.01 and rv._trauma <= 0.01, 2.0)
	_check(rv.hurt <= 0.01 and rv._trauma <= 0.01, "HURT SETTLES PASS (the jolt and the red edge are gone inside two seconds)")
	Engine.time_scale = scale_was


## The newest attack a skeleton rolled, off this screen's own log ({} if none after line `after`).
func _mob_roll(game: Node, after: int) -> Dictionary:
	var found := {}
	for e in game.view.get("log", []):
		if int(e.n) > after and e.roll.has("target") and str(game.view.actors.get(str(e.who), {}).get("kind", "")) == "mob":
			found = e
	return found


## Does the dice strip, once the die has landed, say who hit whom and for how much?
func _strip_reads(game: Node, after: int) -> bool:
	await _until(func(): return game._die_spin <= 0.0, 2.0)
	var e := _mob_roll(game, after)
	var said: String = game.dice_label.text
	return game.dice_box.visible and game.dice_title.text == str(e.text) and str(e.roll.label) in said \
		and (not bool(e.roll.ok) or "%d damage" % int(e.roll.dmg) in said)


## A blow the HOST rolled, taken in first person: stand there and end the turn until a skeleton lands
## one. Whose turn it was, who swung at whom and the damage must be on the screen, and the view must
## jolt by itself (nothing is driven by hand here; HURT FEEL above is the staged one).
func _real_blow_check(game: Node) -> void:
	var rv: Node3D = game.rv
	var after := int(game.view.log[-1].n)
	var jolts0: int = rv.jolts
	var hp0 := int(game.view.actors[game.me()].hp)
	var turn_named := false
	var fp := true
	var read := true
	var rolls := 0
	var blow := {}
	for i in 10:
		if not blow.is_empty() or str(game.view.phase) == "ended":
			break
		if game.my_turn():
			await _click("END TURN")
		var until := Time.get_ticks_msec() + 9000
		while Time.get_ticks_msec() < until and str(game.view.phase) != "ended":
			await _frames(1)
			var now := str(game.view.active)
			var who: Dictionary = game.view.actors.get(now, {})
			if str(who.get("kind", "")) == "mob" and str(who.name) in _turn_says(game):
				turn_named = true
			var e := _mob_roll(game, after)
			if not e.is_empty():
				fp = fp and rv.mode == "fp"
				read = (await _strip_reads(game, after)) and read
				rolls += 1
				after = int(_mob_roll(game, after).n)
				if bool(e.roll.ok) and str(e.roll.target) == game.me():
					blow = e
					_shot("real_blow_first_person")
					break
			elif game.my_turn():
				break
	var lost := hp0 - int(game.view.actors[game.me()].hp)
	_check(not blow.is_empty() and turn_named and fp and read and rv.jolts > jolts0 and lost >= int(blow.roll.dmg),
		"REAL BLOW PASS (%d skeleton rolls by the host in first person: the banner named whose turn it was, the strip read \"%s\" and \"%s\", your view jolted, %d health gone)" % [
			rolls, game.dice_title.text, game.dice_label.text, lost])


## A stand-in phone: a real WebSocket guest (same code the app uses to join someone else's table).
func _guest(port: int, role: String, who: String, token := "") -> Node:
	var g: Node = Guest.new()
	g.client.persist = false                    # many stand-ins share this one device's storage
	add_child(g)
	g.start("ws://127.0.0.1:%d" % port, role, who, token)
	return g


## The stand-in HOST phone's own seat on a stand-in table (peer 0: the only player seat that may START).
class LocalSeat extends Node:
	var client: RefCounted = Client.new()

	func attach(host: Node, role: String, who: String) -> void:
		client.persist = false
		client.role = role
		client.player_name = who
		client.send.connect(func(m: Dictionary): host.handle_local(m))
		host.local.connect(func(m: Dictionary): client.on_msg(m))
		client.hello()

	func stop() -> void:
		pass


func _host_seat(host: Node, who: String) -> Node:
	var s := LocalSeat.new()
	add_child(s)
	s.attach(host, "player", who)
	return s


func _until(cond: Callable, secs := 8.0) -> bool:
	var until := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < until:
		if cond.call():
			return true
		await _frames(2)
	return cond.call()


## The rules bot takes this phone's turns (through its own seat) until `done` or the session ends.
func _bot_plays(game: Node, done: Callable) -> void:
	var until := Time.get_ticks_msec() + 90000
	while not done.call() and str(game.view.phase) != "ended" and Time.get_ticks_msec() < until:
		var a: Dictionary = Bot.next_action(game.view, "blade")
		if not a.is_empty():
			get_node("/root/Net").client.act(a)
		await _frames(2)


## The robot DM's live line. tools/autoplay.sh starts the real server (server/dm_server.mjs) with a
## mock model and a PRETEND price, so two calls fit under its cap and the third is refused. Real
## HTTP, the real server, the real cap code. No model, no key, no money.
func _live_dm_checks() -> void:
	var url := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dm-test-url="):
			url = a.trim_prefix("--dm-test-url=")
	if url == "":
		_check(false, "LIVE DM PASS (no --dm-test-url given: tools/autoplay.sh starts the mock server)")
		return
	var net: Node = get_node("/root/Net")
	var says := func(game: Node) -> PackedStringArray:
		var out: PackedStringArray = []
		for e in game.view.get("log", []):
			if str(e.kind) == "say":
				out.append(str(e.text))
		return out
	# ---- 1. A server that answers: the opening is its words.
	net.dm_url = url
	net.next_seed = 20261221
	await _click("PLAY SOLO")
	await _frames(5)
	await _click("TABLE HOST")
	await _wait_scene("Game")
	var game := get_tree().current_scene
	await _frames(10)
	_check(game.find_child("LiveDM", true, false) != null and bool(game.view.get("live", false)),
		"LIVE DM LOBBY PASS (the join screen says the narration is live)")
	_shot("live_dm_lobby")
	await _click("START")
	await _frames(10)
	await _click("BLADE")
	var remote: RefCounted = net.table.narrator.provider
	var t0 := Time.get_ticks_msec()
	var answered: bool = await _until(func(): return remote.live >= 2 and says.call(game).size() >= 2)
	var opening: PackedStringArray = says.call(game)
	_check(answered and opening.size() >= 2 and opening[0].begins_with("(mock) ") and remote.fell_back == 0,
		"LIVE DM PASS (the opening came from the server over HTTP in %d ms: \"%s\")" % [Time.get_ticks_msec() - t0, opening[0] if opening.size() > 0 else ""])
	await _frames(20)
	_check(answered and not _offline_shown(game), "LIVE DM NOT OFFLINE PASS (while the server speaks, the story card doesn't say offline)")
	_shot("live_dm_opening")
	# ---- 2. The server's cap: the third call is refused there, and the built-in line covers the beat.
	await _click("ROLL d20")
	var covered: bool = await _until(func(): return remote.fell_back >= 1 and says.call(game).size() > opening.size())
	var after: PackedStringArray = says.call(game)
	_check(covered and remote.resting() and remote.asked == 3 and bool(game.view.first_roll) and not after[-1].begins_with("(mock)"),
		"LIVE DM CAP PASS (the server refused call 3 at its cap; the built-in line \"%s\" covered the beat and the phone stopped asking)" % (after[-1] if after.size() > 0 else ""))
	await _frames(5)
	_check(covered and _offline_shown(game), "LIVE DM GOES OFFLINE PASS (the server stopped answering mid-game: the card says so from the first line it covers)")
	await _click("PAUSE")
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	# ---- 3. Nobody answering at all: the table opens on the built-in lines and never stalls.
	net.dm_url = "http://127.0.0.1:9"
	get_node("/root/Save").clear()
	net.next_seed = 20261221
	net.start_solo("torch")
	get_node("/root/Loader").go("res://scenes/game.tscn")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _frames(10)
	await _click("START")
	await _frames(10)
	t0 = Time.get_ticks_msec()
	await _click("BLADE")
	var dead: RefCounted = net.table.narrator.provider
	var opened: bool = await _until(func(): return says.call(game).size() >= 3, 10.0)
	var waited := Time.get_ticks_msec() - t0
	_check(opened and dead.live == 0 and dead.fell_back >= 1 and str(game.view.phase) == "explore" and waited < int(net.dm_wait * 1000.0) + 1500,
		"LIVE DM DOWN PASS (no server answering: the built-in lines opened the game after %d ms and play went on)" % waited)
	await _click("PAUSE")
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	# ---- 4. A live server killed in the middle of the fight (the real process, SIGKILL).
	var kill_url := ""
	var kill_pid := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dm-kill-url="):
			kill_url = a.trim_prefix("--dm-kill-url=")
		elif a.begins_with("--dm-kill-pid="):
			kill_pid = int(a.trim_prefix("--dm-kill-pid="))
	net.dm_url = kill_url
	get_node("/root/Save").clear()
	net.next_seed = 20261221
	net.start_solo("torch")
	get_node("/root/Loader").go("res://scenes/game.tscn")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _frames(10)
	await _click("START")
	await _frames(10)
	await _click("BLADE")
	var doomed: RefCounted = net.table.narrator.provider
	Engine.time_scale = 3.0
	await _bot_plays(game, func(): return bool(game.view.fight))
	var before_kill: int = doomed.live
	var fell0: int = doomed.fell_back
	if kill_pid > 0:
		OS.kill(kill_pid)
	t0 = Time.get_ticks_msec()
	await _bot_plays(game, func(): return doomed.fell_back > fell0)
	var gap := Time.get_ticks_msec() - t0
	var in_fight := bool(game.view.fight)
	await _bot_plays(game, func(): return false)
	Engine.time_scale = 1.0
	await _until(func(): return net.table._slots.is_empty(), 5.0)
	_check(kill_pid > 0 and before_kill >= 3 and fell0 == 0 and in_fight and doomed.fell_back > 1 and str(game.view.phase) == "ended" and net.table._slots.is_empty(),
		"LIVE DM KILLED PASS (the server gave %d lines, then its process was killed mid-fight: the next built-in line came %d ms later, %d beats were covered and the session played to its end)" % [before_kill, gap, doomed.fell_back])
	net.dm_url = ""
	await _click("TITLE")
	await _wait_scene("Title")
	get_node("/root/Save").clear()
	get_tree().reload_current_scene()
	await _frames(10)
	_check(_find("CONTINUE") == null, "LIVE DM CLEANUP PASS (back at a clean title)")


func _offline_shown(game: Node) -> bool:
	var l := game.hud.find_child("OfflineDM", true, false) as Label
	return l != null and l.is_visible_in_tree() and l.text.contains("Offline") and game.say_label.get_parent().is_ancestor_of(l)


func _table_checks() -> void:
	var net: Node = get_node("/root/Net")
	var save: Node = get_node("/root/Save")
	NetScript.HostNetwork.save_card("Cellar Door", "torch-and-rope")     # stand-in hotspot card for the join screen
	# ---- This phone hosts. Nobody else is looking, so the "strongest phone" is this one.
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	_shot("friends_roles")
	await _click("I'M A PLAYER")
	await _wait_scene("Game")
	var game := get_tree().current_scene
	_check(net.mode == "host" and net.host != null and net.host.ws_port > 0 and str(net.table.session).length() == 6,
		"HOST PASS (no table on the network, so this phone opened one: port %d)" % (net.host.ws_port if net.host != null else 0))
	# CI's APK carries the browser build in res://webclient; the bot uses a one-file stand-in.
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://webclient_stub"))
	var f := FileAccess.open("user://webclient_stub/index.html", FileAccess.WRITE)
	f.store_string("<html><body>rnddnd browser client stand-in</body></html>")
	f.close()
	net.host.http.root = "user://webclient_stub"
	net.publish()
	var req := HTTPRequest.new()
	add_child(req)
	req.request("http://127.0.0.1:%d/?s=%s&w=%d" % [net.host.http.port, net.table.session, net.host.ws_port])
	var res: Array = await req.request_completed
	req.queue_free()
	_check(int(res[1]) == 200 and "browser client stand-in" in (res[3] as PackedByteArray).get_string_from_utf8(),
		"WEB JOIN PASS (the host phone itself serves the browser client on the local network: HTTP %d)" % int(res[1]))
	var bo: Node = _guest(net.host.ws_port, "player", "Bo")
	var tv: Node = _guest(net.host.ws_port, "tv", "")
	var seated: bool = await _until(func(): return bo.client.seat != "" and tv.client.seat != "" and game.view.get("seats", []).size() == 3)
	await _frames(10)
	_check(seated and Rules.heroes(net.table.state).size() == 2,
		"JOIN PASS (a second phone and a table screen sat down over real sockets; no code typed)")
	# The hero pick (Duff, Dec 21 2026: "Add a fifth"): five heroes, no two alike, tapped in the lobby.
	var pick: Node = game.find_child("HeroPick", true, false)
	var bo_cls: String = str(net.table.state.actors[str(bo.client.view.you)].cls)
	var bo_btn: Button = game.find_child("Hero_" + bo_cls, true, false)
	_check(pick != null and pick.get_child_count() == 5 and bo_btn != null and bo_btn.disabled and bo_btn.get_node("Col/Who").text == "Taken" and bo_btn.get_node("Col/Holder").text == "Bo",
		"HERO PICK PASS (five heroes in the lobby; Bo's %s shows his name and can't be taken)" % bo_cls)
	var faces := {}
	if pick != null:
		for b in pick.get_children():
			if HeroTile.faults(b).is_empty() and (b as Button).size.y >= 150.0 and (b as Button).size.x >= 100.0:
				faces[(b.get_node("Col/Picture") as TextureRect).texture.resource_path] = true
	_check(faces.size() == 5, "HERO PICTURE PASS (each hero button shows its own hero: %d of 5)" % faces.size())
	await _click_node(game.find_child("Hero_bard", true, false))
	await _until(func(): return str(net.table.state.actors[game.me()].cls) == "bard", 5.0)
	await _frames(10)
	var line: Label = game.find_child("HeroLine", true, false)
	var bard_lit: Button = game.find_child("Hero_bard", true, false)
	_check(str(net.table.state.actors[game.me()].cls) == "bard" and line != null and line.text.begins_with("Bard:") and bard_lit != null and bard_lit.get_node("Col/Who").text == "You",
		"BARD PICK PASS (one tap made this phone the bard; the lobby says what he does: %s)" % (line.text if line != null else ""))
	await _shot("hero_pick")
	bo.client.act({"t": "pick", "cls": "bard"})
	await _frames(10)
	_check(str(net.table.state.actors[str(bo.client.view.you)].cls) == bo_cls, "BARD TAKEN PASS (another phone can't take the bard from this one)")
	await _click_node(game.find_child("Hero_knight", true, false))
	await _until(func(): return str(net.table.state.actors[game.me()].cls) == "knight", 5.0)
	var url: String = net.join_url()
	var has_wifi: bool = game.find_child("WifiCode", true, false) != null
	var has_link: bool = game.find_child("TableCode", true, false) != null
	_check(has_wifi and (has_link or net.my_addresses().is_empty()) and str(tv.client.view.join.get("wifi", "")).begins_with("WIFI:T:WPA;S:Cellar Door;"),
		"QR PASS (join screen shows the Wi-Fi code%s; the table screen gets the same codes)" % (" and the table link " + url if has_link else "; this box has no local address, so no link code"))
	_shot("host_lobby")
	# Codex review 6431914765: a guest phone must not be able to start the table.
	var rng_was: int = net.table.state.rng
	bo.client.act({"t": "start"})
	await _frames(20)
	_check(str(net.table.state.phase) == "lobby" and net.table.state.rng == rng_was and _find("START") != null and game.find_child("Secret", true, false) == null,
		"START GUARD PASS (a guest phone's START is refused by the host: still the lobby, no cards dealt)")
	await _click("START")
	await _frames(10)
	await _click("BLADE")
	bo.client.act({"t": "hand", "item": "lockpick"})
	await _until(func(): return str(game.view.phase) == "explore")
	await _click("ROLL d20")
	await _frames(8)
	await _click("END TURN")
	var bo_hero: String = str(bo.client.view.you)
	await _until(func(): return str(game.view.active) == bo_hero and game.rv.watch == bo_hero)
	_check(str(game.view.active) == bo_hero and game.rv.mode == "fp" and game.rv.watch == bo_hero and _turn_says(game).begins_with("Watching"),
		"SPECTATE PASS (off-turn, this phone looks through the active hero's eyes: %s)" % _turn_says(game))
	bo.client.act({"t": "move", "to": [3, 3]})
	await _settle(game)
	_shot("spectate")
	await _click("SHEET")
	await _frames(5)
	_check(_has_label(str(game.view.actors[game.me()].secret)) and _fact(game, "Bag") == "Blade", "SPECTATE SHEET PASS (own sheet and bag while watching)")
	await _click("CLOSE")
	# Codex review 6431914765: the same phone joining again as the table screen, even showing its
	# player key, gets a plain table-screen seat and none of the player's private truth.
	var spy: Node = _guest(net.host.ws_port, "tv", "", str(bo.client.token))
	await _until(func(): return spy.client.seat != "" and not spy.client.view.is_empty())
	var spy_text := JSON.stringify(spy.client.view)
	_check(str(spy.client.role) == "tv" and spy.client.seat != bo.client.seat and str(spy.client.view.get("you", "x")) == ""
		and not "\"secret\"" in spy_text and not "\"inv\"" in spy_text and int(net.table.seats[bo.client.seat].peer) >= 0,
		"ROLE GUARD PASS (a player's seat key shown while joining as the table screen opens a TV seat only: no card, no bag; the player keeps the seat)")
	spy.stop()
	spy.queue_free()
	var tv_text := JSON.stringify(tv.client.view)
	_check(str(tv.client.view.role) == "tv" and not "\"secret\"" in tv_text and not "\"inv\"" in tv_text,
		"TV TRUTH PASS (the table screen is sent public truth only: no secret cards, no bags)")
	var turn_was: String = str(net.table.state.order[int(net.table.state.turn)])
	tv.client.act({"t": "end"})
	await _frames(15)
	_check(str(net.table.state.order[int(net.table.state.turn)]) == turn_was, "TV READ-ONLY PASS (the table screen cannot act)")
	# A phone falls asleep and comes back.
	var seat: String = bo.client.seat
	bo.drop()
	var away: bool = await _until(func(): return int(net.table.seats[seat].peer) < 0, 5.0)
	var back: bool = await _until(func(): return bo.status == "online" and int(net.table.seats[seat].peer) >= 0, 10.0)
	_check(away and back and bo.reconnects >= 1 and bo.client.seat == seat and int(bo.client.view.actors[bo_hero].x) == 3,
		"REJOIN PASS (dropped phone reconnected by itself to the same seat, hero and tile)")
	# The host closes the app and opens it again.
	var session: String = str(net.table.session)
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	await _frames(5)
	await _click("CONTINUE")
	await _wait_scene("Game")
	game = get_tree().current_scene
	var walked_back: bool = await _until(func(): return net.table != null and net.table.seats.has(seat) and int(net.table.seats[seat].peer) >= 0 and bo.status == "online", 12.0)
	_check(walked_back and str(net.table.session) == session and str(game.view.active) == bo_hero and int(net.table.state.actors[bo_hero].x) == 3,
		"HOST RESTART PASS (host closed and reopened: same table, same turn, and the guest walked back in)")
	bo.stop()
	tv.stop()
	bo.queue_free()
	tv.queue_free()
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	save.clear()
	get_tree().reload_current_scene()
	await _frames(10)

	# ---- Codex review 6431914765, through the real app: this device sits down as a PLAYER at someone
	# else's table (its seat key is saved on the device), leaves, and joins the same table again as
	# the TABLE SCREEN. It must come back as a plain table screen, not as that player.
	var first: Node = Host.new()
	add_child(first)
	first.lan_port = net.lan_port
	first.open(Table.open(20261222, {}, false), 8390, 8391)
	var pat: Node = _host_seat(first, "Pat")
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("I'M A PLAYER")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _until(func(): return net.mode == "guest" and not game.view.is_empty())
	var my_seat: String = str(net.client.seat)
	var my_key: String = str(net.client.token)
	var was_player: bool = net.mode == "guest" and str(game.view.get("you", "")) != "" and Client.recall(str(first.table.session), "player") == my_key and my_key != ""
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	await _until(func(): return int(first.table.seats[my_seat].peer) < 0, 5.0)
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("THIS IS THE TABLE SCREEN")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _until(func(): return net.mode == "guest" and not game.view.is_empty())
	await _frames(10)
	var now_text := JSON.stringify(game.view)
	_check(was_player and str(net.client.role) == "tv" and str(game.view.get("role", "")) == "tv" and str(game.view.get("you", "x")) == "" and str(net.client.seat) != my_seat
		and not "\"secret\"" in now_text and not "\"inv\"" in now_text and game.find_child("Start", true, false) == null
		and str(first.table.seats[my_seat].role) == "player" and int(first.table.seats[my_seat].peer) < 0,
		"TV REJOIN PASS (same device, same table: player seat saved, left, came back as the table screen with no private seat)")
	await _shot("tv_rejoin")
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	pat.queue_free()
	first.close()
	first.queue_free()
	await _frames(10)

	# ---- This device as the TABLE SCREEN of someone else's table (found on the network, nothing typed).
	var other: Node = Host.new()
	add_child(other)
	other.lan_port = net.lan_port
	other.open(Table.open(20261220, {}, false), 8410, 8411)
	other.table.public = {"url": "http://192.168.43.1:8377/?s=%s&w=8378" % other.table.session, "wifi": "WIFI:T:WPA;S:Cellar Door;P:torch-and-rope;;", "ssid": "Cellar Door"}
	var ann: Node = _host_seat(other, "Ann")                       # that table's own host phone
	var cy: Node = _guest(other.ws_port, "player", "Cy")
	await _until(func(): return ann.client.seat != "" and cy.client.seat != "")
	var window_was := get_window().size
	get_window().size = Vector2i(960, 540)
	await _frames(10)
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("THIS IS THE TABLE SCREEN")
	await _wait_scene("Game")
	game = get_tree().current_scene
	var found: bool = await _until(func(): return net.mode == "guest" and str(net.client.role) == "tv" and not game.view.is_empty())
	if not found:
		print("  discovery: mode=%s status=%s refusal=%s role=%s view=%d tables=%s" % [net.mode, net.status, net.refusal, net.client.role, game.view.size(), str(net.tables)])
	_check(found and net.host == null, "DISCOVERY PASS (found the table on the local network and joined as the table screen; it does not host)")
	await _frames(20)
	await _shot("tv_lobby")
	var tv_bad := _wide_faults(game, 0.0)
	_check(tv_bad.is_empty() and game.size.x > 1600.0, "TV LOBBY PASS (the codes, the table and the title are all on the table screen, %dx%d%s)" % [int(game.size.x), int(game.size.y), "" if tv_bad.is_empty() else ": " + "; ".join(tv_bad)])
	ann.client.act({"t": "start"})
	await _frames(5)
	ann.client.act({"t": "hand", "item": "torch"})
	cy.client.act({"t": "hand", "item": "blade"})
	await _until(func(): return str(game.view.phase) == "explore")
	Engine.time_scale = 3.0
	var guard := 0
	while not bool(other.table.state.flags.fight) and guard < 60:
		guard += 1
		for g in [ann, cy]:
			var a: Dictionary = Bot.next_action(g.client.view, "torch")
			if not a.is_empty():
				g.client.act(a)
				await _frames(12)
	var tv_after := int(game.view.log[-1].n) if not game.view.log.is_empty() else 0
	var tv_reads := ""
	for i in 8:                                                     # a few blows so the TV has dice to show
		if i >= 3 and tv_reads != "":
			break
		for g in [ann, cy]:
			var a2: Dictionary = Bot.next_action(g.client.view, "torch")
			if not a2.is_empty():
				g.client.act(a2)
		if tv_reads == "" and await _until(func(): return not _mob_roll(game, tv_after).is_empty(), 6.0):
			var turn: String = game.banner.text
			if await _strip_reads(game, tv_after):
				tv_reads = "%s / %s" % [game.dice_title.text, game.dice_label.text]
			tv_after = int(game.view.log[-1].n)
			print("  tv: banner \"%s\"" % turn.replace("\n", " | "))
		await _until(func(): return not Rules.mob_turn_due(other.table.state), 6.0)
		await _frames(10)
	Engine.time_scale = 1.0
	await _settle(game)
	await _shot("tv_fight")
	_check(game.role() == "tv" and game.act_btn == null and game.rv.mode == "top" and game.say_label.text != "" and bool(game.view.fight),
		"TV VIEW PASS (map, turn banner, narration and dice; no controls): \"%s\"" % game.say_label.text)
	_check(tv_reads != "" and "'s turn" in game.banner.text, "TV BLOW PASS (a skeleton's host-rolled attack, readable on the table screen: \"%s\"; the banner says \"%s\")" % [tv_reads, game.banner.text.replace("\n", " | ")])
	get_window().size = window_was                                 # not always 540x960: RESOLUTION picks a taller phone
	await _frames(10)
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	for g in [ann, cy]:
		g.stop()
		g.queue_free()
	other.close()
	other.queue_free()
	await _frames(10)

	# ---- This device as the human DUNGEON MASTER's private phone.
	other = Host.new()
	add_child(other)
	other.lan_port = net.lan_port
	other.open(Table.open(20261221, {}, false), 8430, 8431)
	ann = _guest(other.ws_port, "player", "Ann")
	cy = _guest(other.ws_port, "player", "Cy")
	await _until(func(): return ann.client.seat != "" and cy.client.seat != "")
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("I'M THE GAME MASTER")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _until(func(): return not game.view.is_empty() and str(game.view.role) == "dm")
	_check(str(other.table.state.dm) == "human" and game.role() == "dm", "PLAYER DM PASS (a person took the DM seat: the robot steps back)")
	await _frames(10)
	await _click("START")
	await _frames(5)
	ann.client.act({"t": "hand", "item": "torch"})
	cy.client.act({"t": "hand", "item": "blade"})
	await _until(func(): return str(game.view.phase) == "explore")
	ann.client.act({"t": "listen"})
	await _frames(15)
	_shot("dm_phone")
	_check(game.view.actors.has("mob_warrior") and not ann.client.view.actors.has("mob_warrior"),
		"DM TRUTH PASS (the DM phone sees the skeletons the players have not found)")
	await _click("WHISPER")
	await _frames(5)
	_shot("dm_whisper")
	await _click("You notice something")
	await _frames(15)
	var heard: bool = "You notice something" in JSON.stringify(ann.client.view.log)
	var leaked: bool = "You notice something" in JSON.stringify(cy.client.view.log)
	_check(heard and not leaked, "WHISPER PASS (the whisper reached one phone and never the other)")
	await _click("TOOLS")
	await _frames(5)
	await _click("ROLL d20 (BEHIND")
	await _frames(10)
	await _click("TOOLS")
	await _frames(5)
	await _click("ROLL d20 (TABLE")
	await _frames(10)
	var ann_log := JSON.stringify(ann.client.view.log)
	_check("behind the screen" in JSON.stringify(game.view.log) and not "behind the screen" in ann_log and "The GM rolls" in ann_log,
		"DM SCREEN PASS (the private roll stayed on the DM phone; the public roll reached the table)")
	await _click("SAY")
	await _frames(5)
	var prompt := _find("East.") if _find("East.") != null else _find("You catch") if _find("You catch") != null else _find("Nice roll") if _find("Nice roll") != null else _find("Just dripping") if _find("Just dripping") != null else _find("Nothing clear")
	var prompt_text := prompt.text if prompt != null else ""
	if prompt != null:
		await _click_node(prompt)
	await _frames(15)
	_check(prompt_text != "" and prompt_text in JSON.stringify(cy.client.view.log),
		"PROMPT CARD PASS (the robot's line came to the human DM as a card; one tap said it to the table)")
	# Slice 2 fix (Dec 22): the DM phone in a fight. The turn order used to wrap in the narrow banner
	# and hide behind the story card.
	net.client.act({"t": "start_fight"})
	await _until(func(): return bool(game.view.get("fight", false)), 6.0)
	await _frames(15)
	var talk: Control = game.talk  # the story card (a rebuilt one can't take the name "Talk" yet)
	var order: Control = game.get("order_label")
	var bf: Font = game.banner.get_theme_font("font")
	var banner_h: float = bf.get_multiline_string_size(game.banner.text, HORIZONTAL_ALIGNMENT_CENTER, game.banner.size.x, game.banner.get_theme_font_size("font_size")).y
	_check(_words_fit(game.banner) and game.banner.get_global_rect().position.y + banner_h <= talk.get_global_rect().position.y + 1
		and order != null and order.visible and _inside(order) and order.get_global_rect().end.y <= talk.get_global_rect().position.y + 1,
		"DM FIGHT LAYOUT PASS (the DM phone's banner and turn order fit above the story card, no word cut)")
	await _shot("dm_fight")
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	for g in [ann, cy]:
		g.stop()
		g.queue_free()
	other.close()
	other.queue_free()
	save.clear()
	await _frames(10)



# ---------------------------------------------------------------- slice 2: remote play + host handoff

## A stand-in phone at a table far away: a real WebSocket seat through the server's table room.
func _remote_guest(url: String, code: String, role: String, who: String, token := "") -> Node:
	var g: Node = Guest.new()
	g.client.persist = false
	add_child(g)
	g.start(Relay.seat_url(url, code), role, who, token)
	return g


## Plays one seat from its own view, like a person on another phone would.
class BotSeat extends Node:
	const BotRules = preload("res://scripts/rnd_bot.gd")
	var guest: Node
	var hand := "torch"
	var _wait := 0.0
	var acted := 0

	func _process(dt: float) -> void:
		_wait -= dt
		if guest == null or _wait > 0.0 or guest.status != "online" or not guest.client.pending.is_empty():
			return
		var a: Dictionary = BotRules.next_action(guest.client.view, hand)
		if not a.is_empty():
			guest.client.act(a)
			acted += 1
			_wait = 0.35


func _bot_seat(g: Node, hand: String) -> Node:
	var b := BotSeat.new()
	b.guest = g
	b.hand = hand
	add_child(b)
	return b


func _remote_checks() -> void:
	var url := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dm-test-url="):
			url = a.trim_prefix("--dm-test-url=")
	if url == "":
		_check(false, "REMOTE PASS (no --dm-test-url given: tools/autoplay.sh starts the server with its table relay)")
		return
	var net: Node = get_node("/root/Net")
	var save: Node = get_node("/root/Save")
	net.dm_url = url
	net.claim_after = 2.0
	net.beat_every = 0.5                                           # the real 3 s goes with the real 20 s wait
	# ---- 1. This phone hosts; a friend far away joins through the server.
	NetScript.HostNetwork.save_card("Cellar Door", "torch-and-rope")     # all three join codes on show
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("I'M A PLAYER")
	await _wait_scene("Game")
	var game := get_tree().current_scene
	var up: bool = await _until(func(): return net.relay != null and net.relay.online(), 10.0)
	await _frames(10)
	if net.host != null:
		net.lan_ip_override = "192.168.43.1"                        # a stand-in hotspot address: all three codes show
		net.host.http.root = "user://webclient_stub"                # the browser-client stand-in from the table checks
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://webclient_stub"))
		var stub := FileAccess.open("user://webclient_stub/index.html", FileAccess.WRITE)
		stub.store_string("<html><body>stand-in</body></html>")
		stub.close()
		net.publish()
		await _frames(10)
	var code: String = str(net.relay.code) if net.relay != null else ""
	_check(up and code.length() == 6 and game.find_child("RemoteCode", true, false) != null and _find("TURN OFF") != null,
		"REMOTE INVITE PASS (the host opened a table room on the server; the lobby shows the from-anywhere code %s)" % code.to_upper())
	_shot("remote_lobby")

	var far: Node = _remote_guest(url, code, "player", "You")     # named like a tile's own word, so is Free below (Codex on 3ebf0a9)
	var sat: bool = await _until(func(): return far.client.seat != "" and game.view.get("seats", []).size() == 2, 10.0)
	_check(sat and net.relay.remote_seats() == 1, "REMOTE JOIN PASS (a phone with no Wi-Fi to the host sat down through the server)")
	# A full lobby (Dec 22 fix): all three join codes, four players and a table screen, at every text
	# size. Nothing may cover the top bar (PAUSE + title), run off the sides, or push START out of reach.
	var extra: Array = [_remote_guest(url, code, "player", "Free"), _remote_guest(url, code, "player", "Bartholomew-Jo"), _remote_guest(url, code, "tv", "")]
	await _until(func(): return game.view.get("seats", []).size() == 5, 10.0)
	await _frames(10)
	var st: Node = get_node("/root/Settings")
	var size_was: int = int(st.get_value("text_size"))
	var fits: PackedStringArray = []
	var all_fit := true
	var tiles: PackedStringArray = []                              # what the hero tiles got wrong, any size, both contrasts
	var hc_was: bool = bool(st.get_value("high_contrast"))
	for ts in [1, 3, 0, 2]:                                        # NORMAL, HUGE, SMALL, LARGE
		st.set_value("text_size", ts)
		st.set_value("high_contrast", true)
		await _frames(12)
		tiles.append_array(_hero_tiles(game))
		if ts == 3:
			if not await _show_tiles(game):
				tiles.append("HUGE, high contrast: the tiles' words don't fit on screen together")
			await _shot("hero_pick_high_contrast_huge")
		st.set_value("high_contrast", false)
		await _frames(12)
		tiles.append_array(_hero_tiles(game))
		var why: String = await _lobby_fit(game)
		fits.append("%s %s" % [st.TEXT_NAMES[ts], "ok" if why == "" else why])
		all_fit = all_fit and why == ""
		if ts == 1:
			await _shot("remote_lobby_full")
		elif ts == 3:
			await _shot("remote_lobby_full_huge")
			if not await _show_tiles(game):
				tiles.append("HUGE: the tiles' words don't fit on screen together")
			await _shot("hero_pick_huge")
	st.set_value("text_size", size_was)
	st.set_value("high_contrast", hc_was)
	await _frames(10)
	_check(tiles.is_empty(), "HERO TILES PASS (4 heroes taken, 4 text sizes, both contrasts: yours says YOU, theirs say their names in full%s)" % ("" if tiles.is_empty() else ": " + "; ".join(tiles)))
	var codes_n := 0
	for n in ["WifiCode", "TableCode", "RemoteCode"]:
		if game.find_child(n, true, false) != null:
			codes_n += 1
	net.lan_ip_override = ""
	_check(codes_n == 3 and game.view.get("seats", []).size() == 5 and all_fit,
		"LOBBY FIT PASS (host lobby, %d join codes, 4 players + TV, %.0fx%.0f: %s)" % [codes_n, game.size.x, game.size.y, ", ".join(fits)])
	for g in extra:
		g.stop()
		g.queue_free()
	await _until(func(): return game.view.get("seats", []).size() == 2, 10.0)
	await _click("TURN OFF")
	await _frames(5)
	var late: Node = _remote_guest(url, code, "player", "Late")
	var shut: bool = await _until(func(): return late.status == "refused", 8.0)
	_check(shut and not net.invites and game.find_child("RemoteCode", true, false) == null and _find("INVITE FROM ANYWHERE") != null,
		"INVITES OFF PASS (one tap closed remote invites: a new friend is refused, the code leaves the lobby)")
	late.stop()
	late.queue_free()
	var typo: Node = _remote_guest(url, "zzzzzz", "player", "Typo")
	var told: bool = await _until(func(): return typo.status == "refused", 8.0)
	_check(told and typo.refusal == typo.NO_TABLE and typo.reconnects == 0, "WRONG CODE PASS (a code with no table is told so, not left knocking)")
	typo.stop()
	typo.queue_free()
	await _click("INVITE FROM ANYWHERE")
	await _frames(5)
	await _click("START")
	await _frames(10)
	await _click("BLADE")
	far.client.act({"t": "hand", "item": "lockpick"})
	await _until(func(): return str(game.view.phase) == "explore", 10.0)
	var mine: String = str(game.view.you)
	var theirs: String = str(far.client.view.get("you", ""))
	var my_secret: String = str(game.view.actors[mine].get("secret", ""))
	var far_secret: String = str(far.client.view.actors.get(theirs, {}).get("secret", ""))
	await _until(func(): return net.relay.saves_sent >= 2, 5.0)
	_check(theirs != "" and my_secret != "" and far_secret != "" and not my_secret in JSON.stringify(far.client.view)
		and not far_secret in JSON.stringify(game.view) and net.relay.saves_sent >= 2,
		"REMOTE TRUTH PASS (through the server each phone still gets only its own truth; the host sent %d checkpoints)" % net.relay.saves_sent)
	var far_seat: String = far.client.seat
	far.drop()
	var away: bool = await _until(func(): return int(net.table.seats[far_seat].peer) < 0, 6.0)
	var back: bool = await _until(func(): return far.status == "online" and int(net.table.seats[far_seat].peer) >= 0, 10.0)
	_check(away and back and far.client.seat == far_seat, "REMOTE REJOIN PASS (the far phone dropped and came back to the same seat through the server)")
	far.stop()
	far.queue_free()
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	save.clear()
	get_tree().reload_current_scene()
	await _frames(10)

	await _sleeping_table_checks()

	# ---- 2. Someone else's phone hosts, this phone sits at it on the Wi-Fi, a friend far away
	# joins through the server; then the host phone dies mid-session.
	var first: Node = Host.new()
	add_child(first)
	first.lan_port = net.lan_port
	first.beat_every = net.beat_every
	first.open(Table.open(20261223, {}, false), 8392, 8393)
	var rel: Node = Relay.new()
	rel.beat_every = net.beat_every
	add_child(rel)
	first.relay = rel
	rel.opened.connect(func(c: String): first.table.remote = {"code": c, "heir": "autoplay-heir"})
	rel.start(url, first.table, first, "", "", "autoplay-heir")
	var pat: Node = _host_seat(first, "Pat")
	await _until(func(): return rel.online(), 10.0)
	var far2: Node = _remote_guest(url, str(rel.code), "player", "Far")
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("I'M A PLAYER")
	await _wait_scene("Game")
	game = get_tree().current_scene
	await _until(func(): return net.mode == "guest" and game.view.has("heir") and far2.client.seat != "", 10.0)
	net.client.act({"t": "pick", "cls": "bard"})                    # this phone plays the bard
	await _until(func(): return str(first.table.state.actors[str(game.view.get("you", ""))].cls) == "bard", 6.0)
	pat.client.act({"t": "start"})
	await _until(func(): return str(first.table.state.phase) == "opening", 6.0)
	pat.client.act({"t": "hand", "item": "blade"})
	far2.client.act({"t": "hand", "item": "torch"})
	net.client.act({"t": "hand", "item": "lockpick"})
	await _until(func(): return str(first.table.state.phase) == "explore", 8.0)
	pat.client.act({"t": "listen"})
	await _frames(20)
	var session: String = str(first.table.session)
	var me_hero: String = str(game.view.get("you", ""))
	var far_hero: String = str(far2.client.view.get("you", ""))
	var pat_token: String = str(pat.client.token)
	var old_key: String = str(rel.key)
	var turn_was: int = int(first.table.state.turn)
	var bags_was := JSON.stringify([first.table.state.actors[me_hero].inv, first.table.state.actors[far_hero].inv])
	await _until(func(): return rel.saves_sent >= 3, 5.0)
	# The host phone dies: no goodbye to the room, the Wi-Fi table is gone.
	var pat_hero: String = Rules.actor_of_seat(first.table.state, str(pat.client.seat))
	var pat_turn: bool = Rules.active(first.table.state) == pat_hero
	net.away_pass = 8.0                                            # the real wait is 60 s (TUNE away_pass)
	var took_before: int = net.took_over
	var t_dead := Time.get_ticks_msec()
	pat.queue_free()
	rel.stop()
	first.close()
	first.queue_free()
	await _until(func(): return net.status == "reconnecting", 5.0)
	await _frames(4)
	_check(net.status != "reconnecting" or (game.banner.text.contains("econnecting") and _words_fit(game.banner)),
		"RECONNECT BANNER PASS (\"%s\" fits the banner without a word split)" % game.banner.text.replace("\n", " "))
	var moved: bool = await _until(func(): return net.mode == "host" and net.took_over == took_before + 1 and net.table != null, 30.0)
	var took_s := (Time.get_ticks_msec() - t_dead) / 1000.0
	var far_back := false
	if moved:
		var far_sat := func() -> bool:
			return far2.status == "online" and str(far2.client.view.get("you", "")) == far_hero and net.table.seats.has(far2.client.seat) and int(net.table.seats[far2.client.seat].peer) >= 0
		far_back = await _until(far_sat, 15.0)
	var said := ""
	if moved:
		for e in net.table.state.log:
			if str(e.text).begins_with("The table moved to"):
				said = str(e.text)
	_check(moved and far_back and str(net.table.session) == session and str(game.view.get("you", "")) == me_hero
		and int(net.table.state.turn) == turn_was and JSON.stringify([net.table.state.actors[me_hero].inv, net.table.state.actors[far_hero].inv]) == bags_was
		and said != "",
		"HANDOFF PASS (host phone died; %.1f s later this phone took the table over from the server's checkpoint: same session, heroes, bags and turn; the far phone followed; the table heard \"%s\")" % [took_s, said])
	await _frames(10)
	_shot("handoff")
	# Dec 22 fix: the dead host's hero held the whole table. Now the table waits, then passes that turn.
	var t_wait := Time.get_ticks_msec()
	var passed := false
	if moved and pat_turn:
		passed = await _until(func(): return Rules.active(net.table.state) != pat_hero, 20.0)
	var waited_s := (Time.get_ticks_msec() - t_wait) / 1000.0
	var away_said := false
	if moved:
		for e in net.table.state.log:
			if str(e.text) == Table.AWAY_LINE % "Pat":
				away_said = true
	_check(passed and away_said,
		"AWAY TURN PASS (the dead host's hero was up; the table waited for that phone, then passed the turn after about %.0f s more, and said why)" % waited_s)
	await _shot("away_turn")
	net.away_pass = 60.0
	# The dead host's phone comes back: its old key no longer opens the host's door.
	var stale: Node = Relay.new()
	var stale_host: Node = Host.new()
	add_child(stale)
	stale.start(url, Table.open(1, {}, false), stale_host, str(net.relay.code) if net.relay != null else "", old_key, "x")
	var refused: bool = await _until(func(): return stale.status == "not_host", 8.0)
	stale.queue_free()
	stale_host.free()
	var pat2: Node = _remote_guest(url, str(net.relay.code), "player", "Pat", pat_token)
	var pat_back: bool = await _until(func(): return pat2.status == "online" and pat2.client.seat != "" and str(pat2.client.view.get("you", "")) != "", 10.0)
	_check(refused and pat_back, "OLD HOST PASS (the old host's key is refused as host; that phone sits back down at its own hero through the server)")
	var b1 := _bot_seat(far2, "torch")
	var b2 := _bot_seat(pat2, "blade")
	sings = 0
	await _play_out(game, "handoff_fight")
	var song_heard := false
	for e in net.table.state.log:
		if str(e.text).contains("plays a rousing song"):
			song_heard = true
	_check(sings > 0 and song_heard, "SING PASS (this phone played the bard: SING was tapped %d times in the fight and the table heard the song)" % sings)
	var ended: bool = str(game.view.phase) == "ended"
	await _until(func(): return far2.status == "refused" and pat2.status == "refused", 5.0)
	var knocks: int = far2.reconnects + pat2.reconnects
	await get_tree().create_timer(4.0).timeout                     # two knocks' worth
	_check(ended and far2.refusal == far2.OVER and pat2.refusal == pat2.OVER and far2.reconnects + pat2.reconnects == knocks
		and str(far2.client.view.get("phase", "")) == "ended" and str(pat2.client.view.get("phase", "")) == "ended",
		"FINISHED TABLE PASS (the room closed behind the session: both far phones have the ending and stopped knocking)")
	_check(ended and (net.relay == null or net.relay.status == "off") and b1.acted + b2.acted > 0,
		"REMOTE SESSION PASS (the session finished on the new host with the far phone and the old host playing; the room was closed at the end)")
	_shot("handoff_end")
	b1.queue_free()
	b2.queue_free()
	far2.stop()
	pat2.stop()
	far2.queue_free()
	pat2.queue_free()
	await _click("TITLE")
	await _wait_scene("Title")
	save.clear()
	get_tree().reload_current_scene()
	await _frames(10)
	await _frozen_host_checks(url)
	await _unsaved_seat_checks(url)
	net.dm_url = ""
	net.claim_after = 8.0
	net.beat_every = 3.0


## Second review of PR #4 (Dec 22): nobody plays for a while, so the server hangs up on a table whose
## host phone is still on. This phone, an app seat far away that could take tables over, must stop
## knocking and leave the table alone; when the host plays on, it joins again and has its seat back.
func _sleeping_table_checks() -> void:
	var url := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--idle-test-url="):
			url = a.trim_prefix("--idle-test-url=")
	if url == "":
		_check(false, "SLEEPING TABLE PASS (no --idle-test-url given: tools/autoplay.sh starts that server)")
		return
	var net: Node = get_node("/root/Net")
	var save: Node = get_node("/root/Save")
	var url_was: String = net.dm_url
	net.dm_url = url
	var first: Node = Host.new()
	add_child(first)
	first.lan_port = net.lan_port + 7                              # not on this phone's Wi-Fi
	first.open(Table.open(20261225, {}, false), 8398, 8399)
	var rel: Node = Relay.new()
	rel.beat_every = net.beat_every
	add_child(rel)
	first.relay = rel
	rel.opened.connect(func(c: String): first.table.remote = {"code": c, "heir": "autoplay-heir-3"})
	rel.start(url, first.table, first, "", "", "autoplay-heir-3")
	var pat: Node = _host_seat(first, "Pat")
	await _until(func(): return rel.online(), 10.0)
	var code: String = str(rel.code)
	net.join_remote(code, "player", "Me")
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await _wait_scene("Game")
	var game := get_tree().current_scene
	var sat: bool = await _until(func(): return game.view.has("heir") and net.client.seat != "", 10.0)
	var seat: String = str(net.client.seat)
	var took_was: int = net.took_over
	var slept: bool = await _until(func(): return rel.status == "asleep" and net.status == "refused", 20.0)
	await _frames(6)
	var told: bool = game.banner != null and "ASLEEP" in game.banner.text.to_upper() and _words_fit(game.banner)
	await _shot("table_asleep")
	# Longer than it takes to ask for a table and get it on this server (2 s + 3 s).
	await get_tree().create_timer(8.0).timeout
	_check(sat and slept and told and net.mode == "guest" and net.took_over == took_was and net._claim_ws == null and rel.status == "asleep" and first.table != null,
		"SLEEPING TABLE PASS (nobody played, so the table fell asleep with its host still on; this far app phone says so, stopped knocking and did not take the table: \"%s\")" % game.banner.text.replace("\n", " "))
	pat.client.act({"t": "tone", "tone": "grim"})
	var woke: bool = await _until(func(): return rel.online(), 8.0)
	net.join_remote(code, "player", "Me")
	var back: bool = await _until(func(): return net.status == "online" and str(net.client.seat) == seat and int(first.table.seats[seat].peer) >= 0, 10.0)
	_check(woke and back and first.table.seats.size() == 2, "TABLE WAKES PASS (the host played on and its room opened again; this phone joined by the same code and has its own seat back)")

	# Third review: the host freezes a moment BEFORE the quiet time is up. That is a lost host, not a
	# sleeping table: this phone takes over (it froze about 1 s before the 5 s this server allows).
	# Counted on the wall clock from the last thing the host said that was play (its checkpoint): on a slow
	# machine the frames and the phone sitting down ate the last half second, and the table slept first.
	pat.client.act({"t": "tone", "tone": "spooky"})
	var last_word := Time.get_ticks_msec()
	var waited: float = rel._save_wait
	while Time.get_ticks_msec() - last_word < 4100:
		await get_tree().process_frame
		if rel._save_wait < waited:                                    # it just sent one
			last_word = Time.get_ticks_msec()
		waited = rel._save_wait
	var froze_after := Time.get_ticks_msec() - last_word
	var awake_then: bool = rel.online() and net.status == "online"
	first.set_process(false)
	rel.set_process(false)
	var took: bool = await _until(func(): return net.mode == "host" and net.took_over == took_was + 1 and net.relay != null and net.relay.online(), 25.0)
	rel.set_process(true)
	var out: bool = await _until(func(): return rel.status == "not_host", 8.0)
	_check(awake_then and took and out and str(net.client.seat) == seat,
		"FROZEN AT THE IDLE CLOSE PASS (the host froze %.1f s into the 5 s; this phone took it over, and the old host is out)%s"
		% [froze_after / 1000.0, "" if awake_then and took and out else " awake %s, took %s, out %s, host %s, this phone %s" % [awake_then, took, out, rel.status, net.status]])
	pat.queue_free()
	rel.stop()
	rel.queue_free()
	first.close()
	first.queue_free()
	await _absent_host_checks(game, url)
	net.dm_url = url_was
	net.stop()
	save.clear()
	get_tree().change_scene_to_file("res://scenes/title.tscn")
	await _wait_scene("Title")
	await _frames(10)


## Third review of PR #4: (1) the host phone is gone for good, everyone was sent off, and this phone's
## player joins again by the code: with no host to tell it how, it still takes the table over.
## (2) This phone hosts, its table falls asleep, the app is closed and opened again: that alone wakes
## nothing. The host is asked, and the button wakes it.
func _absent_host_checks(game: Node, url: String) -> void:
	var net: Node = get_node("/root/Net")
	net.stop()
	var first: Node = Host.new()
	add_child(first)
	first.lan_port = net.lan_port + 7
	first.open(Table.open(20261226, {}, false), 8401, 8402)
	var rel: Node = Relay.new()
	rel.beat_every = net.beat_every
	add_child(rel)
	first.relay = rel
	rel.opened.connect(func(c: String): first.table.remote = {"code": c, "heir": "autoplay-heir-4"})
	rel.start(url, first.table, first, "", "", "autoplay-heir-4")
	var pat: Node = _host_seat(first, "Pat")
	await _until(func(): return rel.online(), 10.0)
	var code: String = str(rel.code)
	net.join("127.0.0.1", first.ws_port, "player", "Me", str(first.table.session))   # on the host's Wi-Fi: no code typed
	await _until(func(): return game.view.has("heir") and net.client.seat != "", 10.0)
	await _until(func(): return rel.saves_sent >= 3, 3.0)
	var seat: String = str(net.client.seat)
	var hero: String = str(game.view.get("you", ""))
	var pat_token: String = str(pat.client.token)
	var took_was: int = net.took_over
	net.stop()                                                     # this player leaves the table,
	pat.queue_free()
	rel.stop()                                                     # and then the host's phone is lost
	rel.queue_free()
	first.close()
	first.queue_free()
	await get_tree().create_timer(6.0).timeout                     # longer than this server lets a table sit
	# Fourth review: the wrong seat first. As the dungeon master this phone never sat here, so it waits.
	net.join_remote(code, "dm", "Me")
	await get_tree().create_timer(9.0).timeout
	var no_dm: bool = net.mode == "guest" and net.took_over == took_was
	net.join_remote(code, "player", "Me")
	var blank: bool = net.client.view.is_empty()
	var took: bool = await _until(func(): return net.mode == "host" and net.took_over == took_was + 1 and net.relay != null and net.relay.online(), 25.0)
	await _frames(10)
	_check(no_dm and blank and took and str(net.client.seat) == seat and str(game.view.get("you", "")) == hero,
		"JOIN AGAIN, NO HOST PASS (this phone sat on the host's Wi-Fi, left, and came back by the code with no host there: as a DM it could not take the table, as its own hero it did)")

	net.client.act({"t": "start"})                                 # the phone's own save starts after the lobby
	await _until(func(): return str(game.view.phase) == "opening", 5.0)
	var slept: bool = await _until(func(): return net.relay != null and net.relay.status == "asleep", 20.0)
	await _frames(6)
	var asked: bool = _find("WAKE THE TABLE") != null
	await _shot("host_table_asleep")
	await _click("NOT NOW")
	await _frames(5)
	var gone: bool = _find("WAKE THE TABLE") == null
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	await _frames(5)
	await _click("CONTINUE")
	await _wait_scene("Game")
	var still: bool = await _until(func(): return net.relay != null and net.relay.status == "asleep", 10.0)
	await _frames(6)
	var pat2: Node = _remote_guest(url, code, "player", "Pat", pat_token)
	var out: bool = await _until(func(): return pat2.status == "refused", 8.0)
	still = still and net.relay.status == "asleep"
	pat2.stop()
	pat2.queue_free()
	await _click("WAKE THE TABLE")
	var woke: bool = await _until(func(): return net.relay.online(), 8.0)
	var pat3: Node = _remote_guest(url, code, "player", "Pat", pat_token)
	var back: bool = await _until(func(): return pat3.status == "online" and str(pat3.client.view.get("you", "")) != "", 10.0)
	await _frames(6)
	_check(slept and asked and gone and still and out and woke and back and _find("WAKE THE TABLE") == null,
		"HOST WAKES IT PASS (the host was told its table fell asleep; closing the app and tapping CONTINUE woke nothing and a friend was still refused; WAKE THE TABLE let him back to his hero)")
	# Put off with NOT NOW, and then somebody plays on: the pop-up must be forgotten by the next view.
	# (Left on record it broke every later view; found and fixed on PR #11, 5ba5133.)
	net.relay.status = "asleep"
	game = get_tree().current_scene
	game._on_view()
	await _frames(5)
	var again: bool = _find("NOT NOW") != null
	await _click("NOT NOW")
	await _frames(5)
	net.relay.status = "online"
	game._on_view()
	_check(again and typeof(game._sleep_box) == TYPE_NIL,        # a freed pop-up still counts as an object, and == null hides that
		"SLEEP PUT OFF PASS (the pop-up closed with NOT NOW is forgotten once the table is awake)")
	pat3.stop()
	pat3.queue_free()


## Fifth review of PR #4: the only phone that could take over sat down after the room's last checkpoint,
## and then the host froze. The room must refuse it, the table must stay the host's, and when the host
## wakes up everyone plays on. (The host saves a new seat at once now; that is switched off here.)
func _unsaved_seat_checks(url: String) -> void:
	var net: Node = get_node("/root/Net")
	var first: Node = Host.new()
	add_child(first)
	first.lan_port = net.lan_port + 7
	first.beat_every = net.beat_every
	first.open(Table.open(20261227, {}, false), 8404, 8405)
	var rel: Node = Relay.new()
	rel.beat_every = net.beat_every
	add_child(rel)
	first.relay = rel
	rel.opened.connect(func(c: String): first.table.remote = {"code": c, "heir": "autoplay-heir-5"})
	rel.start(url, first.table, first, "", "", "autoplay-heir-5")
	var pat: Node = _host_seat(first, "Pat")
	await _until(func(): return rel.online() and rel.saves_sent >= 2, 10.0)
	rel.save_every = 1000.0
	for link in first.table.sat.get_connections():
		first.table.sat.disconnect(link.callable)
	var saves: int = rel.saves_sent
	net.join_remote(str(rel.code), "player", "Me")
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	await _wait_scene("Game")
	var game := get_tree().current_scene
	await _until(func(): return game.view.has("heir") and net.client.seat != "", 10.0)
	var seat: String = str(net.client.seat)
	var took_was: int = net.took_over
	first.set_process(false)
	rel.set_process(false)
	var asked: bool = await _until(func(): return net._claim_ws != null, 15.0)
	await get_tree().create_timer(6.0).timeout                     # the 3 s takeover wait, the question and its answer
	var stayed: bool = net.mode == "guest" and net.took_over == took_was and rel.saves_sent == saves
	first.set_process(true)
	rel.set_process(true)
	await _frames(20)
	pat.client.act({"t": "tone", "tone": "grim"})
	var on: bool = await _until(func(): return rel.online() and str(game.view.get("tone", "")) == "grim", 10.0)
	_check(asked and stayed and on and rel.status == "online" and str(net.client.seat) == seat,
		"NO SEAT, NO TAKEOVER PASS (the host froze before this phone's seat was saved; this phone asked for the table, the room refused it, and the host woke up still the host)")
	pat.queue_free()
	rel.stop()
	rel.queue_free()
	first.close()
	first.queue_free()
	net.stop()
	get_node("/root/Save").clear()
	get_tree().change_scene_to_file("res://scenes/title.tscn")
	await _wait_scene("Title")
	await _frames(10)


## PR #4 review (Dec 22): the host phone FREEZES in the lobby (asleep, not dead: every line stays
## open, nobody hangs up) after its host closed remote invites. This phone still takes the table
## over, and the closed table stays closed: no stranger, and no known key in another role.
func _frozen_host_checks(url: String) -> void:
	var net: Node = get_node("/root/Net")
	var save: Node = get_node("/root/Save")
	var first: Node = Host.new()
	add_child(first)
	first.lan_port = net.lan_port
	first.beat_every = net.beat_every
	first.open(Table.open(20261224, {}, false), 8395, 8396)
	var rel: Node = Relay.new()
	rel.beat_every = net.beat_every
	add_child(rel)
	first.relay = rel
	rel.opened.connect(func(c: String): first.table.remote = {"code": c, "heir": "autoplay-heir-2"})
	rel.start(url, first.table, first, "", "", "autoplay-heir-2")
	var pat: Node = _host_seat(first, "Pat")
	await _until(func(): return rel.online(), 10.0)
	first.beat_every = 1000.0                                      # it will freeze before its first heartbeat to this phone
	first._beat = 1000.0
	var far: Node = _remote_guest(url, str(rel.code), "player", "Far")
	await _click("PLAY WITH FRIENDS")
	await _frames(5)
	await _click("I'M A PLAYER")
	await _wait_scene("Game")
	var game := get_tree().current_scene
	await _until(func(): return net.mode == "guest" and game.view.has("heir") and far.client.seat != "" and game.view.get("seats", []).size() == 3, 10.0)
	rel.set_invites(false)
	await _frames(20)
	var took_was: int = net.took_over
	var t_froze := Time.get_ticks_msec()
	first.set_process(false)
	rel.set_process(false)
	var moved: bool = await _until(func(): return net.mode == "host" and net.took_over == took_was + 1 and net.table != null, 40.0)
	var took_s := (Time.get_ticks_msec() - t_froze) / 1000.0
	var far_back := false
	if moved:
		far_back = await _until(func(): return far.client.seat != "" and net.table.seats.has(far.client.seat) and int(net.table.seats[far.client.seat].peer) >= 0, 15.0)
	rel.set_process(true)                                          # the frozen phone wakes up
	var woke_as_seat: bool = await _until(func(): return rel.status == "not_host", 8.0)
	_check(moved and far_back and woke_as_seat,
		"FROZEN HOST PASS (the host phone froze with its lines open; %.1f s later this phone had the table, the far phone followed, and the old phone woke up as not the host)" % took_s)
	await _until(func(): return net.relay != null and net.relay.online(), 8.0)
	await _frames(10)
	var closed_ui: bool = game.find_child("RemoteCode", true, false) == null and _find("INVITE FROM ANYWHERE") != null
	var seats_was: int = net.table.seats.size() if net.table != null else -1
	var stranger: Node = _remote_guest(url, str(rel.code), "player", "New")
	var tv_key: Node = _remote_guest(url, str(rel.code), "tv", "", str(far.client.token))
	var both_out: bool = await _until(func(): return stranger.status == "refused" and tv_key.status == "refused", 10.0)
	# Far came back after the takeover, so the lobby must not still call that phone away.
	var who: Label = game.find_child("Seats", true, false)
	var far_line := ""
	for l in (who.text.split("\n") if who != null else PackedStringArray()):
		if "Far" in l:
			far_line = l
	_check(far_line != "" and not "(away)" in far_line, "LOBBY PRESENCE PASS (the new host's lobby shows the far phone back at the table: \"%s\")" % far_line)
	_check(moved and not net.invites and closed_ui and both_out and net.table.seats.size() == seats_was,
		"CLOSED TABLE HANDOFF PASS (invites were off before the freeze and stay off on the new host: a stranger and a player's key asking for a TV seat are both refused, still %d seats)" % seats_was)
	await _shot("handoff_closed_lobby")
	for g in [stranger, tv_key, far]:
		g.stop()
		g.queue_free()
	pat.queue_free()
	rel.stop()
	rel.queue_free()
	first.close()
	first.queue_free()
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(5)
	await _click("QUIT TO TITLE")
	await _wait_scene("Title")
	save.clear()
	get_tree().reload_current_scene()
	await _frames(10)


## Widescreen (Duff, Dec 22 2026): every text size in both hands on his phone's shape, an iPhone 11's and an old 16:9 phone, with a
## camera hole at the end. Nothing off the screen, under the hole, cut or split; and in the room, what you hold and the tile ahead
## are on the screen and clear of every panel, for all five heroes with each thing they can carry.
const WIDE_SHAPES := [["S26 Ultra", Vector2i(1170, 540), 45.0], ["iPhone 11", Vector2i(1169, 540), 57.0], ["16:9", Vector2i(960, 540), 0.0]]
const LONG_LINE := "The bones by the well were sorted by length, and whoever did the sorting was careful, patient, and only just interrupted by your big boots."

func _wide_checks(game: Node) -> void:
	var st: Node = get_node("/root/Settings")
	var state: Dictionary = get_node("/root/Net").table.state
	var hero: Dictionary = state.actors[game.me()]
	var was := [int(st.get_value("text_size")), bool(st.get_value("left_handed")), get_window().size, str(hero.cls), str(hero.hand)]
	var bad: PackedStringArray = []
	var hidden: PackedStringArray = []
	var seen := 0
	var looks := 0
	var kinds := 0
	var captions := 0
	var put_off := 0
	var loose: PackedStringArray = []
	var poses := 0
	for shape in WIDE_SHAPES:
		get_window().size = shape[1]
		UI.cutout = shape[2]
		game.rv.visible = false                                      # drawn only where the picture is what's checked: a software renderer takes 0.1 s for the room
		var held := {}
		for cls in game.rv.WEAPON:
			for item in game.rv.LEFT:
				hero.cls = cls
				hero.hand = item
				get_node("/root/Net").table.refresh()
				await _frames(4)
				held["%s with the %s" % [cls, item]] = _held_points(game)
			for look in [1, 2, 3]:                                   # the whole swing, and the spark, in every sleeve: the arm never ends in mid-air
				game.rv._build_hands(cls, "torch", look)
				for far in [false, true]:
					for i in 21:
						game.rv._far = far
						game.rv._swing = i / 20.0
						game.rv._hands(0.0)
						poses += 1
						var open: int = game.rv.sleeve_in_sight()
						if open != 0:
							loose.append("%s, %s, outfit %d, %s at %d%%: %d%% of the open sleeve shows" % [shape[0], cls, look, "spark" if far else "blow", i * 5, open])
			game.rv._vm_key = ""
			game.rv._far = false
			game.rv._swing = 1.0
		hero.cls = was[3]
		hero.hand = was[4]
		get_node("/root/Net").table.refresh()
		await _frames(4)
		kinds = held.size()
		var me := Vector2i(int(hero.x), int(hero.y))
		var ahead := _ahead_points(game, me + Rules.DIRS[int(hero.f)])
		for n in 8:
			var ts := n / 2
			st.set_value("left_handed", n % 2 == 1)
			st.set_value("text_size", ts)
			game._sig = ""
			game._on_view()
			await _frames(4)
			var where := "%s, %s-handed, text %d" % [shape[0], "left" if n % 2 == 1 else "right", ts]
			for what in ["room", "map", "sheet", "asleep", "pause", "settings"]:
				match what:
					"map":
						game.map_open = true
						game._on_view()
					"sheet":
						game.map_open = false
						game._on_view()
						game._sheet()
					"asleep": game._open_sleep()                         # the host's pop-up when the server put the table to sleep
					"pause": game.pause()
					"settings": load("res://scripts/settings_sheet.gd").open(game)
				await _frames(5)
				if what == "room":                                       # settled: now draw it, twice
					game.rv.visible = true
					await _frames(2)
					game.rv.visible = false
				seen += 1
				for f in _wide_faults(game, float(shape[2])):
					bad.append("%s, %s: %s" % [where, what, f])
				if what == "room":
					get_node("/root/Subs").clear()
					get_node("/root/Subs").cue("[a whisper, just for you]")      # Vig, playing build 61: the caption crossed the lantern and the axe
					await _frames(3)
					for words in ["as it is", "the longest lines a DM can send"]:
						if words != "as it is":
							_long_words(game)
							await _frames(3)
							for f in _wide_faults(game, float(shape[2])):
								bad.append("%s, room, %s: %s" % [where, words, f])
						var panels := _panels(game)
						if OS.has_environment("WIDE_TALK"):
							print("TALK ", where, " ", words, " ", panels.get("the story card"), " px ", game.say_label.get_theme_font_size("font_size"), "/", game.whisper_label.get_theme_font_size("font_size"), " labels ", game.say_label.size, game.whisper_label.size, " lines ", game.say_label.get_line_count(), "/", game.whisper_label.get_line_count(), " est ", game.say_label.get_theme_font("font").get_multiline_string_size(game.say_label.text, HORIZONTAL_ALIGNMENT_CENTER, game.say_label.size.x, game.say_label.get_theme_font_size("font_size")))
						for who in held:
							looks += 1
							for f in view_faults(held[who], ahead, panels, Rect2(Vector2.ZERO, game.size)):
								hidden.append("%s, %s, %s: %s" % [where, words, who, f])
						if ts == 3 and (shape[0] == "iPhone 11" or n % 2 == 0):
							game.rv.visible = true
							await _frames(2)
							await _shot("wide_%s_%s_%s" % ["huge" if words == "as it is" else "longest", str(shape[0]).to_lower().replace(" ", "").replace(":", "x"), "left" if n % 2 == 1 else "right"])
							game.rv.visible = false
					captions += int(get_node("/root/Subs").showing() != "")
					get_node("/root/Subs").clear()
					game._dice_left = 0.0
					game.dice_box.visible = false
					game.view.log = game.view.log.filter(func(e): return int(e.n) < 999998)
					game._on_view()
				if what == "pause":
					continue
				if what in ["sheet", "asleep", "settings"]:
					for sh in get_tree().get_nodes_in_group("sheet"):
						if what != "settings" or sh != game.sheet_box.get_meta("sheet"):
							sh.queue_free()
					await _frames(2)
				if what == "asleep":                                     # put off with NOT NOW, then the next word from the table: the sheet is forgotten
					game._on_view()
					put_off += int(typeof(game._sleep_box) == TYPE_NIL)     # a freed sheet still counts as an object, and == null hides that
			game.resume()
			await _frames(2)
	st.set_value("text_size", was[0])
	st.set_value("left_handed", was[1])
	get_window().size = was[2]
	UI.cutout = -1.0
	game.rv.visible = true
	game._sig = ""
	game._on_view()
	get_node("/root/Battery")._idle = 0.0                            # nobody touched the screen meanwhile
	await _frames(8)
	_check(bad.is_empty() and seen == 144, "WIDE FIT PASS (%d screens: 3 phone shapes, 4 text sizes, each in both hands, a camera hole at the end%s)" % [seen, "" if bad.is_empty() else ": " + "; ".join(bad.slice(0, 6)) + " (%d in all)" % bad.size()])
	_check(loose.is_empty() and poses == 1890, "WHOLE ARM PASS (%d moments of all five heroes' blows and the spark, in all three outfits, 3 phone shapes: the arm always runs off the screen%s)" % [poses, "" if loose.is_empty() else ": " + "; ".join(loose.slice(0, 4)) + " (%d in all)" % loose.size()])
	_check(put_off == 24, "SLEEP PUT OFF PASS (the \"table fell asleep\" pop-up closed by hand is forgotten by the next view, %d of 24)" % put_off)
	_check(hidden.is_empty() and looks == 48 * kinds and kinds == 15 and captions == 24, "WIDE VIEW PASS (%d looks: every weapon and everything in the other hand, above the fist, filled in on a 6-unit grid, and the whole ring of the tile ahead are on the screen and under no panel, with a caption, a roll and the longest lines showing too%s)" % [looks, "" if hidden.is_empty() else ": " + "; ".join(hidden.slice(0, 6)) + " (%d in all)" % hidden.size()])


## The longest story line and whisper a DM can send (140 letters each), and a roll with a long name. Only the words on this phone.
func _long_words(game: Node) -> void:
	game.view.log.append({"n": 999998, "vis": "all", "kind": "say", "who": "dm", "text": LONG_LINE, "roll": {}})
	game.view.log.append({"n": 999999, "vis": game.me(), "kind": "whisper", "who": "dm", "text": LONG_LINE, "roll": {}})
	game._refresh()
	game._show_die("Bartholomew-Jo listens at the cellar door", {"raw": 17, "mod": 2, "total": 19, "vs": 12, "ok": true, "label": "YOU HEAR BONES", "sides": 20})
	game._die_spin = 0.0
	game._land_die()


## Where the things in your hands are drawn, in screen points: the whole area each piece covers above the top of its fist, every
## triangle filled in on a grid finer than any panel's edge could slip through, and its corners.
const GRID := 6.0

func _held_points(game: Node) -> Dictionary:
	var out := {}
	for side in [["the weapon", game.rv._vm_right], ["the other hand", game.rv._vm_left]]:
		var parts: Array = side[1].get_children().filter(func(c): return c is MeshInstance3D and (c as MeshInstance3D).mesh != null)
		if parts.size() < 2:
			out[side[0]] = PackedVector2Array()
			continue
		var fist := INF
		for p in _mesh_corners(game, parts[1]):
			fist = minf(fist, p.y)
		out[side[0]] = filled(_mesh_corners(game, parts[0]), fist, GRID)
	return out


## A piece's triangles on the screen, three points each.
func _mesh_corners(game: Node, piece: MeshInstance3D) -> PackedVector2Array:
	var out: PackedVector2Array = []
	for i in piece.mesh.get_surface_count():
		var arr := piece.mesh.surface_get_arrays(i)
		var at: PackedVector2Array = []
		for v in arr[Mesh.ARRAY_VERTEX]:
			at.append(game.rv.cam.unproject_position(piece.global_transform * v))
		if arr[Mesh.ARRAY_INDEX] == null or arr[Mesh.ARRAY_INDEX].is_empty():
			out.append_array(at)
		else:
			for k in arr[Mesh.ARRAY_INDEX]:
				out.append(at[k])
	return out


## One point for every grid square the triangles touch above `low`: the squares inside them, and the ones their corners sit in.
static func filled(tri: PackedVector2Array, low: float, grid: float) -> PackedVector2Array:
	var seen := {}
	for i in range(0, tri.size() - 2, 3):
		var a := tri[i]
		var b := tri[i + 1]
		var c := tri[i + 2]
		for p in [a, b, c]:
			if p.y < low:
				seen[Vector2i((p / grid).floor())] = p
		var from := Vector2i((a.min(b).min(c) / grid).floor())
		var to := Vector2i((a.max(b).max(c) / grid).floor())
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				var mid := (Vector2(x, y) + Vector2(0.5, 0.5)) * grid
				if mid.y < low and not seen.has(Vector2i(x, y)) and Geometry2D.point_is_inside_triangle(mid, a, b, c):
					seen[Vector2i(x, y)] = mid
	return PackedVector2Array(seen.values())


## The tile you would step to, as it is drawn: its middle and the green ring round it, 24 points.
func _ahead_points(game: Node, cell: Vector2i) -> PackedVector2Array:
	var mid: Vector3 = Rules.cell_center(cell.x, cell.y)
	var out: PackedVector2Array = [game.rv.cam.unproject_position(mid)]
	for i in 24:
		out.append(game.rv.cam.unproject_position(mid + Vector3(cos(TAU * i / 24.0), 0, sin(TAU * i / 24.0)) * game.rv.RING_OUT))
	return out


## Everything drawn over the room, by name.
func _panels(game: Node) -> Dictionary:
	var out := {}
	var subs: Node = get_node("/root/Subs")
	if subs.showing() != "":
		out["the caption " + subs.showing()] = subs._bg.get_global_rect()
	for c in game.hud.find_children("*", "Control", true, false):
		if not c.is_visible_in_tree() or c.is_queued_for_deletion():
			continue
		if c is Button or c is PanelContainer:
			if UI.tone(c.get_theme_stylebox("panel" if c is PanelContainer else "normal")).a <= 0.0:
				continue                                               # a frame that only holds things: nothing is drawn
			out["the button " + UI.says(c) if c is Button else ("the roll" if c == game.dice_box else ("the story card" if c.is_ancestor_of(game.say_label) else str(c.name)))] = c.get_global_rect()
		elif c == game.banner or c == game.toast:                    # words with no box: only where the letters are
			var f: Font = c.get_theme_font("font")
			var s: Vector2 = f.get_multiline_string_size(c.text, HORIZONTAL_ALIGNMENT_CENTER, c.size.x, c.get_theme_font_size("font_size"))
			if c.text != "":
				out["the words " + str(c.text).replace("\n", " ")] = Rect2(c.get_global_rect().get_center() - s * 0.5, s)
	return out


## What of the held things and the tile ahead can't be seen: off the screen, or under a panel. Pure, so tests can feed it a bad one.
static func view_faults(held: Dictionary, ahead: PackedVector2Array, panels: Dictionary, screen: Rect2) -> PackedStringArray:
	var out: PackedStringArray = []
	var things := held.duplicate()
	things["the tile ahead"] = ahead
	for what in things:
		var pts: PackedVector2Array = things[what]
		if pts.is_empty():
			out.append("%s isn't there" % what)
			continue
		var lo := pts[0]
		var hi := pts[0]
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var box := Rect2(lo, hi - lo).grow(0.5)                      # a panel or a screen edge that misses this can't touch any of the points
		var off := 0
		for p in pts if not screen.encloses(box) else PackedVector2Array():
			off += int(not screen.has_point(p))
		if off > 0:
			out.append("%s is %d%% off the screen" % [what, ceili(100.0 * off / pts.size())])
		for name in panels:
			var r: Rect2 = (panels[name] as Rect2).grow(3.0)             # the hands sway a little
			if not r.intersects(box):
				continue
			var under := 0
			for p in pts:
				under += int(r.has_point(p))
			if under > 0:
				out.append("%s is %d%% under %s" % [what, ceili(100.0 * under / pts.size()), name])
	return out


## A turn played by finger, start to finish, in both hands on each phone shape: look round, swipe, map, sheet, pause, walk,
## a far tile on the map, end the turn; at the normal and the largest text. Touches go in at the glass (window pixels), so every bit between the glass and the button is in the check.
func _touch_checks(game: Node) -> void:
	var st: Node = get_node("/root/Settings")
	var table: RefCounted = get_node("/root/Net").table
	var was := [int(st.get_value("text_size")), bool(st.get_value("left_handed")), get_window().size]
	var keep: Dictionary = table.state.duplicate(true)
	var me: String = game.me()
	var bad: PackedStringArray = []
	var touches := 0
	game.rv.visible = false                                          # the touches are what's checked: GitHub's software renderer took 147 s to draw the room meanwhile
	for shape in WIDE_SHAPES:
		for left in [false, true]:
			get_window().size = shape[1]
			UI.cutout = shape[2]
			st.set_value("left_handed", left)
			var ts := 1 if (WIDE_SHAPES.find(shape) + int(left)) % 2 == 0 else 3
			st.set_value("text_size", ts)
			for k in keep:
				table.state[k] = keep[k].duplicate(true) if keep[k] is Dictionary or keep[k] is Array else keep[k]
			table.state.moves = 4                                    # a fresh turn, facing somewhere to walk to
			var who: Dictionary = table.state.actors[me]
			for f in 4:
				var n: Vector2i = Vector2i(int(who.x), int(who.y)) + Rules.DIRS[f]
				if Rules.is_floor(n.x, n.y) and not table.state.actors.values().any(func(o): return int(o.x) == n.x and int(o.y) == n.y):
					who.f = f
					break
			table.refresh()
			game._sig = ""
			game._on_view()
			await _frames(12)
			var where := "%s, %s-handed, text %d" % [shape[0], "left" if left else "right", ts]
			var hero := func() -> Dictionary: return game.view.actors[me]
			var f0: int = int(hero.call().f)
			var step := func(ok: bool, what: String) -> void:
				if not ok:
					bad.append("%s: %s" % [where, what])
			await _finger(_mid("TurnRight", game))
			await _frames(3)
			step.call(int(hero.call().f) == posmod(f0 + 1, 4), "the right arrow didn't turn you")
			await _finger(_mid("TurnLeft", game))
			await _frames(3)
			step.call(int(hero.call().f) == f0, "the left arrow didn't turn you back")
			var middle: Vector2 = game.size * Vector2(0.5, 0.45)
			await _finger(middle, middle + Vector2(-150, 6))
			await _frames(3)
			step.call(int(hero.call().f) == posmod(f0 + 1, 4), "a swipe didn't look round")
			await _finger(middle, middle + Vector2(150, 6))
			await _settle(game)
			await _frames(20)
			step.call(int(hero.call().f) == f0, "the swipe back didn't")
			await _finger(_mid("Map", game))
			await _frames(5)
			step.call(game.map_open and game.rv.mode == "top", "MAP didn't open the map")
			await _finger(_mid("Map", game))
			await _frames(5)
			step.call(not game.map_open and game.rv.mode == "fp", "EYES didn't come back")
			await _finger(_mid("Sheet", game))
			await _frames(5)
			step.call(get_tree().get_nodes_in_group("sheet").size() == 1, "SHEET didn't open")
			var close := _find("CLOSE")
			step.call(close != null, "the sheet has no CLOSE in sight")
			if close != null:
				await _finger(close.get_global_rect().get_center())
				await _frames(5)
			step.call(get_tree().get_nodes_in_group("sheet").is_empty(), "CLOSE didn't close the sheet")
			await _finger(game._pause_btn.get_global_rect().get_center())
			await _frames(5)
			step.call(game.paused, "PAUSE didn't pause")
			var on := _find("RESUME")
			if on != null:
				await _finger(on.get_global_rect().get_center())
				await _frames(5)
			step.call(not game.paused, "RESUME didn't resume")
			await _frames(15)
			var at := Vector2i(int(hero.call().x), int(hero.call().y))
			var to := at + (Rules.DIRS[int(hero.call().f)] as Vector2i)
			var can: bool = Rules.view_reach(game.view).has(to)
			await _finger(game.rv.screen_of_cell(to))
			await _settle(game)
			step.call(can and Vector2i(int(hero.call().x), int(hero.call().y)) == to, "a touch on the tile ahead didn't walk there")
			await _finger(_mid("Map", game))
			await _frames(20)
			var reach: Dictionary = Rules.view_reach(game.view)
			var far := Vector2i(-1, -1)
			for c in reach:
				if far.x < 0 or int(reach[c]) > int(reach[far]):
					far = c
			await _finger(game.rv.screen_of_cell(far))
			await _settle(game)
			step.call(far.x >= 0 and int(reach.get(far, 0)) >= 2 and Vector2i(int(hero.call().x), int(hero.call().y)) == far, "a touch on a far tile of the map didn't walk there")
			await _finger(_mid("Map", game))
			await _frames(5)
			var round0: int = int(game.view.round)
			await _finger(_mid("EndTurn", game))
			await _until(func(): return int(game.view.round) > round0, 4.0)
			step.call(int(game.view.round) == round0 + 1, "END TURN didn't end it")
			touches += 14
	for k in keep:
		table.state[k] = keep[k]
	table.refresh()
	st.set_value("text_size", was[0])
	st.set_value("left_handed", was[1])
	get_window().size = was[2]
	game.rv.visible = true
	UI.cutout = -1.0
	game._sig = ""
	game._on_view()
	await _frames(15)
	_check(bad.is_empty() and touches == 84, "TOUCH TURN PASS (a whole turn by finger, 6 times: both hands on 3 phone shapes, normal and largest text, a far map tile too, %d touches and swipes, all landing%s)" % [touches, "" if bad.is_empty() else ": " + "; ".join(bad.slice(0, 8)) + " (%d in all)" % bad.size()])


func _mid(node_name: String, game: Node) -> Vector2:
	var b := game.hud.find_child(node_name, true, false) as Control
	return b.get_global_rect().get_center() if b != null and b.is_visible_in_tree() else Vector2(-50, -50)


## One finger on the glass at canvas point `a`, lifted there or dragged to `b` first.
func _finger(a: Vector2, b := Vector2.INF) -> void:
	var t := get_viewport().get_final_transform()
	var e := InputEventScreenTouch.new()
	e.position = t * a
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(2)
	if b != Vector2.INF:
		var d := InputEventScreenDrag.new()
		d.position = t * b
		d.relative = d.position - e.position
		Input.parse_input_event(d)
		await _frames(2)
	var u := InputEventScreenTouch.new()
	u.position = t * (a if b == Vector2.INF else b)
	u.pressed = false
	Input.parse_input_event(u)
	await _frames(2)


func _wide_faults(from: Node, hole: float) -> PackedStringArray:
	var out: PackedStringArray = []
	var view := from.get_viewport().get_visible_rect()
	var sheets := get_tree().get_nodes_in_group("sheet")
	var top: Node = from if sheets.is_empty() else sheets[-1]          # what is under a sheet is dimmed and can't be touched
	for sc in top.find_children("SheetScroll", "ScrollContainer", true, false):
		var holds := sc.get_child(0) as Control
		if holds.size.y > maxf(holds.get_combined_minimum_size().y, sc.size.y) + 2.0:
			out.append("a scroll bar runs past the end of the sheet (%d for %d)" % [int(holds.size.y), int(holds.get_combined_minimum_size().y)])
	for c in top.find_children("*", "Control", true, false):
		if not (c is Button or c is Label) or not c.is_visible_in_tree() or (c is Label and c.text.strip_edges() == "") or c.is_queued_for_deletion():
			continue
		if c is Label and c.get_parent() == from.get("hud") and from.get("_tags").values().has(c):
			continue                                                   # name tags follow the heroes
		var r: Rect2 = c.get_global_rect()
		var scrolls := false
		var n: Node = c.get_parent()
		while n != null and n != top:
			scrolls = scrolls or n is ScrollContainer
			n = n.get_parent()
		var words := (UI.says(c) if c is Button else str(c.text).replace("\n", " ")).left(22)
		if c is Button and c.has_node("Words"):                       # words in two sizes: both stay on their button
			for l: Label in c.get_node("Words").get_children():
				if l.visible and (not r.grow(1.0).encloses(l.get_global_rect()) or l.get_visible_line_count() < l.get_line_count()):
					out.append("'%s' runs off its button" % words)
		if c is Button and (r.position.x < hole or r.end.x > view.size.x - hole):
			out.append("'%s' sits under the camera hole" % words)
		if r.position.x < -1.0 or r.end.x > view.size.x + 1.0 or (not scrolls and (r.position.y < -1.0 or r.end.y > view.size.y + 1.0)):
			out.append("'%s' runs off the screen" % words)
		if c is Button:
			if c.size.y < 63.0:
				out.append("'%s' is only %d tall" % [words, int(c.size.y)])
			var f: Font = c.get_theme_font("font")
			var px: int = c.get_theme_font_size("font_size")
			var pad: Vector2 = c.get_theme_stylebox("normal").get_minimum_size()
			for word in str(c.text).replace("\n", " ").split(" ", false):
				if c.autowrap_mode != TextServer.AUTOWRAP_OFF and f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > c.size.x - pad.x:
					out.append("'%s' splits a word" % words)
			if f.get_multiline_string_size(c.text, HORIZONTAL_ALIGNMENT_CENTER, c.size.x - pad.x, px).y > c.size.y + 2.0:
				out.append("'%s' is taller than its button" % words)
		elif c.autowrap_mode != TextServer.AUTOWRAP_OFF and not _words_fit(c):
			out.append("'%s' splits a word" % words)
	return out


func _hero_tiles(game: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	var pick: Node = game.find_child("HeroPick", true, false)
	if pick == null or pick.get_child_count() != 5:
		return PackedStringArray(["no hero pick"])
	# Who has whom comes from the table itself, not from what the tiles were told, and as seats, not as words to compare.
	var table: Dictionary = get_node("/root/Net").table.state.actors
	var held := {}
	var called: PackedStringArray = []
	for id in table:
		if str(table[id].get("kind", "")) == "pc":
			held[str(table[id].cls)] = id
			called.append(str(table[id].name))
	for h in Rules.HEROES:
		var b := pick.get_node_or_null("Hero_" + str(h.cls)) as Button
		if b == null:
			out.append("no tile for the %s" % h.cls)
			continue
		out.append_array(HeroTile.faults(b))
		var id = held.get(str(h.cls))
		out.append_array(HeroTile.disagrees(b, id != null, id != null and id == game.me(), "" if id == null else str(table[id].name)))
	for word in ["You", "Free"]:                                    # the two guests whose names read like the tile's own words
		if not word in called:
			out.append("nobody at the table is called %s" % word)
	if held.size() != 4:
		out.append("%d heroes are taken, not 4" % held.size())
	return out


## Scroll the lobby until every hero tile's words are on screen, for a picture. False when they can't all fit.
func _show_tiles(game: Node) -> bool:
	var pick: Control = game.find_child("HeroPick", true, false)
	var n: Node = pick
	while n != null and not n is ScrollContainer:
		n = n.get_parent()
	if n == null:
		return false
	var sc := n as ScrollContainer
	sc.scroll_vertical += int(pick.get_global_rect().end.y - sc.get_global_rect().end.y) + 8
	await _frames(4)
	var seen := sc.get_global_rect().grow(1.0)
	for b in pick.get_children():
		for l in b.get_node("Col").get_children():
			if l is Label and not seen.encloses((l as Label).get_global_rect()):
				return false
	return true


## Why the lobby doesn't fit the screen, or "" when it does: the join card stays below the top bar
## (PAUSE fully visible and tappable, the title clear), inside the sides, and START is on screen or
## inside a scroll box that really does bring it into view (it is scrolled there and back).
func _lobby_fit(game: Node) -> String:
	var pause := _find("PAUSE")
	var start := _find("START")
	if pause == null or start == null:
		return "no lobby"
	var card: Control = null                                       # the join card: nearest panel above START
	var scroll: ScrollContainer = null
	var n: Node = start.get_parent()
	while n != null and n != game:
		if card == null and n is PanelContainer:
			card = n
		if n is ScrollContainer:
			scroll = n
			break
		n = n.get_parent()
	if card == null:
		return "no lobby"
	var view := game.get_viewport().get_visible_rect().size
	var top: float = maxf(pause.get_global_rect().end.y, game.banner.get_global_rect().end.y)
	var shown := scroll.get_global_rect() if scroll != null else card.get_global_rect()
	if shown.position.y < top - 1.0:
		return "covers the top bar by %d px" % int(top - shown.position.y)
	if not _inside(card):
		return "runs off the side"
	for l in card.find_children("*", "Label", true, false):
		if l.visible and l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.text != "" and not _words_fit(l):
			return "splits a word (%s)" % l.text.replace("\n", " ").left(24)
	if shown.end.y > view.y + 1.0:
		return "runs off the bottom"
	var sr := start.get_global_rect()
	var reachable := sr.position.y >= shown.position.y - 1.0 and sr.end.y <= shown.end.y + 1.0
	if not reachable and scroll != null:                           # below the fold: scroll to it and look
		var was := scroll.scroll_vertical
		scroll.ensure_control_visible(start)
		await _frames(3)
		sr = start.get_global_rect()
		var box := scroll.get_global_rect()
		reachable = sr.position.y >= box.position.y - 1.0 and sr.end.y <= box.end.y + 1.0 and sr.end.y <= view.y + 1.0
		scroll.scroll_vertical = was
		await _frames(3)
	if not reachable:
		return "START off screen"
	return ""


## Every word of a label fits its width (a word wider than the box is cut mid-word).
func _words_fit(l: Label) -> bool:
	if l == null:
		return false
	var f: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	for w in l.text.replace("\n", " ").split(" ", false):
		if f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > l.size.x + 1.0:
			return false
	return true


## A control and everything visible inside it are on the screen, left to right.
func _inside(c: Control) -> bool:
	if c == null:
		return false
	var w := get_viewport().get_visible_rect().size.x
	var r := c.get_global_rect()
	if r.position.x < -1.0 or r.end.x > w + 1.0:
		return false
	for k in c.get_children():
		if k is Control and k.visible and not _inside(k):
			return false
	return true
