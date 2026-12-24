extends RefCounted
## Paint that takes a third of the room in a finished build, with not one pixel changed. A phone build stores the graphics chip's own format as it
## is, and fifteen painted bodies made the app 160 MB bigger (Dec 24 2026). addons/small_paint squeezes each file at export; this
## opens it again. In the editor and in the tests there is nothing to open: the ordinary .webp loads.
const EXT := ".paint"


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


static func unpack(b: PackedByteArray) -> Image:
	if b.size() < 17:
		return null
	var raw := b.slice(16).decompress(b.decode_u32(12), FileAccess.COMPRESSION_ZSTD)
	return Image.create_from_data(b.decode_u32(0), b.decode_u32(4), true, b.decode_u32(8), raw) if raw.size() == b.decode_u32(12) else null


## The picture at this path, however this build carries it.
static func open(path: String) -> Texture2D:
	if not FileAccess.file_exists(path + EXT):
		return load(path)
	return ImageTexture.create_from_image(unpack(FileAccess.get_file_as_bytes(path + EXT)))
