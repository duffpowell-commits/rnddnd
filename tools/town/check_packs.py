#!/usr/bin/env python3
"""What art a finished build really carries (Codex on bba71ad: the source check can't see the packages).
Usage: python3 tools/town/check_packs.py build/android/rnddnd.apk [build/web/index.pck]      (or --self-test)
A phone build must hold the full set and the light one, plus the browser copy it serves; a browser build only the light one.
KayKit must be in neither. Paint must be there and squeezed (addons/small_paint): raw, the outfits alone made the app 160 MB bigger. Every paint file is opened by the game's own code and compared with its source (open_paint.gd). Reads the packages' own file lists (zip, and the Godot pack's directory), not loose text.
Prints the list; last line TOWN PACKS PASS, or FAIL lines and exit 1."""
import io, os, re, struct, subprocess, sys, tempfile, zipfile
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BODIES = ["knight", "mage", "rogue", "barbarian", "bard", "guest", "footman"]
CARRIED = ["sword", "staff", "knife", "axe", "rapier"]                   # one per hero, on the body
FIRST_PERSON = ["fist_" + b for b in BODIES[:5]] + ["prop_blade", "prop_lamp", "prop_key"]  # your own hands, and what only they hold
DRESSED = [w + b + n for w in ("body_", "fist_") for b in BODIES[:5] for n in ("1", "3")]                 # what heroes grow into
NEED = ["body_" + b for b in BODIES] + DRESSED + ["prop_" + h for h in CARRIED] + FIRST_PERSON


def source_paint(d):
    """Every paint file the project itself has for that set: a build must carry each one, walls and floors too (Codex on 1efd0cf)."""
    got = sorted(n for n in os.listdir(os.path.join(ROOT, "assets", "models", d)) if n.endswith(".webp"))
    if len(got) < 3 * len(NEED):
        raise ValueError("%s: only %d paint files in the project" % (d, len(got)))
    return got


def pack_files(blob):
    """The file list of a Godot 4 pack, from its directory."""
    return list(pack_dir(blob))


def pack_dir(blob):
    """name -> (where, size) of every file in a Godot 4 pack."""
    if blob[:4] != b"GDPC":
        raise ValueError("not a Godot pack")
    ver, _, _, _, flags = struct.unpack_from("<IIIII", blob, 4)
    at = 24
    base = struct.unpack_from("<Q", blob, 24)[0] if flags & 2 else 0      # offsets count from here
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
    out = {}
    for _ in range(n):
        size, = struct.unpack_from("<I", blob, at)
        where, long = struct.unpack_from("<QQ", blob, at + 4 + size)
        out[blob[at + 4:at + 4 + size].rstrip(b"\0").decode().removeprefix("res://")] = (base + where, long)
        at += 4 + size + 8 + 8 + 16 + 4
    return out


def judge(label, names, want, ban):
    bad = []
    for d in want:
        have = {m.group(1) for n in names for m in [re.search(r"assets/models/%s/rnddnd_town_(\w+)_v1\.(?:res|scn)(?:\.remap)?$" % d, n)] if m}
        bad += ["FAIL %s: %s has no %s" % (label, d, x) for x in NEED if x not in have]
        carried = {n.rsplit("/", 1)[-1] for n in names if "assets/models/%s/" % d in n and n.endswith(".paint")}
        bad += ["FAIL %s: %s has no paint file %s" % (label, d, n) for n in source_paint(d) if n + ".paint" not in carried]
        print("%s: %s holds %d pieces and bodies: %s" % (label, d, len(have), " ".join(sorted(have))))
    raw = [n for n in names if re.search(r"rnddnd_town_\w+\.webp-\w+(\.\w+)?\.ctex$|assets/models/town(_lo)?/[^/]+\.webp(\.remap|\.import)?$", n)]
    bad += ["FAIL %s: %d paint files are raw, first %s" % (label, len(raw), raw[0])] if raw else []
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


def paints(files):
    """Every squeezed paint file in these builds: (build, set, file name, bytes)."""
    def inside(label, blob):
        return [(label, n, blob[a:a + z]) for n, (a, z) in pack_dir(blob).items()]
    got = []
    for f in files:
        if f.endswith(".apk"):
            z = zipfile.ZipFile(f)
            got += [("apk", n.removeprefix("assets/"), z.read(n)) for n in z.namelist() if n.endswith(".paint")]
            got += inside("browser copy in the apk", z.read("assets/webclient/index.pck"))
        else:
            got += inside("web", open(f, "rb").read())
    return [(label, n.split("/")[-2], n.split("/")[-1], b) for label, n, b in got if n.endswith(".paint")]


