extends RefCounted
## Paint that takes a third of the room in a finished build, with not one pixel changed. A phone build stores the graphics chip's own format as it
## is, and fifteen painted bodies made the app 160 MB bigger (Dec 24 2026). addons/small_paint squeezes each file at export; this
## opens it again. In the editor and in the tests there is nothing to open: the ordinary .webp loads.
const EXT := ".paint"
const MOST := 4096                                    # no paint of ours is wider
const TOO_BIG := 23 * 1024 * 1024                     # a 4096 x 4096 picture with every smaller copy, not squeezed at all, is 22 MB
const BLOCK := {Image.FORMAT_ETC2_RGB8: 8, Image.FORMAT_ETC2_RGBA8: 16, Image.FORMAT_DXT1: 8, Image.FORMAT_DXT5: 16}      # bytes per 4 x 4 pixels
static var ZSTD := PackedByteArray([0x28, 0xB5, 0x2F, 0xFD])      # how a squeezed block begins


## One picture as bytes: width, height, format, size when open, then everything else squeezed.
static func pack(i: Image) -> PackedByteArray:
	var raw := i.get_data()
	var out := PackedByteArray()
	out.resize(16)
	out.encode_u32(0, i.get_width())
	out.encode_u32(4, i.get_height())
	out.encode_u32(8, i.get_format())
	out.encode_u32(12, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


## The picture in these bytes, or null if they aren't exactly one: a sane size, a format we ship, as many bytes as that picture
## with its smaller copies takes, and nothing cut off. Nothing is opened before the header adds up.
static func unpack(b: PackedByteArray) -> Image:
	if b.size() < 17:
		return null
	var w := b.decode_u32(0)
	var h := b.decode_u32(4)
	var f := b.decode_u32(8)
	var n := bytes_for(w, h, f)
	if n == 0 or b.decode_u32(12) != n or b.slice(16, 20) != ZSTD:
		return null
	var raw := b.slice(16).decompress(n, FileAccess.COMPRESSION_ZSTD)
	return Image.create_from_data(w, h, true, f, raw) if raw.size() == n else null


## How many bytes a w x h picture in this format takes with its smaller copies. 0 = not a picture we ship.
static func bytes_for(w: int, h: int, f: int) -> int:
	if not BLOCK.has(f) or w < 4 or h < 4 or w > MOST or h > MOST or w & (w - 1) != 0 or h & (h - 1) != 0:
		return 0
	var n := 0
	while true:
		n += ceili(w / 4.0) * ceili(h / 4.0) * int(BLOCK[f])
		if w == 1 and h == 1:
			return n
		w = maxi(1, w >> 1)
		h = maxi(1, h >> 1)
	return 0


## The picture at this path, however this build carries it, or null (told in the log) if it is missing or damaged.
static func open(path: String) -> Texture2D:
	if FileAccess.file_exists(path + EXT):
		var i := unpack(_read(path + EXT))
		if i != null:
			return ImageTexture.create_from_image(i)
		push_warning("damaged paint: " + path)
		return null
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_warning("missing paint: " + path)
	return null


## The file's bytes, or none if it is bigger than any squeezed picture of ours could be: measured before a byte is read.
static func _read(file: String) -> PackedByteArray:
	var f := FileAccess.open(file, FileAccess.READ)
	return f.get_buffer(f.get_length()) if f != null and f.get_length() <= TOO_BIG else PackedByteArray()


## What a piece wears when its own paint can't be opened: plain grey, flat, dull. It looks wrong, and the game goes on.
static func plain(kind: String) -> Texture2D:
	var i := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
	i.fill({"col": Color(0.45, 0.42, 0.40), "nrm": Color(0.5, 0.5, 1.0), "orm": Color(1.0, 0.9, 0.0)}.get(kind, Color.GRAY))
	return ImageTexture.create_from_image(i)
