extends Control
## The table screen. One scene, four faces, picked by this device's seat:
##   player  first person through your hero's eyes; tap a lit tile to walk; MAP flips to the overhead
##           squad map; off your turn you watch through the active hero's eyes and keep your own SHEET
##   dm      the human dungeon master's private phone: all truth, whispers, prompt cards, rulings
##   tv      the table view: public truth only (map, turn order, big dice, narration). It never hosts.
##   solo    a player seat with the robot DM narrating (stub provider, offline)
## Everything shown comes from the view the host allowed this seat (Net.client.view).
## Foundation pieces kept from the template: PAUSE, Android back = pause, auto-pause + checkpoint
## when the app leaves the front, pause menu (resume / settings / bug / quit), autosave + CONTINUE,
## left-handed layout, colourblind-safe colours with shape cues, captions for sound cues, vibration.

const UI = preload("res://scripts/ui.gd")
const SettingsSheet = preload("res://scripts/settings_sheet.gd")
const BugReport = preload("res://scripts/bug_report.gd")
const ControlsLegend = preload("res://scripts/controls_legend.gd")
const Town = preload("res://scripts/rnd_town.gd")
const HeroTile = preload("res://scripts/hero_tile.gd")
const HeroGrowth = preload("res://scripts/hero_growth.gd")
const Growth = preload("res://scripts/rnd_growth.gd")
const Rules = preload("res://scripts/rnd_rules.gd")
const RoomView = preload("res://scripts/rnd_room_view.gd")
const QR = preload("res://scripts/rnd_qr.gd")
const Narrator = preload("res://scripts/rnd_narrator.gd")
const NetScript = preload("res://scripts/rnd_net.gd")

const ENDINGS := {
	"cleared": ["The cellar is quiet", "good"], "slipped": ["You slipped away", "info"], "fallen": ["The cellar keeps you", "bad"]}
const HAND_HINT := {"torch": "see further", "blade": "hit easier", "lockpick": "opens the chest", "empty": "one more step"}
const WHISPERS := ["You notice something the others missed.", "Someone here is lying.", "Check the closet. Alone."]
## Dark corners in first person, and a red edge for a moment when you are hit (shape: it closes in).
const VIGNETTE := """
shader_type canvas_item;
uniform float strength = 0.0;
uniform float hurt = 0.0;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float d = length(uv * vec2(1.0, 1.12));
	float edge = smoothstep(0.34, 0.86, d);
	float close_in = smoothstep(0.36 - hurt * 0.08, 0.8, d) * hurt;
	vec3 c = mix(vec3(0.0), vec3(0.5, 0.02, 0.02), clamp(hurt * 1.4, 0.0, 1.0));
	COLOR = vec4(c, clamp(edge * strength + close_in * 0.36, 0.0, 0.88));
}
"""

var view: Dictionary = {}
var paused := false
var over := false
var map_open := false
var sheet_box: VBoxContainer
var rv: Node3D
var field: Control
var hud: Control
var banner: Label
var order_label: Label                    # phones: the turn order on its own line under the top bar
var _pause_btn: Button
var held_wide := false                     # a phone (or a laptop) held sideways, not the TV: thumbs work the two lower corners
var _edge := 24.0                          # how far in from the sides the controls sit (UI.edge: clear of the camera hole)
var _top := 30.0
var corners: Array[Control] = []           # the two thumb clusters of a sideways phone, left then right
var talk: VBoxContainer                     # the GM's letter, and under it a patch of cloth with what only you hear
var letter: PanelContainer
var aside: PanelContainer
var say_label: Label
var whisper_label: Label
var aside_label: Label                     # over the whisper: whose ears it is for
var glow: TextureRect                      # lamplight on the floor round a lit seal
var offline_label: Label                   # over the story: the robot DM is on its built-in lines (Vig, Dec 23 2026)
var dice_box: PanelContainer
var dice_label: Label
var dice_title: Label
var die_face: Label
var deck: PanelContainer             # the solid control panel along the bottom of a phone
var vignette: ColorRect
var act_btn: Button
var end_btn: Button
var map_btn: Button
var toast: Label

var _net: Node
var _settings: Node
var _sig := ""
var _sleep_box: VBoxContainer              # the host's "the table fell asleep" sheet
var _sleep_seen := false
var _tags: Dictionary = {}
var _last_log := -1
var _dice_left := 0.0
var _die_spin := 0.0                 # seconds the die face still tumbles before it shows what was rolled
var _die: Dictionary = {}
var _toast_left := 0.0
var _press := Vector2.ZERO
var _pressed := false
var _ending_shown := false
var _rescan_shown := false
var fight_seen_fp := false            # the bot notes that the fight was fought in first person


var _turn_told := ""                       # the turn the banner last announced as yours, "round|hero"
var _turn_waits_now := false
var turn_waits := 0                       # the bot counts how often your turn waited for a blow to finish showing


const TV_CANVAS := Vector2i(540, 960)         # grows to 1706 x 960 on a TV; phones use the project's 960 x 540


func _ready() -> void:
	_net = get_node("/root/Net")
	_settings = get_node("/root/Settings")
	_settings.changed.connect(_on_setting)
	theme = UI.theme()
	if _net.mode == "":                                           # opened directly: CONTINUE, or a fresh solo
		var save: Node = get_node("/root/Save")
		if not (save.exists() and _net.resume(save.read())):
			_net.start_solo("torch")
	if role() == "tv":                                             # read from the sofa: the table screen keeps its own, finer canvas
		get_window().content_scale_size = TV_CANVAS
	rv = RoomView.new()
	rv.name = "Room"
	add_child(rv)
	field = Control.new()
	field.name = "Field"
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	field.gui_input.connect(_field_input)
	add_child(field)
	vignette = ColorRect.new()
	vignette.name = "Vignette"
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := Shader.new()
	vs.code = VIGNETTE
	var vm := ShaderMaterial.new()
	vm.shader = vs
	vignette.material = vm
	add_child(vignette)
	hud = Control.new()
	hud.name = "Hud"
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	_bind_client()
	_net.status_changed.connect(_on_view)
	get_viewport().size_changed.connect(func(): _sig = ""; _on_view())
	get_node("/root/Audio").music("music_loop")
	get_node("/root/Subs").place(0.5)                              # clear of the control deck and the dice strip
	_on_view()


func _exit_tree() -> void:
	get_window().content_scale_size = Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width")), int(ProjectSettings.get_setting("display/window/size/viewport_height")))
	var subs: Node = get_node_or_null("/root/Subs")
	if subs != null:
		subs.place(0.78)


## The kind of screen this device chose to be. Never taken from what the table sent back.
func role() -> String:
	return str(_net.my_role)


func me() -> String:
	return str(view.get("you", ""))


func my_turn() -> bool:
	return me() != "" and str(view.get("active", "")) == me() and str(view.get("phase", "")) in ["explore", "fight"]


func checkpoint() -> void:
	_net._checkpoint()


func bug_state() -> String:
	return "mode %s role %s phase %s round %s active %s net %s rev %s paused %s" % [_net.mode, role(),
		view.get("phase", "?"), view.get("round", "?"), view.get("active", "?"), _net.status, view.get("rev", "?"), paused]


func _on_setting(key: String) -> void:
	if key in ["text_size", "high_contrast", "left_handed", "colorblind"]:
		theme = UI.theme()
		_sig = ""
		_on_view()


# ---------------------------------------------------------------- view -> screen

## Listen to Net's current seat. After a host handoff (slice 2) Net seats this phone again with a
## new client, so the screen follows it.
var _bound: RefCounted


func _bind_client() -> void:
	if _bound == _net.client:
		return
	if _bound != null:
		if _bound.view_changed.is_connected(_on_view):
			_bound.view_changed.disconnect(_on_view)
		if _bound.rejected.is_connected(_say_toast):
			_bound.rejected.disconnect(_say_toast)
	_bound = _net.client
	_bound.view_changed.connect(_on_view)
	_bound.rejected.connect(_say_toast)


func _on_view() -> void:
	# Never retry a stale link. PLAY AGAIN opens a different table while guests
	# may still be reading the ending and marks from the night they just finished.
	if _net.mode == "guest" and _net.status == "refused" and _net.refusal == "That table has changed. Scan the current table code.":
		if not _rescan_shown:
			_rescan_shown = true
			over = true
			if _ending_shown and is_instance_valid(sheet_box):
				var notice := UI.label(_net.refusal, 20)
				sheet_box.add_child(notice)
				sheet_box.move_child(notice, 1)  # below the heading, before the epilogue and marks
				return
			if is_instance_valid(sheet_box):
				UI.close_sheet(sheet_box)
			sheet_box = UI.sheet(self)
			sheet_box.add_child(UI.label("Table changed", 30, UI.ACCENT))
			sheet_box.add_child(UI.label(_net.refusal, 22))
			sheet_box.add_child(UI.button("Title", quit_to_title))
		return
	_bind_client()
	_sleep_sheet()
	view = _net.client.view
	if not view.is_empty() and str(view.get("role", "")) != str(_net.my_role):
		view = {}                                                  # a seat of another kind: keep it off this screen
	if view.is_empty():
		_layout("wait")
		_refresh()
		return
	rv.sync(view)
	var phase := str(view.phase)
	var active := str(view.active)
	if role() == "player" and phase in ["explore", "fight"] and not map_open:
		rv.mode = "fp"
		# Off-turn: through the active hero's eyes. A skeleton's turn is watched from your own.
		rv.watch = active if active != me() and view.actors.has(active) and view.actors[active].kind == "pc" else me()
		if not view.actors.has(rv.watch) or not bool(view.actors[rv.watch].alive):
			rv.mode = "top"
	else:
		rv.mode = "top"
		if size.x > size.y and role() in ["player", "dm"] and phase in ["lobby", "opening"]:
			rv.mode = "show"                                       # held sideways: the cards sit over the cellar itself
	_layout("%s|%s|%s|%s|%s|%s" % [role(), phase, _settings.get_value("left_handed"), size.x > size.y, map_open,
		("%d%s%s%s%d%s" % [view.get("seats", []).hash(), view.get("persona", ""), view.get("live", false), view.get("tone", ""),
			view.get("join", {}).hash(), str(_hero_classes()) + str(_net.relay != null and _net.relay.online())]) if phase == "lobby" else "0"])
	_refresh()
	_new_lines()
	if phase == "ended" and not _ending_shown:
		_ending_shown = true
		_show_ending()


