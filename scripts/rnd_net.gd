extends Node
## Autoload "Net": everything between the screens and the table.
##   solo   the table runs in this app, no network at all (works in airplane mode)
##   host   the table runs in this app AND listens on the local network for phones, the DM and the TV
##   guest  this app is one seat at someone else's table (native app or the browser build)
## The host never needs the internet: guests reach it over whatever local network the phones share.
## HOST NETWORK (Duff's call, Dec 20 2026 11:46 CT): GDScript only, no native plugin, so the game
## cannot switch a hotspot on by itself. The host turns on the phone's own hotspot; `HostNetwork`
## below is the one place that knows that, so a later build can swap in a real "create network".

const Rules = preload("res://scripts/rnd_rules.gd")
const Table = preload("res://scripts/rnd_table.gd")
const Client = preload("res://scripts/rnd_client.gd")
const Host = preload("res://scripts/rnd_host.gd")
const Guest = preload("res://scripts/rnd_guest.gd")
const Election = preload("res://scripts/rnd_election.gd")
const Narrator = preload("res://scripts/rnd_narrator.gd")
const Relay = preload("res://scripts/rnd_relay.gd")
const Growth = preload("res://scripts/rnd_growth.gd")

const HTTP_PORT := 8377
const WS_PORT := 8378
const LAN_PORT := 47474
const NET_FILE := "user://table_net.cfg"
## Where the robot-DM server lives (server/dm_server.mjs). Empty = no server: the robot DM speaks
## its authored lines and nothing leaves the phone. DECLARED PLACEHOLDER: empty until Duff picks a
## provider and a place to run the server. The AI key is never here: only the server has it.
const DM_URL_SETTING := "rnddnd/dm_server_url"
const DM_PASS_SETTING := "rnddnd/dm_table_pass"
## Gameplay numbers with live sliders (DEV MENU -> TUNE). Copied into a table when it opens.
const TUNE := {"move_tiles": [2.0, 8.0], "sight": [4.0, 14.0], "pc_hp": [4.0, 30.0], "pc_hit": [0.0, 10.0],
	"minion_hp": [2.0, 30.0], "warrior_hp": [2.0, 40.0], "chest_dc": [2.0, 20.0], "mob_delay": [0.2, 3.0],
	"tough_hp_pct": [0.0, 10.0],
	"dm_wait": [1.0, 8.0], "claim_after": [2.0, 30.0], "away_pass": [10.0, 180.0]}
## Said to the table when another phone took it over (slice 2: the host phone died).
const MOVED_LINE := "The table moved to %s's phone."
const MOVED_LINE_NONAME := "The table moved to another phone."

signal status_changed
signal seek_done(result: Dictionary)

var move_tiles := 4.0
var sight := 9.0
var pc_hp := 12.0
var pc_hit := 4.0
var minion_hp := 7.0
var warrior_hp := 12.0
var chest_dc := 12.0
var tough_hp_pct := float(Rules.DEFAULT_CFG.tough_hp_pct)          # the cellar's answer to a grown party, per step of growth and per hero
var mob_delay := 1.1
var dm_wait := 3.5                        # seconds the table waits for a live line before the authored one is used
var away_pass := 60.0                     # seconds a robot-DM table waits for a gone phone on its turn
var claim_after := 8.0                    # seconds without the host before an app phone asks to take over
var dm_url := ""                          # robot-DM server address; "" = authored lines only
var dm_pass := ""
var next_seed := 0                        # tests and the bot set this for a repeatable table; 0 = roll a fresh one

var mode := ""
var table: RefCounted
var client: RefCounted = Client.new()
var status := ""                          # "", "connecting", "online", "reconnecting", "refused"
var refusal := ""
var my_role := "player"
var host: Node                            # rnd_host.gd while this phone hosts
var guest: Node                           # rnd_guest.gd while this phone is a seat at another table
var relay: Node                           # rnd_relay.gd while this phone hosts and the server is reachable
var invites: bool:                        # remote invites (Duff's lock: on in the lobby, one tap off); kept with the table
	get: return table == null or table.invites
