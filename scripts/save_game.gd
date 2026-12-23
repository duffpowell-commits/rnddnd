extends Node
## Autoload "Save": the run in progress, one JSON file. Games call Save.write(state) at every
## checkpoint and the game scene calls it again on pause and when the phone sends the app to
## the background (a call, a notification, the home button). Title shows CONTINUE when
## Save.exists(). GAME OVER calls Save.clear().
##
## Writes go to a temp file first, then replace the real one, so a kill mid-write can't leave
## a half-written save.
##
## In a browser, user:// is only memory. Godot copies it to the browser's storage a little later: after
## the next frame, and then one browser turn for every file in it. A phone that struggles with frames
## needs seconds for that, and a browser killed meanwhile loses the last moves (Vig's play test of build
## 67, Dec 23 2026: a killed skeleton was back). So every save also goes straight into a small store of
## its own, in the same call (`_box`, BOX_JS), and settle() takes the newer of the two at start-up.

const VERSION := 1
const PROFILE_VERSION := 1
var profile_path := "user://profile.json"
var path := "user://run.json"
var _box: Variant = null                  # the browser's own store: how() / text(name) / put(name, text); null in the app

## One IndexedDB store with a record per save. put() sends the text and the commit to the browser at
## once and waits for nothing, so it holds even if this page never gets another turn.
const BOX_JS := """
window.rndSaveBox = (function () {
	let db = null, how = 'opening';
	const got = {};
	const off = function () { how = 'off'; };
	try {
		const ask = indexedDB.open('saves:' + location.pathname, 1);
		ask.onupgradeneeded = function () { ask.result.createObjectStore('s'); };
		ask.onerror = off;
		ask.onblocked = off;
		ask.onsuccess = function () {
			db = ask.result;
			db.onversionchange = function () { db.close(); db = null; };
			const cur = db.transaction('s', 'readonly').objectStore('s').openCursor();
			cur.onerror = off;
			cur.onsuccess = function () {
				const c = cur.result;
				if (c) { got[c.key] = String(c.value); c.continue(); } else { how = 'ready'; }
			};
		};
	} catch (e) { off(); }
	return {
		how: function () { return how; },
		text: function (name) { return got[name] || ''; },
		put: function (name, text) {
			if (!db) return false;
			try {
				const t = db.transaction('s', 'readwrite', { durability: 'strict' });
				t.objectStore('s').put(text, name);
				if (t.commit) t.commit();
				return true;
			} catch (e) { return false; }
		},
	};
})();
"""


func _ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(BOX_JS, true)
		_box = JavaScriptBridge.get_interface("rndSaveBox")


## Boot waits for this before the title looks for a save. In the app there is nothing to wait for.
func settle() -> void:
	if _box == null:
		return
	var t0 := Time.get_ticks_msec()
	while str(_box.how()) == "opening" and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	for target in [path, profile_path]:
		_take_newer(target, str(_box.text(target.get_file())))


## The browser's store has `text` for this save: if that is newer than the file, the file catches up.
## A cleared save leaves a note with its time there, so an older file can't bring a finished run back.
func _take_newer(target: String, text: String) -> void:
	var j := JSON.new()
	if text == "" or j.parse(text) != OK or not j.data is Dictionary:
		return
	if float(j.data.get("_saved_at", 0.0)) <= float(_read(target).get("_saved_at", 0.0)):
		return
	if bool(j.data.get("_cleared", false)):
		_remove(target)
	else:
		_put_file(target, text)


func exists() -> bool:
	return FileAccess.file_exists(path)


func write(state: Dictionary) -> bool:
	return _write(path, state, VERSION)


## Persistent unlocks and progress survive clear() at game over.
func write_profile(state: Dictionary) -> bool:
	return _write(profile_path, state, PROFILE_VERSION)


func _write(target: String, state: Dictionary, version: int) -> bool:
	var data := state.duplicate(true)
	data["_version"] = version
	data["_saved_at"] = Time.get_unix_time_from_system()
	var text := JSON.stringify(data)
	if _box != null:
		_box.put(target.get_file(), text)
	return _put_file(target, text)


func _put_file(target: String, text: String) -> bool:
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("save failed: %s" % FileAccess.get_open_error())
		return false
	if not f.store_string(text):
		f.close()
		return false
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	# Replace in one rename so a failed write leaves the old file available.
	var abs_path := ProjectSettings.globalize_path(target)
	return DirAccess.rename_absolute(abs_tmp, abs_path) == OK


## The saved state, or {} if there's none (or it's unreadable).
func read() -> Dictionary:
	return _migrate(_read(path))


func read_profile() -> Dictionary:
	return _read(profile_path)


func _read(target: String) -> Dictionary:
	if not FileAccess.file_exists(target):
		return {}
	var j := JSON.new()
	if j.parse(FileAccess.get_file_as_string(target)) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data


func clear() -> void:
	if _box != null:
		_box.put(path.get_file(), JSON.stringify({"_cleared": true, "_saved_at": Time.get_unix_time_from_system()}))
	_remove(path)


func _remove(target: String) -> void:
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(target))


## Old saves keep loading: bump VERSION and upgrade here when the save format changes.
func _migrate(d: Dictionary) -> Dictionary:
	return d