## The host's phone, when nobody played for 30 minutes and the server sent the far friends off.
## They can only come back once this host plays on: the button, or any move at the table.
func _sleep_sheet() -> void:
	var asleep: bool = _net.relay != null and _net.relay.status == "asleep"
	if not asleep:
		if _net.relay == null or _net.relay.online():
			_sleep_seen = false
		if is_instance_valid(_sleep_box):                          # NOT NOW may have freed it already
			UI.close_sheet(_sleep_box)
		_sleep_box = null
		return
	if _sleep_seen:
		return
	_sleep_seen = true
	_open_sleep()


func _open_sleep() -> void:
	_sleep_box = UI.sheet(self)
	_sleep_box.name = "SleepSheet"
	_sleep_box.add_child(UI.label("The table fell asleep", 28, UI.ACCENT))
	_sleep_box.add_child(UI.label("Nobody played for a while. Friends who are not in the room can't join until you wake the table.", 18))
	_sleep_box.add_child(UI.lit(UI.button("Wake the table", func(): _net.relay.play_on(), 88)))
	_sleep_box.add_child(UI.button("Not now", func(): UI.close_sheet(_sleep_box)))


func _layout(sig: String) -> void:
	if sig == _sig:
		return
	_sig = sig
	for c in hud.get_children():
		c.queue_free()
	_tags.clear()
	banner = null
	order_label = null
	say_label = null
	whisper_label = null
	offline_label = null
	act_btn = null
	end_btn = null
	map_btn = null
	corners = []
	var left: bool = _settings.get_value("left_handed")
	var wide := size.x > size.y
	held_wide = wide and role() != "tv"
	_edge = UI.edge(self) if held_wide else 24.0
	_top = 14.0 if held_wide else 30.0
	if _story_side():
		_ribbon()
	else:
		_pause_btn = UI.sign_button("pause", "Pause", pause, 40.0)
		_pause_btn.name = "Pause"
		_corner(_pause_btn, left, UI.MIN_TOUCH)
	var legend := ControlsLegend.make(["pause"])
	legend.name = "Legend"
	legend.top = _top + UI.MIN_TOUCH + 12
	hud.add_child(legend)
	banner = UI.label("", 21, UI.ACCENT)
	banner.anchor_right = 1.0
	banner.offset_left = 88 + _edge
	banner.offset_right = -88 - _edge
	banner.offset_top = _top
	banner.offset_bottom = _top + (UI.MIN_TOUCH if role() != "tv" else 98)
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if held_wide:                                                  # it stands on the room itself
		banner.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.03))
		banner.add_theme_constant_override("outline_size", 11)
	hud.add_child(banner)
	var subs: Node = get_node("/root/Subs")
	if _story_side():                                              # captions stand in the gap over one thumb's buttons, short of what you hold
		if left:
			subs.dock(size.x * 0.5 + 254.0, size.x - _edge, LOOK_TOP - 6.0)      # right of the sword's guard
		else:
			subs.dock(_edge, _edge + _corner_w(false, CORNER_L), LOOK_TOP - 6.0)
	else:
		subs.place(0.5)                                            # clear of the control deck and the dice strip
	if _story_side():                                              # only for trouble here: whose turn it is stands on the buttons themselves
		banner.anchor_left = 0.5
		banner.anchor_right = 0.5
		banner.offset_left = _strip_left()
		banner.offset_right = STRIP_END
		banner.visible = false
	if not wide or (held_wide and role() == "dm"):
		# Dec 22 fix: the turn order used to wrap inside the banner and hide behind the story card.
		# On a phone it gets its own line in the gap above that card, cut with "..." if it is long.
		order_label = UI.label("", 16, UI.DIM)
		order_label.name = "Order"
		order_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		order_label.clip_text = true
		order_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		order_label.anchor_right = 1.0
		order_label.offset_left = 24
		order_label.offset_right = -24
		order_label.offset_top = _top + UI.MIN_TOUCH + (8 if not wide else 0)
		order_label.offset_bottom = _top + UI.MIN_TOUCH + (44 if not wide else 28)
		order_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		order_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		order_label.visible = false
		hud.add_child(order_label)
	toast = UI.label("", 20, UI.key("warn"))
	toast.anchor_right = 1.0
	toast.offset_top = _top + UI.MIN_TOUCH + (8 if not held_wide else 76)
	toast.offset_bottom = toast.offset_top + 40
	if _story_side():                                              # the top row between PAUSE and the turn banner is free
		toast.anchor_left = 0.5
		toast.anchor_right = 0.5
		toast.offset_left = _strip_left()
		toast.offset_right = STRIP_END
		toast.offset_top = _top
		toast.offset_bottom = _top + UI.MIN_TOUCH
		toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		toast.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.03))
		toast.add_theme_constant_override("outline_size", 11)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(toast)
	if view.is_empty():
		return
	var phase := str(view.phase)
	# Narration card: one or two short lines, never a wall of text (Blitzo #3 hard no).
	var on_tv := role() == "tv"
	talk = VBoxContainer.new()
	talk.name = "Talk"
	talk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	talk.add_theme_constant_override("separation", -7)             # the cloth is pinned over the letter's foot
	letter = PanelContainer.new()
	letter.name = "Letter"
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	letter.theme = UI.theme("paper")
	letter.add_theme_stylebox_override("panel", UI.piece("paper", 26, 14))
	talk.add_child(letter)
	var tv_box := VBoxContainer.new()
	tv_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv_box.add_theme_constant_override("separation", 5)
	letter.add_child(tv_box)
	offline_label = UI.label("Offline GM", 24 if on_tv else 18, UI.ACCENT)
	offline_label.name = "OfflineDM"
	offline_label.visible = false
	tv_box.add_child(offline_label)
	say_label = UI.label("", SAY if not on_tv else 34)
	say_label.add_theme_constant_override("line_spacing", 2)
	tv_box.add_child(say_label)
	var aside_box := UI.patch(talk, "cloth", 18, 12)
	aside = aside_box.get_parent()
	aside.name = "Aside"
	aside_label = UI.label("", 18, UI.ACCENT)
	aside_box.add_child(aside_label)
	whisper_label = UI.label("", HUSH)
	whisper_label.add_theme_font_override("font", UI.italic())
	aside_box.add_child(whisper_label)
	for l: Label in [offline_label, say_label, aside_label, whisper_label]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hud.add_child(talk)
	# The dice: a die face that tumbles and lands, and one line that says what it meant. On a phone
	# it sits just above the controls so the fight in the middle of the screen stays clear.
	dice_box = PanelContainer.new()
	dice_box.name = "Dice"
	dice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice_box.visible = false
	dice_box.theme = UI.theme("cloth")
	dice_box.add_theme_stylebox_override("panel", UI.piece("cloth", 14, 12))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 14)
	drow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice_box.add_child(drow)
	var face_box := PanelContainer.new()
	face_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var big := role() == "tv"
	face_box.custom_minimum_size = Vector2(96, 96) if big else Vector2(70, 70)
	face_box.add_theme_stylebox_override("panel", UI.box(Color("1d1020") if not UI.contrast() else Color.BLACK, UI.LAMP if not UI.contrast() else Color.WHITE, 3, 14))
	die_face = UI.label("20", 44 if big else 32, UI.ACCENT)
	die_face.name = "DieFace"
	die_face.autowrap_mode = TextServer.AUTOWRAP_OFF
	die_face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	die_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_box.add_child(die_face)
	drow.add_child(face_box)
	var dcol := VBoxContainer.new()
	dcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dcol.alignment = BoxContainer.ALIGNMENT_CENTER
	dcol.add_theme_constant_override("separation", 2)
	dcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drow.add_child(dcol)
	dice_title = UI.label("", 24 if big else 17, UI.DIM)
	dice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	dice_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.add_child(dice_title)
	dice_label = UI.label("", 30 if big else 21)
	dice_label.add_theme_font_override("font", UI.head())
	dice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	dice_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dcol.add_child(dice_label)
	hud.add_child(dice_box)
	if _story_side():                                              # up between PAUSE and your weapon: the tile ahead stays in sight
		dice_box.anchor_left = 0.5
		dice_box.anchor_right = 0.5
		dice_box.offset_left = _strip_left()
		dice_box.offset_right = STRIP_END
		dice_box.offset_top = _top
		dice_box.grow_vertical = Control.GROW_DIRECTION_END
	elif held_wide:                                                # low in the middle, between the thumbs
		var half := minf(290.0, size.x * 0.5 - _edge - CORNER_R - 12.0)
		dice_box.anchor_left = 0.5
		dice_box.anchor_right = 0.5
		dice_box.anchor_top = 1.0
		dice_box.anchor_bottom = 1.0
		dice_box.offset_left = -half
		dice_box.offset_right = half
		dice_box.offset_bottom = -14
		dice_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	elif wide:                                                     # the TV: top-left corner, off the map
		dice_box.offset_left = 24
		dice_box.offset_right = 24 + (640 if big else 500)
		dice_box.offset_top = 130
		dice_box.grow_vertical = Control.GROW_DIRECTION_END
	else:
		dice_box.anchor_right = 1.0
		dice_box.anchor_top = 1.0
		dice_box.anchor_bottom = 1.0
		dice_box.offset_left = 20
		dice_box.offset_right = -20
		dice_box.offset_bottom = -300
		dice_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# The control deck: on a phone in play, a solid panel along the bottom (the room is drawn above
	# it, so nothing in your hands hides behind a button). Elsewhere it is only a frame for a card.
	deck = PanelContainer.new()
	deck.name = "Deck"
	deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck.anchor_top = 1.0
	deck.anchor_bottom = 1.0
	deck.anchor_right = 1.0
	deck.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var solid: bool = not wide and phase in ["explore", "fight"] and role() in ["player", "dm"]
	deck.set_meta("solid", solid)
	var ds := StyleBoxFlat.new()
	ds.bg_color = (Color.BLACK if UI.contrast() else Color("1d1020")) if solid else Color(0, 0, 0, 0)
	ds.border_color = Color.WHITE if UI.contrast() else UI.BRASS_DIM
	ds.border_width_top = 2 if solid else 0
	ds.content_margin_left = 20 if solid else 24
	ds.content_margin_right = 20 if solid else 24
	ds.content_margin_top = 16 if solid else 0
	ds.content_margin_bottom = 34 if solid else 40
	deck.add_theme_stylebox_override("panel", ds)
	hud.add_child(deck)
	var bottom := VBoxContainer.new()
	bottom.name = "Bottom"
	bottom.add_theme_constant_override("separation", 14 if solid else UI.GAP)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deck.add_child(bottom)
	if held_wide:                                                  # cards fill the width under the top bar
		deck.anchor_top = 0.0
		deck.offset_top = _top + UI.MIN_TOUCH + 8
		deck.offset_left = _edge
		deck.offset_right = -_edge
		deck.offset_bottom = -14
		ds.set_content_margin_all(0)
		bottom.alignment = BoxContainer.ALIGNMENT_END
	elif wide:                                                     # the TV: its one card in a column on the right
		deck.anchor_left = 1.0
		deck.offset_left = -632
		deck.offset_right = -32                                    # a TV cuts a little off its edges
	if phase == "lobby":
		_lobby(bottom)
	elif phase == "opening":
		_opening(bottom)
	elif phase in ["explore", "fight"]:
		if role() == "player":
			_player_bar(bottom, left)
		elif role() == "dm":
			_dm_bar(bottom)
	# Talk card sits above the bottom controls on phones, along the bottom on the TV.
	talk.anchor_left = 0.5 if wide else 0.0
	talk.anchor_right = 0.5 if wide else 1.0
	var talk_w := 520.0 if not held_wide else minf(330.0, size.x * 0.5 - _edge)
	talk.offset_left = -talk_w if wide else 24.0
	talk.offset_right = talk_w if wide else -24.0
	if phase == "lobby":
		talk.visible = false
	elif role() == "tv":
		talk.anchor_top = 1.0
		talk.anchor_bottom = 1.0
		talk.offset_bottom = -36
		talk.grow_vertical = Control.GROW_DIRECTION_BEGIN
	elif _story_side():                                            # a column of its own, right of what you hold and above that thumb
		talk.anchor_right = 1.0
		talk.offset_left = STORY_IN
		talk.offset_right = -_edge
		talk.offset_top = STORY_TOP
		talk.grow_vertical = Control.GROW_DIRECTION_END
	elif held_wide:
		talk.offset_top = _top + UI.MIN_TOUCH + (32 if role() == "dm" else 6)
		talk.grow_vertical = Control.GROW_DIRECTION_END
		talk.visible = phase != "opening"
	else:
		talk.offset_top = 30 + UI.MIN_TOUCH + 50
		talk.grow_vertical = Control.GROW_DIRECTION_END
	# Tell the map which edges the HUD covers so no tile hides under a button.
	var covered_bottom := 150.0 if role() == "tv" else (190.0 if role() == "dm" else 300.0)
	if phase == "lobby" and not wide:
		covered_bottom = 560.0
	elif phase == "opening" and not wide:
		covered_bottom = 420.0
	rv.inset = Rect2(0, 250.0 if not wide else 130.0, 580.0 if wide and phase in ["lobby", "opening"] else 0.0, covered_bottom if not wide else 150.0)
	for sh in get_tree().get_nodes_in_group("sheet"):              # open sheets stay on top of a rebuilt HUD
		if sh.get_parent() == self:
			move_child(sh, -1)


