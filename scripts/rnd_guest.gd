extends Node
## One seat's connection to someone else's table (native app or browser build): a WebSocket that
## keeps knocking. If the phone sleeps, loses Wi-Fi or the host restarts, it reconnects by itself
## and shows its seat key, so the same seat, hero and turn come back with no code to type.

const Client = preload("res://scripts/rnd_client.gd")

signal status_changed

var client: RefCounted = Client.new()
var status := "connecting"                # connecting, online, reconnecting, refused
var refusal := ""
var reconnects := 0
var _ws: WebSocketPeer
var _url := ""
var _was_open := false
var _retry := 0.0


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
		status_changed.emit())
	_dial()


func _dial() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_was_open = false
	_ws.connect_to_url(_url)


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
			client.hello()                                         # with the seat key when we have one
			status_changed.emit()
		while _ws.get_available_packet_count() > 0:
			var msg: Variant = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
			if msg is Dictionary:
				client.on_msg(msg)
	elif st == WebSocketPeer.STATE_CLOSED and status != "refused":
		if status != "reconnecting":
			status = "reconnecting"
			status_changed.emit()
		_retry += dt
		if _retry >= 1.5:
			_retry = 0.0
			reconnects += 1
			_dial()
