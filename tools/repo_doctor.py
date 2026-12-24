#!/usr/bin/env python3
"""Universal check 5: repo doctor / repo-lint (Discussion #1 consensus, Duff's standing order, Dec 16 2026).

Usage: python3 tools/repo_doctor.py [--root DIR] [--repo NAME] [--signing-dir DIR]
  --root         the game repo (default: .)
  --repo         repo name (default: $GITHUB_REPOSITORY's name, else the git remote's name)
  --signing-dir  signing folder (default: ROOT/signing); fixtures point this elsewhere
Prints one line per finding, then REPO DOCTOR PASS, or REPO DOCTOR FAIL (n): <findings> with exit 1.
Reports every problem at once rather than stopping at the first.

Fails on:
  icon       missing project icon, stock Godot SVG or inherited starter icon in a game
  package    invalid or mismatched Android identity (check_package)
  signing    incomplete signing material (check_signing)
  template   com.duffpowell.starter anywhere in export_presets.cfg / project.godot / GAME_PACKAGE, or
             the display name "Starter Game" (config/name or package/name) in any repo but
             godot-game-starter itself
  engine     build.yml's GODOT_VERSION isn't 4.8[.x]-stable, or project.godot's config/features
             doesn't start with "4.8"
  presets    export_presets.cfg missing, or no Android or no Web preset in it
  naming     signing/ doesn't hold the shared names keystone.keystore.enc + keystone.sha256 +
             unlock.sh, holds another key/pin file, or build.yml doesn't run signing/unlock.sh with
             secrets.KEYSTONE_PASS, or unlock.sh doesn't point at the shared names
  fail-open  unlock.sh can exit 0 without KEYSTONE_PASS (same probe as tools/check_signing.py)
"""
import argparse, hashlib, io, os, re, sys
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_package, check_signing  # noqa: E402

TEMPLATE_PKG = "com.duffpowell.starter"
TEMPLATE_NAME = "Starter Game"
STARTER_REPO = "godot-game-starter"
STARTER_ICON = "68221d1a2ebac84f754aedbfb790800ec41f800ed1816a1e7d99e77b65246795"
SHARED = {"keystone.keystore.enc", "keystone.sha256", "unlock.sh"}
ALLOWED_EXTRA = {"make_keystone.sh"}


