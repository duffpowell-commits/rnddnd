extends Node
## Autoload "Save": the run in progress, one JSON file. Games call Save.write(state) at every
## checkpoint and the game scene calls it again on pause and when the phone sends the app to
## the background (a call, a notification, the home button). Title shows CONTINUE when
## Save.exists(). GAME OVER calls Save.clear().
##
## Writes go to a temp file first, then replace the real one, so a kill mid-write can't leave
## a half-written save.

const VERSION := 1
const PROFILE_VERSION := 1
var profile_path := "user://profile.json"
var path := "user://run.json"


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
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("save failed: %s" % FileAccess.get_open_error())
		return false
	if not f.store_string(JSON.stringify(data)):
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
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Old saves keep loading: bump VERSION and upgrade here when the save format changes.
func _migrate(d: Dictionary) -> Dictionary:
	return d