func _corner(b: Button, right: bool, w: int) -> void:
	var h := int(b.custom_minimum_size.y)
	b.anchor_left = 1.0 if right else 0.0
	b.anchor_right = b.anchor_left
	var x := -_edge - w if right else _edge
	b.offset_left = x
	b.offset_right = x + w
	b.offset_top = _top
	b.offset_bottom = _top + h
	hud.add_child(b)


## Held sideways and playing: the story keeps to a column at the right, so your weapon, your lantern and whatever stands in front
## of you stay in the open at every text size (Vig, Dec 22 2026: at the largest text the card hid much of the blade).
const STORY_IN := 196.0                    # from mid-screen; the widest weapon, the barbarian's axe, ends 189 in
const STORY_TOP := 18.0
const STORY_LOW := 274.0                   # the letter and the cloth under it end above that thumb's buttons
const STRIP_END := 50.0                    # the top strip, from the ribbon to just past the middle, short of your weapon: a roll, a notice
const RIBBON := 95.0                       # the bookmark with PAUSE, MAP and SHEET: always at the left, the story always at the right
const SAY := 27                            # the GM's words; UI.label adds 3
const HUSH := 20
func _story_side() -> bool:
	return held_wide and role() == "player" and str(view.get("phase", "")) not in ["lobby", "opening"]


## The story in its column: the player's own text size, and smaller only when a long line wouldn't fit above the buttons.
func _fit_story() -> void:
	var w := size.x * 0.5 - STORY_IN - _edge
	var room := STORY_LOW - STORY_TOP - 1.0
	var px := [UI.font_size(SAY + 3), UI.font_size(HUSH + 3), mini(UI.font_size(21), 22)]      # large text goes to the words, not to who says them
	while px[1] > 13:
		var tall := 0.0
		for side in [[letter, [[offline_label, px[2]], [say_label, px[0]]], 52.0, 28.0], [aside, [[aside_label, px[2]], [whisper_label, px[1]]], 36.0, 24.0]]:
			if not side[0].visible:
				continue
			tall += side[3]
			for one in side[1]:
				if one[0].visible:
					var f: Font = one[0].get_theme_font("font")
					var h := f.get_multiline_string_size(one[0].text, HORIZONTAL_ALIGNMENT_LEFT, w - side[2], one[1]).y
					tall += h + 5.0 + (roundf(h / f.get_height(one[1])) - 1.0) * one[0].get_theme_constant("line_spacing")
		if tall <= room + (7.0 if letter.visible and aside.visible else 0.0):
			break
		px = [px[0] - 1, mini(px[1], px[0] - 3), mini(px[2], maxi(px[0] - 4, 13))]      # the whisper stays a step smaller
	for one in [[say_label, px[0]], [whisper_label, px[1]], [offline_label, px[2]], [aside_label, px[2]]]:
		one[0].add_theme_font_size_override("font_size", one[1])


## The bookmark: a ribbon hung from the top of the screen, with what you need least. One sign and two words, a seam between each.
func _ribbon() -> void:
	var strip := PanelContainer.new()
	strip.name = "Ribbon"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.theme = UI.theme("cloth")
	var cloth := UI.piece("ribbon", 7, 0)
	cloth.content_margin_bottom = 30.0 if not UI.contrast() else 6.0
	if not UI.contrast():
		cloth.sews = PackedFloat32Array([84.0, 158.0])
	strip.add_theme_stylebox_override("panel", cloth)
	strip.offset_left = _edge
	strip.offset_right = _edge + RIBBON
	hud.add_child(strip)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 2)
	strip.add_child(col)
	_pause_btn = UI.sign_button("pause", "Pause", pause, 38.0, 83)
	_pause_btn.name = "Pause"
	map_btn = UI.button("Eyes" if map_open else "Map", func():
		map_open = not map_open
		_on_view())
	map_btn.name = "Map"
	var sheet_btn := UI.button("Sheet", _sheet)
	sheet_btn.name = "Sheet"
	for b: Button in [_pause_btn, map_btn, sheet_btn]:
		b.theme_type_variation = "Sign"
		if b.text != "":
			UI.fit_button(b, 27, RIBBON - 14.0, UI.MIN_TOUCH, 18.0)
		col.add_child(b)


