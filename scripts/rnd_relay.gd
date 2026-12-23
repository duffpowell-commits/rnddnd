extends Node
## The host phone's line to its table's room on the DM server (remote play + host handoff, slice 2,
## Duff's lock Dec 21 2026). The table stays here: the room only passes messages to and from seats
## that dialed in from elsewhere (server/lib/relay.mjs). Remote seats become ordinary table peers,
## so a remote phone goes through the same door, the same rules and the same per-seat view as a
## phone on the Wi-Fi.
##
## It also sends the room the table's checkpoint whenever the table moves, so another phone with
## the app can take the table over if this phone dies (Net._claim).
##
## Join rule (Duff's lock): a new seat from outside the room may sit down only while the table is in
## the lobby and remote invites are on. After START, or with invites off, only a seat that comes
## back with its own seat key gets in.

signal status_changed
signal opened(code: String)

const REFUSE_NEW := "This table isn't taking new seats from outside the room right now."

var base := ""                        # the server, e.g. https://rnddnd-dm.example.workers.dev
var table_pass := ""
var code := ""
var key := ""                         # the host's key into the room (secret, this phone only)
var heir := ""                        # what an app phone shows to take the table over
var table: RefCounted
var host: Node                        # rnd_host.gd: owns the peer numbers
var invites: bool:                    # the table's own switch, so its save and the next host carry it
	get: return table == null or table.invites
	set(on): table.invites = on
var beat_every := 3.0                 # seconds between "still here"s: the room counts a silent host as gone
var _beat := 0.0
var status := "off"                   # off, opening, online, reconnecting, asleep, not_host, failed
var save_every := 0.5                 # seconds between checkpoints while the table moves
var redial_after := 2.0
var saves_sent := 0
var _ws: WebSocketPeer
var _peer_of: Dictionary = {}         # room seat id -> table peer
var _rid_of: Dictionary = {}          # table peer -> room seat id
var _dirty := false
var _save_wait := 0.0
var _retry := 0.0
var _was_open := false
var _wake := false                    # somebody said to play on: the next dial may wake a sleeping room
var _meta_sent := ""
var _req: HTTPRequest
var _kick_at: Dictionary = {}         # room seat id -> msec: refused seats are hung up on a moment later


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


static func ws_base(http_base: String) -> String:
	var b := http_base.strip_edges().trim_suffix("/")
	if b.begins_with("https://"):
		return "wss://" + b.trim_prefix("https://")
	if b.begins_with("http://"):
		return "ws://" + b.trim_prefix("http://")
	return ""


## The link a remote friend opens: the server hands out the browser build at /play/.
static func play_url(http_base: String, table_code: String) -> String:
	return "%s/play/?t=%s" % [http_base.strip_edges().trim_suffix("/"), table_code]


static func seat_url(http_base: String, table_code: String) -> String:
	return "%s/v1/table/%s?as=seat" % [ws_base(http_base), table_code]


## Open (code == "") or rejoin (code and key from a save or a takeover) the table's room.
func start(server: String, t: RefCounted, h: Node, room_code := "", room_key := "", heir_key := "") -> void:
	base = server.strip_edges().trim_suffix("/")
	watch(t)
	host = h
	heir = heir_key
	if room_code != "":
		code = room_code
		key = room_key
		_dial()
		return
	status = "opening"
	status_changed.emit()
	_req = HTTPRequest.new()
	_req.timeout = 8.0
	add_child(_req)
	_req.request_completed.connect(_on_opened)
	var headers := PackedStringArray(["content-type: application/json"])
	if table_pass != "":
		headers.append("x-table-pass: " + table_pass)
	if _req.request(base + "/v1/table", headers, HTTPClient.METHOD_POST, "{}") != OK:
		_fail()


