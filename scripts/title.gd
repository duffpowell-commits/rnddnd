extends Control
## Title: CONTINUE (when a table is saved), PLAY SOLO, PLAY WITH FRIENDS, SETTINGS, REPORT A BUG,
## version number. Tap the version number 5 times for the dev menu (dev builds only).
## PLAY WITH FRIENDS has no codes to type: a phone with the app finds the table on the local
## network (or opens one if it is the strongest phone looking); a browser that was opened from the
## host's QR code already knows where the table is.

const UI = preload("res://scripts/ui.gd")
const Config = preload("res://scripts/config.gd")
const SettingsSheet = preload("res://scripts/settings_sheet.gd")
const BugReport = preload("res://scripts/bug_report.gd")
const Narrator = preload("res://scripts/rnd_narrator.gd")
const RoomView = preload("res://scripts/rnd_room_view.gd")
const LOGO := "res://assets/ui/rnddnd_ui_title_v1.webp"        # made by tools/town/src/logo.py

var _ver_taps := 0
var _box: VBoxContainer
var _role := "player"
var _name := ""
var _code := ""                          # a remote table code typed in PLAY WITH FRIENDS (slice 2)
var _auto_done := false


func _ready() -> void:
	get_viewport().size_changed.connect(_build)
	get_node("/root/Settings").changed.connect(_on_setting)
	get_node("/root/Audio").music("music_loop")
	get_node("/root/Net").seek_done.connect(_on_seek)
	_build()
	if not _auto_done and not web_table().is_empty():              # arrived by scanning the host's code
		_auto_done = true
		friends.call_deferred()


func _on_setting(key: String) -> void:
	if key in ["text_size", "high_contrast", "low_graphics", "left_handed"]:
		_build()


func _build() -> void:
	for c in get_children():
		if not c.is_in_group("sheet") and c.name != "Backdrop":
			c.name = "Old%d" % c.get_index()                        # it goes at the end of the frame: the new one gets the plain name
			c.queue_free()
	theme = UI.theme()
	# Behind the menu: the cellar itself, torches burning, seen from where the heroes will stand.
	# Not on LOW graphics (slow phones, software rendering): there the menu stays light and quick.
	var low: bool = get_node("/root/Settings").get_value("low_graphics")
	if low and has_node("Backdrop"):
		get_node("Backdrop").queue_free()
		get_node("Backdrop").name = "BackdropGone"
	if not low and not has_node("Backdrop"):
		var room: Node3D = RoomView.new()
		room.name = "Backdrop"
		room.mode = "show"
		add_child(room)
		move_child(room, 0)
	var bg := ColorRect.new()                                      # a scrim so the menu reads over the room
	bg.color = Color(UI.BG, 1.0 if UI.contrast() or low else 0.28)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	move_child(bg, 1)
	# Upright: the name up top, the menu along the bottom, the torch-lit room between them.
	# Sideways: the menu in a column under one thumb, the name over the room beside it.
	var wide := UI.is_wide(self)
	var left: bool = get_node("/root/Settings").get_value("left_handed")
	var in_from := UI.edge(self)
	var head := VBoxContainer.new()
	head.set_anchors_preset(Control.PRESET_CENTER_TOP)
	head.custom_minimum_size = Vector2(460, 0)
	head.grow_horizontal = Control.GROW_DIRECTION_BOTH
	head.offset_top = 120
	head.add_theme_constant_override("separation", 6)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	col.custom_minimum_size = Vector2(380, 0)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.offset_bottom = -110
	col.add_theme_constant_override("separation", UI.GAP)
	add_child(col)
	if wide:
		var side := 0.0 if left else 1.0
		col.set_anchors_preset(Control.PRESET_CENTER_LEFT if left else Control.PRESET_CENTER_RIGHT)
		col.custom_minimum_size.x = 420
		col.grow_horizontal = Control.GROW_DIRECTION_END if left else Control.GROW_DIRECTION_BEGIN
		col.grow_vertical = Control.GROW_DIRECTION_BOTH
		col.offset_left = in_from + 12.0 if left else -in_from - 12.0
		col.offset_right = col.offset_left
		col.offset_top = 0.0
		col.offset_bottom = 0.0
		col.add_theme_constant_override("separation", 12)
		head.set_anchors_preset(Control.PRESET_FULL_RECT)
		head.alignment = BoxContainer.ALIGNMENT_CENTER
		head.custom_minimum_size.x = 0
		head.offset_left = in_from + (0.0 if side == 1.0 else 444.0)
		head.offset_right = -in_from - (444.0 if side == 1.0 else 0.0)
		head.offset_top = 0.0
		head.offset_bottom = -40.0
	var room_w := 460.0 if not wide else get_viewport_rect().size.x - 2.0 * in_from - 444.0
	head.add_child(_game_name(room_w))
	var tag := UI.label("The Cellar Door", 19)
	tag.add_theme_font_override("font", UI.head())
	tag.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.03))
	tag.add_theme_constant_override("outline_size", 10)
	head.add_child(tag)
	var save: Node = get_node("/root/Save")
	if save.exists():
		var d: Dictionary = save.read()
		col.add_child(UI.lit(UI.button("Continue  (round %d)" % int(d.get("round", 1)), func(): _play(true), 88)))
	var alone := UI.button("Play solo", solo, 88 if not save.exists() else UI.MIN_TOUCH)
	col.add_child(alone if save.exists() else UI.lit(alone))
	col.add_child(UI.button("Play with friends", friends))
	col.add_child(UI.button("Settings", func(): SettingsSheet.open(self)))
	col.add_child(UI.button("Report a bug", func(): BugReport.open(self)))
	var ver := UI.label(Config.version_label(), 18, UI.DIM)
	ver.name = "Version"
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.anchor_right = 1.0
	ver.offset_top = -64
	ver.offset_bottom = -16
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	ver.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_ver_taps += 1
			if _ver_taps >= 5:
				_ver_taps = 0
				get_node("/root/DebugMenu").open())
	if wide:                                                       # under the name, clear of the menu
		ver.offset_left = head.offset_left
		ver.offset_right = head.offset_right
	add_child(ver)
	for sh in get_tree().get_nodes_in_group("sheet"):
		if sh.get_parent() == self:
			move_child(sh, -1)


