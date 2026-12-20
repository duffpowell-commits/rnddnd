#!/usr/bin/env python3
"""Universal check 3: Android package identity (Torque work order, Dec 16 2026).

Usage: python3 tools/check_package.py [--root DIR] [--repo NAME]
  --root  folder holding export_presets.cfg (default: .)
  --repo  repo name (default: $GITHUB_REPOSITORY's name, else the git remote's name)
Last line: PACKAGE CHECK PASS, or PACKAGE CHECK FAIL: <reason> with exit 1.

The repo's declared game package is:
  - the first line of GAME_PACKAGE in --root, if that file exists: for a game whose package
    already shipped (a package is permanent once an APK ships under it), else
  - com.studio3idfox.<slug> (Duff's studio pattern, starter issue #39, Dec 17 2026), slug = the repo
    name lowercased with everything but a-z0-9 removed. No package segment may start with a digit
    (why the brand segment is "studio3idfox"), so a repo whose slug starts with one must declare
    GAME_PACKAGE instead of getting an invented prefix.
Fails if the Android preset's package/unique_name differs from it, if either is the template default
com.duffpowell.starter (Rush shipped that from its preset), or if a repo other than the starter
declares the starter's own package (an inherited GAME_PACKAGE is a template leftover). CI exports the preset as-is,
so what passes here is what the APK carries; build.yml also checks the APK's package with aapt.
"""
import argparse, os, re, subprocess, sys

DEFAULT = "com.duffpowell.starter"
STUDIO = "com.studio3idfox"
STARTER_REPO = "godot-game-starter"
STARTER_PKGS = {"com.duffpowell.godotgamestarter", STUDIO + ".godotgamestarter"}
JAVA_PKG = re.compile(r"^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$")


def fail(msg):
    print("PACKAGE CHECK FAIL: " + msg)
    return 1


def repo_name(root):
    gr = os.environ.get("GITHUB_REPOSITORY", "")
    if "/" in gr:
        return gr.split("/", 1)[1]
    try:
        url = subprocess.run(["git", "-C", root, "config", "--get", "remote.origin.url"],
                             capture_output=True, text=True).stdout.strip()
    except OSError:
        url = ""
    return re.sub(r"\.git$", "", url.rstrip("/").rsplit("/", 1)[-1]) if url else ""


def slug_package(name):
    """com.studio3idfox.<slug>, or None when the slug is empty or starts with a digit."""
    slug = re.sub(r"[^a-z0-9]", "", name.lower())
    if not slug or slug[0].isdigit():
        return None
    return STUDIO + "." + slug


def android_unique_names(cfg_text):
    """unique_name of every preset whose platform is Android."""
    names, section, platform = [], None, {}
    for line in cfg_text.splitlines():
        m = re.match(r"^\[preset\.(\d+)(\.options)?\]$", line.strip())
        if m:
            section = m.group(1)
            continue
        if section is None:
            continue
        kv = re.match(r'^(platform|package/unique_name)="(.*)"$', line.strip())
        if kv:
            platform.setdefault(section, {})[kv.group(1)] = kv.group(2)
    for sec, vals in sorted(platform.items()):
        if vals.get("platform") == "Android":
            names.append(vals.get("package/unique_name", ""))
    return names


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--repo", default=None)
    a = ap.parse_args(argv)
    cfg = os.path.join(a.root, "export_presets.cfg")
    if not os.path.isfile(cfg):
        return fail("no export_presets.cfg in %s" % a.root)
    repo = a.repo or repo_name(a.root)
    declared_file = os.path.join(a.root, "GAME_PACKAGE")
    if os.path.isfile(declared_file):
        declared, source = open(declared_file).read().strip().partition("\n")[0].strip(), "GAME_PACKAGE"
    else:
        if not repo:
            return fail("can't tell the repo name (pass --repo, or add GAME_PACKAGE)")
        declared, source = slug_package(repo), "repo name %r" % repo
        if declared is None:
            return fail("repo name %r gives no valid package: no segment may start with a digit; "
                        "declare it in GAME_PACKAGE (e.g. %s.<name>)" % (repo, STUDIO))
    print("declared package: %s (from %s)" % (declared, source))
    if not JAVA_PKG.match(declared):
        return fail("declared package %r is not a valid Android package name "
                    "(lowercase segments, none starting with a digit)" % declared)
    if declared in STARTER_PKGS and (repo or "").lower() != STARTER_REPO:
        return fail("declared package %s is the starter's own; a game made from the template must "
                    "declare its own (delete GAME_PACKAGE for %s.<game>)" % (declared, STUDIO))
    if declared == DEFAULT:
        return fail("declared package is the template default %s; give the game its own" % DEFAULT)
    names = android_unique_names(open(cfg).read())
    if not names:
        return fail("no Android preset in export_presets.cfg")
    for n in names:
        if n == DEFAULT:
            return fail("Android preset still has the template default unique_name %s (want %s)" % (DEFAULT, declared))
        if n != declared:
            return fail("Android preset unique_name %r does not match the declared package %r" % (n, declared))
    print("ok Android unique_name: %s" % ", ".join(names))
    print("PACKAGE CHECK PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
