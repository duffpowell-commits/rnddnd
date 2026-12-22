#!/usr/bin/env python3
"""What art a finished build really carries (Codex on bba71ad: the source check can't see the packages).
Usage: python3 tools/town/check_packs.py build/android/rnddnd.apk [build/web/index.pck]      (or --self-test)
A phone build must hold the full set and the light one, plus the browser copy it serves; a browser build only the light one.
KayKit must be in neither. Reads the packages' own file lists (zip, and the Godot pack's directory), not loose text.
Prints the list; last line TOWN PACKS PASS, or FAIL lines and exit 1."""
import io, os, re, struct, sys, tempfile, zipfile
BODIES = ["knight", "mage", "rogue", "barbarian", "bard", "guest", "footman"]
CARRIED = ["sword", "staff", "knife", "axe", "rapier"]                   # one per hero, on the body
FIRST_PERSON = ["fist_" + b for b in BODIES[:5]] + ["prop_blade", "prop_lamp", "prop_key"]  # your own hands, and what only they hold
NEED = ["body_" + b for b in BODIES] + ["prop_" + h for h in CARRIED] + FIRST_PERSON


def pack_files(blob):
    """The file list of a Godot 4 pack, from its directory."""
    if blob[:4] != b"GDPC":
        raise ValueError("not a Godot pack")
    ver, _, _, _, flags = struct.unpack_from("<IIIII", blob, 4)
    at = 24
    if ver >= 3:
        _, at = struct.unpack_from("<QQ", blob, 24)
    elif ver == 2:
        at = 32 + 64
    else:
        raise ValueError("pack format %d is not one this reads" % ver)
    if flags & 1:
        raise ValueError("the pack's directory is encrypted")
    n, = struct.unpack_from("<I", blob, at)
    at += 4
    out = []
    for _ in range(n):
        size, = struct.unpack_from("<I", blob, at)
        out.append(blob[at + 4:at + 4 + size].rstrip(b"\0").decode().removeprefix("res://"))
        at += 4 + size + 8 + 8 + 16 + 4
    return out


def judge(label, names, want, ban):
    bad = []
    for d in want:
        have = {m.group(1) for n in names for m in [re.search(r"assets/models/%s/rnddnd_town_(\w+)_v1\.(?:res|scn)(?:\.remap)?$" % d, n)] if m}
        bad += ["FAIL %s: %s has no %s" % (label, d, x) for x in NEED if x not in have]
        print("%s: %s holds %d pieces and bodies: %s" % (label, d, len(have), " ".join(sorted(have))))
    for d in ban:
        n = [x for x in names if "assets/models/%s/" % d in x]
        bad += ["FAIL %s: %d files of %s shipped, first %s" % (label, len(n), d, n[0])] if n else []
    return bad


def look(files):
    bad = []
    for f in files:
        if f.endswith(".apk"):
            z = zipfile.ZipFile(f)
            bad += judge("apk", z.namelist(), ["town", "town_lo"], ["kaykit"])
            if "assets/webclient/index.pck" in z.namelist():
                bad += judge("browser copy in the apk", pack_files(z.read("assets/webclient/index.pck")), ["town_lo"], ["town", "kaykit"])
            else:
                bad.append("FAIL apk: no browser copy inside")
        else:
            bad += judge("web", pack_files(open(f, "rb").read()), ["town_lo"], ["town", "kaykit"])
    return bad


# ---------------------------------------------------------------- it must also say no (Codex on 9286d94)
def _pack(names):
    d = struct.pack("<I", len(names))
    for n in names:
        p = n.encode() + b"\0" * (-len(n) % 4)
        d += struct.pack("<I", len(p)) + p + b"\0" * 36
    return b"GDPC" + struct.pack("<IIIII", 4, 4, 8, 0, 2) + struct.pack("<QQ", 112, 112) + b"\0" * 72 + d


def self_test():
    def art(d, skip=None):
        return ["assets/models/%s/rnddnd_town_%s_v1.%s" % (d, n, "scn" if n.startswith("body_") else "res") for n in NEED if n != skip]

    def run(full=art("town"), lo=art("town_lo"), web=art("town_lo"), more=(), web_more=(), nested=True):
        with tempfile.TemporaryDirectory() as t:
            with zipfile.ZipFile(os.path.join(t, "g.apk"), "w") as z:
                for n in full + lo + list(more):
                    z.writestr("assets/" + n, b"")
                if nested:
                    z.writestr("assets/webclient/index.pck", _pack(web + list(web_more)))
            open(os.path.join(t, "index.pck"), "wb").write(_pack(web + list(web_more)))
            keep, sys.stdout = sys.stdout, io.StringIO()
            try:
                return look([os.path.join(t, "g.apk"), os.path.join(t, "index.pck")])
            finally:
                sys.stdout = keep
    kk = ["assets/models/kaykit/rnddnd_hero_mage_v1.glb"]
    first, held = FIRST_PERSON[0], "prop_axe"
    cases = [("a whole build", run(), None), ("no " + first, run(full=art("town", first)), first), ("no light " + first, run(lo=art("town_lo", first)), first),
             ("no " + held, run(full=art("town", held)), held), ("no body", run(full=art("town", "body_mage")), "body_mage"),
             ("a browser pack short of a piece", run(web=art("town_lo", first)), first), ("no browser copy", run(nested=False), "no browser copy"),
             ("KayKit in the apk", run(more=kk), "kaykit"), ("KayKit in the browser", run(web_more=kk), "kaykit"),
             ("the full set in a browser", run(web_more=art("town")), "of town shipped"),
             ("a name that is only text in some file", run(full=art("town", held), more=["notes/%s.txt" % held]), held)]
    bad = [n for n, got, want in cases if (bool(got) if want is None else not any(want in g for g in got))]
    print("TOWN PACKS SELF-TEST " + ("PASS (%d cases)" % len(cases) if not bad else "FAIL: " + "; ".join(bad)))
    return 1 if bad else 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        sys.exit(self_test())
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    faults = look(sys.argv[1:])
    print("\n".join(faults) if faults else "TOWN PACKS PASS (%d packages)" % len(sys.argv[1:]))
    sys.exit(1 if faults else 0)
