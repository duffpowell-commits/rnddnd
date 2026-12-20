extends RefCounted
## Who hosts? The strongest phone in the room, picked the same way on every phone so they all
## agree without a vote (Duff's lock, Dec 20 2026: one host, the single referee; the TV never hosts).
## A browser tab cannot host at all (no listening sockets), so native apps always outrank it.

## This device's candidate card.
static func me(device_id: String, wants_tv := false) -> Dictionary:
	var mem: Dictionary = OS.get_memory_info()
	return {
		"id": device_id,
		"can_host": not OS.has_feature("web") and not wants_tv,
		"cores": OS.get_processor_count(),
		"ram_mb": int(int(mem.get("physical", 0)) / 1048576),
		# Godot 4 has no battery call without a native plugin (GDScript-only rule), so a phone
		# reports "unknown" (-1) and the pick rests on memory and cores. The score still reads
		# these two, ready for the day a build can fill them.
		"plugged": false,
		"battery": -1,
	}


static func score(c: Dictionary) -> int:
	if not bool(c.get("can_host", false)):
		return -1
	var s := int(c.get("ram_mb", 0)) / 256 + int(c.get("cores", 1)) * 4
	if bool(c.get("plugged", false)):
		s += 6
	elif int(c.get("battery", 100)) >= 0 and int(c.get("battery", 100)) < 20:
		s -= 12                                                    # a dying phone is a bad referee
	return maxi(s, 0)


## The id that should host, or "" when nobody in the list can. Ties go to the lowest id, so every
## phone computes the same answer from the same list.
static func pick(cands: Array) -> String:
	var best := ""
	var best_s := -1
	for c in cands:
		var s := score(c)
		if s > best_s or (s == best_s and s >= 0 and str(c.id) < best):
			best_s = s
			best = str(c.id)
	return best if best_s >= 0 else ""
