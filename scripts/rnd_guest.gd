extends Node
## One seat's connection to someone else's table (native app or browser build): a WebSocket that
## keeps knocking. If the phone sleeps, loses Wi-Fi or the host restarts, it reconnects by itself
## and shows its seat key, so the same seat, hero and turn come back with no code to type.

const Client = preload("res://scripts/rnd_client.gd")

const QUIET_AFTER := 6.0                    # seconds without a word (heartbeats come every 3) before the host counts as gone

signal status_changed

var client: RefCounted = Client.new()
var status := "connecting"                # connecting, online, reconnecting, refused
var refusal := ""
var reconnects := 0
var _ws: WebSocketPeer
var _url := ""
var _was_open := false
var _retry := 0.0
## Closes that are final: this seat stops knocking and says why (server/lib/relay.mjs has the list).
const OVER := "THIS TABLE IS OVER"
const NO_TABLE := "NO TABLE HAS THAT CODE\nIt may be over. Check the code with your host."
const ASLEEP := "THE TABLE FELL ASLEEP\nJoin again when the host plays on."
const FINAL := {4001: OVER, 4002: ASLEEP, 4004: NO_TABLE}
var direct := false                         # on the host's own Wi-Fi: this seat times the host's silence itself
var _silent := 0.0                          # seconds since the host's last word on an open line
var _lost_at := -1                          # msec when this seat last lost its host (line down, or the room said so)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func start(url: String, role: String, player_name: String, token := "") -> void:
	_url = url
	client.role = role
	client.player_name = player_name
	client.token = token
	client.send.connect(func(m: Dictionary):
		if _ws != null and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			_ws.send_text(JSON.stringify(m)))
	client.refused.connect(func(why: String):
		refusal = why
		status = "refused"
		drop()                                                     # hang up: a refused seat stops knocking
		status_changed.emit())
	_dial()


func _dial() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_was_open = false
	_ws.connect_to_url(_url)


## The line closed. A table that ended, that has no room, or that fell asleep (rnd_relay.gd: 30
## minutes with no play) is not a lost host: this seat stops knocking and never asks to take it over.
## Any other close: knock again.
func hung_up(code: int) -> void:
	if code in FINAL:
		refusal = FINAL[code]
		status = "refused"
		_lost_at = -1
		status_changed.emit()
	elif _lost_at < 0:
		_lost_at = Time.get_ticks_msec()


## Seconds this seat has been without its host (0 while the host answers).
func host_gone_for() -> float:
	return 0.0 if _lost_at < 0 else (Time.get_ticks_msec() - _lost_at) / 1000.0


## One message from the table (or, for a far seat, from its room about the table).
func heard(msg: Dictionary) -> void:
	var t := str(msg.get("t", ""))
	_silent = 0.0
	if t in ["host_away", "host_moved"]:                     # a remote seat: the room says the host is gone
		if _lost_at < 0:
			_lost_at = Time.get_ticks_msec()
	elif t in ["welcome", "view", "beat", "host_awake"]:
		_lost_at = -1
	elif t == "host_back":                                   # a (new) host is listening: hello again, with the key
		client.hello()
	client.on_msg(msg)
	if t == "over":                                          # the ending came just before this: read, so hang up
		hung_up(4001)
		drop()


## A frozen host phone (asleep, app in the background) keeps its line open and just stops talking.
## A host at the same Wi-Fi sends a heartbeat (rnd_host.gd), so its silence is counted here, from the
## moment the line opens; a far seat is told by the room instead. A long frame counts little: it means THIS phone was asleep.
func listen_for(dt: float) -> void:
	if not direct:
		return
	_silent += minf(dt, 0.5)
	if _silent >= QUIET_AFTER and _lost_at < 0:
		_lost_at = Time.get_ticks_msec()


## Cut the line (the bot uses this to stand in for a phone that fell asleep).
func drop() -> void:
	if _ws != null:
		_ws.close()


func stop() -> void:
	status = "refused"                           # stops the knocking
	drop()


func _process(dt: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			status = "online"
			_lost_at = -1
			_silent = 0.0
			client.hello()                                         # with the seat key when we have one
			status_changed.emit()
		while _ws.get_available_packet_count() > 0:
			var msg: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
			if msg is Dictionary:
				heard(msg)
		listen_for(dt)
	elif st == WebSocketPeer.STATE_CLOSED and status != "refused":
		hung_up(_ws.get_close_code())
		if status == "refused":
			return
		if status != "reconnecting":
			status = "reconnecting"
			status_changed.emit()
		_retry += dt
		if _retry >= 1.5:
			_retry = 0.0
			reconnects += 1
			_dial()