## A thumb's corner of a sideways phone: a stack of rows, the one you need most at the bottom.
const CORNER_L := 264.0
const CORNER_R := 284.0
const DO_W := 191.0                        # END TURN's ribbon, and under it the seal
const SEAL := Vector2(165, 175)
const PANE := 88.0
const LOOK_TOP := 424.0                    # where the two round panes begin
## A corner as wide as `most`, or as wide as what you hold leaves it: the sword's guard ends 243 right of the middle, the lantern 250
## left of it (a phone with a deep camera hole, or an old 16:9 one).
func _corner_w(at_right: bool, most: float) -> float:
	return minf(most, floorf(size.x * 0.5 - _edge - (250.0 if at_right else 258.0)))


func _thumbs(at_right: bool, w: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "ThumbRight" if at_right else "ThumbLeft"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 10)
	v.anchor_left = 1.0 if at_right else 0.0
	v.anchor_right = v.anchor_left
	v.anchor_top = 1.0
	v.anchor_bottom = 1.0
	v.offset_left = -_edge - w if at_right else _edge
	v.offset_right = v.offset_left + w
	v.offset_bottom = -16
	v.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.add_child(v)
	corners.append(v)
	return v


func _row(parent: Node) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", UI.GAP)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _wide(b: Control) -> Control:
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


func _card(parent: Node) -> VBoxContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.theme = UI.theme("paper")
	parent.add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(box)
	return box


## Shrink a heading until its longest word fits its box (a word never splits mid-word) and all
## its lines fit the box's height.
func _fit_words(l: Label, base: int, box_w := -1.0, box_h := -1.0) -> void:
	var f: Font = l.get_theme_font("font")
	var width := box_w if box_w > 0.0 else (l.size.x if l.size.x > 0.0 else size.x - 380.0)
	var fs := UI.font_size(base)
	var low := UI.font_size(12)
	var height := box_h if box_h > 0.0 else (l.size.y if l.size.y > 0.0 else float(UI.MIN_TOUCH))
	while fs > low:
		var ok := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, width, fs).y <= height + 1.0
		for w in l.text.replace("\n", " ").split(" ", false):
			if f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
				ok = false
				break
		if ok:
			break
		fs -= 1
	l.add_theme_font_size_override("font_size", fs)


## One join code: the QR and its words, never wider than the code itself.
func _code_col(node_name: String, text: String, words: String, px: int, font: int) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = node_name
	col.custom_minimum_size.x = px
	var code := _qr(text, px)
	code.mouse_filter = Control.MOUSE_FILTER_PASS                  # a tap shows it big enough to scan from across the table
	code.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			_big_code(text, words))
	col.add_child(code)
	var l := UI.label(words, font)
	l.custom_minimum_size.x = px
	_fit_words(l, font + 2, px, 9999.0)                            # body text runs +2 (UI.label); big text shrinks, never splits a word
	col.add_child(l)
	return col


func _big_code(text: String, words: String) -> void:
	var box := UI.sheet(self)
	box.add_child(UI.label(words.replace("\n", "  "), 20, UI.ACCENT))
	box.add_child(_qr(text, int(minf(size.y - 250.0, 420.0))))
	box.add_child(UI.button("Close", func(): UI.close_sheet(box)))


func _qr(text: String, px: int) -> TextureRect:
	var t := TextureRect.new()
	t.texture = QR.texture(text, 4)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


# ---------------------------------------------------------------- lobby (the join screen)

func _lobby(bottom: VBoxContainer) -> void:
	if held_wide:
		_lobby_wide(bottom)
		return
	# Dec 22 fix: a full lobby (three join codes, four players and a TV, big text) grew taller than
	# the phone and covered PAUSE and the title. The card now sits in a box that stops below the top
	# bar and scrolls when the card is taller than that.
	var scroll := ScrollContainer.new()
	scroll.name = "LobbyScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bottom.add_child(scroll)
	var box := _card(scroll)
	box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.get_parent().minimum_size_changed.connect(_fit_lobby.bind(scroll))
	_fit_lobby.call_deferred(scroll)
	_lobby_join(box)
	_lobby_seats(box)
	if role() == "player" and view.get("actors", {}).has(me()):
		_hero_pick(box)
	if role() == "tv":
		box.add_child(UI.label("Waiting for the host to start.", 19, UI.DIM))
		return
	_lobby_dm(box)
	_lobby_start(box)


## Held sideways: the table on the left (codes, who's here, the robot DM), your hero on the right with START always in reach.
## Each side scrolls on its own when it is too tall.
func _lobby_wide(bottom: VBoxContainer) -> void:
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom.alignment = BoxContainer.ALIGNMENT_BEGIN
	var cols := _row(bottom)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	var picks: bool = role() == "player" and view.get("actors", {}).has(me())
	var sides: Array[VBoxContainer] = []
	for i in 2:
		var side := VBoxContainer.new()
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.add_theme_constant_override("separation", 10)
		side.custom_minimum_size.x = _lobby_left() if i == 0 else 0.0
		if i == 1:
			_wide(side)
		cols.add_child(side)
		var scroll := ScrollContainer.new()
		scroll.name = "LobbyScroll" if i == 0 else "HeroScroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.add_child(scroll)
		var box := _card(scroll)
		box.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.append(box)
	if bool(_settings.get_value("left_handed")):
		cols.move_child(cols.get_child(1), 0)
	_lobby_join(sides[0])
	_lobby_seats(sides[0])
	if role() == "tv":
		return
	_lobby_dm(sides[0])
	for b in sides[0].find_children("*", "Button", true, false):
		(b as Button).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if picks:
		_hero_pick(sides[1])
	else:
		sides[1].add_child(UI.label("The game master" if role() == "dm" else "Your seat", 22, UI.ACCENT))
		sides[1].add_child(UI.label("You run the cellar. The players pick their heroes on their own phones." if role() == "dm" else "Waiting for a seat.", 19))
	_lobby_start(sides[1].get_parent().get_parent().get_parent())


func _lobby_left() -> float:
	var join: Dictionary = view.get("join", {})                    # codes to scan need the room
	var codes := int(str(join.get("wifi", "")) != "") + int(str(join.get("url", "")) != "") + int(str(join.get("remote", "")) != "")
	return floorf((size.x - 2.0 * _edge - 14.0) * (0.38 if codes < 2 else 0.45))


func _lobby_join(box: VBoxContainer) -> void:
	var hosting: bool = _net.mode == "host"
	var join: Dictionary = view.get("join", {})
	if bool(view.get("solo", false)):
		box.add_child(UI.label("Solo table", 26, UI.ACCENT))
	else:
		box.add_child(UI.label("Join this table", 26, UI.ACCENT))
		var codes := _row(box)
		codes.alignment = BoxContainer.ALIGNMENT_CENTER
		var wifi := str(join.get("wifi", ""))
		var url := str(join.get("url", ""))
		var remote := str(join.get("remote", ""))
		var n_codes := int(wifi != "") + int(url != "") + int(remote != "")
		var code_px := 250 if size.x > size.y else 200             # bigger on the TV: it is read from the sofa
		if held_wide:
			code_px = 170
		var tiny := 17 if n_codes < 3 else 15
		if n_codes > 1:
			# Side by side, and every column fits inside the card on a phone (Dec 22 fix: with three
			# codes the third ran off the right edge). 110 = the card's own margins and padding.
			code_px = mini(code_px, int(((size.x if not held_wide else _lobby_left() + 48.0) - 110.0 - UI.GAP * (n_codes - 1)) / n_codes))
		if remote != "" and size.x <= size.y:
			code_px = mini(code_px, 160)                           # the invite toggle needs the room on a phone
		if wifi != "":
			codes.add_child(_code_col("WifiCode", wifi, "1  Join Wi-Fi\n%s" % str(join.get("ssid", "")), code_px, tiny))
		if url != "":
			codes.add_child(_code_col("TableCode", url, "%s  Open the table\n(phone camera)" % ("2" if wifi != "" else "Scan:"), code_px, tiny))
		if remote != "":                                           # slice 2: friends who are not in the room
			var r := _code_col("RemoteCode", remote, ("%d  " % n_codes if n_codes > 1 else "") + "From anywhere\ncode %s" % str(join.get("code", "")).to_upper(), code_px, tiny)
			codes.add_child(r)
			if hosting:
				# One tap off (Duff's lock). Seats already at the table keep their seats.
				var off := UI.button("Turn off", func(): _net.set_invites(false))
				off.name = "Invites"
				off.add_theme_font_size_override("font_size", UI.font_size(18))
				r.add_child(off)
		elif hosting and _net.relay != null and _net.relay.online():
			var on := UI.button("Invite from anywhere", func(): _net.set_invites(true))
			on.name = "Invites"
			on.add_theme_font_size_override("font_size", UI.font_size(20))
			box.add_child(on)
		if hosting and url == "":
			box.add_child(UI.label(UI.together("Phones with the app find this table by themselves.") + "\n" + UI.together("The scan-to-join link needs the installed build."), 17, UI.DIM))
		if hosting and wifi == "":
			box.add_child(UI.button("Add the Wi-Fi code", _wifi_sheet))
		if hosting and wifi != "":
			box.add_child(UI.button("Change Wi-Fi code", _wifi_sheet))


