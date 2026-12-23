extends Node
## A hosted table on the local network: the Table (the one referee) plus the three doors into it.
##   WebSocket  phones, the DM phone and the TV talk to the table here (plain ws://, LAN only)
##   HTTP       hands the browser build to iPhones / TV browsers (rnd_http.gd)
##   UDP        a once-a-second "table here" card so phones with the app need no code at all
## Peer 0 is the host phone's own seat (signal `local`); it gets no shortcut past the table.

const Http = preload("res://scripts/rnd_http.gd")

signal local(msg: Dictionary)

var table: RefCounted
var relay: Node                           # rnd_relay.gd: seats that dialed in from outside the room (slice 2)
var http: RefCounted = Http.new()
var ws_port := 0
var lan_port := 47474
var device_id := ""
var beacons_sent := 0
var beat_every := 3.0                     # seconds between heartbeats to the phones on the Wi-Fi (rnd_guest.gd listens)
var _beat := 0.0
var _tcp := TCPServer.new()
var _peers: Dictionary = {}               # peer id -> WebSocketPeer
var _next_peer := 1
var _udp := PacketPeerUDP.new()
var _beacon := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # a paused screen must not stall the table


## Start serving `t`. Returns false when no port could be opened (the table still works locally).
func open(t: RefCounted, ws_base: int, http_base: int) -> bool:
	table = t
	table.outbox.connect(_send)
	for p in [ws_base, ws_base + 10, ws_base + 20]:
		if _tcp.listen(p) == OK:
			ws_port = p
			break
	http.start(http_base)
	_udp.set_broadcast_enabled(true)
	return ws_port != 0


func close() -> void:
	_tcp.stop()
	for p in _peers:
		_peers[p].close()
	_peers.clear()
	http.stop()
	table = null


func handle_local(msg: Dictionary) -> void:
	if table != null:
		table.handle(0, msg.duplicate(true))


## A fresh peer number for a seat that comes through another door (the relay).
func alloc_peer() -> int:
	_next_peer += 1
	return _next_peer - 1


func _send(peer: int, msg: Dictionary) -> void:
	if peer == 0:
		local.emit(msg.duplicate(true))
	elif relay != null and relay.owns(peer):
		relay.send(peer, msg)
	elif _peers.has(peer) and _peers[peer].get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peers[peer].send_text(JSON.stringify(msg))


func guests() -> int:
	return _peers.size()


func _process(dt: float) -> void:
	if table == null:
		return
	table.tick(dt)
	while _tcp.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1 << 18
		ws.outbound_buffer_size = 1 << 20
		if ws.accept_stream(_tcp.take_connection()) == OK:
			_peers[_next_peer] = ws
			_next_peer += 1
	for p in _peers.keys():
		var ws: WebSocketPeer = _peers[p]
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var msg: Variant = JSON.parse_string(ws.get_packet().get_string_from_utf8())
				if msg is Dictionary:
					table.handle(p, msg)
		elif st == WebSocketPeer.STATE_CLOSED:
			_peers.erase(p)
			table.drop(p)
	_beat -= dt
	if _beat <= 0.0:
		_beat = beat_every
		for p in _peers:
			_send(p, {"t": "beat"})
	http.poll()
	_beacon -= dt
	if _beacon <= 0.0:
		_beacon = 1.0
		var players := 0
		for s in table.seats:
			if table.seats[s].role == "player":
				players += 1
		var card := JSON.stringify({"g": "rnddnd", "v": 1, "s": table.session, "ws": ws_port, "http": http.port,
			"seats": players, "phase": table.state.phase, "id": device_id})
		for addr in ["255.255.255.255", "127.0.0.1"]:
			_udp.set_dest_address(addr, lan_port)
			_udp.put_packet(card.to_utf8_buffer())
		beacons_sent += 1
