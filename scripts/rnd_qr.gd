extends RefCounted
## QR code maker (byte mode, error level M, versions 1-10: up to 213 bytes). Pure GDScript, no
## plugin, so the host phone can draw the join codes offline. `encode(text)` returns the modules as
## an Array of PackedByteArray rows (1 = dark); `texture(text)` gives a crisp ImageTexture with the
## 4-module quiet zone scanners need. tests/run_tests.gd checks it against reference matrices.

# Per version 1..10 at level M: [total codewords, ec codewords per block, blocks g1, data per g1 block, blocks g2, data per g2 block]
const SPEC := [
	[26, 10, 1, 16, 0, 0], [44, 16, 1, 28, 0, 0], [70, 26, 1, 44, 0, 0], [100, 18, 2, 32, 0, 0],
	[134, 24, 2, 43, 0, 0], [172, 16, 4, 27, 0, 0], [196, 18, 4, 31, 0, 0], [242, 22, 2, 38, 2, 39],
	[292, 22, 3, 36, 2, 37], [346, 26, 4, 43, 1, 44]]
const ALIGN := [[], [6, 18], [6, 22], [6, 26], [6, 30], [6, 34], [6, 22, 38], [6, 24, 42], [6, 26, 46], [6, 28, 50]]

static var _exp := PackedInt32Array()
static var _log := PackedInt32Array()


static func _gf_init() -> void:
	if _exp.size() > 0:
		return
	_exp.resize(512)
	_log.resize(256)
	var x := 1
	for i in 255:
		_exp[i] = x
		_log[x] = i
		x <<= 1
		if x & 0x100:
			x ^= 0x11d
	for i in range(255, 512):
		_exp[i] = _exp[i - 255]


static func _mul(a: int, b: int) -> int:
	return 0 if a == 0 or b == 0 else _exp[_log[a] + _log[b]]


## Reed-Solomon remainder: `n` error-correction bytes for `data`.
static func _rs(data: PackedByteArray, n: int) -> PackedByteArray:
	_gf_init()
	var gen := PackedInt32Array([1])
	for i in n:
		var nxt := PackedInt32Array()
		nxt.resize(gen.size() + 1)
		for j in gen.size():
			nxt[j] ^= _mul(gen[j], 1)
			nxt[j + 1] ^= _mul(gen[j], _exp[i])
		gen = nxt
	var rem := PackedByteArray()
	rem.resize(n)
	for b in data:
		var f: int = b ^ rem[0]
		for k in n - 1:
			rem[k] = rem[k + 1] ^ _mul(gen[k + 1], f)
		rem[n - 1] = _mul(gen[n], f)
	return rem


## Smallest version (1-10) whose level-M capacity holds `n` bytes, or 0 when it is too long.
static func version_for(n: int) -> int:
	for v in range(1, 11):
		var s: Array = SPEC[v - 1]
		var cap: int = s[2] * s[3] + s[4] * s[5]
		var need := 4 + (8 if v < 10 else 16) + 8 * n          # mode + count + data bits
		if need <= cap * 8:
			return v
	return 0


## Modules for `text` (UTF-8 bytes). `mask` -1 picks the lowest-penalty mask like a normal encoder.
## Returns [] when the text does not fit in version 10.
static func encode(text: String, mask: int = -1) -> Array:
	var bytes := text.to_utf8_buffer()
	var v := version_for(bytes.size())
	if v == 0:
		return []
	var s: Array = SPEC[v - 1]
	var cap: int = s[2] * s[3] + s[4] * s[5]
	var bits := PackedByteArray()
	_push(bits, 4, 4)                                           # byte mode
	_push(bits, bytes.size(), 8 if v < 10 else 16)
	for b in bytes:
		_push(bits, b, 8)
	for i in mini(4, cap * 8 - bits.size()):
		bits.append(0)
	while bits.size() % 8 != 0:
		bits.append(0)
	var data := PackedByteArray()
	for i in range(0, bits.size(), 8):
		var x := 0
		for k in 8:
			x = (x << 1) | bits[i + k]
		data.append(x)
	var pad := 0
	while data.size() < cap:
		data.append(0xEC if pad % 2 == 0 else 0x11)
		pad += 1
	# Split into blocks, add error correction, interleave.
	var blocks: Array = []
	var ecs: Array = []
	var at := 0
	for g in 2:
		for i in int(s[2 + g * 2]):
			var blen: int = s[3 + g * 2]
			var blk := data.slice(at, at + blen)
			at += blen
			blocks.append(blk)
			ecs.append(_rs(blk, s[1]))
	var out := PackedByteArray()
	for i in maxi(int(s[3]), int(s[5])):
		for blk in blocks:
			if i < blk.size():
				out.append(blk[i])
	for i in int(s[1]):
		for e in ecs:
			out.append(e[i])
	# Matrix: function patterns first, then data in the zigzag, then the best mask.
	var n := 17 + 4 * v
	var m: Array = []
	var fn: Array = []
	for y in n:
		var r := PackedByteArray()
		r.resize(n)
		m.append(r)
		var f := PackedByteArray()
		f.resize(n)
		fn.append(f)
	for p in [[0, 0], [n - 7, 0], [0, n - 7]]:
		for dy in range(-1, 8):
			for dx in range(-1, 8):
				var x: int = p[0] + dx
				var y: int = p[1] + dy
				if x < 0 or y < 0 or x >= n or y >= n:
					continue
				var ring := maxi(absi(dx - 3), absi(dy - 3))
				_put(m, fn, x, y, 1 if ring <= 1 or ring == 3 else 0)
	for i in range(8, n - 8):
		_put(m, fn, i, 6, 1 if i % 2 == 0 else 0)
		_put(m, fn, 6, i, 1 if i % 2 == 0 else 0)
	var al: Array = ALIGN[v - 1]
	for ay in al:
		for ax in al:
			if (ax == 6 and ay == 6) or (ax == 6 and ay == al[-1]) or (ax == al[-1] and ay == 6):
				continue                                             # the three finder corners
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					_put(m, fn, ax + dx, ay + dy, 1 if maxi(absi(dx), absi(dy)) != 1 else 0)
	_put(m, fn, 8, n - 8, 1)                                     # the dark module
	for i in 9:                                                  # reserve format areas
		fn[8][i] = 1
		fn[i][8] = 1
	for i in 8:
		fn[8][n - 1 - i] = 1
		fn[n - 1 - i][8] = 1
	if v >= 7:
		var vb := _bch(v, 0x1f25, 12, 6)
		for i in 18:
			var bit := (vb >> i) & 1
			_put(m, fn, i / 3, n - 11 + i % 3, bit)
			_put(m, fn, n - 11 + i % 3, i / 3, bit)
	var stream := PackedByteArray()
	for b in out:
		_push(stream, b, 8)
	var idx := 0
	var x2 := n - 1
	var up := true
	while x2 > 0:
		if x2 == 6:
			x2 -= 1
		for i in n:
			var y2 := n - 1 - i if up else i
			for dx in 2:
				var xx := x2 - dx
				if fn[y2][xx]:
					continue
				m[y2][xx] = stream[idx] if idx < stream.size() else 0
				idx += 1
		up = not up
		x2 -= 2
	var best: Array = []
	var best_pen := -1
	for k in (range(8) if mask < 0 else [mask]):
		var c: Array = []
		for y in n:
			var row: PackedByteArray = m[y].duplicate()
			for x in n:
				if not fn[y][x] and _mask(k, x, y):
					row[x] ^= 1
			c.append(row)
		_format(c, n, k)
		var pen := _penalty(c, n)
		if best_pen < 0 or pen < best_pen:
			best_pen = pen
			best = c
	return best


