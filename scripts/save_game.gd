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
##
## Newer means the higher `_seq`: every save and every clear counts one up from whatever either copy
## holds. Never the clock: it can stand still between two saves, and people set it back (only two copies
## from before the counter still go by it, once, see _newer). In a browser a
## clear is written like a save, as a note that says so, in both copies; whichever one arrives wins over
## the finished run (Codex review of 815f8d2).

const VERSION := 1
const PROFILE_VERSION := 1
var profile_path := "user://profile.json"
var path := "user://run.json"
var _box: Variant = null                  # the browser's own store (BOX_JS); null in the app
var _last := {}                           # file name -> the highest _seq this session has seen or written

## One IndexedDB store with a record per save. put() sends the text and the commit to the browser at
## once and waits for nothing, so it holds even if this page never gets another turn. The browser may
## still turn it down (no space, a crash of its own): then the newest text is sent again, up to 5 times.
## stored() says how the newest text of a save fared: 'wait', 'yes' or 'no'.
const BOX_JS := """
window.rndSaveBox = (function () {
	let db = null, how = 'opening';
	const got = {}, want = {}, fate = {}, tries = {};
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
	const seqOf = function (text) { try { return Number(JSON.parse(text)._seq) || 0; } catch (e) { return 0; } };
	const send = function (name) {
		const text = want[name];
		const t = db.transaction('s', 'readwrite', { durability: 'strict' });
		t.oncomplete = function () { if (want[name] === text) fate[name] = 'yes'; };
		t.onabort = function () {
			if (want[name] !== text) return;           // a newer save is already on its way
			tries[name] += 1;
			try {
				if (tries[name] > 5) throw t.error;
				send(name);
			} catch (e) {
				fate[name] = 'no';
				console.warn('save not stored by the browser: ' + e);
			}
		};
		t.objectStore('s').put(text, name);
		if (t.commit) t.commit();
	};
	return {
		how: function () { return how; },
		seq: function (name) { return seqOf(got[name] || ''); },
		stored: function (name) { return fate[name] || 'wait'; },
		text: function (name) { return got[name] || ''; },
		put: function (name, text) {
			want[name] = text;
			tries[name] = 0;
			fate[name] = 'wait';
			try { send(name); return true; } catch (e) { fate[name] = 'no'; return false; }   // not open, or shut again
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


## `text` is what the browser's store has for this save. The copy with the higher _seq is the newer one,
## and the other one catches up. A clear note counts like a save. On a tie the store's copy stands: it
## got its text in the call that made it, the file some time later.
func _take_newer(target: String, text: String) -> void:
	var boxed := _parse(text)
	var filed := _raw(target)
	if filed.is_empty() and boxed.is_empty():
		return
	if boxed.is_empty() or _newer(filed, boxed):
		_box.put(target.get_file(), FileAccess.get_file_as_string(target))
	elif FileAccess.get_file_as_string(target) != text:
		_put_file(target, text)


## Two copies from before the counter (build 78 and older) have only their times to go by. The next save
## numbers both, and a numbered copy beats one without.
func _newer(a: Dictionary, b: Dictionary) -> bool:
	if _seq_of(a) == 0 and _seq_of(b) == 0:
		return float(a.get("_saved_at", 0.0)) > float(b.get("_saved_at", 0.0))
	return _seq_of(a) > _seq_of(b)


func _seq_of(d: Dictionary) -> int:
	return int(d.get("_seq", 0))


## One more than anything either copy holds, or this session wrote.
func _next_seq(target: String) -> int:
	var name := target.get_file()
	if not _last.has(name):
		_last[name] = _seq_of(_raw(target))
	_last[name] = maxi(int(_last[name]), int(_box.seq(name)) if _box != null else 0) + 1
	return _last[name]


func exists() -> bool:
	return FileAccess.file_exists(path) and not bool(_raw(path).get("_cleared", false))


func write(state: Dictionary) -> bool:
	return _write(path, state, VERSION)


## Persistent unlocks and progress survive clear() at game over.
func write_profile(state: Dictionary) -> bool:
	return _write(profile_path, state, PROFILE_VERSION)


func _write(target: String, state: Dictionary, version: int) -> bool:
	var data := state.duplicate(true)
	data["_version"] = version
	data["_seq"] = _next_seq(target)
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
	var d := _raw(target)
	return {} if bool(d.get("_cleared", false)) else d


## What the file holds, a clear note included.
func _raw(target: String) -> Dictionary:
	return _parse(FileAccess.get_file_as_string(target)) if FileAccess.file_exists(target) else {}


func _parse(text: String) -> Dictionary:
	var j := JSON.new()
	if text == "" or j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	return j.data


func clear() -> void:
	if _box == null:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	# A removed file could come back with the browser's older copy: leave a note that outranks it, twice.
	var text := JSON.stringify({"_cleared": true, "_seq": _next_seq(path)})
	_box.put(path.get_file(), text)
	_put_file(path, text)


## Old saves keep loading: bump VERSION and upgrade here when the save format changes.
func _migrate(d: Dictionary) -> Dictionary:
	return d