var beat_every := 3.0                     # seconds between the host's heartbeats (the bot shortens this)
var remote_code := ""                     # this seat came in through the server, at this table code
var remote_base := ""
var lan_ip_override := ""                 # autoplay only: pretend this is the phone's Wi-Fi address
var took_over := 0                        # times this phone took a table over (tests, bug reports)
var _claim_ws: WebSocketPeer
var _claim_open := false
var _claim_code := ""
var _claim_who := {}                      # what the claim says first: the takeover key and this seat's proof
var _claim_cool := 0.0
var lan_port := LAN_PORT
var device_id := ""
var tables: Dictionary = {}               # session -> {ip, ws, http, seats, phase, session, at} seen on the LAN

var _udp_out: PacketPeerUDP
var _udp_in: PacketPeerUDP
var _beacon := 0.0
var _seek_left := 0.0
var _cands: Dictionary = {}
var _seek_tv := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # a paused screen must not stall the table
	add_to_group("tunable")
	device_id = "%08x%04x" % [randi(), Time.get_ticks_usec() & 0xffff]
	dm_url = url_for_build(str(ProjectSettings.get_setting(DM_URL_SETTING, "")), OS.has_feature("template"))
	dm_pass = str(ProjectSettings.get_setting(DM_PASS_SETTING, ""))
	var dm: Node = get_node_or_null("/root/DebugMenu")
	if dm != null and dm.has_method("apply_tune"):
		dm.apply_tune(self)


## The live robot-DM server is reached only from an exported build (the phone APK, the web build):
## the editor, the rule tests and the CI autoplay bot run from source and never call it, so they
## never spend Duff's $5 whatever the setting says. Autoplay points at its own local mock server.
static func url_for_build(setting: String, exported: bool) -> String:
	var u := setting.strip_edges()
	return u if exported and u.begins_with("https://") else ""


func _seed() -> int:
	var sd := next_seed if next_seed != 0 else int(randi())
	next_seed = 0
	return sd


func cfg() -> Dictionary:
	return {"move_tiles": int(round(move_tiles)), "sight": int(round(sight)), "pc_hp": int(round(pc_hp)),
		"pc_hit": int(round(pc_hit)), "minion_hp": int(round(minion_hp)), "warrior_hp": int(round(warrior_hp)),
		"chest_dc": int(round(chest_dc)), "tough_hp_pct": int(round(tough_hp_pct))}


# ---------------------------------------------------------------- starting and stopping

func stop() -> void:
	mode = ""
	status = ""
	refusal = ""
	if table != null:
		table.close()                                              # late lines from the DM server stay with the old table
	table = null
	if host != null:
		host.close()
		host.queue_free()
	host = null
	if guest != null:
		guest.stop()
		guest.queue_free()
	guest = null
	if relay != null:
		relay.stop()
		relay.queue_free()
	relay = null
	if _claim_ws != null:
		_claim_ws.close()
	_claim_ws = null
	_claim_cool = 0.0                                              # a "no" from one table says nothing about the next
	remote_code = ""
	lan_listen(false)
	_seek_left = 0.0
	client = Client.new()


func start_solo(persona: String, player_name := "") -> void:
	stop()
	mode = "solo"
	my_role = "player"
	_open_table(Table.open(_seed(), cfg(), true))
	_seat_me("player", player_name)
	client.act({"t": "persona", "persona": persona})
	status = "online"
	status_changed.emit()


## Open a table on this phone. `role` is this phone's own seat: "player" or "dm" (never "tv":
## the table screen is a window, not the referee).
func start_host(role: String, player_name := "") -> bool:
	stop()
	mode = "host"
	my_role = "dm" if role == "dm" else "player"
	_open_table(Table.open(_seed(), cfg(), false))
	var ok := _serve()
	_start_relay()
	_seat_me(my_role, player_name)
	publish()
	status = "online"
	status_changed.emit()
	return ok


## Put the join codes where every seat (and so the TV) can show them.
func publish() -> void:
	if table == null or mode != "host":
		return
	var card: Dictionary = HostNetwork.load_card()
	table.public = {"url": join_url() if host != null and host.http.has_client() else "",
		"wifi": HostNetwork.wifi_text(str(card.ssid), str(card.pass)), "ssid": str(card.ssid)}
	if relay != null and relay.online() and invites:
		table.public["remote"] = Relay.play_url(relay.base, relay.code)
		table.public["code"] = str(relay.code)
	table.refresh()


## The server address the relay and remote seats use ("" = no server: Wi-Fi only).
func server_base() -> String:
	return dm_url.strip_edges().trim_suffix("/")


## Remote invites on or off (the lobby's one tap). Seats already at the table keep their seats.
func set_invites(on: bool) -> void:
	if table == null:
		return
	table.invites = on
	if relay != null:
		relay.set_invites(on)
	publish()


