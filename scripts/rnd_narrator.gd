extends RefCounted
## The robot dungeon master's voice. The rules engine (rnd_rules.gd) decides everything that
## happens and pushes "beats"; a narration PROVIDER turns a beat into one or two short lines.
##
## Provider contract (anything with this one method can be plugged in with `use(provider)`):
##     func request(beat: String, ctx: Dictionary, persona: String, done: Callable) -> void
##         # call done.call(lines) with an Array of 1-2 short Strings, now or later
## A provider only ever receives a COPY of the beat's facts and can only hand back text, so a
## personality can never change a die, a rule or an outcome (Duff's lock, Dec 20 2026).
##
## Two providers:
##   Stub    authored lines, offline, no key, no account, no spend. Always there.
##   Remote  asks the robot-DM server (server/dm_server.mjs) for the lines. The server holds the AI
##           key and the $5-a-month cap; this phone holds neither. Whenever the server is slow,
##           down, over its cap or says something odd, Remote hands the beat to the Stub, so the
##           table never waits on the internet and never stops because of it.
## DECLARED PLACEHOLDER: the server only has a mock model behind it until Duff picks a provider
## and OKs spending (scope lock, Dec 20 2026). The Stub's lines are first drafts for the Writer's
## Desk (Torque / Blitzo review), not final copy.

const PERSONAS := {
	"enabler": {"name": "Chaotic Enabler", "blurb": "Says yes. Then says \"and\"."},
	"torch": {"name": "Whispering Torch", "blurb": "Few words. All of them cold."},
	"host": {"name": "Table Host", "blurb": "Warm. Good for a first night."},
}
const MAX_LINES := 2
const MAX_CHARS := 90

var provider: RefCounted = Stub.new()


func use(p: RefCounted) -> void:
	provider = p


## Ask for a beat's lines. `done` gets them trimmed to the phone rule: at most 2 short lines.
func narrate(beat: String, ctx: Dictionary, persona: String, done: Callable) -> void:
	var p := persona if PERSONAS.has(persona) else "torch"
	provider.request(beat, ctx.duplicate(true), p, func(lines: Array):
		var out: Array = []
		for l in lines.slice(0, 3 if beat == "opening" else MAX_LINES):
			out.append(str(l).left(MAX_CHARS))
		done.call(out))