static func _push(bits: PackedByteArray, value: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		bits.append((value >> i) & 1)


static func _put(m: Array, fn: Array, x: int, y: int, v: int) -> void:
	m[y][x] = v
	fn[y][x] = 1


static func _bch(value: int, poly: int, total_shift: int, data_bits: int) -> int:
	var d := value << total_shift
	var top := total_shift + data_bits - 1
	for i in range(top, total_shift - 1, -1):
		if (d >> i) & 1:
			d ^= poly << (i - total_shift)
	return (value << total_shift) | d


static func _mask(k: int, x: int, y: int) -> bool:
	match k:
		0: return (x + y) % 2 == 0
		1: return y % 2 == 0
		2: return x % 3 == 0
		3: return (x + y) % 3 == 0
		4: return (y / 2 + x / 3) % 2 == 0
		5: return (x * y) % 2 + (x * y) % 3 == 0
		6: return ((x * y) % 2 + (x * y) % 3) % 2 == 0
		_: return ((x + y) % 2 + (x * y) % 3) % 2 == 0


static func _format(c: Array, n: int, k: int) -> void:
	var f := _bch((0 << 3) | k, 0x537, 10, 5) ^ 0x5412           # level M = 00
	for i in 15:
		var bit := (f >> i) & 1
		# Copy 1: around the top-left finder.
		if i < 6:
			c[i][8] = bit
		elif i < 8:
			c[i + 1][8] = bit
		elif i == 8:
			c[8][7] = bit
		else:
			c[8][14 - i] = bit
		# Copy 2: split between the other two finders.
		if i < 8:
			c[8][n - 1 - i] = bit
		else:
			c[n - 15 + i][8] = bit
	c[n - 8][8] = 1


static func _penalty(c: Array, n: int) -> int:
	var pen := 0
	var dark := 0
	for y in n:
		for horizontal in 2:
			var run := 0
			var last := -1
			var hist := 0                                         # last 11 modules as bits
			for x in n:
				var v: int = c[y][x] if horizontal == 0 else c[x][y]
				if v == last:
					run += 1
				else:
					if run >= 5:
						pen += run - 2
					run = 1
					last = v
				hist = ((hist << 1) | v) & 0x7ff
				if x >= 10 and (hist == 0x05d or hist == 0x5d0):
					pen += 40
			if run >= 5:
				pen += run - 2
		for x in n:
			dark += c[y][x]
	for y in n - 1:
		for x in n - 1:
			var v: int = c[y][x]
			if v == c[y][x + 1] and v == c[y + 1][x] and v == c[y + 1][x + 1]:
				pen += 3
	pen += 10 * (absi(dark * 20 - n * n * 10) / (n * n))
	return pen


## Rows as "0101..." strings (tests and debugging).
static func rows(text: String, mask: int = -1) -> PackedStringArray:
	var out := PackedStringArray()
	for r in encode(text, mask):
		var s := ""
		for b in r:
			s += "1" if b else "0"
		out.append(s)
	return out


## White-on-nothing texture: dark modules black, light modules white, with the quiet zone.
static func texture(text: String, px: int = 6) -> ImageTexture:
	var m := encode(text)
	if m.is_empty():
		return null
	var n := m.size()
	var size := (n + 8) * px
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for y in n:
		for x in n:
			if m[y][x]:
				img.fill_rect(Rect2i((x + 4) * px, (y + 4) * px, px, px), Color.BLACK)
	return ImageTexture.create_from_image(img)
