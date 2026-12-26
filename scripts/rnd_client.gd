extends RefCounted
## One seat's side of the table: remembers who it is (seat + secret token), holds the latest view
## the host allowed it, and sends actions. Used by every screen, including the host's own and solo,
## so there is one code path. Unanswered actions are kept and sent again after a reconnect with the
## SAME id; the host applies an id once, so a dropped phone can never move or roll twice.

signal send(msg: Dictionary)
signal view_changed
signal refused(why: String)
signal rejected(err: String)                 # the host said no to an action (shown as a short toast)
signal grew(cls: String, record: Dictionary) # a night ended: this seat's hero and its marks now (Net keeps them)

const SEATS_FILE := "user://seats.cfg"

var view: Dictionary = {}
var seat := ""
var token := ""
var role := "player"
var player_name := ""
var session := ""
var wrong_seat := false                      # the table offered a seat of another role: nothing is shown
var persist := true                          # keep the seat key on this device (stand-in bot seats do not)
var alias := ""                              # also keep the key under this name (a remote table's code)
var app := not OS.has_feature("web")         # the app can take the table over if the host dies; a browser can't
var heroes: Dictionary = {}                  # this phone's own heroes, {cls: marks}: told to the table in hello
var pending: Dictionary = {}                 # action id -> action, until the host acks it
var _heir_kept := ""
var _tag := ""
var _n := 0


func _init() -> void:
	_tag = "%08x" % (randi() & 0xffffffff)


func hello() -> void:
	var m := {"t": "hello", "name": player_name, "role": role, "token": token, "app": app}
	# Local addresses can be reused by a different table. Remote seats use their room code.
	if session != "" and alias == "":
		m["session"] = session
	if role == "player" and not heroes.is_empty():
		m["heroes"] = heroes
	send.emit(m)


## Queue an action and send it. Returns its id.
func act(action: Dictionary) -> String:
	_n += 1
	var a := action.duplicate(true)
	a["id"] = "%s-%d" % [_tag, _n]
	pending[a.id] = a
	send.emit({"t": "act", "a": a})
	return a.id


func on_msg(msg: Dictionary) -> void:
	match str(msg.get("t", "")):
		"welcome":
			if str(msg.get("role", role)) != role:
				# The table answered with a seat of another kind than this screen asked for.
				# Never show it: a table screen must not turn into someone's private phone.
				wrong_seat = true
				view = {}
				refused.emit("That seat is a different kind of seat. Join again.")
				return
			# Older hosts may accept the hello even if the link is stale. Keep the original
			# key and pending actions on this device until the right table answers.
			if session != "" and alias == "" and str(msg.get("session", "")) != session:
				wrong_seat = true
				view = {}
				refused.emit("That table has changed. Scan the current table code.")
				return
			wrong_seat = false
			seat = str(msg.get("seat", ""))
			token = str(msg.get("token", ""))
			session = str(msg.get("session", ""))
			if persist:
				remember(session, role, token)
				if alias != "":
					remember(alias, role, token)
			for id in pending:                                     # anything the host never answered
				send.emit({"t": "act", "a": pending[id]})
		"view":
			var v: Variant = msg.get("v", {})
			if v is Dictionary and not wrong_seat and str(v.get("role", role)) == role:
				view = v
				_keep_heir()
				var night: Variant = view.get("grow", {})
				if role == "player" and night is Dictionary and night.get("after") is Dictionary:
					grew.emit(str(night.get("cls", "")), night.after)
				view_changed.emit()
		"ack":
			pending.erase(str(msg.get("id", "")))
			if not bool(msg.get("ok", true)):
				rejected.emit(str(msg.get("err", "")))
		"refused":
			refused.emit(str(msg.get("why", "")))


## An app seat is told how to take its table over if the host is lost. Kept on the device beside this
## seat's own key, per table code and role, because after joining again there may be no host left to
## say it. It is only good together with that seat (rnd_net.gd heir_card).
func _keep_heir() -> void:
	var h: Variant = view.get("heir", {})
	if persist and h is Dictionary and str(h.get("heir", "")) != "" and str(h.heir) != _heir_kept:
		_heir_kept = str(h.heir)
		var by_code := str(h.get("code", ""))
		remember("heir:" + by_code, role, _heir_kept)
		remember("code:" + by_code, role, token)                   # a Wi-Fi seat may have to come back by the code


# The token is the key to a seat, so it is kept on this device only, per table session AND per
# role: the key a phone earned as a player is never shown when it later joins as the table screen.
static func remember(sess: String, as_role: String, tok: String) -> void:
	if sess == "" or tok == "" or as_role == "":
		return
	var c := ConfigFile.new()
	c.load(SEATS_FILE)
	c.set_value("seats", "%s|%s" % [sess, as_role], tok)
	c.save(SEATS_FILE)


static func recall(sess: String, as_role: String) -> String:
	var c := ConfigFile.new()
	if sess == "" or as_role == "" or c.load(SEATS_FILE) != OK:
		return ""
	return str(c.get_value("seats", "%s|%s" % [sess, as_role], ""))