class Remote extends RefCounted:
	## `transport` does the HTTP: func(body: Dictionary, done: Callable), and calls
	## done.call(code: int, answer: Dictionary) once: the HTTP status (0 = no answer in time) and
	## the parsed JSON. Net supplies the real one; tests supply fakes. Nothing else leaves the phone:
	## the body is the beat's name, the voice, the table's code and four plain facts.
	const SEND := ["who", "target", "dmg", "hands"]
	var transport: Callable
	var fallback: RefCounted = Stub.new()
	var table := ""
	var rest_cap_ms := 600000                  # the server said "cap reached": do not ask again for a while
	var rest_error_ms := 30000                 # the server did not answer: stop adding a wait to every beat
	var on_budget: Callable                    # gets the server's `budget` {percent, warn, capped, resets_at}
	var asked := 0
	var live := 0                              # beats the server answered
	var fell_back := 0                         # beats the authored lines covered
	var now := func() -> int: return Time.get_ticks_msec()
	var _rest_until := -1

	## Lines from somewhere this phone does not control are cleaned before the table sees them: at
	## most `most` short lines, and no number the rules did not hand over (a model that writes
	## "takes 12 damage" when the dice said 4 has made it up, so that line is dropped).
	## Same word lists as the server (server/lib/prompt.mjs NOT_IN_ROOM, TONE_BANS): a line that brings
	## in a creature or loot the Cellar Door doesn't hold, or a word the table's tone rules out, is
	## dropped here too (Duff, Dec 21 2026: "Add all three").
	const NOT_IN_ROOM := "(?i)\\b(dragon\\w*|goblin\\w*|orcs?|trolls?|ogres?|giants?|zombies?|ghouls?|ghosts?|wraiths?|spectres?|specters?|vampires?|werewol\\w*|wol(f|ves)|rats?|spiders?|snakes?|serpents?|bats?|demons?|devils?|lich\\w*|slimes?|imps?|kobolds?|cultists?|necromancers?|gold|coins?|gems?|jewels?|rings?|amulets?|keys?|treasures?|scrolls?|wands?|maps?|crowns?|altars?|traps?)\\b"
	const TONE_BANS := {
		"family": "(?i)\\b(blood\\w*|bleed\\w*|gore|gory|guts|entrails|viscera|flesh|corpse\\w*|sever\\w*|decapitat\\w*|dismember\\w*|torture\\w*|damn\\w*|hell|shit\\w*|fuck\\w*|bitch\\w*|bastard\\w*)\\b",
		"spooky": "(?i)\\b(gore|gory|guts|entrails|viscera|decapitat\\w*|dismember\\w*|torture\\w*|shit\\w*|fuck\\w*|bitch\\w*|bastard\\w*)\\b",
		"grim": "(?i)\\b(entrails|viscera|torture\\w*|fuck\\w*)\\b",
	}

	## The line with a hero's own digits taken out of the way, for the NUMBER check only: "Bo2" is not a
	## made-up number. Only a name that is ONE word with letters and digits in it is excused ("Bo 2" and
	## "takes 14" are not: their number stands alone, and in a line it reads as a claim), only as a whole
	## word, longest first. A mark is left in its place, so the check can see where it stood. Same rule as
	## the server (server/lib/prompt.mjs withoutNames).
	static func without_names(line: String, names: Array) -> String:
		var own: Array = names.filter(func(n: String) -> bool:
			return _finds("^\\S+$", n) and _finds("\\p{L}", n) and _finds("\\p{N}", n))
		if own.is_empty():
			return line
		own.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
		var parts: Array = []
		for n in own:
			var text := ""
			for ch in str(n):
				text += "\\" + ch if ch in "\\^$.|?*+()[]{}" else ch     # a name is text, never a pattern
			parts.append(text)
		var whole := RegEx.new()
		whole.compile("(?<![\\p{L}\\p{M}\\p{N}_])(?:%s)(?![\\p{L}\\p{M}\\p{N}_])" % "|".join(parts))
		return whole.sub(line, char(1), true)

	## What may stand right before and after the damage for it to be the whole number, and what turns it
	## into another one. Same patterns as the server's (server/lib/prompt.mjs).
	const BEFORE := "(?:^|[\\s\\p{Z}(\"'“‘«\\[—:])$"
	const SIGNED := "(?i)(?:(?!—)[\\p{Pd}\\p{Sm}*/^⁻₋]|\\b(?:minus|negative|plus|times))[\\s\\p{Z}]*$"
	const AFTER := "^(?:$|[\\s\\p{Z}.,!?;:)\"'”’»\\]…—])"
	const SCALED := "(?i)^[\\s\\p{Z}]*(?:[\\p{Sm}*/^%‰]|(?:hundred|thousand|million|billion|dozen|score|percent|times|point|and (?:a|one) (?:half|third|quarter))\\b)"
	const IN_WORDS := "(?i)\\b(?:one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|dozen|half|double|triple)(?:[\\s-]+\\p{L}+){0,2}[\\s-]+(?:damage|points?|health|hp)\\b"

	## A hero's name standing where the damage would ("takes x14", "x14 damage"): nobody can tell which it is.
	const NAME_AS_DAMAGE := "(?i)\\b(?:takes?|taking|loses?|losing|suffers?|deals?|dealing|for|by|costs?|minus|plus)[\\s\\p{Z}]+\\x01|\\x01[\\s\\p{Z}\\p{Pd}]*(?:(?:more|extra|full|whole|total|points?[\\s\\p{Z}]+of|hit|bone|cold|fire)[\\s-]+)*(?:damage|points?|health|hp)\\b"

	static func _finds(pattern: String, text: String) -> bool:
		var re := RegEx.new()
		re.compile(pattern)
		return re.search(text) != null

	## True when the line makes a number up. It may state ONE number, once: the damage the dice gave,
	## whole, in plain digits. "4.4", "-4", "4 4", "4%", "4 hundred", "９" and "twelve damage" are all
	## other numbers. Same rule as the server (server/lib/prompt.mjs madeUpNumber).
	static func made_up_number(line: String, ctx: Dictionary) -> bool:
		var bare := without_names(line, [str(ctx.get("who", "")), str(ctx.get("target", ""))])
		if _finds(IN_WORDS, line) or _finds(NAME_AS_DAMAGE, bare):
			return true
		var digits := RegEx.new()
		digits.compile("\\p{N}+")                  # any script's digits: ９, ٩, ⑫, ½
		var runs := digits.search_all(bare)
		if runs.is_empty():
			return false
		var dmg := int(ctx.get("dmg", 0))
		if runs.size() > 1 or dmg == 0 or runs[0].get_string() != str(dmg):
			return true
		var before := bare.left(runs[0].get_start())
		var after := bare.substr(runs[0].get_end())
		return not _finds(BEFORE, before) or _finds(SIGNED, before) or not _finds(AFTER, after) or _finds(SCALED, after)

	static func clean(lines: Variant, ctx: Dictionary, most: int) -> Array:
		var out: Array = []
		if not lines is Array:
			return out
		var off_room := RegEx.new()
		off_room.compile(NOT_IN_ROOM)
		var banned := RegEx.new()
		banned.compile(str(TONE_BANS.get(str(ctx.get("tone", "spooky")), TONE_BANS["spooky"])))
		for raw in lines:
			if not raw is String:
				continue
			var line := ""
			for ch in str(raw):
				line += " " if ch.unicode_at(0) < 32 or ch.unicode_at(0) == 127 else ch
			line = " ".join(line.split(" ", false))
			if line == "":
				continue
			if made_up_number(line, ctx):                    # the whole line, before it is cut: "44" must not become "4"
				continue
			# These two read the line exactly as the table would: a name never hides a word.
			if off_room.search(line) != null or banned.search(line) != null:
				continue
			out.append(line.left(MAX_CHARS))
			if out.size() >= most:
				break
		return out

	func resting() -> bool:
		return int(now.call()) < _rest_until

	func request(beat: String, ctx: Dictionary, persona: String, done: Callable) -> void:
		if not transport.is_valid() or resting():
			fell_back += 1
			fallback.request(beat, ctx, persona, done)
			return
		asked += 1
		var facts := {}
		for k in SEND:
			if ctx.has(k):
				facts[k] = ctx[k]
		var once := {"done": false}                # a transport that answers twice is only heard once
		var tone := str(ctx.get("tone", "spooky"))
		transport.call({"table": table, "beat": beat, "persona": persona, "tone": tone, "ctx": facts}, func(code: int, answer: Dictionary):
			if once.done:
				return
			once.done = true
			if answer.get("budget") is Dictionary and on_budget.is_valid():
				on_budget.call(answer.budget)
			var lines: Array = []
			if code == 200:
				lines = clean(answer.get("lines", []), ctx, 3 if beat == "opening" else MAX_LINES)
			if lines.is_empty():
				_rest_until = int(now.call()) + (rest_cap_ms if code == 402 else rest_error_ms)
				fell_back += 1
				fallback.request(beat, ctx, persona, done)
			else:
				live += 1
				done.call(lines))


