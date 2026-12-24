extends RefCounted
## Heroes that grow (scope locked by Duff, Dec 24 2026: "Use your picks"). A hero gets better at what the
## player uses: what they carry tonight can earn up to three marks, anything else one. Marks become ranks,
## ranks add up to a look (new, seasoned, grand), and the look brings a move no other hero has.
##
## A record is one hero's marks, {"blade": n, "torch": n, "lockpick": n, "empty": n}. It lives on the
## player's own phone (Save's profile), travels to the host in "hello", and is frozen into the table at
## START. The host cleans it: only numbers a hero can really have get in. Nothing here is ever taken away.
## In the table: actor.rec = marks at START, actor.g = ranks and look (public), actor.learn = tonight's marks.

const SKILLS: Array[String] = ["blade", "torch", "lockpick", "empty"]
const SKILL_NAMES := {"blade": "Blade", "torch": "Torch", "lockpick": "Lockpick", "empty": "Empty hands"}
const RANK_AT: Array[int] = [3, 8, 15]                  # marks for rank 1, 2, 3
const TOP := 15
const CARRIED := 3                                      # marks a night for what you carry
const OTHER := 1                                        # and for anything else
const LOOK_AT: Array[int] = [2, 5]                      # ranks, all skills together, for the second and third look
const LOOKS: Array[String] = ["NEW", "SEASONED", "GRAND"]
const PERKS := {
	"blade": ["+1 to hit", "+1 damage", "Big hits on a 19 or 20"],
	"torch": ["See 1 tile further", "+2 when you listen", "The hero beside you shares your light"],
	"lockpick": ["The chest doesn't use up your action", "One more healing draught in the chest", "Jam a door shut"],
	"empty": ["1 more step", "Slip past a skeleton in a fight", "Dodge the first blow each night"]}
## Each hero's own move: name, what it does at the second look, and at the third.
const MOVES := {
	"knight": ["GUARD", "She takes half the damage meant for a hero beside her.", "Her half hurts 2 less."],
	"mage": ["SPARK", "Hits a skeleton up to 3 tiles away, a little softer.", "Now as hard as a blow up close."],
	"rogue": ["BACKSTAB", "Hits harder when a friend is next to the same skeleton.", "Harder still."],
	"barbarian": ["FOLLOW THROUGH", "Dropping a skeleton gives one more swing.", "So does a big hit."],
	"bard": ["SECOND VERSE", "Whoever hears the song also gets 1 more step.", "And +3 on the next attack, not +2."]}


static func fresh() -> Dictionary:
	return {"blade": 0, "torch": 0, "lockpick": 0, "empty": 0}


static func clean_record(r: Variant) -> Dictionary:
	var out := fresh()
	if r is Dictionary:
		for s in SKILLS:
			var n: Variant = r.get(s, 0)
			out[s] = clampi(int(n), 0, TOP) if n is int or n is float else 0
	return out


## What a phone says about its heroes, made safe: known heroes, known skills, possible numbers.
static func clean(heroes: Variant, classes: Array) -> Dictionary:
	var out := {}
	if heroes is Dictionary:
		for cls in classes:
			if heroes.has(cls):
				out[cls] = clean_record(heroes[cls])
	return out


static func total(rec: Dictionary) -> int:
	var n := 0
	for s in SKILLS:
		n += int(rec.get(s, 0))
	return n


static func rank(marks: int) -> int:
	var r := 0
	for at in RANK_AT:
		if marks >= at:
			r += 1
	return r


static func ranks_total(rec: Dictionary) -> int:
	var n := 0
	for s in SKILLS:
		n += rank(int(rec.get(s, 0)))
	return n


static func look(rec: Dictionary) -> int:
	var n := ranks_total(rec)
	return 3 if n >= LOOK_AT[1] else (2 if n >= LOOK_AT[0] else 1)


## The public part of a record: ranks and look.
static func shown(rec: Dictionary) -> Dictionary:
	var g := {"look": look(rec)}
	for s in SKILLS:
		g[s] = rank(int(rec.get(s, 0)))
	return g


