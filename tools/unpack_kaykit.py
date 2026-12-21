#!/usr/bin/env python3
"""Copies the KayKit models rnddnd uses out of packs/*.zip into assets/models/kaykit/.

Each zip's SHA-256 is checked against PINS first (the same hashes as packs/PACKS.md), so a model in
the game always comes from the exact pack Torque stocked. Files are renamed to the studio contract
rnddnd_<category>_<name>_v1.glb. Re-run after changing WANT; it prints one line per file.
Usage: python3 tools/unpack_kaykit.py [--check]   (--check: verify hashes + that every file is present)
"""
import hashlib, os, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "kaykit")
PINS = {
    "KayKit-Dungeon-Remastered-1.0.zip": "8e92aa460f5be4252dff0cf030f92846ab74b875ce4756076ecce75b5d0c9bee",
    "KayKit-Character-Pack-Adventures-1.0.zip": "e19176d799036452bc783c00dd1036e158c66c5a43b7285ccbfea3466d6f57bf",
    "KayKit-Character-Pack-Skeletons-1.0.zip": "bb666ec30ff243f54cffdd936fcceeb5c68cdb424d230fe637b7bfd756c0c8e6",
}
DUNGEON = ["floor_tile_large", "floor_tile_large_rocks", "floor_dirt_large", "floor_tile_big_grate",
           "wall", "wall_cracked", "wall_doorway", "wall_gated", "pillar", "pillar_decorated",
           "torch_mounted", "chest", "barrel_large", "barrel_small_stack", "crates_stacked",
           "banner_patternA_red", "rubble_half", "table_medium_broken", "stairs", "candle_triple",
           "keg", "shelves", "sword_shield", "coin_stack_small", "trunk_small_A", "stool",
           # first-person hands and the mood pass (Dec 21)
           "torch_lit", "key", "candle_lit", "rubble_large", "banner_shield_red", "keyring_hanging", "box_stacked"]
WANT = {  # zip -> [(suffix inside the zip, output name)]
    "KayKit-Dungeon-Remastered-1.0.zip": [], 
    "KayKit-Character-Pack-Adventures-1.0.zip": [
        ("Characters/gltf/%s.glb" % n, "rnddnd_hero_%s_v1.glb" % n.lower()) for n in ("Knight", "Mage", "Rogue", "Barbarian")],
    "KayKit-Character-Pack-Skeletons-1.0.zip": [
        ("Characters/gltf/%s.glb" % n, "rnddnd_monster_%s_v1.glb" % n.lower()) for n in ("Skeleton_Minion", "Skeleton_Warrior")],
}


def main() -> int:
    check = "--check" in sys.argv
    bad = 0
    for zname, want in WANT.items():
        zpath = os.path.join(ROOT, "packs", zname)
        got = hashlib.sha256(open(zpath, "rb").read()).hexdigest()
        if got != PINS[zname]:
            print("HASH FAIL %s: %s, pinned %s" % (zname, got, PINS[zname]))
            return 1
        with zipfile.ZipFile(zpath) as z:
            names = z.namelist()
            if "Dungeon" in zname:
                want = []
                for n in DUNGEON:
                    hit = [x for x in names if x.endswith("/gltf/%s.gltf.glb" % n) or x.endswith("/gltf/%s.glb" % n)]
                    want.append((hit[0] if hit else n, "rnddnd_dungeon_%s_v1.glb" % n.lower()))
            for suffix, out in want:
                hit = [x for x in names if x.endswith(suffix)]
                dst = os.path.join(OUT, out)
                if not hit:
                    print("MISSING in %s: %s" % (zname, suffix)); bad += 1; continue
                data = z.read(hit[0])
                if check:
                    ok = os.path.exists(dst) and open(dst, "rb").read() == data
                    print(("same  " if ok else "DIFF  ") + out); bad += 0 if ok else 1
                else:
                    os.makedirs(OUT, exist_ok=True)
                    open(dst, "wb").write(data)
                    print("wrote %s (%d B) <- %s" % (out, len(data), hit[0].split("/addons/")[-1]))
    print("KAYKIT UNPACK %s" % ("FAIL (%d)" % bad if bad else "PASS"))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