# ---------------------------------------------------------------- remote play: the host's room

func _start_relay(room_code := "", room_key := "") -> void:
	if server_base() == "" or host == null or table == null:
		return
	var heir := str(table.remote.get("heir", ""))
	if heir == "":
		heir = Crypto.new().generate_random_bytes(18).hex_encode()  # a fresh heir key, never from the dice
	relay = Relay.new()
	relay.name = "TableRelay"
	relay.table_pass = dm_pass
	relay.beat_every = beat_every
	add_child(relay)
	host.relay = relay
	relay.opened.connect(func(c: String):
		if table != null:
			table.remote = {"code": c, "heir": heir}
			_checkpoint()
			publish())
	relay.status_changed.connect(_on_relay_status)
	relay.start(server_base(), table, host, room_code, room_key, heir)


func _on_relay_status() -> void:
	if relay != null and relay.status == "not_host" and mode == "host":
		# Another phone took this table over while this one was away: sit back down as a seat.
		var tok := str(client.token)
		var who := str(client.player_name)
		var code := str(relay.code)
		var base := server_base()
		var save: Node = get_node_or_null("/root/Save")
		if save != null:
			save.clear()
		join_remote(code, my_role, who, base, tok)
		return
	if relay != null and relay.status == "asleep":
		publish()                                                  # the lobby stops showing a code that lets nobody in
	status_changed.emit()


## Bring back a saved table (solo or hosted) after the app was closed: same session, same seats.
func resume(saved: Dictionary) -> bool:
	stop()
	var snap: Variant = JSON.to_native(saved.get("table", {}))
	if not snap is Dictionary or not snap.has("state"):
		return false
	mode = str(saved.get("mode", "solo"))
	my_role = str(saved.get("my_role", "player"))
	_open_table(Table.restore(snap))
	if mode == "host":
		_serve()
		var rr: Dictionary = saved.get("relay", {})
		if not rr.is_empty():
			_start_relay(str(rr.get("code", "")), str(rr.get("key", "")))
	client.token = str(saved.get("my_token", ""))
	_seat_me(my_role, str(saved.get("my_name", "")))
	publish()
	status = "online"
	status_changed.emit()
	return client.seat != ""


func _open_table(t: RefCounted) -> void:
	table = t
	table.mob_delay = mob_delay
	if dm_url != "":
		var live := Narrator.Remote.new()
		live.table = str(table.session)
		live.transport = _dm_ask
		live.on_budget = table.on_ai_budget
		table.narrator.use(live)
	table.changed.connect(_checkpoint)
	if mode == "solo":
		table.outbox.connect(func(peer: int, msg: Dictionary):
			if peer == 0:
				client.on_msg(msg.duplicate(true)))


func _serve() -> bool:
	host = Host.new()
	host.name = "TableHost"
	host.lan_port = lan_port
	host.device_id = device_id
	host.beat_every = beat_every
	add_child(host)
	host.local.connect(func(msg: Dictionary): client.on_msg(msg))
	return host.open(table, WS_PORT, HTTP_PORT)


func _seat_me(role: String, player_name: String) -> void:
	client.role = role
	client.player_name = player_name
	_own_heroes(client)
	client.send.connect(func(m: Dictionary):
		if table != null:
			table.handle(0, m.duplicate(true)))
	client.hello()


## This phone's heroes: told to the table when the player sits down, kept when a night ends. They live in
## Save's profile, which a finished run never clears.
func _own_heroes(c: RefCounted) -> void:
	var save: Node = get_node_or_null("/root/Save")
	if save == null:
		return
	c.heroes = Growth.clean(save.read_profile().get("heroes", {}), Growth.MOVES.keys())
	c.grew.connect(keep_hero)


func keep_hero(cls: String, record: Dictionary) -> void:
	var save: Node = get_node_or_null("/root/Save")
	if save == null or not Growth.MOVES.has(cls):
		return
	var profile: Dictionary = save.read_profile()
	var all := Growth.clean(profile.get("heroes", {}), Growth.MOVES.keys())
	var now := Growth.merge(all.get(cls, {}), record)
	if all.has(cls) and all[cls] == now:                          # the same night, heard again
		return
	all[cls] = now
	profile["heroes"] = all
	save.write_profile(profile)


