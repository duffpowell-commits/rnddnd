extends RefCounted
## A very small web server inside the host phone. It hands the browser build of this same game
## (the files in res://webclient/, put there by CI) to any phone on the host's network, so an
## iPhone or a TV browser can join with nothing installed and no internet: scan, load, play.
## Read-only: GET and HEAD of files in one folder, nothing else. Not a general web server.

const TYPES := {"html": "text/html; charset=utf-8", "js": "application/javascript", "wasm": "application/wasm",
	"pck": "application/octet-stream", "png": "image/png", "svg": "image/svg+xml", "json": "application/json",
	"ico": "image/x-icon", "css": "text/css"}
const CHUNK := 65536

var root := "res://webclient"
var port := 0
var served := 0                              # finished responses (tests and the lobby read it)
var _tcp := TCPServer.new()
var _conns: Array = []                       # {peer, buf, out, at, t}
var _cache: Dictionary = {}


func start(p: int) -> bool:
	for tryp in [p, p + 10, p + 20]:
		if _tcp.listen(tryp) == OK:
			port = tryp
			return true
	return false


func stop() -> void:
	_tcp.stop()
	_conns.clear()
	_cache.clear()


## True when this build carries the browser client (CI builds do; the editor does not).
func has_client() -> bool:
	return FileAccess.file_exists(root + "/index.html")


func poll() -> void:
	while _tcp.is_connection_available():
		var s := _tcp.take_connection()
		s.set_no_delay(true)
		_conns.append({"peer": s, "buf": PackedByteArray(), "out": PackedByteArray(), "at": 0, "t": Time.get_ticks_msec()})
	for c in _conns.duplicate():
		var s: StreamPeerTCP = c.peer
		s.poll()
		if s.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - int(c.t) > 60000:
			_conns.erase(c)
			continue
		if c.out.is_empty():
			var n := s.get_available_bytes()
			if n > 0:
				var grown: PackedByteArray = c.buf
				grown.append_array(s.get_partial_data(n)[1])
				c.buf = grown
			var head: String = c.buf.get_string_from_utf8()
			if "\r\n\r\n" in head:
				c.out = _respond(head)
			elif c.buf.size() > 16384:
				_conns.erase(c)
				s.disconnect_from_host()
		else:
			var end := mini(int(c.at) + CHUNK, c.out.size())
			var res: Array = s.put_partial_data(c.out.slice(int(c.at), end))
			if res[0] != OK:
				_conns.erase(c)
				continue
			c.at = int(c.at) + int(res[1])
			c.t = Time.get_ticks_msec()
			if int(c.at) >= c.out.size():
				served += 1
				s.disconnect_from_host()
				_conns.erase(c)


func _respond(head: String) -> PackedByteArray:
	var line := head.get_slice("\r\n", 0).split(" ")
	if line.size() < 2 or not line[0] in ["GET", "HEAD"]:
		return _plain(405, "Method not allowed")
	var path := line[1].get_slice("?", 0).uri_decode()
	if path == "/" or path == "":
		path = "/index.html"
	if ".." in path or "\\" in path or not path.begins_with("/"):
		return _plain(400, "Bad path")
	var file := root + path
	if not _cache.has(file):
		if FileAccess.file_exists(file):
			_cache[file] = FileAccess.get_file_as_bytes(file)
		elif path in ["/index.png", "/index.icon.png", "/index.apple-touch-icon.png"] and ResourceLoader.exists(file, "Texture2D"):
			# The APK keeps these three browser images as imported textures only.
			var texture := ResourceLoader.load(file, "Texture2D") as Texture2D
			var image := texture.get_image() if texture != null else null
			if image == null or image.is_empty() or (image.is_compressed() and image.decompress() != OK):
				return _plain(404, "Not found")
			_cache[file] = image.save_png_to_buffer()
		elif not has_client():
			return _plain(503, "This build of the game does not carry the browser client. Use a build from CI (the APK does).")
		else:
			return _plain(404, "Not found")
	var body: PackedByteArray = _cache[file]
	var out := ("HTTP/1.1 200 OK\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n"
		% [TYPES.get(path.get_extension().to_lower(), "application/octet-stream"), body.size()]).to_utf8_buffer()
	if line[0] == "GET":
		out.append_array(body)
	return out


func _plain(code: int, text: String) -> PackedByteArray:
	var body := text.to_utf8_buffer()
	var out := ("HTTP/1.1 %d X\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, body.size()]).to_utf8_buffer()
	out.append_array(body)
	return out
