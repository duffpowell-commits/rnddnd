#!/usr/bin/env python3
"""What art a finished build really carries (Codex on bba71ad: the source check can't see the packages).
Usage: python3 tools/town/check_packs.py build/android/rnddnd.apk [build/web/index.pck]
A phone build must hold the full set and the light one, plus the browser copy it serves; a browser build only the light one.
KayKit must be in neither. Prints the list; last line TOWN PACKS PASS, or FAIL lines and exit 1."""
import re, sys, zipfile
BODIES = ["knight", "mage", "rogue", "barbarian", "bard", "guest", "footman"]
HELD = ["sword", "staff", "knife", "axe", "rapier"]
PATH = re.compile(rb"assets/models/[a-z_0-9]+/[A-Za-z_0-9.\-]+")


def paths(blob):
    return sorted({m.group().decode() for m in PATH.finditer(blob)})


def judge(label, names, want, ban):
    bad = []
    for d in want:
        have = {re.sub(r"^rnddnd_town_|_v1\..*$", "", n.split("/")[-1]) for n in names if "/%s/" % d in n and re.search(r"_v1\.(res|scn)", n)}
        first = "prop_" if "prop_knife" in have and "hand_knife" not in have else "hand_"
        need = ["body_" + b for b in BODIES] + ["prop_" + h for h in HELD] + [first + h for h in HELD]
        bad += ["FAIL %s: %s has no %s" % (label, d, x) for x in need if x not in have]
        print("%s: %s holds %d pieces and bodies: %s" % (label, d, len(have), " ".join(sorted(have))))
    for d in ban:
        n = [x for x in names if "/%s/" % d in x]
        bad += ["FAIL %s: %d files of %s shipped, first %s" % (label, len(n), d, n[0])] if n else []
    return bad


def main(files):
    bad = []
    for f in files:
        if f.endswith(".apk"):
            z = zipfile.ZipFile(f)
            names = [n for n in z.namelist() if "assets/models/" in n]
            bad += judge("apk", names, ["town", "town_lo"], ["kaykit"])
            if "assets/webclient/index.pck" in z.namelist():
                bad += judge("browser copy in the apk", paths(z.read("assets/webclient/index.pck")), ["town_lo"], ["town", "kaykit"])
            else:
                bad.append("FAIL apk: no browser copy inside")
        else:
            bad += judge("web", paths(open(f, "rb").read()), ["town_lo"], ["town", "kaykit"])
    print("\n".join(bad) if bad else "TOWN PACKS PASS (%d packages)" % len(files))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]) if len(sys.argv) > 1 else print(__doc__) or 2)