func _lobby_seats(box: VBoxContainer) -> void:
	var names: PackedStringArray = []
	for s in view.get("seats", []):
		var tag := "Table screen" if s.role == "tv" else ("Game master" if s.role == "dm" else str(view.actors.get(str(s.actor), {}).get("cls", "hero")).capitalize())
		names.append("%s %s%s" % [tag, ("· " + str(s.name)) if str(s.name) != "" else "", "" if bool(s.on) else " (away)"])
	var who := UI.label("\n".join(names), 19)
	who.name = "Seats"
	box.add_child(who)


func _lobby_dm(box: VBoxContainer) -> void:
	if str(view.dm) == "robot":
		var p := str(view.persona)
		var order := ["torch", "enabler", "host"]
		box.add_child(UI.button("Robot GM: %s" % str(Narrator.PERSONAS[p].name), func():
			_net.client.act({"t": "persona", "persona": order[(order.find(p) + 1) % 3]})))
		box.add_child(UI.label(str(Narrator.PERSONAS[p].blurb), 17, UI.DIM))
		var tone := str(view.get("tone", "spooky"))
		var tones := ["family", "spooky", "grim"]
		var tb := UI.button("Tone: %s" % str(TONE_NAMES.get(tone, tone)), func():
			_net.client.act({"t": "tone", "tone": tones[(tones.find(tone) + 1) % 3]}))
		tb.name = "Tone"
		box.add_child(tb)
		if bool(view.get("live", false)):                          # the one part of the game that goes online
			var live := UI.label("Live narration  (*)  built-in lines if it drops", 16, UI.key("info"))
			live.name = "LiveDM"
			box.add_child(live)
		var note := ai_budget_note(view.get("ai", {}))
		if note != "":
			var n := UI.label(note, 16, UI.key("warn"))
			n.name = "AiBudget"
			box.add_child(n)


func _lobby_start(box: Container) -> void:
	var hosting: bool = _net.mode == "host"
	if hosting or role() == "dm" or bool(view.get("solo", false)):
		var go := UI.lit(UI.button("Start", func(): _net.client.act({"t": "start"}), 88 if not held_wide else 76))
		go.name = "Start"
		box.add_child(go)
	else:
		box.add_child(UI.label("You're in. Waiting for the host to start.", 19, UI.DIM))


## Size the lobby's scroll box to its card, but never taller than the room under the top bar. Long
## button words wrap instead of widening the card past the screen.
func _fit_lobby(scroll: ScrollContainer) -> void:
	if not is_instance_valid(scroll) or scroll.get_child_count() == 0:
		return
	var card: Control = scroll.get_child(0)
	for b in card.find_children("*", "Button", true, false):
		if b.autowrap_mode == TextServer.AUTOWRAP_OFF and not b.clip_text:
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var top := 30.0 + UI.MIN_TOUCH                                   # the top bar: PAUSE and the title
	if is_instance_valid(_pause_btn):
		top = maxf(top, _pause_btn.get_global_rect().end.y)
	if is_instance_valid(banner):
		top = maxf(top, banner.get_global_rect().end.y)
	var room := size.y - top - 12.0 - 40.0                           # 40: the deck's bottom margin
	var want := minf(card.get_combined_minimum_size().y, room)
	if absf(scroll.custom_minimum_size.y - want) > 0.5:
		scroll.custom_minimum_size.y = want


func _hero_classes() -> String:
	var out: PackedStringArray = []
	for id in view.get("actors", {}):
		if str(view.actors[id].get("kind", "")) == "pc":
			out.append("%s:%s" % [id, view.actors[id].cls])
	return ",".join(out)


## Pick your hero (Duff, Dec 21 2026: "Add a fifth"): five heroes, four seats, no two alike. A tap
## asks the table; a hero someone else has shows who has it and can't be tapped.
func _hero_pick(box: VBoxContainer) -> void:
	var mine := str(view.actors[me()].cls)
	box.add_child(UI.label("Your hero", 19, UI.ACCENT))
	var grid := HFlowContainer.new()                                 # three to a row, the last two in the middle
	grid.name = "HeroPick"
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.resized.connect(func():
		var w := floorf((grid.size.x - 16.0) / 3.0) if not held_wide else floorf((grid.size.x - 34.0) / 5.0)
		for c: Control in grid.get_children():
			if absf(c.custom_minimum_size.x - w) > 0.5:
				c.custom_minimum_size.x = w
				HeroTile.fit(c, w, HeroTile.PICTURE if not held_wide or int(_settings.get_value("text_size")) < 2 else 101.0))
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	for h in Rules.HEROES:
		var cls := str(h.cls)
		var holder := ""
		var look := Growth.look(_net.client.heroes.get(cls, {}))      # as far as this phone has brought them
		for id in view.actors:
			var a: Dictionary = view.actors[id]
			if id != me() and str(a.get("kind", "")) == "pc" and str(a.cls) == cls:
				holder = str(a.name)
				look = Growth.look_of(a)
		var b := HeroTile.make(h, holder, cls == mine, func(): _net.client.act({"t": "pick", "cls": cls}), look)
		grid.add_child(b)
	box.add_child(grid)
	var line := UI.label("%s: %s" % [str(Rules.hero_info(mine).get("name", "")),
		HeroGrowth.lobby_line(Rules.hero_info(mine), view.actors[me()].get("g", {}))], 17, UI.DIM)
	line.name = "HeroLine"
	box.add_child(line)


func _wifi_sheet() -> void:
	var card: Dictionary = NetScript.HostNetwork.load_card()
	var box := UI.sheet(self)
	box.add_child(UI.label("Wi-Fi code", 28, UI.ACCENT))
	box.add_child(UI.label(UI.together("Turn on this phone's hotspot, then type its name and password here once. Friends scan the code to join it."), 18))
	var ssid := LineEdit.new()
	ssid.placeholder_text = "Hotspot name"
	ssid.text = str(card.ssid)
	ssid.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	box.add_child(ssid)
	var pw := LineEdit.new()
	pw.placeholder_text = "Hotspot password"
	pw.text = str(card.pass)
	pw.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	box.add_child(pw)
	UI.foot(box, [UI.button("Cancel", func(): UI.close_sheet(box), 76), UI.lit(UI.button("Save", func():
		NetScript.HostNetwork.save_card(ssid.text.strip_edges(), pw.text)
		_net.publish()
		UI.close_sheet(box), 76))])


# ---------------------------------------------------------------- opening (secret card + what's in your hand)

func _opening(bottom: VBoxContainer) -> void:
	var box := _card(bottom)
	if role() != "player" or not view.actors.has(me()):
		box.add_child(UI.label("The heroes check their pockets...", 24, UI.ACCENT))
		return
	var a: Dictionary = view.actors[me()]
	var own := box                                                   # sideways: the secret on the left, the choice on the right
	if held_wide:
		var cols := _row(box)
		cols.add_theme_constant_override("separation", 28)
		own = VBoxContainer.new()
		box = VBoxContainer.new()
		for c: VBoxContainer in [own, box]:
			c.alignment = BoxContainer.ALIGNMENT_CENTER
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			c.add_theme_constant_override("separation", 10)
			cols.add_child(_wide(c))
	var secret := UI.secret(own, "For your eyes only", str(a.get("secret", "")))
	secret.name = "Secret"
	if str(a.hand) != "":
		box.add_child(UI.label("In your hand: %s. Waiting for the others..." % Rules.HAND_NAMES[str(a.hand)], 19, UI.DIM))
		return
	box.add_child(UI.label("What's in your hand?", 24, UI.ACCENT))
	var rows := [_row(box), _row(box)]
	for i in Rules.HANDS.size():
		var item: String = Rules.HANDS[i]
		var got := int(a.get("g", {}).get(item, 0))                 # how good this hero is with it already
		var b := UI.button("", func(): _net.client.act({"t": "hand", "item": item}), 96)
		b.name = "Hand_" + item
		UI.words(b, "%s%s" % [Rules.HAND_NAMES[item], " %d" % got if got > 0 else ""], HAND_HINT[item], 28, 20, (size.x - 2.0 * _edge) * 0.25 - 50.0 if held_wide else size.x * 0.5 - 90.0, 78.0)
		rows[i / 2].add_child(_wide(b))


# ---------------------------------------------------------------- player controls

func _player_bar(bottom: VBoxContainer, left: bool) -> void:
	if held_wide:
		_player_corners(left)
		return
	var r1 := _row(bottom)
	var turn_l := UI.sign_button("left", "Turn left", func(): _face(-1), 44.0, 88)
	turn_l.name = "TurnLeft"
	turn_l.custom_minimum_size.x = 96
	var turn_r := UI.sign_button("right", "Turn right", func(): _face(1), 44.0, 88)
	turn_r.name = "TurnRight"
	turn_r.custom_minimum_size.x = 96
	act_btn = UI.button("", _act, 88)
	act_btn.name = "Act"
	act_btn.theme_type_variation = "Lit"
	r1.add_child(turn_l)
	r1.add_child(_wide(act_btn))
	r1.add_child(turn_r)
	var r2 := _row(bottom)
	map_btn = UI.button("Eyes" if map_open else "Map", func():
		map_open = not map_open
		_on_view())
	map_btn.name = "Map"
	var sheet_btn := UI.button("Sheet", _sheet)
	sheet_btn.name = "Sheet"
	end_btn = UI.button("", func(): _net.client.act({"t": "end"}))
	end_btn.name = "EndTurn"
	var order: Array = [map_btn, sheet_btn, end_btn]
	if left:
		order.reverse()                                           # END TURN under the thumb that holds the phone
	for b in order:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", UI.font_size(23))
		r2.add_child(_wide(b))


