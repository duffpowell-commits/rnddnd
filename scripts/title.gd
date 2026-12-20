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

var _ver_taps := 0
var _box: VBoxContainer
var _role := "player"
var _name := ""
var _auto_done := false


func _ready() -> void:
	get_node("/root/Settings").changed.connect(_on_setting)
	get_node("/root/Audio").music("music_loop")
	get_node("/root/Net").seek_done.connect(_on_seek)
	_build()
	if not _auto_done and not web_table().is_empty():              # arrived by scanning the host's code
		_auto_done = true
		friends.call_deferred()


func _on_setting(key: String) -> void:
	if key in ["text_size", "high_contrast"]:
		_build()


func _build() -> void:
	for c in get_children():
		if not c.is_in_group("sheet"):
			c.queue_free()
	theme = UI.theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	move_child(bg, 0)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.custom_minimum_size = Vector2(380, 0)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", UI.GAP)
	add_child(col)
	col.add_child(UI.label(Config.game_title(), 44, UI.ACCENT))
	col.add_child(Control.new())
	var save: Node = get_node("/root/Save")
	if save.exists():
		var d: Dictionary = save.read()
		col.add_child(UI.button("CONTINUE  (ROUND %d)" % int(d.get("round", 1)), func(): _play(true), 88))
	col.add_child(UI.button("PLAY SOLO", solo, 88 if not save.exists() else UI.MIN_TOUCH))
	col.add_child(UI.button("PLAY WITH FRIENDS", friends, 88 if not save.exists() else UI.MIN_TOUCH))
	col.add_child(UI.button("SETTINGS", func(): SettingsSheet.open(self)))
	col.add_child(UI.button("REPORT A BUG", func(): BugReport.open(self)))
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
	add_child(ver)
	for sh in get_tree().get_nodes_in_group("sheet"):
		if sh.get_parent() == self:
			move_child(sh, -1)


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
	_box.add_child(UI.label("PICK YOUR DUNGEON MASTER", 26, UI.ACCENT))
	_box.add_child(UI.label("A robot, and proud of it. Same dice whoever you pick.", 17, UI.DIM))
	for p in ["torch", "enabler", "host"]:
		var persona: String = p
		var b := UI.button("%s\n%s" % [str(Narrator.PERSONAS[p].name).to_upper(), Narrator.PERSONAS[p].blurb], func():
			get_node("/root/Save").clear()
			get_node("/root/Net").start_solo(persona)
			get_node("/root/Loader").go("res://scenes/game.tscn"), 96)
		b.add_theme_font_size_override("font_size", UI.font_size(19))
		_box.add_child(b)
	_box.add_child(UI.button("BACK", _close))


## The table this browser tab was opened from: {host, ws, session}, or {} in the app.
static func web_table() -> Dictionary:
	if not OS.has_feature("web"):
		return {}
	var host := str(JavaScriptBridge.eval("window.location.hostname", true))
	var query := str(JavaScriptBridge.eval("window.location.search", true)).trim_prefix("?")
	var q := {}
	for pair in query.split("&", false):
		q[pair.get_slice("=", 0)] = pair.get_slice("=", 1).uri_decode()
	if host == "" or not q.has("s") or not q.has("w"):
		return {}
	return {"host": host, "ws": int(q["w"]), "session": str(q["s"])}


## PLAY WITH FRIENDS: who are you at this table?
func friends() -> void:
	_close()
	_box = UI.sheet(self)
	_box.add_child(UI.label("PLAY WITH FRIENDS", 26, UI.ACCENT))
	if OS.has_feature("web") and web_table().is_empty():
		_box.add_child(UI.label("Open this page by scanning the code on the host's phone or on the TV. A browser can join a table but cannot open one.", 19))
		_box.add_child(UI.button("BACK", _close))
		return
	var line := LineEdit.new()
	line.name = "Name"
	line.placeholder_text = "Your name (optional)"
	line.max_length = 14
	line.text = _name
	line.custom_minimum_size = Vector2(0, UI.MIN_TOUCH)
	_box.add_child(line)
	for r in [["I'M A PLAYER", "player"], ["I'M THE DUNGEON MASTER", "dm"], ["THIS IS THE TABLE SCREEN (TV)", "tv"]]:
		var role: String = r[1]
		_box.add_child(UI.button(r[0], func():
			_name = line.text.strip_edges()
			_find(role), 88 if role == "player" else UI.MIN_TOUCH))
	_box.add_child(UI.button("BACK", _close))


func _find(role: String) -> void:
	_role = role
	var net: Node = get_node("/root/Net")
	var web := web_table()
	_close()
	if not web.is_empty():
		net.join(str(web.host), int(web.ws), role, _name, str(web.session))
		get_node("/root/Loader").go("res://scenes/game.tscn")
		return
	_box = UI.sheet(self)
	_box.add_child(UI.label("LOOKING FOR A TABLE...", 26, UI.ACCENT))
	_box.add_child(UI.label("Everyone on the same Wi-Fi or hotspot. If nobody has opened a table, the strongest phone opens it.", 18, UI.DIM))
	_box.add_child(UI.button("CANCEL", func():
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
		_box.add_child(UI.label("NO TABLE FOUND", 26, UI.ACCENT))
		_box.add_child(UI.label("The table screen cannot open a table. Start one on a phone first, then try again.", 19))
		_box.add_child(UI.button("OK", _close, 88))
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