def open_paints(files):
    """The names can all be right and a file still be damaged: the game's own code opens each one and compares it with the source."""
    bad, by = [], {}
    for label, d, n, b in paints(files):
        by.setdefault(label, []).append((d, n, b))
    for label, all_ in by.items():
        with tempfile.TemporaryDirectory() as t:
            for d, n, b in all_:
                os.makedirs(os.path.join(t, d), exist_ok=True)
                open(os.path.join(t, d, n), "wb").write(b)
            run = subprocess.run(["godot", "--headless", "--path", ROOT, "--script", "tools/town/open_paint.gd", "--", t], capture_output=True, text=True, timeout=240)
        said = [x for x in run.stdout.splitlines() if x.startswith(("FAIL", "PAINT PASS"))]
        print("%s: %s" % (label, said[-1] if said else "no answer from open_paint.gd"))
        if run.returncode != 0 or not said or said[-1] != "PAINT PASS (%d files)" % len(all_):
            bad += ["FAIL %s: %s" % (label, x) for x in (said or ["paint could not be checked"])]
    return bad


# ---------------------------------------------------------------- it must also say no (Codex on 9286d94 and 0a827c6)
def _pack(names, loose=b""):
    """A small Godot pack. `loose` goes in as file contents after the directory: words in there are not files."""
    d = struct.pack("<I", len(names))
    for n in names:
        p = n.encode() + b"\0" * (-len(n) % 4)
        d += struct.pack("<I", len(p)) + p + b"\0" * 36
    return b"GDPC" + struct.pack("<IIIII", 4, 4, 8, 0, 2) + struct.pack("<QQ", 112, 112) + b"\0" * 72 + d + loose