## Held sideways: one thumb looks round (two lamplit panes), the other rolls, strikes and opens things (the seal) and ends the turn
## (the ribbon over it). Left-handed swaps them. Over the map there is nothing to look round at, so the panes go.
func _player_corners(left: bool) -> void:
	var look := _thumbs(left, PANE * 2.0 + 16.0)
	look.offset_bottom = -28.0
	if not map_open:
		var low := _row(look)
		low.add_theme_constant_override("separation", 16)
		for d in [-1, 1]:
			var b := UI.sign_button("left" if d < 0 else "right", "Turn left" if d < 0 else "Turn right", func(): _face(d), 44.0, int(PANE))
			b.name = "TurnLeft" if d < 0 else "TurnRight"
			b.theme_type_variation = "Pane"
			b.custom_minimum_size.x = PANE
			low.add_child(b)
	else:
		look.offset_right = look.offset_left
		look.visible = false
	var do := _thumbs(not left, DO_W)
	do.offset_bottom = -5.0
	do.add_theme_constant_override("separation", 15)
	end_btn = UI.button("", func(): _net.client.act({"t": "end"}))
	end_btn.name = "EndTurn"
	end_btn.theme_type_variation = "TailFlip" if left else "Tail"     # its notch to the middle of the screen
	end_btn.custom_minimum_size.x = DO_W
	do.add_child(end_btn)
	act_btn = UI.button("", _act, int(SEAL.y))
	act_btn.name = "Act"
	act_btn.theme_type_variation = "Seal"
	act_btn.custom_minimum_size.x = SEAL.x
	act_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if left else Control.SIZE_SHRINK_END
	do.add_child(act_btn)
	glow = TextureRect.new()
	glow.name = "Glow"
	glow.texture = _glow_texture()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.material = CanvasItemMaterial.new()
	(glow.material as CanvasItemMaterial).blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.visible = false
	hud.add_child(glow)
	hud.move_child(glow, 0)
	var at := Vector2(_edge + SEAL.x * 0.5 if left else size.x - _edge - SEAL.x * 0.5, size.y - 74.0)
	glow.position = at - Vector2(330, 220)
	glow.size = Vector2(660, 440)


static var _glow_tex: GradientTexture2D
static func _glow_texture() -> Texture2D:
	if _glow_tex == null:
		_glow_tex = GradientTexture2D.new()
		_glow_tex.width = 128
		_glow_tex.height = 128
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(0.34, 0.17, 0.06))
		g.set_color(1, Color.BLACK)
		g.add_point(0.45, Color(0.13, 0.06, 0.02))
		_glow_tex.gradient = g
	return _glow_tex


func _face(turn: int) -> void:
	if view.actors.has(me()):
		_net.client.act({"t": "face", "f": posmod(int(view.actors[me()].f) + turn, 4)})


func _act() -> void:
	var c := Rules.context_action(view)
	if c == "listen":
		_net.client.act({"t": "listen"})
	elif c.begins_with("attack:") or c.begins_with("spark:"):
		_net.client.act({"t": "attack", "target": c.get_slice(":", 1)})
	elif c == "open":
		_net.client.act({"t": "interact"})
	elif c == "leave":
		_net.client.act({"t": "leave"})
	elif c == "use":
		_net.client.act({"t": "use"})
	elif c == "song":
		_net.client.act({"t": "song"})


func _sheet() -> void:
	if not view.actors.has(me()):
		return
	var a: Dictionary = view.actors[me()]
	var box := UI.sheet(self)
	var rec: Dictionary = a.get("rec", {})
	var now := rec.duplicate()                                     # tonight's marks count when the night ends
	for s in a.get("learn", {}):
		now[s] = mini(Growth.TOP, int(now.get(s, 0)) + int(a.learn[s]))
	HeroGrowth.sheet(box, a, rec, now, UI.is_wide(self))
	var under: Array = []
	if str(view.get("dm", "")) == "robot":                    # table safety: anyone can pull the robot DM's last line
		var pull := UI.button("Skip the GM's last line", func():
			_net.client.act({"t": "pull_line"})
			UI.close_sheet(box))
		pull.name = "PullLine"
		under.append(pull)
	under.append(UI.lit(UI.button("Close", func(): UI.close_sheet(box), 76)))
	UI.foot(box, under)


func _field_input(e: InputEvent) -> void:
	if paused or over or not e is InputEventMouseButton or e.button_index != MOUSE_BUTTON_LEFT:
		return
	if e.pressed:
		_press = e.position
		_pressed = true
	elif _pressed:
		_pressed = false
		var drag: Vector2 = e.position - _press
		if absf(drag.x) > 70.0 and absf(drag.x) > absf(drag.y) * 1.5 and rv.mode == "fp":
			_face(1 if drag.x < 0 else -1)                         # swipe to look around
		elif drag.length() < 24.0:
			tap(e.position)


## A tap on the room (also what the autoplay bot calls): walk to a lit tile, or hit what's next to you.
func tap(p: Vector2) -> void:
	if role() != "player" or not my_turn() or paused or over:
		return
	var c: Vector2i = rv.cell_at(p)
	if c.x < 0:
		return
	for id in view.actors:
		var m: Dictionary = view.actors[id]
		if m.kind == "mob" and bool(m.alive) and int(m.x) == c.x and int(m.y) == c.y and Rules.hit_from(view, me(), id) != "":
			_net.client.act({"t": "attack", "target": id})
			return
	if Rules.view_reach(view).has(c):
		_net.client.act({"t": "move", "to": [c.x, c.y]})
		UI.buzz(12)


# ---------------------------------------------------------------- dungeon master's phone

func _dm_bar(bottom: VBoxContainer) -> void:
	var r := _row(bottom) if not held_wide else null
	var w := UI.button("Whisper", _dm_whisper, 88)
	w.name = "Whisper"
	var s := UI.button("Say", _dm_say, 88)
	s.name = "Say"
	var t := UI.button("Tools", _dm_tools, 88)
	t.name = "Tools"
	if held_wide:
		var left: bool = _settings.get_value("left_handed")
		var talk_side := _thumbs(left, CORNER_L)
		for b: Button in [s, w]:
			UI.fit_button(b, 22, CORNER_L, 88)
			talk_side.add_child(b)
		UI.fit_button(t, 22, CORNER_R, 88)
		_thumbs(not left, CORNER_R).add_child(t)
		return
	for b in [w, s, t]:
		r.add_child(_wide(b))


func _dm_whisper() -> void:
	var box := UI.sheet(self)
	box.add_child(UI.label("Whisper to one player", 26, UI.ACCENT))
	var line := LineEdit.new()
	line.placeholder_text = "Your own whisper, or a card"
	line.max_length = 140
	line.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	box.add_child(line)
	var pick := OptionButton.new()
	pick.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	var seats: Array = []
	for id in view.actors:
		var a: Dictionary = view.actors[id]
		if a.kind == "pc":
			pick.add_item(str(a.name))
			seats.append(str(a.get("seat", "")))
	box.add_child(pick)
	var send := func(text: String):
		if not seats.is_empty() and text.strip_edges() != "":
			_net.client.act({"t": "whisper", "to": seats[maxi(pick.selected, 0)], "text": text})
			UI.close_sheet(box)
	for w in WHISPERS:
		var card := UI.button(w, func(): send.call(w))
		card.add_theme_font_size_override("font_size", UI.font_size(22))
		box.add_child(card)
	UI.foot(box, [UI.button("Close", func(): UI.close_sheet(box), 76), UI.lit(UI.button("Send", func(): send.call(line.text), 76))])


func _dm_say() -> void:
	var box := UI.sheet(self)
	box.add_child(UI.label("Say to the table", 26, UI.ACCENT))
	var line := LineEdit.new()
	line.placeholder_text = "One short line, in your own words"
	line.max_length = 140
	line.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	box.add_child(line)
	# Prompt cards: what the robot would have said. Yours to use, change or ignore.
	var hints: Array = []
	for e in view.get("log", []):
		if str(e.kind) == "hint":
			hints.append(str(e.text))
	for h in hints.slice(-3):
		var card := UI.button(h, func():
			_net.client.act({"t": "say", "text": h})
			UI.close_sheet(box))
		card.add_theme_font_size_override("font_size", UI.font_size(22))
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(card)
	UI.foot(box, [UI.button("Close", func(): UI.close_sheet(box), 76), UI.lit(UI.button("Say it", func():
		if line.text.strip_edges() != "":
			_net.client.act({"t": "say", "text": line.text})
			UI.close_sheet(box), 76))])


func _dm_tools() -> void:
	var box := UI.sheet(self)
	box.add_child(UI.label("GM tools", 26, UI.ACCENT))
	var act := func(a: Dictionary):
		_net.client.act(a)
		UI.close_sheet(box)
	box.add_child(UI.button("Roll d20 (table sees it)", func(): act.call({"t": "dm_roll", "sides": 20, "public": true})))
	box.add_child(UI.button("Roll d20 (behind the screen)", func(): act.call({"t": "dm_roll", "sides": 20, "public": false})))
	if not bool(view.fight):
		box.add_child(UI.button("Start the fight", func(): act.call({"t": "start_fight"})))
	box.add_child(UI.button("Skip this turn", func(): act.call({"t": "skip"})))
	box.add_child(UI.button("Pull the last GM line", func(): act.call({"t": "pull_line"})))
	for id in view.actors:
		var a: Dictionary = view.actors[id]
		if a.kind == "mob" and bool(a.alive):
			var mid: String = id
			box.add_child(UI.button("Show %s health" % str(a.name), func(): act.call({"t": "reveal", "target": mid})))
		elif a.kind == "pc" and not bool(view.get("dm_marked", false)) and str(view.phase) in ["explore", "fight"]:
			var to := str(a.get("seat", ""))
			box.add_child(UI.button("A mark for %s's idea" % str(a.name), func(): act.call({"t": "mark", "to": to})))
	UI.foot(box, [UI.lit(UI.button("Close", func(): UI.close_sheet(box), 76))])


