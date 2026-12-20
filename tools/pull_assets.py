#!/usr/bin/env python3
"""Pull pinned, hash-checked assets from the Foxboard library into a game (Foxboard lane, Day 0).

  python3 tools/pull_assets.py --library <git-url-or-local-path> --ref <branch|tag|sha> \
      --ids prop.food.apple,prop.furniture.chair [--want assets.want] [--dest assets/lib] \
      [--allow-placeholder] [--budget size_budget.json]
  python3 tools/pull_assets.py --verify --ref <pinned-sha> [--dest assets/lib]   # game CI
      (the expected sha comes from the game's workflow, not from the lock, so a wrong pin fails)

- Resolves deps (shared textures) transitively and keeps the library's shelf paths under --dest, so a
  GLB's relative texture URI still resolves.
- Refuses retired rows always, and placeholder rows unless --allow-placeholder (release builds pull
  approved rows only; plan section 6).
- Verifies every file's sha256 against the library manifest, then writes ASSETS.lock.
- An incremental pull at a different library commit than the lock is refused; --repin allows it only
  when every entry already in the lock is still in the new manifest with the same sha256. Nothing is
  written on any refusal.
- Budget (optional size_budget.json: {"bytes_total": N, "tris_play_total": M}): refuses a pull whose
  ship_bytes (or bytes when ship_bytes is not measured yet, with a warning) or gameplay-LOD triangles
  would cross it, counting everything already in the lock.
Stdlib only. Exit 0 = done, 1 = refused or failed.
"""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, tempfile

LOCK = "ASSETS.lock"


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def open_library(src, ref, tmp):
    """Return (library_dir, resolved_commit). Local paths are read in place (tests); URLs are fetched
    shallow and sparse, so a pull never downloads the whole library."""
    if os.path.isdir(src) and not ref:
        lib = os.path.join(src, "library") if os.path.isdir(os.path.join(src, "library")) else src
        return lib, "local"
    repo = os.path.join(tmp, "lib")
    os.makedirs(repo)
    git(repo, "init", "-q")
    git(repo, "remote", "add", "origin", src)
    git(repo, "config", "core.sparseCheckout", "true")
    git(repo, "sparse-checkout", "set", "--no-cone", "/library/manifest.json")
    git(repo, "fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", ref)
    git(repo, "checkout", "-q", "FETCH_HEAD")
    return os.path.join(repo, "library"), git(repo, "rev-parse", "HEAD")


def fetch_paths(lib, paths):
    repo = os.path.dirname(lib)
    if os.path.isdir(os.path.join(repo, ".git")):
        git(repo, "sparse-checkout", "add", *["/library/" + p for p in paths])


def resolve(rows, wanted):
    out, todo = [], list(wanted)
    while todo:
        i = todo.pop(0)
        if i in out:
            continue
        if i not in rows:
            raise SystemExit("REFUSED: %s is not in the library manifest" % i)
        out.append(i)
        todo.extend(rows[i].get("deps", []))
    return out


def is_sha(ref):
    return bool(re.fullmatch(r"[0-9a-f]{7,40}", ref or ""))