func _checkpoint() -> void:
	var save: Node = get_node_or_null("/root/Save")
	if save == null or table == null:
		return
	if table.state.phase == "ended":
		save.clear()
		if relay != null and relay.status == "online":
			relay.close_room()                                     # the room forgets the table and its checkpoint
	elif table.state.phase != "lobby":
		var w := {"mode": mode, "my_role": my_role, "my_token": client.token, "my_name": client.player_name,
			"round": int(table.state.round), "table": JSON.from_native(table.snapshot())}
		if relay != null and str(relay.code) != "":
			w["relay"] = {"code": str(relay.code), "key": str(relay.key)}
		save.write(w)


## Join a table as a guest. `session` lets this device find its old seat key (rejoin).
func join(ip: String, port: int, role: String, player_name: String, session := "") -> void:
	_join_url("ws://%s:%d" % [ip, port], role, player_name, Client.recall(session, role), true, session)


## Join a table from anywhere, through the server, by its 6-letter code (slice 2).
func join_remote(code: String, role: String, player_name: String, base := "", token := "") -> void:
	var b := base if base != "" else server_base()
	var c := code.strip_edges().to_lower()
	var tok := token if token != "" else Client.recall("code:" + c, role)
	_join_url(Relay.seat_url(b, c), role, player_name, tok)
	remote_code = c
	remote_base = b
	client.alias = "code:" + c
	if tok != "":
		Client.remember("code:" + c, role, tok)


func _join_url(url: String, role: String, player_name: String, token: String, direct := false, session := "") -> void:
	stop()
	mode = "guest"
	my_role = role
	guest = Guest.new()
	guest.name = "TableGuest"
	guest.direct = direct
	add_child(guest)
	client = guest.client
	client.session = session  # Carry the local link through the first hello and every retry.
	status = "connecting"
	guest.status_changed.connect(func():
		status = guest.status
		refusal = guest.refusal
		status_changed.emit())
	_own_heroes(client)
	guest.start(url, role, player_name, token)
	status_changed.emit()


# ---------------------------------------------------------------- host handoff (slice 2)

## How this phone may take its table over, {code, heir}: what its host last told it, or, when the
## player joined again by the code and no host is there to say it, what this phone kept from before.
func heir_card() -> Dictionary:
	var told: Variant = client.view.get("heir", {})
	if told is Dictionary and not told.is_empty():
		return told
	var kept := Client.recall("heir:" + remote_code, my_role) if remote_code != "" else ""
	# It was given to one seat: only that seat, with its own key and role, may use it.
	if str(client.token) == "" or str(client.token) != Client.recall("code:" + remote_code, my_role):
		kept = ""
	return {} if kept == "" else {"code": remote_code, "heir": kept}

## This seat has lost its host for a while: ask the table's room whether this phone should take
## the table over. The room waits for 20 s of host silence and picks the strongest phone that asked
## (server/lib/relay.mjs), so every phone can ask without a vote.
func _start_claim(heir: Dictionary) -> void:
	var me := Election.me(device_id, my_role == "tv")
	_claim_code = str(heir.get("code", ""))
	_claim_ws = WebSocketPeer.new()
	_claim_open = false
	_claim_who = claim_who(heir, Election.score(me))
	if _claim_ws.connect_to_url(claim_url(_claim_code)) != OK:
		_claim_ws = null
		_claim_cool = 10.0


func claim_url(code: String) -> String:
	return "%s/v1/table/%s?as=claim" % [Relay.ws_base(server_base()), code]


## The first thing a claim says. The takeover key and the seat proof go here and never in the URL,
## which ends up in logs.
func claim_who(heir: Dictionary, score: int) -> Dictionary:
	return {"t": "who", "heir": str(heir.get("heir", "")), "seat": Table.seat_proof(my_role, str(client.token)),
		"id": device_id, "score": score, "name": str(client.player_name)}