def read(path):
    try:
        return open(path, encoding="utf-8").read()
    except OSError:
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--repo", default=None)
    ap.add_argument("--signing-dir", default=None)
    a = ap.parse_args()
    root = a.root
    sdir = a.signing_dir or os.path.join(root, "signing")
    repo = a.repo or check_package.repo_name(root)
    finds = []

    def bad(kind, msg):
        finds.append("%s: %s" % (kind, msg))
        print("FIND %s: %s" % (kind, msg))

    presets = read(os.path.join(root, "export_presets.cfg"))
    project = read(os.path.join(root, "project.godot"))
    build = read(os.path.join(root, ".github", "workflows", "build.yml"))
    gpkg = read(os.path.join(root, "GAME_PACKAGE"))

    # Check the configured asset by content, even when icon.svg was renamed.
    match = re.search(r'^config/icon\s*=\s*"res://([^"]+)"', project or "", re.M)
    icon = (Path(root) / match.group(1)).resolve() if match else None
    if not icon or not icon.is_relative_to(Path(root).resolve()) or not icon.is_file() or not icon.stat().st_size:
        bad("icon", "missing project.godot config/icon or empty/missing icon file")
    else:
        data = icon.read_bytes().replace(b"\r\n", b"\n")
        # Godot 4.8 DefaultProjectIcon.svg face geometry.
        if b"M105 673v33q407 354 814 0v-33z" in data and b"m105 673 152 14q12 1 15 14" in data:
            bad("icon", "stock Godot icon in %s" % icon)
        if repo.lower() != STARTER_REPO and hashlib.sha256(data).hexdigest() == STARTER_ICON:
            bad("icon", "starter icon in %s" % icon)

    # template leftovers
    for name, text in (("export_presets.cfg", presets), ("project.godot", project), ("GAME_PACKAGE", gpkg)):
        if text and TEMPLATE_PKG in text:
            bad("template", "%s still contains the template package %s" % (name, TEMPLATE_PKG))
    if presets is not None:
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = check_package.main(["--root", root, "--repo", repo])
        if rc:
            bad("package", buf.getvalue().strip().splitlines()[-1].removeprefix("PACKAGE CHECK FAIL: "))
    if repo.lower() != STARTER_REPO:
        if project and re.search(r'^config/name="%s"' % TEMPLATE_NAME, project, re.M):
            bad("template", 'project.godot config/name is still "%s"' % TEMPLATE_NAME)
        if presets and re.search(r'^package/name="%s"' % TEMPLATE_NAME, presets, re.M):
            bad("template", 'export_presets.cfg package/name is still "%s"' % TEMPLATE_NAME)

    # engine pin
    if build is None:
        bad("engine", ".github/workflows/build.yml is missing, so the engine isn't pinned")
    else:
        m = re.search(r"GODOT_VERSION:\s*['\"]?([0-9][^'\"\s]*)", build)
        if not m or not re.match(r"^4\.8(\.\d+)?-stable$", m.group(1)):
            bad("engine", "build.yml GODOT_VERSION is %r, want 4.8-stable" % (m.group(1) if m else None))
    if project is None:
        bad("engine", "project.godot is missing")
    else:
        m = re.search(r'^config/features=PackedStringArray\("([^"]*)"', project, re.M)
        if not m or not re.match(r"^4\.8$", m.group(1)):
            bad("engine", "project.godot config/features is %r, want \"4.8\"" % (m.group(1) if m else None))

    # export presets
    if presets is None:
        bad("presets", "export_presets.cfg is missing")
    else:
        plats = set(re.findall(r'^platform="([^"]+)"', presets, re.M))
        for want in ("Android", "Web"):
            if want not in plats:
                bad("presets", "export_presets.cfg has no %s preset" % want)

    # signing naming
    if not os.path.isdir(sdir):
        bad("naming", "no signing/ folder")
    else:
        files = set(os.listdir(sdir))
        for f in sorted(SHARED - files):
            bad("naming", "signing/ lacks %s (shared name)" % f)
        for f in sorted(files - SHARED - ALLOWED_EXTRA):
            if re.search(r"\.(keystore|enc|jks|p12|sha256)$", f) or "keystore" in f:
                bad("naming", "signing/%s doesn't follow the shared naming (keystone.keystore.enc / keystone.sha256)" % f)
        unlock = read(os.path.join(sdir, "unlock.sh")) or ""
        if unlock and not ("signing/keystone.keystore.enc" in unlock and "signing/keystone.sha256" in unlock):
            bad("naming", "unlock.sh doesn't point at signing/keystone.keystore.enc and signing/keystone.sha256")
    if build is not None:
        if not re.search(r"(bash|sh)\s+signing/unlock\.sh", build):
            bad("naming", "build.yml doesn't run signing/unlock.sh")
        if "secrets.KEYSTONE_PASS" not in build:
            bad("naming", "build.yml doesn't pass secrets.KEYSTONE_PASS")

    # fail-closed unlock.sh (only meaningful if the files are there)
    if os.path.isfile(os.path.join(sdir, "unlock.sh")):
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc = check_signing.main(["check_signing.py", sdir])
        last = buf.getvalue().strip().splitlines()[-1] if buf.getvalue().strip() else ""
        if rc != 0:
            kind = "fail-open" if "succeeds with KEYSTONE_PASS" in last else "signing"
            bad(kind, last.removeprefix("SIGNING CHECK FAIL: "))

    if finds:
        print("REPO DOCTOR FAIL (%d): %s" % (len(finds), " | ".join(finds)))
        return 1
    print("REPO DOCTOR PASS (%s)" % (repo or "?"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