## The game's name: the logo, or plain letters for HIGH CONTRAST (and if the picture is ever missing).
func _game_name(room_w: float) -> Control:
	var tex: Texture2D = load(LOGO) if not UI.contrast() and ResourceLoader.exists(LOGO) else null
	if tex == null:
		var l := UI.label(Config.game_title().to_upper(), 58, UI.ACCENT)
		l.name = "GameName"
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.03))
		l.add_theme_constant_override("outline_size", 10)
		return l
	var logo := TextureRect.new()
	logo.name = "GameName"
	logo.texture = tex
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size.y = minf(room_w * tex.get_height() / tex.get_width(), 330.0)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return logo


func _play(resume: bool) -> void:
	var net: Node = get_node("/root/Net")
	net.stop()
	if not resume:
		get_node("/root/Save").clear()
	elif not net.resume(get_node("/root/Save").read()):
		get_node("/root/Save").clear()                             # a save this build cannot read: start clean
		_build()
		return
	get_node("/root/Loader").go("res://scenes/game.tscn")


func _close() -> void:
	UI.close_sheet(_box)
	_box = null


## PLAY SOLO: pick the robot dungeon master you want, then straight in.
func solo() -> void:
	_close()
	_box = UI.sheet(self)
	_box.add_child(UI.label("Pick your game master", 26, UI.ACCENT))
	_box.add_child(UI.label("A robot, and proud of it. Same dice whoever you pick.", 17, UI.DIM))
	for p in ["torch", "enabler", "host"]:
		var persona: String = p
		var b := UI.button("", func():
			get_node("/root/Save").clear()
			get_node("/root/Net").start_solo(persona)
			get_node("/root/Loader").go("res://scenes/game.tscn"), 96)
		var wide := UI.is_wide(self)
		UI.words(b, str(Narrator.PERSONAS[p].name), str(Narrator.PERSONAS[p].blurb), 27, 19, 350.0 if wide else 390.0, 80.0)
		_box.add_child(b)
	_box.add_child(UI.button("Back", _close))


## The table this browser tab was opened from: {host, ws, session} (the host phone's own link on
## the Wi-Fi), {remote, base} (the server's link for friends far away, slice 2), or {} in the app.
static func web_table() -> Dictionary:
	if not OS.has_feature("web"):
		return {}
	var host := str(JavaScriptBridge.eval("window.location.hostname", true))
	var query := str(JavaScriptBridge.eval("window.location.search", true)).trim_prefix("?")
	return parse_table_link(host, str(JavaScriptBridge.eval("window.location.origin", true)), query)