def verify(dest, expected=""):
    lock = json.load(open(os.path.join(dest, LOCK)))
    if expected:
        if not is_sha(expected):
            print("ASSETS VERIFY FAIL: --ref must be the pinned commit sha, not %r" % expected)
            return 1
        if not lock.get("commit", "").startswith(expected):
            print("ASSETS VERIFY FAIL: lock is pinned to %s, expected %s" % (lock.get("commit"), expected))
            return 1
    bad = []
    for i, a in lock["assets"].items():
        p = os.path.join(dest, a["path"])
        if not os.path.exists(p) or sha(p) != a["sha256"]:
            bad.append(i)
    for b in bad:
        print("FAIL", b, "missing or changed since the pull")
    print("ASSETS VERIFY %s: %d assets, %d bad" % ("PASS" if not bad else "FAIL", len(lock["assets"]), len(bad)))
    return 0 if not bad else 1


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--library")
    ap.add_argument("--ref", default="")
    ap.add_argument("--ids", default="")
    ap.add_argument("--want", help="file with one asset id per line")
    ap.add_argument("--dest", default="assets/lib")
    ap.add_argument("--allow-placeholder", action="store_true")
    ap.add_argument("--budget")
    ap.add_argument("--verify", action="store_true")
    ap.add_argument("--repin", action="store_true",
                    help="allow moving an existing lock to a new library commit; every kept entry is revalidated")
    a = ap.parse_args(argv)
    if a.verify:
        return verify(a.dest, a.ref)
    wanted = [x.strip() for x in a.ids.split(",") if x.strip()]
    if a.want:
        wanted += [l.strip() for l in open(a.want) if l.strip() and not l.startswith("#")]
    if not a.library or not wanted:
        ap.error("--library and at least one id are required")

    with tempfile.TemporaryDirectory() as tmp:
        lib, commit = open_library(a.library, a.ref, tmp)
        rows = {r["id"]: r for r in json.load(open(os.path.join(lib, "manifest.json")))["assets"]}
        ids = resolve(rows, wanted)
        for i in ids:
            st = rows[i]["status"]
            if st == "retired" or (st == "placeholder" and not a.allow_placeholder):
                print("REFUSED: %s is %s%s" % (i, st, "" if st == "retired" else " (use --allow-placeholder for prototypes)"))
                return 1

        lockp = os.path.join(a.dest, LOCK)
        lock = json.load(open(lockp)) if os.path.exists(lockp) else {"assets": {}}
        old_commit = lock.get("commit")
        if lock["assets"] and old_commit and old_commit != commit:
            kept = [k for k in lock["assets"] if k not in ids]
            if not a.repin:
                print("REFUSED: the lock is pinned to %s; this pull is %s. Re-run with --repin to move the pin "
                      "(every kept entry is revalidated)." % (old_commit[:12], commit[:12]))
                return 1
            for k in kept:
                r = rows.get(k)
                if r is None:
                    print("REFUSED: --repin: kept entry %s is not in the library at %s" % (k, commit[:12])); return 1
                if r["sha256"] != lock["assets"][k]["sha256"]:
                    print("REFUSED: --repin: kept entry %s changed at %s; pull it again explicitly" % (k, commit[:12])); return 1
                if r["status"] == "retired":
                    print("REFUSED: --repin: kept entry %s is %s at %s" % (k, r["status"], commit[:12])); return 1
                lock["assets"][k]["status"] = r["status"]
        if a.budget:
            b = json.load(open(a.budget))
            merged = dict(lock["assets"])
            for i in ids:
                r = rows[i]
                sb = r["stats"].get("ship_bytes")
                if sb is None:
                    print("WARN %s: ship_bytes not measured yet, counting file bytes" % i)
                merged[i] = {"bytes": sb if sb is not None else r["stats"]["bytes"],
                             "tris_play": (r.get("tris") or {}).get("play") or 0}
            tb = sum(x.get("bytes", 0) for x in merged.values())
            tt = sum(x.get("tris_play", 0) for x in merged.values())
            if "bytes_total" in b and tb > b["bytes_total"]:
                print("REFUSED: %d bytes would exceed the budget of %d" % (tb, b["bytes_total"])); return 1
            if "tris_play_total" in b and tt > b["tris_play_total"]:
                print("REFUSED: %d gameplay triangles would exceed the budget of %d" % (tt, b["tris_play_total"])); return 1

        fetch_paths(lib, [rows[i]["export"] for i in ids])
        staged = []
        for i in ids:
            r = rows[i]
            src = os.path.join(lib, r["export"])
            if sha(src) != r["sha256"]:
                print("REFUSED: %s does not match its manifest sha256" % i); return 1
            relp = os.path.relpath(r["export"], "exports")
            staged.append((i, src, relp, r))
        for i, src, relp, r in staged:
            dst = os.path.join(a.dest, relp)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copyfile(src, dst)
            lock["assets"][i] = {"path": relp.replace(os.sep, "/"), "sha256": r["sha256"], "license": r["license"],
                                 "status": r["status"], "source": r["source"],
                                 "bytes": r["stats"].get("ship_bytes") or r["stats"]["bytes"],
                                 "tris_play": (r.get("tris") or {}).get("play") or 0}
        lock.update({"library": a.library, "ref": a.ref or "local", "commit": commit})
        os.makedirs(a.dest, exist_ok=True)
        with open(lockp, "w") as fh:
            json.dump(lock, fh, indent=1, sort_keys=True)
            fh.write("\n")
    print("PULL PASS: %d assets (%d asked, %d deps) from %s @ %s -> %s" % (
        len(ids), len(wanted), len(ids) - len(set(wanted)), a.library, commit[:12], a.dest))
    return 0


if __name__ == "__main__":
    sys.exit(main())
