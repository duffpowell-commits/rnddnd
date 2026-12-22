"""Paint from the handmade kit -> .webp files + Godot import settings (phone-compressed, mipmaps, no normal-map guessing). The
finer compression (high_quality) looked the same here and made the CI's software renderer about 6x slower.
python3 tools/town/pack_paint.py <folder with pngs> <out folder> <prefix> <col size> name[:size] ..."""
import os, sys
from PIL import Image
src, out, pre, size = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
os.makedirs(out, exist_ok=True)
light = out.rstrip('/').endswith('_lo')          # the browser's set: people keep full paint, half-size bumps
IMP = '''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://%s"

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=1
roughness/src_normal=""
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
'''
total = 0
for a in sys.argv[5:]:
    n, _, s = a.partition(':'); s = int(s or size)
    for k in ('col', 'orm', 'nrm'):
        i = Image.open(os.path.join(src, pre + n + '_' + k + '.png')); w = s // 2 if k == 'orm' or (k == 'nrm' and light and n.startswith('body_')) else s
        i = i.convert('RGBA' if k == 'col' and not (light and n.startswith('body_') and n not in ('body_guest', 'body_footman')) and i.convert('RGBA').getchannel('A').getextrema()[1] > 12 else 'RGB')      # alpha = glow; without any, the paint costs half on the phone. Living eyes lose their glow in the light set
        if i.width != w: i = Image.merge(i.mode, [b.resize((w, w), Image.LANCZOS) for b in i.split()])      # band by band: a resize of RGBA would black out paint that doesn't glow
        p = os.path.join(out, 'rnddnd_town_%s_%s_v1.webp' % (n, k)); i.save(p, quality=90 if k != 'nrm' else 93, method=6, exact=True); total += os.path.getsize(p)
        if not os.path.exists(p + '.import'): open(p + '.import', 'w').write(IMP % p)
print(len(sys.argv) - 5, 'pieces,', total // 1024, 'KB of paint')