def self_test():
    """Each case breaks one place and must raise exactly its own faults: the phone's two sets, the browser copy inside the app, and
    the browser pack on its own are separate, so a fault in one can't stand in for a fault in another."""
    def file(d, n):
        return "assets/models/%s/rnddnd_town_%s_v1.%s" % (d, n, "scn" if n.startswith("body_") else "res")

    def art(d, skip=None):
        return [file(d, n) for n in NEED if n != skip] + paint(d)

    def paint(d, skip=None):
        return ["assets/models/%s/%s.paint" % (d, n) for n in source_paint(d) if n != skip]

    def run(full=art("town"), lo=art("town_lo"), more=(), inside=art("town_lo"), inside_loose=b"", alone=art("town_lo"), alone_loose=b""):
        with tempfile.TemporaryDirectory() as t:
            with zipfile.ZipFile(os.path.join(t, "g.apk"), "w") as z:
                for n in full + lo + list(more):
                    z.writestr("assets/" + n, b"")
                if inside is not None:
                    z.writestr("assets/webclient/index.pck", _pack(inside, inside_loose))
            open(os.path.join(t, "index.pck"), "wb").write(_pack(alone, alone_loose))
            keep, sys.stdout = sys.stdout, io.StringIO()
            try:
                return look([os.path.join(t, "g.apk"), os.path.join(t, "index.pck")])
            finally:
                sys.stdout = keep

    def lacks(where, d, n):
        return ["FAIL %s: %s has no %s" % (where, d, n)]

    def ships(where, d, files):
        return ["FAIL %s: %d files of %s shipped, first %s" % (where, len(files), d, files[0])]
    IN, OUT = "browser copy in the apk", "web"
    raw = ".godot/imported/rnddnd_town_body_mage3_col_v1.webp-0a1b2c.etc2.ctex"
    kk = ["assets/models/kaykit/rnddnd_hero_mage_v1.glb"]
    cases = [("a whole build", run(), []),
             ("the browser copy missing", run(inside=None), ["FAIL apk: no browser copy inside"]),
             ("a hand gone, its prop still there", run(full=art("town", "fist_knight")), lacks("apk", "town", "fist_knight")),
             ("a name that is only text in some other file of the app", run(full=art("town", "prop_axe"), more=["notes/prop_axe.txt"]), lacks("apk", "town", "prop_axe")),
             ("KayKit in the app", run(more=kk), ships("apk", "kaykit", ["assets/" + kk[0]])),
             ("KayKit in the browser copy inside", run(inside=art("town_lo") + kk), ships(IN, "kaykit", kk)),
             ("KayKit in the browser pack", run(alone=art("town_lo") + kk), ships(OUT, "kaykit", kk)),
             ("the full set in the browser copy inside", run(inside=art("town_lo") + art("town")), ships(IN, "town", art("town"))),
             ("the full set in the browser pack", run(alone=art("town_lo") + art("town")), ships(OUT, "town", art("town")))]
    whole = [file("town", n) for n in NEED]
    cases += [("raw paint in the app", run(more=[raw]), ["FAIL apk: 1 paint files are raw, first assets/" + raw]),
              ("raw paint in the browser copy inside", run(inside=art("town_lo") + [raw]), ["FAIL %s: 1 paint files are raw, first %s" % (IN, raw)]),
              ("raw paint in the browser pack", run(alone=art("town_lo") + [raw]), ["FAIL %s: 1 paint files are raw, first %s" % (OUT, raw)]),
              ("one paint file gone", run(full=whole + paint("town", "rnddnd_town_body_bard1_nrm_v1.webp")), ["FAIL apk: town has no paint file rnddnd_town_body_bard1_nrm_v1.webp"])]
    floor, lit = "rnddnd_town_floor0_col_v1.webp", [file("town_lo", n) for n in NEED]      # not in NEED: only the project's own list knows it
    gone = lambda where, d: ["FAIL %s: %s has no paint file %s" % (where, d, floor)]
    cases += [("a floor's paint gone from the app", run(full=whole + paint("town", floor)), gone("apk", "town")),
              ("a floor's light paint gone from the app", run(lo=lit + paint("town_lo", floor)), gone("apk", "town_lo")),
              ("a floor's paint gone from the browser copy inside", run(inside=lit + paint("town_lo", floor)), gone(IN, "town_lo")),
              ("a floor's paint gone from the browser pack", run(alone=lit + paint("town_lo", floor)), gone(OUT, "town_lo"))]
    for tail in ("", ".remap", ".import"):                           # the ordinary file, beside its squeezed one
        n = "assets/models/town_lo/" + floor + tail
        cases += [("the ordinary paint%s in the app" % tail, run(more=[n]), ["FAIL apk: 1 paint files are raw, first assets/" + n]),
                  ("the ordinary paint%s in the browser copy inside" % tail, run(inside=art("town_lo") + [n]), ["FAIL %s: 1 paint files are raw, first %s" % (IN, n)]),
                  ("the ordinary paint%s in the browser pack" % tail, run(alone=art("town_lo") + [n]), ["FAIL %s: 1 paint files are raw, first %s" % (OUT, n)])]
    for n in NEED:                                                   # every piece, in each of the four places
        cases += [("no full " + n, run(full=art("town", n)), lacks("apk", "town", n)), ("no light " + n, run(lo=art("town_lo", n)), lacks("apk", "town_lo", n)),
                  ("no %s in the browser copy inside" % n, run(inside=art("town_lo", n)), lacks(IN, "town_lo", n)),
                  ("no %s in the browser pack" % n, run(alone=art("town_lo", n)), lacks(OUT, "town_lo", n))]
    for n in ["fist_knight", "prop_knife", "body_mage"]:              # its path stands in the pack as file contents, not in the directory
        words = ("res://" + file("town_lo", n) + "\0" + file("town_lo", n) + ".remap").encode()
        cases += [("%s only as words inside the nested pack" % n, run(inside=art("town_lo", n), inside_loose=words), lacks(IN, "town_lo", n)),
                  ("%s only as words inside the browser pack" % n, run(alone=art("town_lo", n), alone_loose=words), lacks(OUT, "town_lo", n))]
    bad = ["%s: got %s" % (n, got) for n, got, want in cases if got != want]
    print("TOWN PACKS SELF-TEST " + ("PASS (%d cases)" % len(cases) if not bad else "FAIL (%d of %d)\n%s" % (len(bad), len(cases), "\n".join(bad))))
    return 1 if bad else 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        sys.exit(self_test())
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    faults = look(sys.argv[1:])
    faults = faults or open_paints(sys.argv[1:])
    print("\n".join(faults) if faults else "TOWN PACKS PASS (%d packages)" % len(sys.argv[1:]))
    sys.exit(1 if faults else 0)
