#!/usr/bin/env python3
"""Universal check 4: Gate B receipt (Torque work order, Dec 16 2026).

CI recomputes each built artifact's byte size and SHA-256 and posts them on the PR, so a receipt
anyone writes ("APK 41,203,112 bytes, sha256 ab12...") can be checked against the artifact itself.

  python3 tools/receipt.py make FILE... [--json OUT] [--md OUT] [--head SHA] [--run URL]
      -> one line per file: "RECEIPT <name> <bytes> <sha256>"; optional JSON + Markdown comment.
  python3 tools/receipt.py verify RECEIPT.json FILE...
      -> RECEIPT VERIFY PASS, or RECEIPT VERIFY FAIL: <reason> (exit 1): every file must be in the
         receipt with the same size and SHA-256, and every receipt entry must have its file.
"""
import argparse, hashlib, json, os, sys

MARKER = "<!-- gate-b-receipt -->"


def measure(path):
    h, n = hashlib.sha256(), 0
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
            n += len(chunk)
    return {"name": os.path.basename(path), "bytes": n, "sha256": h.hexdigest()}


def dupes(names):
    seen, d = set(), []
    for n in names:
        if n in seen and n not in d:
            d.append(n)
        seen.add(n)
    return d


def make(a):
    d = dupes(os.path.basename(p) for p in a.files)
    if d:  # one name, two files: a receipt keyed by name can't say which one it measured
        print("RECEIPT MAKE FAIL: duplicate file name(s) %s" % ", ".join(d))
        return 1
    items = [measure(p) for p in a.files]
    for it in items:
        print("RECEIPT %s %d %s" % (it["name"], it["bytes"], it["sha256"]))
    doc = {"head": a.head, "source": a.source, "run": a.run, "artifacts": items}
    if a.json:
        json.dump(doc, open(a.json, "w"), indent=2)
    if a.md:
        rows = "\n".join("| `%s` | %s | `%s` |" % (it["name"], format(it["bytes"], ","), it["sha256"]) for it in items)
        open(a.md, "w").write(
            "%s\n**Gate B receipt (CI-computed)** for head `%s`%s%s\n\n| artifact | bytes | sha256 |\n|---|---:|---|\n%s\n\n"
            "Recomputed by CI from the built files. A receipt that doesn't match these numbers isn't for this build. "
            "Check a download with `sha256sum`, or `python3 tools/receipt.py verify receipt.json FILE`.\n"
            % (MARKER, a.head or "?",
               ("; built from verified checkout `%s`" % a.source) if a.source else "",
               (" — [run](%s)" % a.run) if a.run else "", rows))
    return 0


def verify(a):
    try:
        doc = json.load(open(a.receipt))
        names = [it["name"] for it in doc["artifacts"]]
        want = {it["name"]: it for it in doc["artifacts"]}
    except (OSError, ValueError, KeyError, TypeError) as e:
        print("RECEIPT VERIFY FAIL: unreadable receipt (%s)" % e)
        return 1
    # Duplicate names on either side would let one entry silently stand for two files
    # (Codex review of 1b5d745, finding 3), so both sides must be unique before comparing.
    d = dupes(names)
    if d:
        print("RECEIPT VERIFY FAIL: receipt lists %s more than once" % ", ".join(d))
        return 1
    d = dupes(os.path.basename(p) for p in a.files)
    if d:
        print("RECEIPT VERIFY FAIL: two files given named %s; verify one at a time" % ", ".join(d))
        return 1
    got = {os.path.basename(p): measure(p) for p in a.files}
    for name, g in got.items():
        w = want.get(name)
        if w is None:
            print("RECEIPT VERIFY FAIL: %s is not in the receipt" % name)
            return 1
        if int(w.get("bytes", -1)) != g["bytes"]:
            print("RECEIPT VERIFY FAIL: %s is %d bytes, receipt says %s" % (name, g["bytes"], w.get("bytes")))
            return 1
        if str(w.get("sha256", "")).lower() != g["sha256"]:
            print("RECEIPT VERIFY FAIL: %s sha256 is %s, receipt says %s" % (name, g["sha256"], w.get("sha256")))
            return 1
        print("ok %s %d %s" % (name, g["bytes"], g["sha256"]))
    missing = sorted(set(want) - set(got))
    if missing:
        print("RECEIPT VERIFY FAIL: receipt lists %s but no such file was given" % ", ".join(missing))
        return 1
    print("RECEIPT VERIFY PASS")
    return 0


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    m = sub.add_parser("make")
    m.add_argument("files", nargs="+")
    m.add_argument("--json")
    m.add_argument("--md")
    m.add_argument("--head")
    m.add_argument("--run")
    m.add_argument("--source", help="the commit the artifacts were built from (verified by the caller)")
    v = sub.add_parser("verify")
    v.add_argument("receipt")
    v.add_argument("files", nargs="+")
    a = ap.parse_args()
    return make(a) if a.cmd == "make" else verify(a)


if __name__ == "__main__":
    sys.exit(main())