func _claim_tick() -> void:
	_claim_ws.poll()
	var st := _claim_ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN and not _claim_open:
		_claim_open = true
		_claim_ws.send_text(JSON.stringify(_claim_who))
	while _claim_ws.get_available_packet_count() > 0:
		var m: Variant = JSON.parse_string(_claim_ws.get_packet().get_string_from_utf8())
		if not m is Dictionary:
			continue
		match str(m.get("t", "")):
			"offer":
				_claim_ws.send_text(JSON.stringify({"t": "take"}))     # still here: the room knows this phone's seat is in its checkpoint
			"you_host":
				_claim_ws.close()
				_claim_ws = null
				_take_over(str(m.get("data", "")), str(m.get("key", "")), str(m.get("code", _claim_code)))
				return
			"host_here", "host_moved", "no_save", "not_yours":
				_claim_ws.close()
				_claim_done(true)
				return
	if st == WebSocketPeer.STATE_CLOSED:
		if _claim_ws.get_close_code() in [4001, 4003, 4004]:    # no heir, or no such table any more
			_claim_done(false, 1e9)
		elif _claim_ws.get_close_code() == 4002:                # asleep: its own host is still there
			_claim_done(false, 60.0)
		else:
			_claim_done(false)


## The claim is over without this phone hosting. A phone on the Wi-Fi whose host vanished from
## the Wi-Fi sits back down through the server instead, with its own seat key.
func _claim_done(switch: bool, cool := 10.0) -> void:
	_claim_ws = null
	_claim_cool = cool
	if switch and mode == "guest" and remote_code == "" and _claim_code != "":
		join_remote(_claim_code, my_role, str(client.player_name), server_base(), str(client.token))
		_claim_cool = cool                                         # joining starts it over; this answer still counts


## The table in a checkpoint, if this phone has a seat at it (its key AND role, as at the table's own
## door). A phone with no seat there would host a table where its player isn't sitting.
func table_for(snap: Variant, token: String, role: String) -> RefCounted:
	if not snap is Dictionary or not snap.has("state"):
		return null
	var t: RefCounted = Table.restore(snap)
	return t if t.seat_by_key(token, role) != "" else null


func _take_over(data: String, room_key: String, room_code: String) -> void:
	var parsed: Variant = JSON.parse_string(data)
	var tok := str(client.token)
	var mine := table_for(JSON.to_native(parsed) if parsed != null else null, tok, my_role)
	if mine == null:                                              # the room checks this first: only a broken checkpoint gets here
		_claim_done(true, 1e9)
		return
	var who := str(client.player_name)
	var role := my_role
	stop()
	mode = "host"
	my_role = role
	_open_table(mine)
	_serve()
	_start_relay(room_code, room_key)
	client.token = tok
	_seat_me(my_role, who)
	Rules.say(table.state, "all", "sys", "dm", MOVED_LINE % who if who != "" else MOVED_LINE_NONAME)
	table.refresh()
	_checkpoint()
	publish()
	took_over += 1
	status = "online"
	status_changed.emit()


# ---------------------------------------------------------------- the robot DM's line to its server

## One question to the robot-DM server. `done.call(code, answer)`: the HTTP status and the parsed
## JSON, or (0, {}) when nothing usable came back within `dm_wait` seconds. Only the phone that
## runs the table ever calls this; guests, the TV and the DM phone never talk to the server.
func _dm_ask(body: Dictionary, done: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = dm_wait
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, raw: PackedByteArray):
		req.queue_free()
		var answer: Variant = JSON.parse_string(raw.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
		done.call(code if result == HTTPRequest.RESULT_SUCCESS else 0, answer if answer is Dictionary else {}))
	var headers := PackedStringArray(["content-type: application/json"])
	if dm_pass != "":
		headers.append("x-table-pass: " + dm_pass)
	if req.request(dm_url.trim_suffix("/") + "/v1/narrate", headers, HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		req.queue_free()
		done.call(0, {})


# ---------------------------------------------------------------- every frame

func _process(dt: float) -> void:
	if table != null:
		table.mob_delay = mob_delay
		table.away_pass = away_pass
		if mode == "solo":
			table.tick(dt)                                         # a hosted table is ticked by its host node
	if _udp_in != null:
		_lan_listen()
	if _seek_left > 0.0:
		_seek_tick(dt)
	if _claim_ws != null:
		_claim_tick()
	elif mode == "guest" and guest != null and my_role != "tv" and server_base() != "":
		_claim_cool -= dt
		if _claim_cool <= 0.0 and guest.host_gone_for() >= claim_after:
			var heir := heir_card()
			if not heir.is_empty():
				_start_claim(heir)


# ---------------------------------------------------------------- finding a table on the local network

## Addresses guests can use to reach this phone, best guess first (hotspot and Wi-Fi ranges).
func my_addresses() -> Array[String]:
	var out: Array[String] = []
	if lan_ip_override != "":                                  # the bot's stand-in for a box with no Wi-Fi
		out.append(lan_ip_override)
		return out
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)):
			out.append(a)
	out.sort_custom(func(p: String, q: String): return p.begins_with("192.168.") and not q.begins_with("192.168."))
	return out