# ---------------------------------------------------------------- live text

const TONE_NAMES := {"family": "Family", "spooky": "Spooky", "grim": "Grim"}


## The lobby line about the AI DM's monthly $5: "" until the month is 80% used.
static func ai_budget_note(ai: Dictionary) -> String:
	if bool(ai.get("capped", false)):
		var r := str(ai.get("resets", ""))
		return "AI GM budget used up this month%s. Built-in lines tonight." % ((" (back " + r + ")") if r != "" else "")
	if bool(ai.get("warn", false)):
		return "AI GM: %d%% of this month's $5 used." % int(float(ai.get("percent", 80)))
	return ""


## Your turn is announced when the blow before it has landed, not on top of it. The buttons work at once either way.
func _blow_first() -> bool:
	var turn := "%s|%s" % [view.get("round", 0), view.get("active", "")]
	_turn_waits_now = my_turn() and turn != _turn_told and rv.blow_showing() and rv.striker != me()
	if my_turn() and not _turn_waits_now:
		_turn_told = turn
	return _turn_waits_now


func _refresh() -> void:
	if banner == null or view.is_empty():
		if banner != null:
			banner.text = "Joining the table..." if _net.status != "refused" else _net.refusal
		return
	var phase := str(view.phase)
	var active := str(view.active)
	var name_of := func(id: String) -> String:
		return str(view.actors[id].name) if view.actors.has(id) else "A skeleton"
	var text := ""
	var order_text := ""
	if _net.status == "reconnecting":
		text = "Lost the table\nreconnecting..."
	elif _net.status == "refused" and phase != "ended":            # the room closes behind a finished session: THE END says it
		text = _net.refusal
	elif phase == "lobby":
		text = "The Cellar Door"
	elif phase == "opening":
		text = "Before you go down"
	elif phase == "ended":
		text = "The end"
	elif _blow_first():
		text = "%s\nstrikes" % str(name_of.call(rv.striker))
	elif my_turn():
		text = "Roll to listen" if not bool(view.first_roll) else ("Your turn\n%d step%s left" % [int(view.moves), "" if int(view.moves) == 1 else "s"])
	elif role() == "player":
		text = "Watching\n%s" % str(name_of.call(active))
	else:
		text = "%s%s's turn" % ["Fight\n" if bool(view.fight) else "", str(name_of.call(active))]
		var names: PackedStringArray = []
		for id in view.order:
			if view.actors.has(id) and bool(view.actors[id].alive):
				names.append(("> " if id == active else "") + str(view.actors[id].name))
		order_text = "   ".join(names)                             # turn order, active marked with an arrow
		if order_label == null:
			text += "\n" + order_text                              # the TV has room for it in the banner
		else:
			text = "Fight" if bool(view.fight) else "Exploring"     # phone: whose turn is the arrow on the order line
	banner.text = text
	_fit_words(banner, 24 if role() != "tv" else 34)
	if _story_side():
		banner.visible = _net.status in ["reconnecting", "refused"] or phase == "ended"
	if order_label != null:
		order_label.text = order_text
		order_label.visible = order_text != ""
	if act_btn != null:
		var c := Rules.context_action(view)
		var yours := my_turn()
		var steps := int(view.get("moves", 0))
		var now := ["Tap a", "lit tile"] if yours and steps > 0 else (["Nothing", "in reach"] if yours else ["Watching", str(name_of.call(active))])
		if _turn_waits_now:
			now = [str(name_of.call(rv.striker)), "strikes"]
		elif c == "listen":
			now = ["Roll d20", "to listen"]
		elif c.begins_with("attack:"):
			now = ["Attack", str(name_of.call(c.trim_prefix("attack:")))]
		elif c.begins_with("spark:"):
			now = ["Spark", str(name_of.call(c.trim_prefix("spark:")))]
		elif c == "open":
			now = ["Shut", "the door"] if Rules.would_shut(view) else ["Open", ""]
		elif c == "leave":
			now = ["Leave", "by the stairs"]
		elif c == "use":
			now = ["Drink", "the draught"]
		elif c == "song":
			now = ["Sing", "+%d to the others" % Rules.song_bonus(view, view.actors[me()])]
		act_btn.disabled = c == ""
		if held_wide:                                                # it can be pressed at once, but the blow has the word first
			act_btn.theme_type_variation = "SealWait" if _turn_waits_now else "Seal"
		end_btn.disabled = not yours or not bool(view.first_roll)
		var left_to_go := "" if end_btn.disabled or _turn_waits_now else "%d step%s left" % [steps, "" if steps == 1 else "s"]
		if held_wide:
			UI.words(act_btn, now[0], now[1], 36, 25, 124.0, 92.0)
			UI.words(end_btn, "End turn", left_to_go, 30, 20, DO_W - 48.0, UI.MIN_TOUCH - 10.0)
			var notch := 9.0 if end_btn.theme_type_variation == "Tail" else -9.0
			end_btn.get_node("Words").offset_left += notch
			end_btn.get_node("Words").offset_right += notch
			act_btn.get_node("Words").offset_bottom = -15.0          # the middle of the wax, not of the ribbons under it
			glow.visible = c != "" and not _turn_waits_now and not UI.contrast()
		else:
			UI.words(act_btn, now[0], now[1], 28, 21, maxf(120.0, size.x - 2.0 * 20.0 - 2.0 * (96.0 + UI.GAP) - 50.0), 74.0)
			UI.words(end_btn, "End turn", left_to_go, 23, 17, maxf(90.0, (size.x - 40.0 - 2.0 * UI.GAP) / 3.0 - 30.0), UI.MIN_TOUCH - 12.0)
	rv.show_reach(Rules.view_reach(view) if my_turn() else {}, UI.key("good"))
	if over and is_instance_valid(sheet_box):
		var ep := sheet_box.find_child("Epilogue", true, false) as Label
		if ep != null:
			ep.text = _epilogue()
	var card: Dictionary = Rules.card_lines(view.get("log", []))
	var said := str(card.said)
	var mine := str(card.mine)
	if say_label != null:
		say_label.text = UI.together(said)
		letter.visible = said != ""
		aside.visible = mine != ""
		aside_label.text = "Whispered to you" if mine.begins_with("Whisper: ") else "A line you could say"
		whisper_label.text = UI.together(mine.trim_prefix("Whisper: ").trim_prefix("Prompt: "))
		offline_label.visible = bool(view.get("dm_off", false)) and said != ""
		if _story_side():
			_fit_story()
		talk.visible = phase != "lobby" and (said != "" or mine != "") and not (held_wide and phase == "opening")
	_refresh_tags()


## Name + health tags over the heroes and any skeleton the seat may know about.
func _refresh_tags() -> void:
	var want := {}
	var room_px: float = size.y - rv.inset.position.y - rv.inset.size.y
	if str(view.get("phase", "")) in ["explore", "fight", "lobby", "opening"] and (rv.mode == "fp" or size.x > size.y or room_px > 190.0):
		for id in view.actors:
			var a: Dictionary = view.actors[id]
			if not bool(a.alive) or (rv.mode == "fp" and id == rv.watch):
				continue
			want[id] = true
			if not _tags.has(id):
				var l := UI.label("", 22 if role() == "tv" else 17)
				l.mouse_filter = Control.MOUSE_FILTER_IGNORE
				l.autowrap_mode = TextServer.AUTOWRAP_OFF
				l.add_theme_color_override("font_outline_color", Color.BLACK)
				l.add_theme_constant_override("outline_size", 6)
				hud.add_child(l)
				hud.move_child(l, 0)
				_tags[id] = l
			var turn := "> " if id == str(view.active) else ""
			var hp := (" %d/%d" % [int(a.hp), int(a.hpm)]) if a.has("hp") else ""
			_tags[id].text = turn + str(a.name) + hp
			_tags[id].add_theme_color_override("font_color", UI.key("bad") if a.kind == "mob" else (UI.ACCENT if id == str(view.active) else UI.ink()))
	for id in _tags.keys():
		if not want.has(id):
			_tags[id].queue_free()
			_tags.erase(id)


func _new_lines() -> void:
	var first := _last_log < 0
	var newest := maxi(_last_log, 0)
	for e in view.get("log", []):
		var n := int(e.n)
		if n <= _last_log:
			continue
		newest = maxi(newest, n)
		if first:
			continue
		var die: Dictionary = e.get("roll", {})
		if not die.is_empty():
			_show_die(str(e.text), die)
		elif str(e.kind) == "whisper" and role() == "player":
			UI.buzz(40)
			get_node("/root/Subs").cue("[a whisper, just for you]")
	_last_log = newest


## Where the roll and the short notices start, from mid-screen: right of the ribbon.
func _strip_left() -> float:
	return _edge + RIBBON + 14.0 - size.x * 0.5