class Stub extends RefCounted:
	## Authored lines, three voices over the same beats. {who} {target} {dmg} are filled from the
	## beat's facts. Several options per beat rotate so a fight does not repeat itself.
	const LINES := {
		"enabler": {
			"opening": ["Smells like wet rope and bad ideas. My favourite.", "One torch. It is losing.", "Something past the wall is counting you. Out loud."],
			"hand_torch": "A torch! Bold. Everything down here can see you now.",
			"hand_blade": "Blade out already? I like where your head is.",
			"hand_lockpick": "A lockpick. So we are robbing the place. Good.",
			"hand_empty": "Empty hands! The purest plan there is.",
			"listen_ok": ["Bones. East. Two sets, clicking like dice.", "You hear it: something bored, past that wall."],
			"listen_fail": ["Drip. Drip. Could be anything. Go find out!", "Nothing. Suspicious. Proceed loudly."],
			"fight_start": ["They saw you. They are delighted. Roll!", "Skeletons! Finally, someone to talk to."],
			"pc_hit": ["{who} connects. {target} loses a rib it liked.", "Crack! {dmg} off {target}. Do it again."],
			"pc_crit": ["{who} hits so hard the dice applaud. {dmg}!"],
			"pc_miss": ["{who} swings at where {target} was. Stylish.", "Miss! The wall never saw it coming."],
			"pc_kill": ["{target} comes apart like a dropped tray. Lovely.", "{who} turns {target} into a pile. Next!"],
			"mob_hit": ["{who} clips {target} for {dmg}. Rude.", "{target} takes {dmg}. Walk it off!"],
			"mob_crit": ["{who} lands a beauty on {target}: {dmg}. Even I winced."],
			"mob_miss": ["{who} swings wide. Skeletons: no depth perception.", "{who} misses {target}. Laugh at it."],
			"mob_kill": ["{target} is down! Somebody do something heroic.", "{target} drops. This got interesting."],
			"fight_won": ["Quiet. You broke all of them. Now break the room.", "All bones, no skeletons. Well done, menaces."],
			"door": ["The door gives. It was hoping you'd knock.", "Door's open. Whatever was in there knows."],
			"chest_open": ["Chest open! One bottle. Smells medicinal. Drink it.", "It opens. A draught, and somebody's initials."],
			"chest_stuck": ["The chest says no. Hit it again, harder.", "Stuck. The lock is laughing at you."],
			"exit": ["Stairs up. You could just leave. I won't tell.", "The way out. Boring! But it's right there."],
			"ending_cleared": ["Out you go, cellar emptied. They'll blame you for the mess.", "You leave it quiet. It was not quiet before you."],
			"ending_slipped": ["You left them down there, clicking. They'll remember that.", "Up the stairs, problem unsolved. Classic."],
			"ending_fallen": ["And that's everyone on the floor. Great effort. Again?", "The cellar keeps you. It has shelves for this."],
			"side_note": ["Psst. Between us: the closet first.", "Private note: they hit harder than they look."],
		},
		"torch": {
			"opening": ["Damp stone. Old tallow.", "The torch leans away from the east wall.", "Past it, something shifts its weight."],
			"hand_torch": "Your light. The dark notes it.",
			"hand_blade": "Steel, drawn early. It listens.",
			"hand_lockpick": "A pick. Something here is locked for a reason.",
			"hand_empty": "Nothing in your hands. Nothing to drop.",
			"listen_ok": ["East. Bone on stone. Two of them.", "A slow scrape, beyond the wall. Not rats."],
			"listen_fail": ["Water. Your own breath. Nothing else, yet.", "The dark gives you nothing."],
			"fight_start": ["Hollow eyes turn. They stand.", "They were waiting. Now they are not."],
			"pc_hit": ["{who} strikes. {target} cracks. {dmg}.", "Bone splinters. {dmg}."],
			"pc_crit": ["{who} finds the seam. {dmg}. It nearly folds."],
			"pc_miss": ["{who} cuts air.", "The blow lands on nothing."],
			"pc_kill": ["{target} falls into its own pieces.", "{target} is bones again. Only bones."],
			"mob_hit": ["Cold iron finds {target}. {dmg}.", "{who} does not miss. {dmg}."],
			"mob_crit": ["{who} strikes deep. {target}: {dmg}."],
			"mob_miss": ["Rust whispers past {target}.", "{who} strikes stone."],
			"mob_kill": ["{target} goes down. The torch gutters.", "{target} is still."],
			"fight_won": ["Stillness. Dust settling.", "Nothing stands but you."],
			"door": ["The hinge speaks once.", "The door moves. Colder air."],
			"chest_open": ["The lid lifts. One bottle, sealed in wax.", "Inside: a draught. Someone left it for no one."],
			"chest_stuck": ["The lock holds.", "It will not open. Not like that."],
			"exit": ["Stairs. Grey light above.", "The way up. It waits."],
			"ending_cleared": ["You climb. Behind you, nothing moves.", "The cellar is empty now. It will not stay empty."],
			"ending_slipped": ["You climb. Below, the clicking goes on.", "You leave them standing. They can wait."],
			"ending_fallen": ["The torch burns down. No one lifts it.", "The cellar is quiet again."],
			"side_note": ["Only you heard that.", "It is looking at you. Just you."],
		},
		"host": {
			"opening": ["Okay! Picture damp stone and old candle smoke.", "One torch on the wall, burning low.", "And past the east wall, something is moving."],
			"hand_torch": "Torch in hand. Good call, you'll see further.",
			"hand_blade": "Blade ready. You'll hit a little easier.",
			"hand_lockpick": "Lockpick! There's a chest that will like that.",
			"hand_empty": "Hands free. You'll move a step quicker.",
			"listen_ok": ["Nice roll. You hear two sets of bones, to the east.", "You catch it: scraping, past that wall."],
			"listen_fail": ["Just dripping water this time. No harm done.", "Nothing clear. You can still go look."],
			"fight_start": ["The skeletons spot you. Here we go, turn order's up!", "Fight! Check the order at the top. You've got this."],
			"pc_hit": ["{who} hits {target} for {dmg}. Nice.", "Solid hit: {dmg} to {target}."],
			"pc_crit": ["Natural 20! {who} deals {dmg}. Huge."],
			"pc_miss": ["{who} misses. Happens to everyone.", "No luck that time, {who}."],
			"pc_kill": ["{target} is down! Great work, {who}.", "That one's finished. Well played."],
			"mob_hit": ["{who} hits {target} for {dmg}. Hang in there.", "Ouch: {dmg} to {target}."],
			"mob_crit": ["Rough one: {who} crits {target} for {dmg}."],
			"mob_miss": ["{who} misses {target}. Phew.", "It swings and misses. Lucky."],
			"mob_kill": ["{target} is down. The rest of you, stay close.", "{target} falls. Keep going, you can turn this."],
			"fight_won": ["That's the fight! Look around before you go.", "All clear. Nicely done, everyone."],
			"door": ["The door swings. There's a small room behind it.", "Door's open now."],
			"chest_open": ["The chest opens: a healing draught. It's in your bag.", "Got it open! One healing draught inside."],
			"chest_stuck": ["The chest stays shut. Try again next turn.", "No luck on the lock this time."],
			"exit": ["Those stairs lead out. Leave whenever you like.", "That's the exit. Stay or go, your call."],
			"ending_cleared": ["You climb out with the cellar cleared. Great table.", "Out and safe, job done. Thanks for playing."],
			"ending_slipped": ["You slip out and leave the skeletons behind. That counts.", "Out safe. They're still down there, though."],
			"ending_fallen": ["Everyone's down. It happens. Want another go?", "That's a wipe. Next time, stick together."],
			"side_note": ["Just for you: the closet is worth a look.", "Quiet tip: fight near a friend."],
		},
	}
	var _turn := 0

	func request(beat: String, ctx: Dictionary, persona: String, done: Callable) -> void:
		var book: Dictionary = LINES.get(persona, LINES["torch"])
		var lines: Array = []
		if beat == "opening":
			lines = book["opening"].duplicate()
			# Whatever the first hero holds shifts the last line (Blitzo #3, beat F).
			var hands: Array = ctx.get("hands", [])
			if hands.size() > 0 and book.has("hand_" + str(hands[0])):
				lines[2] = str(book["hand_" + str(hands[0])])
		elif book.has(beat):
			var entry: Variant = book[beat]
			var options: Array = entry if entry is Array else [entry]
			lines = [options[_turn % options.size()]]
			_turn += 1
		var out: Array = []
		for l in lines:
			out.append(str(l).format({"who": ctx.get("who", "Someone"), "target": ctx.get("target", "it"), "dmg": ctx.get("dmg", 0)}))
		done.call(out)
