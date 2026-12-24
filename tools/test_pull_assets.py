#!/usr/bin/env python3
"""Self-test for tools/pull_assets.py against a throwaway git library. Last line: PULL ASSETS PASS."""
import hashlib, json, os, subprocess, sys, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pull_assets  # noqa: E402


def sh(cwd, *a):
    subprocess.run(a, cwd=cwd, check=True, capture_output=True)


def make_library(root):
    lib = os.path.join(root, "library")
    os.makedirs(os.path.join(lib, "exports", "3d", "props", "food", "Textures"))
    files = {"3d/props/food/apple.glb": b"glTF-apple", "3d/props/food/Textures/colormap.png": b"png-colormap",
             "3d/props/food/old.glb": b"glTF-old", "3d/props/food/pie.glb": b"glTF-pie"}
    for p, data in files.items():
        open(os.path.join(lib, "exports", p), "wb").write(data)
    h = lambda p: hashlib.sha256(files[p]).hexdigest()
    row = lambda i, p, st, deps, tris, size: {"id": i, "export": "exports/" + p, "sha256": h(p), "status": st,
                                              "deps": deps, "license": "CC0-1.0", "source": "sources/x.md",
                                              "tris": {"play": tris}, "stats": {"bytes": size, "ship_bytes": None}}
    rows = [row("prop.food.apple", "3d/props/food/apple.glb", "approved", ["tex.food.colormap"], 300, 1000),
            row("tex.food.colormap", "3d/props/food/Textures/colormap.png", "approved", [], 0, 500),
            row("prop.food.old", "3d/props/food/old.glb", "retired", [], 100, 100),
            row("prop.food.pie", "3d/props/food/pie.glb", "placeholder", [], 900, 2000)]
    json.dump({"assets": rows}, open(os.path.join(lib, "manifest.json"), "w"))
    sh(root, "git", "init", "-q", "-b", "main")
    sh(root, "git", "add", "-A")
    sh(root, "git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "-m", "lib")
    return root


def run(*argv):
    try:
        return pull_assets.main(list(argv))
    except SystemExit as e:
        return 1 if e.code not in (0, None) else 0


with tempfile.TemporaryDirectory() as t:
    repo = make_library(os.path.join(t, "repo"))
    url = "file://" + repo
    dest = os.path.join(t, "game", "assets", "lib")

    assert run("--library", url, "--ref", "main", "--ids", "prop.food.apple", "--dest", dest) == 0
    lock = json.load(open(os.path.join(dest, "ASSETS.lock")))
    assert set(lock["assets"]) == {"prop.food.apple", "tex.food.colormap"}, lock["assets"]
    assert os.path.exists(os.path.join(dest, "3d/props/food/Textures/colormap.png")), "dep texture keeps its relative path"
    assert len(lock["commit"]) == 40, lock["commit"]
    print("ok  pulls an asset with its texture dep and pins the commit")

    assert run("--library", url, "--ref", "main", "--ids", "prop.food.pie", "--dest", dest) == 1
    print("ok  refuses a placeholder without --allow-placeholder")
    assert run("--library", url, "--ref", "main", "--ids", "prop.food.old", "--dest", dest, "--allow-placeholder") == 1
    print("ok  refuses a retired row")
    assert run("--library", url, "--ref", "main", "--ids", "prop.food.nope", "--dest", dest) == 1
    print("ok  refuses an unknown id")

    budget = os.path.join(t, "size_budget.json")
    json.dump({"tris_play_total": 1000}, open(budget, "w"))
    assert run("--library", url, "--ref", "main", "--ids", "prop.food.pie", "--dest", dest,
               "--allow-placeholder", "--budget", budget) == 1
    print("ok  refuses a pull that crosses the triangle budget (300 held + 900 > 1000)")
    json.dump({"bytes_total": 2500}, open(budget, "w"))
    assert run("--library", url, "--ref", "main", "--ids", "prop.food.pie", "--dest", dest,
               "--allow-placeholder", "--budget", budget) == 1
    print("ok  refuses a pull that crosses the byte budget (1500 held + 2000 > 2500)")

    assert run("--verify", "--dest", dest) == 0
    open(os.path.join(dest, "3d/props/food/apple.glb"), "ab").write(b"x")
    assert run("--verify", "--dest", dest) == 1
    print("ok  --verify catches a file changed after the pull")

    open(os.path.join(repo, "library/exports/3d/props/food/pie.glb"), "ab").write(b"tamper")
    sh(repo, "git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qam", "tamper")
    assert run("--library", url, "--ref", "main", "--ids", "prop.food.pie", "--dest", dest + "2", "--allow-placeholder") == 1
    print("ok  refuses a file that does not match its manifest sha256")
    # --- pin checks (fresh-eyes review of ae5eb7c) ---
    pin_repo = make_library(os.path.join(t, "pinrepo"))
    purl = "file://" + pin_repo
    commit_a = subprocess.run(["git", "rev-parse", "HEAD"], cwd=pin_repo, capture_output=True, text=True).stdout.strip()
    pdest = os.path.join(t, "pingame", "assets", "lib")
    assert run("--library", purl, "--ref", commit_a, "--ids", "prop.food.apple", "--dest", pdest) == 0
    man_p = os.path.join(pin_repo, "library", "manifest.json")
    m = json.load(open(man_p))
    m["assets"] = [r for r in m["assets"] if r["id"] != "prop.food.apple"]
    json.dump(m, open(man_p, "w"))
    sh(pin_repo, "git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qam", "drop apple")
    commit_b = subprocess.run(["git", "rev-parse", "HEAD"], cwd=pin_repo, capture_output=True, text=True).stdout.strip()

    assert run("--verify", "--dest", pdest, "--ref", commit_a) == 0
    assert run("--verify", "--dest", pdest, "--ref", commit_b) == 1
    assert run("--verify", "--dest", pdest, "--ref", "main") == 1
    print("ok  --verify fails when the lock's commit is not the expected pin (and needs a sha)")

    def snapshot(d):
        out = {}
        for root, _, files in os.walk(d):
            for f in files:
                fp = os.path.join(root, f)
                out[os.path.relpath(fp, d)] = open(fp, "rb").read()
        return out
    before = snapshot(pdest)
    assert run("--library", purl, "--ref", commit_b, "--ids", "tex.food.colormap", "--dest", pdest) == 1
    assert snapshot(pdest) == before, "destination must be unchanged after a refused pin change"
    print("ok  refuses a pin change on an incremental pull and leaves the destination untouched")
    assert run("--library", purl, "--ref", commit_b, "--ids", "tex.food.colormap", "--dest", pdest, "--repin") == 1
    assert snapshot(pdest) == before, "destination must be unchanged when --repin revalidation fails"
    print("ok  --repin refuses when a kept entry (apple) is gone from the new manifest, destination untouched")

    ok_repo = make_library(os.path.join(t, "okrepo"))
    ourl = "file://" + ok_repo
    oa = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ok_repo, capture_output=True, text=True).stdout.strip()
    odest = os.path.join(t, "okgame", "assets", "lib")
    assert run("--library", ourl, "--ref", oa, "--ids", "prop.food.apple", "--dest", odest) == 0
    open(os.path.join(ok_repo, "library", "NOTE"), "w").write("unrelated change")
    sh(ok_repo, "git", "add", "-A")
    sh(ok_repo, "git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "note")
    ob = subprocess.run(["git", "rev-parse", "HEAD"], cwd=ok_repo, capture_output=True, text=True).stdout.strip()
    assert run("--library", ourl, "--ref", ob, "--ids", "prop.food.pie", "--dest", odest, "--allow-placeholder", "--repin") == 0
    olock = json.load(open(os.path.join(odest, "ASSETS.lock")))
    assert olock["commit"] == ob and "prop.food.apple" in olock["assets"], olock
    assert run("--verify", "--dest", odest, "--ref", ob) == 0
    print("ok  --repin moves the pin when every kept entry still matches the new manifest")
print("PULL ASSETS PASS")