## The room for words on the roll's strip, held sideways: the strip less its margins, the die and the gap.
func _dice_w() -> float:
	return dice_box.offset_right - dice_box.offset_left - 28.0 - 70.0 - 14.0


func _show_die(what: String, die: Dictionary) -> void:
	if dice_label == null:
		return
	_die = die.duplicate()
	_die["what"] = what
	dice_title.text = what
	if _story_side():                                              # so the strip ends above your lantern
		_fit_words(dice_title, 19, _dice_w(), 50.0)
	dice_label.text = ""
	dice_box.visible = true
	_dice_left = 3.4
	_die_spin = 0.38                                               # the face tumbles, then lands on what the host rolled
	var audio: Node = get_node("/root/Audio")
	var ok: bool = bool(die.get("ok", true))
	audio.sfx("hit" if die.has("target") and ok else "click")     # the dice strip is the caption for this sound
	if die.has("target") and ok and str(die.target) == me():
		UI.buzz(90)
		audio.sfx("bad")


## The die has landed: show the face and say what it meant, in words and with a shape cue.
func _land_die() -> void:
	var die := _die
	var mod := int(die.get("mod", 0))
	var line := ""
	if mod != 0:
		line = "%d + %d = %d" % [int(die.raw), mod, int(die.total)]
	if int(die.get("vs", 0)) > 0:
		line += ("  vs %d" if line != "" else "vs %d") % int(die.vs)
	var ok: bool = bool(die.get("ok", true))
	var mark := "(+) " if ok else "(x) "                           # shape cue next to the colour
	var tail := mark + str(die.get("label", ""))
	if int(die.get("dmg", 0)) > 0:
		tail += "  %d damage" % int(die.dmg)
	die_face.text = str(int(die.raw))
	dice_label.text = (line + "   " + tail) if line != "" else tail
	if _story_side():
		_fit_words(dice_label, 21, _dice_w(), 100.0)
	var col := UI.key("good") if ok else UI.key("bad")
	dice_label.add_theme_color_override("font_color", col)
	die_face.add_theme_color_override("font_color", col if die.has("label") else UI.ACCENT)


func _say_toast(err: String) -> void:
	if toast != null and err != "":
		toast.text = err.left(1).to_upper() + err.substr(1)
		_toast_left = 2.2


func _process(dt: float) -> void:
	if _turn_waits_now and not rv.blow_showing():
		turn_waits += 1
		_refresh()
	if _die_spin > 0.0 and die_face != null:
		_die_spin -= dt
		if _die_spin <= 0.0:
			_land_die()
		else:
			die_face.text = str(1 + (Time.get_ticks_msec() / 45) % maxi(int(_die.get("sides", 20)), 2))
	if _dice_left > 0.0:
		_dice_left -= dt
		if _dice_left <= 0.0 and dice_box != null:
			dice_box.visible = false
	# The room is drawn above the control deck: tell it how much of the screen the deck takes.
	var deck_h := 0.0
	if is_instance_valid(deck) and bool(deck.get_meta("solid", false)):
		deck_h = deck.size.y
		if is_instance_valid(dice_box) and size.x <= size.y:
			dice_box.offset_bottom = -(deck_h + 12.0)
	rv.deck = deck_h / maxf(size.y, 1.0)
	# On a phone the map fits between whatever is at the top (banner, the DM's words) and the deck.
	if is_instance_valid(deck) and (size.x <= size.y or held_wide) and not view.is_empty():
		var top_cover := _top + UI.MIN_TOUCH + (16.0 if not held_wide else 4.0)
		if say_label != null:
			if talk.visible:
				top_cover = talk.position.y + talk.size.y + 14.0
		if not held_wide:
			rv.inset = Rect2(0, top_cover, 0, deck.size.y + 14.0)
		elif _story_side() and corners.size() == 2:                # the map runs from the left thumb to the story, the whole height
			var a := 0 if corners[0].anchor_left == 0.0 else 1       # the one on the left
			rv.inset = Rect2(maxf(corners[a].size.x if corners[a].visible else 0.0, RIBBON) + _edge + 10.0, 12.0, size.x * 0.5 - STORY_IN + 10.0, 12.0)
		elif corners.size() == 2:                                  # the map sits between the thumbs
			var a := 0 if corners[0].anchor_left == 0.0 else 1       # the one on the left
			rv.inset = Rect2(corners[a].size.x + _edge + 10.0, top_cover, corners[1 - a].size.x + _edge + 10.0, 12.0)
		else:
			rv.inset = Rect2(0, top_cover, 0, 12.0)
	var fp: bool = rv.mode == "fp"
	var vmat := vignette.material as ShaderMaterial
	vmat.set_shader_parameter("strength", 0.62 if fp else 0.0)
	vmat.set_shader_parameter("hurt", rv.hurt if fp else 0.0)
	if _toast_left > 0.0:
		_toast_left -= dt
		if toast != null and _story_side():
			toast.offset_top = _top if not dice_box.visible else dice_box.position.y + dice_box.size.y + 4.0
			toast.offset_bottom = toast.offset_top + UI.MIN_TOUCH
		if _toast_left <= 0.0 and toast != null:
			toast.text = ""
	var watching: bool = fp and rv.watch != me()
	var occupied: Array[Rect2] = []
	for id in _tags:
		var l: Label = _tags[id]
		var p: Vector2 = rv.screen_of_actor(id)
		l.visible = p.x > -900
		l.position = p - Vector2(l.size.x * 0.5, l.size.y)
		if not fp and _story_side():                                # over the map: out from under the ribbon
			l.position.x = maxf(l.position.x, rv.inset.position.x)
		if watching and l.visible and view.actors[id].kind == "mob":
			var bounds := l.get_rect().grow(l.get_theme_constant("outline_size"))
			var shift := _spectator_shift(bounds, occupied)
			l.position.y += shift
			bounds.position.y += shift
			occupied.append(bounds)


## Only the text moves. Try the next row below, or above near the bottom of the screen.
func _spectator_shift(bounds: Rect2, occupied: Array[Rect2]) -> float:
	for i in range(1 + 2 * occupied.size()):
		var dy := ceilf(i * 0.5) * (bounds.size.y + 2.0) * (1.0 if i % 2 else -1.0)
		var row := Rect2(bounds.position + Vector2(0, dy), bounds.size)
		if dy != 0.0 and (row.position.y < 0.0 or row.end.y > size.y):
			continue
		var clear := true
		for other in occupied:
			if row.intersects(other):
				clear = false
				break
		if clear:
			return dy
	return 0.0


# ---------------------------------------------------------------- the end

func _show_ending() -> void:
	over = true
	var e: Array = ENDINGS.get(str(view.ending), ["The end", "info"])
	var audio: Node = get_node("/root/Audio")
	audio.sfx("gameover" if str(view.ending) == "fallen" else "level")   # the ending card is its caption
	if is_instance_valid(sheet_box):
		UI.close_sheet(sheet_box)
	sheet_box = UI.sheet(self)
	sheet_box.add_child(UI.label(str(e[0]), 34, UI.key(str(e[1]))))
	var epilogue := UI.label(_epilogue(), 22)
	epilogue.name = "Epilogue"
	sheet_box.add_child(epilogue)
	var night: Variant = view.get("grow", {})
	if night is Dictionary and not night.is_empty():
		sheet_box.add_child(HeroGrowth.night_card(night, held_wide))
	if _net.mode in ["solo", "host"]:
		sheet_box.add_child(UI.lit(UI.button("Play again", play_again, 88)))
	sheet_box.add_child(UI.button("Title", quit_to_title))


## The DM's closing line. A live DM's line can arrive a moment after the ending itself, so the
## card shows the newest line and is refreshed when a later one lands (_refresh).
func _epilogue() -> String:
	var last := ""
	for l in view.get("log", []):
		if str(l.kind) == "say":
			last = str(l.text)
	return last


func play_again() -> void:
	if _net.mode == "solo":
		_net.start_solo(str(view.get("persona", "torch")), _net.client.player_name)
	else:
		_net.start_host(_net.my_role, _net.client.player_name)
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- pause (template behaviour)

func pause() -> void:
	if paused or over:
		return
	paused = true
	checkpoint()
	get_node("/root/Subs").clear()
	sheet_box = UI.sheet(self)
	sheet_box.add_child(UI.label("Paused", 30, UI.ACCENT))
	if _net.mode != "solo":
		sheet_box.add_child(UI.label("The table keeps going while this is open.", 18, UI.DIM))
	sheet_box.add_child(UI.lit(UI.button("Resume", resume, 88)))
	sheet_box.add_child(UI.button("Settings", func(): SettingsSheet.open(self)))
	sheet_box.add_child(UI.button("Report a bug", func(): BugReport.open(self)))
	sheet_box.add_child(UI.button("Quit to title", quit_to_title))


func resume() -> void:
	UI.close_sheet(sheet_box)
	sheet_box = null
	paused = false


func quit_to_title() -> void:
	if not over:
		checkpoint()
	_net.stop()
	get_tree().change_scene_to_file("res://scenes/title.tscn")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			pause.call_deferred()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back.call_deferred()


func _go_back() -> void:
	var sheets := get_tree().get_nodes_in_group("sheet")
	if over:
		return
	if sheets.size() > 1 or (sheets.size() == 1 and not paused):
		sheets[-1].queue_free()
	elif paused:
		resume()
	else:
		pause()