## The rank that works right now: a skill helps while you carry its thing.
static func using(a: Dictionary, skill: String) -> int:
	return int(a.get("g", {}).get(skill, 0)) if str(a.get("hand", "")) == skill else 0


static func look_of(a: Dictionary) -> int:
	return int(a.get("g", {}).get("look", 1))


static func has_move(a: Dictionary, cls: String, at_look := 2) -> bool:
	return str(a.get("cls", "")) == cls and look_of(a) >= at_look


## One mark for doing something well. Returns true when it counted (there is a most per night).
static func learn(a: Dictionary, skill: String) -> bool:
	if str(a.get("kind", "")) != "pc":
		return false
	if not a.has("learn"):
		a["learn"] = {}
	var most := CARRIED if str(a.get("hand", "")) == skill else OTHER
	if int(a.learn.get(skill, 0)) >= most:
		return false
	a.learn[skill] = int(a.learn.get(skill, 0)) + 1
	return true


## How much a party's growth is worth tonight, 0 (all new) to 5: per hero the rank in what they carry plus one
## for each look past the first, averaged. The cellar gets that much tougher.
static func party_power(heroes: Array) -> int:
	if heroes.is_empty():
		return 0
	var n := 0
	for a in heroes:
		n += using(a, str(a.get("hand", ""))) + look_of(a) - 1
	return int(round(float(n) / heroes.size()))


## The night is over: what this hero takes home. `leader` = the most marks any hero sat down with.
## A newer hero's marks count double until they catch up; if everyone fell, half is kept, rounded up.
static func settle(a: Dictionary, leader: int, fallen: bool) -> Dictionary:
	var before := clean_record(a.get("rec", {}))
	var earned := fresh()
	for s in SKILLS:
		var n := int(a.get("learn", {}).get(s, 0)) + (1 if str(a.get("dm_mark", "")) == s else 0)
		earned[s] = int(ceil(n / 2.0)) if fallen else n
	for s in SKILLS:                                                # a full skill takes no more, and uses up nothing
		earned[s] = mini(int(earned[s]), TOP - int(before[s]))
	var room := maxi(0, leader - total(before) - total(earned))      # how far the doubling may still go
	var after := before.duplicate()
	var got := {}
	var doubled := false
	for s in SKILLS:
		var n := int(earned[s])
		var extra := mini(mini(n, room), TOP - int(before[s]) - n)
		room -= extra
		doubled = doubled or extra > 0
		n += extra
		if n > 0:
			got[s] = n
			after[s] = int(before[s]) + n
	var up: Array = []
	for s in SKILLS:
		for r in range(rank(int(before[s])) + 1, rank(int(after[s])) + 1):
			up.append([s, r])
	return {"cls": str(a.cls), "carried": str(a.get("hand", "")), "before": before, "after": after, "got": got, "up": up,
		"doubled": doubled, "halved": fallen and not got.is_empty(), "dm_mark": str(a.get("dm_mark", "")) != "",
		"look_from": look(before), "look_to": look(after)}


## Two copies of a record (this phone's, and what a finished night says): marks only ever go up, so
## hearing about the same night twice changes nothing.
static func merge(mine: Variant, night: Variant) -> Dictionary:
	var a := clean_record(mine)
	var b := clean_record(night)
	for s in SKILLS:
		a[s] = maxi(int(a[s]), int(b[s]))
	return a


## "2 more marks for rank 1", or "" at the top.
static func next_words(marks: int) -> String:
	var r := rank(marks)
	if r >= RANK_AT.size():
		return ""
	var n := RANK_AT[r] - marks
	return "%d more mark%s for rank %d" % [n, "" if n == 1 else "s", r + 1]


static func move_words(cls: String, at_look: int) -> String:
	var m: Array = MOVES.get(cls, ["", "", ""])
	return "" if at_look < 2 else (str(m[1]) if at_look == 2 else "%s %s" % [m[1], m[2]])
