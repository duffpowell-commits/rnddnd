extends RefCounted
## One seat's side of the table: remembers who it is (seat + secret token), holds the latest view
## the host allowed it, and sends actions. Used by every screen, including the host's own and solo,
## so there is one code path. Unanswered actions are kept and sent again after a reconnect with the
## SAME id; the host applies an id once, so a dropped phone can never move or roll twice.

signal send(msg: Dictionary)
signal view_changed
signal refused(why: String)
signal rejected(err: String)                 # the host said no to an action (shown as a short toast)

const SEATS_FILE := "user://seats.cfg"

var view: Dictionary = {}
var seat := ""
var token := ""
var role := "player"
var player_name := ""
var session := ""
var persist := true                          # keep the seat key on this device (stand-in bot seats do not)
var pending: Dictionary = {}                 # action id -> action, until the host acks it
var _tag := ""
var _n := 0


func _init() -> void:
	_tag = "%08x" % (randi() & 0xffffffff)


func hello() -> void:
	send.emit({"t": "hello", "name": player_name, "role": role, "token": token})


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
			seat = str(msg.get("seat", ""))
			token = str(msg.get("token", ""))
			role = str(msg.get("role", role))
			session = str(msg.get("session", ""))
			if persist:
				remember(session, token)
			for id in pending:                                     # anything the host never answered
				send.emit({"t": "act", "a": pending[id]})
		"view":
			var v: Variant = msg.get("v", {})
			if v is Dictionary:
				view = v
				view_changed.emit()
		"ack":
			pending.erase(str(msg.get("id", "")))
			if not bool(msg.get("ok", true)):
				rejected.emit(str(msg.get("err", "")))
		"refused":
			refused.emit(str(msg.get("why", "")))


# The token is the key to a seat, so it is kept on this device only, per table session.
static func remember(sess: String, tok: String) -> void:
	if sess == "" or tok == "":
		return
	var c := ConfigFile.new()
	c.load(SEATS_FILE)
	c.set_value("seats", sess, tok)
	c.save(SEATS_FILE)


static func recall(sess: String) -> String:
	var c := ConfigFile.new()
	if sess == "" or c.load(SEATS_FILE) != OK:
		return ""
	return str(c.get_value("seats", sess, ""))
