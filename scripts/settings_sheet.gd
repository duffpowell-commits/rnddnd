extends RefCounted
## The SETTINGS sheet (title and pause menu): SettingsSheet.open(parent).
## Changing text size or high contrast rebuilds the sheet so the new look shows at once.

const UI = preload("res://scripts/ui.gd")
const Quality = preload("res://scripts/quality.gd")
const StudioSplash = preload("res://branding/studio_splash.gd")


static func open(parent: Node) -> VBoxContainer:
	var s: Node = parent.get_node("/root/Settings")
	var box := UI.sheet(parent, 500)
	box.add_child(UI.label("Settings", 28, UI.ACCENT))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 600 if not UI.is_wide(parent) else 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", UI.GAP)
	scroll.add_child(col)

	_slider(col, s, "Master volume", "master", 0.0, 1.0)
	_slider(col, s, "Music", "music", 0.0, 1.0)
	_toggle(col, s, "Game music", "game_music")
	_slider(col, s, "Sound effects", "sfx", 0.0, 1.0)
	_slider(col, s, "Brightness", "gamma", 0.6, 1.6)
	_toggle(col, s, "Vibration", "vibration")
	var text_b := UI.button("Text size: " + s.text_name().to_lower())
	text_b.name = "text_size"
	text_b.pressed.connect(func():
		s.set_value("text_size", (int(s.get_value("text_size")) + 1) % s.TEXT_SCALES.size())
		_reopen(box, parent, "text_size"))
	col.add_child(text_b)
	_toggle(col, s, "Subtitles", "subtitles")
	_toggle(col, s, "High contrast", "high_contrast", func(): _reopen(box, parent, "high_contrast"))
	_toggle(col, s, "Colorblind colors", "colorblind")
	_toggle(col, s, "Left-handed controls", "left_handed")
	_toggle(col, s, "Invert look", "invert_y")
	_slider(col, s, "Look sensitivity", "sensitivity", 0.3, 2.0)
	var q_b := UI.button("Graphics: " + Quality.NAMES[maxi(int(s.get_value("tier")), 0)].to_lower())
	q_b.name = "tier"
	q_b.pressed.connect(func():
		s.set_value("tier_by_hand", true)
		Quality.apply(parent.get_tree(), (maxi(int(s.get_value("tier")), 0) + 1) % 3)
		q_b.text = "Graphics: " + Quality.NAMES[int(s.get_value("tier"))].to_lower())
	col.add_child(q_b)
	_toggle(col, s, "Controls legend", "show_legend")
	_toggle(col, s, "Battery saver", "battery_saver")
	_toggle(col, s, "Share anonymous stats", "share_stats")
	col.add_child(UI.button("Controls", func(): open_controls(parent)))
	col.add_child(UI.button("Credits", func(): _open_credits(parent)))
	UI.foot(box, [UI.lit(UI.button("Done", func(): UI.close_sheet(box), 76))])
	if UI.is_wide(parent):
		UI.two_up(col)
	return box


static func _open_credits(parent: Node) -> void:
	var box := UI.sheet(parent, 500)
	box.add_child(UI.label("Credits", 28, UI.ACCENT))
	box.add_child(UI.label("Published by " + StudioSplash.PUBLISHER))
	UI.foot(box, [UI.lit(UI.button("Done", func(): UI.close_sheet(box), 76))])


## Rebuilt in the new look, with the button you pressed still under your finger (Vig, Dec 23 2026: it jumped back to the top).
static func _reopen(box: VBoxContainer, parent: Node, key: String) -> void:
	var was: float = box.find_child(key, true, false).get_global_rect().get_center().y
	UI.close_sheet(box)
	var fresh := open(parent)
	var list := fresh.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	list.modulate.a = 0.0                                            # until it stands where it did
	for i in 3:                                                      # the sheet pairs its buttons up and the words settle
		await parent.get_tree().process_frame
		if not is_instance_valid(list):
			return
	var b := fresh.find_child(key, true, false) as Control
	list.scroll_vertical += int(b.get_global_rect().get_center().y - was)
	list.modulate.a = 1.0


static func _toggle(col: Control, s: Node, title: String, key: String, after: Callable = Callable()) -> void:
	var b := UI.button(title + ": " + ("on" if s.get_value(key) else "off"))
	b.name = key
	b.pressed.connect(func():
		s.set_value(key, not s.get_value(key))
		b.text = title + ": " + ("on" if s.get_value(key) else "off")
		if after.is_valid():
			after.call())
	col.add_child(b)


static func _slider(col: Control, s: Node, title: String, key: String, lo: float, hi: float) -> void:
	col.add_child(UI.label(title, 20))
	var sl := HSlider.new()
	sl.name = key
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 0.05
	sl.value = float(s.get_value(key))
	sl.custom_minimum_size = Vector2(0, UI.MIN_TOUCH - 16)
	sl.focus_mode = Control.FOCUS_NONE
	sl.value_changed.connect(func(v: float): s.set_value(key, v))
	col.add_child(sl)


## CONTROLS: every action with its key / pad input. Tap one, then press the new key or button.
static func open_controls(parent: Node) -> VBoxContainer:
	var c: Node = parent.get_node("/root/Controls")
	var box := UI.sheet(parent, 500)
	box.add_child(UI.label("Controls", 28, UI.ACCENT))
	var hint := UI.label("Tap an action, then press a key or pad button", 18, UI.DIM)
	box.add_child(hint)
	for a in c.ACTIONS:
		var b := UI.button(c.ACTIONS[a] + ": " + c.describe(a), Callable(), 64)
		b.name = a
		b.pressed.connect(func():
			hint.text = "Press a key or button for " + c.ACTIONS[a]
			var cap := _Capture.new()
			cap.done = func(e: InputEvent):
				c.rebind(a, e)
				b.text = c.ACTIONS[a] + ": " + c.describe(a)
				hint.text = "Saved"
			box.add_child(cap))
		box.add_child(b)
	box.add_child(UI.button("Reset to defaults", func():
		c.reset()
		UI.close_sheet(box)
		open_controls(parent)))
	UI.foot(box, [UI.lit(UI.button("Done", func(): UI.close_sheet(box), 76))])
	return box


## Grabs the next key / pad button / stick push, then removes itself.
class _Capture extends Node:
	var done: Callable

	func _input(e: InputEvent) -> void:
		var ok: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) \
			or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.6)
		if not ok:
			return
		if e is InputEventJoypadMotion:
			e.axis_value = signf(e.axis_value)
		get_viewport().set_input_as_handled()
		done.call(e)
		queue_free()