func _on_opened(result: int, http_code: int, _h: PackedStringArray, raw: PackedByteArray) -> void:
	_req.queue_free()
	_req = null
	var j: Variant = JSON.parse_string(raw.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
	if http_code != 200 or not j is Dictionary or str(j.get("code", "")).length() != 6:
		_fail()
		return
	code = str(j.code)
	key = str(j.host_key)
	_dial()


func _fail() -> void:
	status = "failed"                                       # no internet or no server: the Wi-Fi table goes on
	status_changed.emit()


func host_url() -> String:
	return "%s/v1/table/%s?as=host" % [ws_base(base), code]


## The first thing this line says: the host key goes here and never in the URL, which ends up in logs.
func who() -> Dictionary:
	return {"t": "who", "key": key, "wake": "1" if _wake else ""}


func _dial() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	_ws.outbound_buffer_size = 1 << 20
	_was_open = false
	_meta_sent = ""
	if _ws.connect_to_url(host_url()) != OK:
		status = "reconnecting"


## The table this room is for: its checkpoints go out when it changes, and a sleeping room is opened
## again when somebody makes a move at it.
func watch(t: RefCounted) -> void:
	table = t
	table.changed.connect(func(): _dirty = true)
	table.acted.connect(play_on)
	table.sat.connect(func():
		if online():
			_save_now())


## Somebody at this table plays on: a move, or the host's WAKE THE TABLE button. Only this wakes a
## sleeping room; a line that redials by itself, or an app opened again, is told it is asleep.
func play_on() -> void:
	if status == "asleep":
		_wake = true
		status = "reconnecting"
		status_changed.emit()
		_dial()


func online() -> bool:
	return status == "online"


func owns(peer: int) -> bool:
	return _rid_of.has(peer)


func send(peer: int, msg: Dictionary) -> void:
	if _rid_of.has(peer):
		_out({"to": _rid_of[peer], "m": msg})


func set_invites(on: bool) -> void:
	invites = on
	_meta()
	if online():
		_save_now()                                          # a phone that takes over next must know this at once


## The session ended: the room forgets the table and its checkpoint.
func close_room() -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_out({"t": "close"})
		_ws.poll()
	stop()


func stop() -> void:
	if _ws != null:
		_ws.close()
	_ws = null
	for p in _rid_of.keys():
		if table != null:
			table.drop(p)
	_peer_of.clear()
	_rid_of.clear()
	if status != "not_host":
		status = "off"


func remote_seats() -> int:
	return _peer_of.size()


func _out(obj: Dictionary) -> void:
	if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(obj))


func _meta() -> void:
	if table == null:
		return
	var m := {"t": "meta", "open": invites, "phase": str(table.state.phase), "heir": heir}
	var sig := JSON.stringify(m)
	if sig != _meta_sent and _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_meta_sent = sig
		_out(m)


func _save_now() -> void:
	_dirty = false
	_save_wait = 0.0
	_out({"t": "save", "data": JSON.stringify(JSON.from_native(table.snapshot())), "seats": table.host_proofs()})
	saves_sent += 1


## Is this hello one the table may hear? One that opens a seat there always is (a phone coming back).
## The table itself answers that, so the two doors can't disagree about what a key opens.
func admits(msg: Dictionary) -> bool:
	if table.seat_by_key(str(msg.get("token", "")), str(msg.get("role", "player"))) != "":
		return true
	return invites and str(table.state.phase) == "lobby"


func _from_room(m: Dictionary) -> void:
	if m.has("join"):
		var rid := int(m.join)
		if not _peer_of.has(rid):
			var p: int = host.alloc_peer()
			_peer_of[rid] = p
			_rid_of[p] = rid
	elif m.has("leave"):
		var rid := int(m.leave)
		if _peer_of.has(rid):
			var p: int = _peer_of[rid]
			_peer_of.erase(rid)
			_rid_of.erase(p)
			table.drop(p)
	elif m.has("from"):
		var rid := int(m.from)
		var msg: Variant = m.get("m", {})
		if not _peer_of.has(rid) or not msg is Dictionary:
			return
		if str(msg.get("t", "")) == "hello" and not admits(msg):
			_out({"to": rid, "m": {"t": "refused", "why": REFUSE_NEW}})
			_kick_at[rid] = Time.get_ticks_msec() + 5000         # the phone hangs up itself; if not, the room does
			return
		table.handle(_peer_of[rid], msg)


func _process(dt: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			_out(who())
			_wake = false
			status = "online"
			_meta()
			_save_now()
			status_changed.emit()
			opened.emit(code)
		while _ws != null and _ws.get_available_packet_count() > 0:
			var m: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
			if m is Dictionary:
				_from_room(m)                                    # may end the session (close_room)
		if _ws == null:
			return
		_meta()
		for rid in _kick_at.keys():
			if Time.get_ticks_msec() >= int(_kick_at[rid]):
				_kick_at.erase(rid)
				if _peer_of.has(rid):
					_out({"t": "kick", "rid": rid})
		_beat -= dt
		if _beat <= 0.0:
			_beat = beat_every
			_out({"t": "beat"})
		_save_wait += dt
		if _dirty and _save_wait >= save_every:
			_save_now()
	elif st == WebSocketPeer.STATE_CLOSED:
		for p in _rid_of.keys():                             # the room is gone for now: its seats are away
			table.drop(p)
		_peer_of.clear()
		_rid_of.clear()
		if _ws.get_close_code() == 4003:                     # another phone holds the table now
			_ws = null
			status = "not_host"
			status_changed.emit()
			return
		if _ws.get_close_code() == 4002:                     # nobody played for 30 minutes: see play_on
			_ws = null
			status = "asleep"
			status_changed.emit()
			return
		if _ws.get_close_code() == 4004 or _ws.get_close_code() == 4001:
			_ws = null                                       # the room was closed: nothing to come back to
			status = "off"
			status_changed.emit()
			return
		if status != "reconnecting":
			status = "reconnecting"
			status_changed.emit()
		_retry += dt
		if _retry >= redial_after:
			_retry = 0.0
			_dial()
