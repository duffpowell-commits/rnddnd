#!/usr/bin/env python3
"""Reads the finished builds and says which way up they play (Duff, Dec 22 2026: "This should be widescreen").
Usage: AAPT=/path/to/aapt python3 tools/check_orientation.py build/android/rnddnd.apk [build/web/index.html]
The APK's launch screen must be one of Android's two landscapes that work either way up: userLandscape (11), which is what Godot 4.8
writes for "sensor landscape", or sensorLandscape (6), which scripts/sideways.gd asks for once the game runs. The browser page must
carry the script that turns the game on an upright phone. Last line ORIENTATION PASS, or FAIL lines and exit 1."""
import os, re, shutil, subprocess, sys
NAMES = {-1: "unspecified", 0: "landscape", 1: "portrait", 4: "sensor", 6: "sensorLandscape", 7: "sensorPortrait", 11: "userLandscape", 13: "fullUser"}


def launch_orientation(tree):
    """screenOrientation of the activity (or its alias's target) that the home screen starts, from `aapt dump xmltree`."""
    acts, cur = {}, None
    for line in tree.splitlines():
        m = re.match(r"(\s*)E: ([\w\-]+)", line)
        if m and m[2] in ("activity", "activity-alias"):
            cur = {"kind": m[2], "launch": False, "turn": None, "name": None, "target": None}
            acts[len(acts)] = cur
        elif m and m[2] in ("service", "receiver", "provider"):
            cur = None
        if cur is None:
            continue
        for key, word in (("name", "name"), ("target", "targetActivity")):
            m = re.search(r"A: android:%s\(0x[0-9a-f]+\)=\"([^\"]+)\"" % word, line)
            if m:
                if m[1] == "android.intent.category.LAUNCHER":
                    cur["launch"] = True
                elif cur[key] is None:
                    cur[key] = m[1]
        m = re.search(r"A: android:screenOrientation\(0x[0-9a-f]+\)=\(type 0x10\)0x([0-9a-f]+)", line)
        if m:
            v = int(m[1], 16)
            cur["turn"] = v - (1 << 32) if v >= 1 << 31 else v
    start = [a for a in acts.values() if a["launch"]]
    out = []
    for a in start:
        t = a
        if a["kind"] == "activity-alias":
            t = next((b for b in acts.values() if b["kind"] == "activity" and b["name"] == a["target"]), a)
        out.append(t["turn"])
    return out


def main(files):
    bad = []
    for f in files:
        if f.endswith(".apk"):
            aapt = os.environ.get("AAPT") or shutil.which("aapt")
            tree = subprocess.run([aapt, "dump", "xmltree", f, "AndroidManifest.xml"], capture_output=True, text=True, check=True).stdout
            got = launch_orientation(tree)
            print("%s: launch screen is %s" % (os.path.basename(f), ", ".join("%s (%s)" % (NAMES.get(g, "?"), g) for g in got) or "not found"))
            if not got or any(g not in (6, 11) for g in got):
                bad.append("FAIL %s: want userLandscape (11) or sensorLandscape (6)" % f)
        else:
            page = open(f, encoding="utf-8").read()
            ok = "rotate(90deg)" in page and "getBoundingClientRect" in page
            print("%s: %s" % (os.path.basename(f), "turns itself on an upright phone" if ok else "stays upright"))
            if not ok:
                bad.append("FAIL %s: no script to turn the game" % f)
    print("\n".join(bad) if bad else "ORIENTATION PASS (%d builds)" % len(files))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]) if len(sys.argv) > 1 else __doc__)