static func parse_table_link(host: String, origin: String, query: String) -> Dictionary:
	var q := {}
	for pair in query.split("&", false):
		q[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	if q.has("t") and str(q["t"]).length() == 6 and origin.begins_with("http"):
		return {"remote": str(q["t"]).to_lower(), "base": origin}
	if host == "" or not q.has("s") or not q.has("w"):
		return {}
	return {"host": host, "ws": int(q["w"]), "session": str(q["s"])}


## PLAY WITH FRIENDS: who are you at this table?
func friends() -> void:
	_close()
	_box = UI.sheet(self)
	_box.add_child(UI.label("Play with friends", 26, UI.ACCENT))
	if OS.has_feature("web") and web_table().is_empty():
		_box.add_child(UI.label("Open this page by scanning the code on the host's phone or on the TV. A browser can join a table but cannot open one.", 19))
		_box.add_child(UI.button("Back", _close))
		return
	var line := LineEdit.new()
	line.name = "Name"
	line.placeholder_text = "Your name (optional)"
	line.max_length = 14
	line.text = _name
	line.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	_box.add_child(line)
	# Slice 2: a friend far away gives you the 6-letter code from their lobby.
	var code_line := LineEdit.new()
	code_line.name = "TableCodeInput"
	code_line.placeholder_text = "A far friend's table code"
	code_line.max_length = 6
	code_line.text = _code
	code_line.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	if not OS.has_feature("web") and get_node("/root/Net").server_base() != "":
		_box.add_child(code_line)
	for r in [["I'm a player", "player"], ["I'm the game master", "dm"], ["This is the table screen (TV)", "tv"]]:
		var role: String = r[1]
		_box.add_child(UI.button(r[0], func():
			_name = line.text.strip_edges()
			_code = code_line.text.strip_edges().to_lower()
			_find(role), 88 if role == "player" else UI.MIN_TOUCH))
	_box.add_child(UI.button("Back", _close))


func _find(role: String) -> void:
	_role = role
	var net: Node = get_node("/root/Net")
	var web := web_table()
	_close()
	if web.has("remote"):
		net.join_remote(str(web.remote), role, _name, str(web.base))
		get_node("/root/Loader").go("res://scenes/game.tscn")
		return
	if _code.length() == 6:
		net.join_remote(_code, role, _name)
		get_node("/root/Loader").go("res://scenes/game.tscn")
		return
	if not web.is_empty():
		net.join(str(web.host), int(web.ws), role, _name, str(web.session))
		get_node("/root/Loader").go("res://scenes/game.tscn")
		return
	_box = UI.sheet(self)
	_box.add_child(UI.label("Looking for a table...", 26, UI.ACCENT))
	_box.add_child(UI.label("Everyone on the same Wi-Fi or hotspot. If nobody has opened a table, the strongest phone opens it.", 18, UI.DIM))
	_box.add_child(UI.button("Cancel", func():
		net.stop()
		_close()))
	net.seek(role == "tv")


func _on_seek(result: Dictionary) -> void:
	if _box == null:
		return
	var net: Node = get_node("/root/Net")
	if result.has("join"):
		var t: Dictionary = result.join
		net.join(str(t.ip), int(t.ws), _role, _name, str(t.session))
	elif result.has("host"):
		get_node("/root/Save").clear()
		net.start_host(_role, _name)
	else:
		_close()
		_box = UI.sheet(self)
		_box.add_child(UI.label("No table found", 26, UI.ACCENT))
		_box.add_child(UI.label("The table screen cannot open a table. Start one on a phone first, then try again.", 19))
		_box.add_child(UI.lit(UI.button("OK", _close, 88)))
		return
	_close()
	get_node("/root/Loader").go("res://scenes/game.tscn")


func _notification(what: int) -> void:
	# Android back on the title closes the top sheet; it never quits by accident.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var sheets := get_tree().get_nodes_in_group("sheet")
		if sheets.size() > 0:
			sheets[-1].queue_free()


func bug_state() -> String:
	return "title, save=%s" % get_node("/root/Save").exists()