func join_url() -> String:
	var ips := my_addresses()
	if table == null or host == null or ips.is_empty() or host.http.port <= 0 or host.ws_port <= 0:
		return ""
	return "http://%s:%d/?s=%s&w=%d" % [ips[0], host.http.port, table.session, host.ws_port]


func lan_listen(on: bool) -> void:
	if on and _udp_in == null:
		_udp_in = PacketPeerUDP.new()
		if _udp_in.bind(lan_port) != OK:
			_udp_in = null
	elif not on and _udp_in != null:
		_udp_in.close()
		_udp_in = null


func _lan_listen() -> void:
	while _udp_in.get_available_packet_count() > 0:
		var raw := _udp_in.get_packet()
		var ip := _udp_in.get_packet_ip()
		var msg: Variant = JSON.parse_string(raw.get_string_from_utf8())
		if not msg is Dictionary or str(msg.get("g", "")) != "rnddnd":
			continue
		if msg.has("cand"):
			var c: Variant = msg.cand
			if c is Dictionary and c.has("id"):
				_cands[str(c.id)] = c
		elif msg.has("s") and str(msg.get("id", "")) != device_id:
			tables[str(msg.s)] = {"ip": ip, "ws": int(msg.get("ws", WS_PORT)), "http": int(msg.get("http", 0)),
				"seats": int(msg.get("seats", 0)), "phase": str(msg.get("phase", "")), "session": str(msg.s),
				"at": Time.get_ticks_msec()}


## PLAY WITH FRIENDS on a native phone: look for a table for a moment; if there is none, the
## strongest phone that is looking hosts and the others find it. Emits seek_done with
## {"join": table} or {"host": true}. `tv` = this device only wants to be the table screen.
func seek(tv := false, seconds := 2.5) -> void:
	tables.clear()
	_cands.clear()
	_seek_tv = tv
	_cands[device_id] = Election.me(device_id, tv)
	lan_listen(true)
	if _udp_out == null:
		_udp_out = PacketPeerUDP.new()
		_udp_out.set_broadcast_enabled(true)
	_seek_left = seconds
	_beacon = 0.0


func _seek_tick(dt: float) -> void:
	_seek_left -= dt
	_beacon -= dt
	if _beacon <= 0.0:
		_beacon = 0.4
		var card := JSON.stringify({"g": "rnddnd", "cand": _cands[device_id]})
		for addr in ["255.255.255.255", "127.0.0.1"]:
			_udp_out.set_dest_address(addr, lan_port)
			_udp_out.put_packet(card.to_utf8_buffer())
	if not tables.is_empty():
		_seek_left = 0.0
		seek_done.emit({"join": tables.values()[0]})
	elif _seek_left <= 0.0:
		var winner := Election.pick(_cands.values())
		if winner == device_id:
			seek_done.emit({"host": true})
		elif winner == "":
			seek_done.emit({"none": true})
		else:
			_cands = {device_id: _cands[device_id]}                # the stronger phone is opening: wait for it
			_seek_left = 3.0


# ---------------------------------------------------------------- the host's network card (QR 1)

## What the lobby needs to draw the Wi-Fi code. The host types the hotspot's name and password once
## (kept on this phone only); the game cannot read them or switch the hotspot on (GDScript only).
class HostNetwork:
	static func load_card() -> Dictionary:
		var c := ConfigFile.new()
		c.load(NET_FILE)
		return {"ssid": str(c.get_value("wifi", "ssid", "")), "pass": str(c.get_value("wifi", "pass", ""))}

	static func save_card(ssid: String, password: String) -> void:
		var c := ConfigFile.new()
		c.set_value("wifi", "ssid", ssid)
		c.set_value("wifi", "pass", password)
		c.save(NET_FILE)

	## The text a phone camera understands as "join this Wi-Fi".
	static func wifi_text(ssid: String, password: String) -> String:
		if ssid == "":
			return ""
		var esc := func(s: String) -> String:
			return s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace(":", "\\:").replace("\"", "\\\"")
		if password == "":
			return "WIFI:T:nopass;S:%s;;" % esc.call(ssid)
		return "WIFI:T:WPA;S:%s;P:%s;;" % [esc.call(ssid), esc.call(password)]
