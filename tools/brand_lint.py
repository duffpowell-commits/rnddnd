#!/usr/bin/env python3
"""Brand hooks: page kit + brand lint, inherited by every game (work order Dec 16 2026, under Duff's
cleanup / horizon / unanimity mandates). The page-kit piece of the adopted publish pipeline; it does
NOT publish anything.

  python3 tools/brand_lint.py pagekit    [--root DIR]
  python3 tools/brand_lint.py logo       [--root DIR] [--repo NAME] [--canonical-file F | --canonical-url U]
  python3 tools/brand_lint.py disclosure [--root DIR] [--repo NAME]
  python3 tools/brand_lint.py naming     [--root DIR] [--repo NAME]
  python3 tools/brand_lint.py crew       [--root DIR] [--repo NAME] [--crew-master-dir DIR] [--record]
  python3 tools/brand_lint.py all        (all five, every finding reported)
Each prints "BRAND <CHECK> PASS", or "BRAND <CHECK> FAIL: <reason>" with exit 1.

1 pagekit     page_kit/ must hold description.md (non-empty), tags.txt (exactly 10 distinct non-empty
              tags, one per line), cover.png at exactly 630x500, and screenshots/ with >= 3 phone-size
              images (portrait, width >= 360, height/width between 1.6 and 2.3, e.g. 540x960, 1080x2400).
2 logo        branding/studio_logo.webp must be byte-identical (SHA-256) to the canonical master: the
              starter's copy. In godot-game-starter the master is the file itself, pinned by
              branding/studio_logo.sha256. Elsewhere it's fetched from the starter's main branch (or
              --canonical-file / --canonical-url). Missing, altered, or forked (another image whose
              name holds "logo", or another copy of the logo bytes anywhere in the repo) fails.
3 disclosure  package identity is the game's own (tools/check_package.py) AND page_kit/page.json has a
              non-empty "ai_disclosure" string that isn't a placeholder (TODO/TBD/DRAFT/PLACEHOLDER/
              FIXME/lorem). Presence only: the wording is Duff's to approve. page.json's "package", if
              given, must equal the declared package.
5 crew        page_kit/crew.json lists every crew character (CREW below) once, each with a non-empty
              one-line role and three files (Gemini's crew-kit contract, Dec 17 2026):
                portrait  branding/crew/studio_crew_<name>_portrait_v<N>.(png|webp)  512x512, hash-checked
                thumb     branding/crew/studio_crew_<name>_thumb_v<N>.(png|webp)     128x128, hash-checked
                ref       branding/crew/studio_crew_<name>_ref_v<N>.(png|webp)       any size, recorded
              each as {"path", "sha256"}. <name> = the character's name, lowercased, a-z0-9 only (this is
              the studio-level form of <game>_<category>_<name>_v<N>). The masters live ONLY in the
              starter, next to the logo master: in godot-game-starter every file must exist locally with
              its recorded hash, and every image in branding/crew/ must be listed (no orphans). Other
              repos check each file against the starter's main (or --crew-master-dir), and their
              crew.json must equal the starter's manifest (the approval record). Local copies (Duff's
              ruling, Dec 17 2026): a copy byte-identical to an approved master is legal anywhere; an
              image in a crew location (branding/crew/**, or named studio_crew_*) that isn't fails as
              divergent/unapproved; any other image within NEAR dHash bits of a master (or its mirror)
              fails as a renamed-and-modified copy. Limit: a cropped copy (~5%+) can fall outside
              NEAR. Appearance standard (Duff, Dec 17 2026): each entry's "appearance" declares
              third_eye and ear_piercings (true / false / "required"); a portrait recorded as approved
              fails unless both are true, except one of the eight pre-standard masters whose
              later_pass flag, manifest hash and verified portrait bytes all equal its pin in
              PRE_STANDARD_PINS, with a non-blank ruling (printed as FLAG). Any other flag fails. Pixels are Torque's intake gate, not this
              lint. Backdrop, no text, bare paws and 64px legibility are visual calls for Torque's
              intake, not this lint.
4 naming      art assets (images, models, textures under assets/, audio excluded) must be named
              <game>_<category>_<name>_v<N>.<ext>, <game> = the last part of the declared package.
              Every violation is listed; only ones not in assets/NAMING_BASELINE.txt (grandfathered
              paths, one per line) fail the check. Adopting it in an existing game: run
              `naming --write-baseline` once and commit the baseline.
"""
import argparse, hashlib, io, json, os, re, sys, urllib.request
from contextlib import redirect_stdout

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_package  # noqa: E402

STARTER_REPO = "godot-game-starter"
LOGO = "branding/studio_logo.webp"
LOGO_PIN = "branding/studio_logo.sha256"
LOGO_URL = "https://raw.githubusercontent.com/duffpowell-commits/godot-game-starter/main/" + LOGO
IMG = (".png", ".webp", ".jpg", ".jpeg", ".svg", ".gif")
ART = IMG + (".glb", ".gltf", ".fbx", ".obj", ".blend", ".ktx", ".ktx2", ".exr", ".hdr", ".tga", ".bmp", ".psd")
PLACEHOLDER = re.compile(r"\b(todo|tbd|draft|placeholder|fixme|lorem)\b", re.I)
SKIP_DIRS = {".git", ".godot", "node_modules", "tests", "grok_art", "docs"}


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def declared(root, repo):
    """(package, game slug) via check_package's rule, quietly."""
    gp = os.path.join(root, "GAME_PACKAGE")
    if os.path.isfile(gp):
        pkg = open(gp).read().strip().splitlines()[0].strip()
    else:
        pkg = check_package.slug_package(repo or check_package.repo_name(root))
    return pkg, pkg.rsplit(".", 1)[-1]


def walk(root):
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
        for f in files:
            yield os.path.relpath(os.path.join(d, f), root).replace(os.sep, "/")


# 1 -------------------------------------------------------------------------------------------
def decoded_size(path):
    """(w, h) after fully decoding every pixel, or (None, reason). A header alone isn't an image:
    a cover cut off after 48 bytes still reports its size (Codex review of 1f5f357, finding 2)."""
    from PIL import Image
    try:
        with Image.open(path) as im:
            im.load()
            return im.size, None
    except Exception as e:  # truncated, corrupt or not an image at all
        return None, "%s: %s" % (type(e).__name__, e)


def pagekit(a):
    from PIL import Image
    kit = os.path.join(a.root, "page_kit")
    if not os.path.isdir(kit):
        return ["page_kit/ is missing"]
    out = []
    desc = os.path.join(kit, "description.md")
    if not os.path.isfile(desc) or not open(desc).read().strip():
        out.append("page_kit/description.md is missing or empty")
    tp = os.path.join(kit, "tags.txt")
    if not os.path.isfile(tp):
        out.append("page_kit/tags.txt is missing")
    else:
        tags = [t.strip() for t in open(tp).read().splitlines() if t.strip()]
        if len(tags) != 10:
            out.append("page_kit/tags.txt has %d tags, needs exactly 10" % len(tags))
        elif len({t.lower() for t in tags}) != 10:
            out.append("page_kit/tags.txt repeats a tag")
    cp = os.path.join(kit, "cover.png")
    if not os.path.isfile(cp):
        out.append("page_kit/cover.png is missing")
    else:
        size, err = decoded_size(cp)
        if err:
            out.append("page_kit/cover.png can't be decoded (%s)" % err)
        elif size != (630, 500):
            out.append("page_kit/cover.png is %dx%d, needs 630x500" % size)
    sd = os.path.join(kit, "screenshots")
    shots = sorted(f for f in os.listdir(sd) if f.lower().endswith(IMG)) if os.path.isdir(sd) else []
    phone = []
    for f in shots:
        size, err = decoded_size(os.path.join(sd, f))
        if err:
            print("  can't decode screenshots/%s (%s); not counted" % (f, err))
            continue
        w, h = size
        if w >= 360 and 1.6 <= h / float(w) <= 2.3:
            phone.append(f)
        else:
            print("  not phone-size: screenshots/%s (%dx%d)" % (f, w, h))
    if len(phone) < 3:
        out.append("page_kit/screenshots/ has %d phone-size screenshots, needs at least 3" % len(phone))
    return out


# 2 -------------------------------------------------------------------------------------------
def logo(a):
    repo = a.repo or check_package.repo_name(a.root)
    path = os.path.join(a.root, LOGO)
    if not os.path.isfile(path):
        return ["%s is missing" % LOGO]
    have = sha(path)
    if a.canonical_file:
        want, src = sha(a.canonical_file), "canonical file %s" % a.canonical_file
    elif repo.lower() == STARTER_REPO and not a.canonical_url:
        pin = os.path.join(a.root, LOGO_PIN)
        if not os.path.isfile(pin):
            return ["%s (the master's pin) is missing" % LOGO_PIN]
        want, src = open(pin).read().split()[0].lower(), LOGO_PIN
    else:
        url = a.canonical_url or LOGO_URL
        try:
            want, src = hashlib.sha256(urllib.request.urlopen(url, timeout=30).read()).hexdigest(), url
        except OSError as e:
            return ["can't fetch the canonical logo from %s (%s)" % (url, e)]
    print("  logo %s, canonical %s (%s)" % (have[:12], want[:12], src))
    out = []
    if have != want:
        out.append("%s differs from the canonical master (sha256 %s..., want %s...)" % (LOGO, have[:12], want[:12]))
    for rel in walk(a.root):
        if rel == LOGO or not rel.lower().endswith(IMG):
            continue
        full = os.path.join(a.root, rel)
        if "logo" in os.path.basename(rel).lower():
            out.append("forked logo copy: %s (use %s)" % (rel, LOGO))
        elif os.path.getsize(full) == os.path.getsize(path) and sha(full) == have:
            out.append("forked logo copy: %s has the logo's bytes (use %s)" % (rel, LOGO))
    return out


# 3 -------------------------------------------------------------------------------------------
def disclosure(a):
    out = []
    argv = ["check_package.py", "--root", a.root] + (["--repo", a.repo] if a.repo else [])
    buf, old = io.StringIO(), sys.argv
    try:
        sys.argv = argv
        with redirect_stdout(buf):
            rc = check_package.main()
    finally:
        sys.argv = old
    if rc != 0:
        out.append("package: " + buf.getvalue().strip().splitlines()[-1].replace("PACKAGE CHECK FAIL: ", ""))
    pj = os.path.join(a.root, "page_kit", "page.json")
    try:
        page = json.load(open(pj))
    except (OSError, ValueError) as e:
        return out + ["page_kit/page.json is missing or not JSON (%s)" % e]
    disc = page.get("ai_disclosure")
    if not isinstance(disc, str) or not disc.strip():
        out.append("page_kit/page.json ai_disclosure is missing or empty (wording is Duff's to approve)")
    elif PLACEHOLDER.search(disc):
        out.append("page_kit/page.json ai_disclosure is a placeholder (%r), not an approved line" % disc[:60])
    pkg, _ = declared(a.root, a.repo)
    if "package" in page and page["package"] != pkg:
        out.append("page_kit/page.json package %r is not the declared package %r" % (page["package"], pkg))
    return out


# 4 -------------------------------------------------------------------------------------------
def naming(a):
    _, game = declared(a.root, a.repo)
    rx = re.compile(r"^%s_[a-z0-9]+_[a-z0-9][a-z0-9_-]*_v\d+\.[a-z0-9]+$" % re.escape(game))
    bp = os.path.join(a.root, "assets", "NAMING_BASELINE.txt")
    base = set()
    if os.path.isfile(bp):
        base = {l.strip() for l in open(bp) if l.strip() and not l.startswith("#")}
    viol = []
    for rel in walk(a.root):
        if not rel.startswith("assets/") or not rel.lower().endswith(ART):
            continue
        if not rx.match(os.path.basename(rel)):
            viol.append(rel)
    new = [v for v in viol if v not in base]
    for v in viol:
        print("  %s %s" % ("NEW " if v in new else "base", v))
    for s in sorted(base - set(viol)):
        print("  stale baseline entry (fixed or gone; delete it): %s" % s)
    print("  pattern: %s_<category>_<name>_v<N>.<ext>; %d violation(s), %d new" % (game, len(viol), len(new)))
    if a.write_baseline:  # one-time adoption in an existing game: grandfather what's there today
        os.makedirs(os.path.dirname(bp), exist_ok=True)
        open(bp, "w").write("# Art assets that predate the naming contract (%s_<category>_<name>_v<N>.<ext>).\n"
                            "# Written by brand_lint.py naming --write-baseline; delete lines as files are renamed.\n"
                            % game + "".join(v + "\n" for v in sorted(viol)))
        print("  wrote %s (%d paths)" % (os.path.relpath(bp, a.root), len(viol)))
        return []
    return ["art asset not named %s_<category>_<name>_v<N>.<ext>: %s" % (game, v) for v in new]


CREW = ["Torque", "Reynard", "Blitzo", "Vig", "Claude", "Codex", "Shug", "Draper", "Duet", "Gemini"]
CREW_DIR = "branding/crew"
# Appearance standard (Duff's ruling, Dec 17 2026): every crew fox portrait carries a third-eye
# marking centered on the forehead and stacked ear piercings. The lint can't judge pixels; it checks
# the declared record in crew.json ("appearance"), which Torque's visual intake gate verifies.
STANDARD = ("third_eye", "ear_piercings")
# The masters approved before the standard, pinned HERE, in the lint's own rule data, by the SHA-256
# of the portrait Duff approved (crew-portrait-sets-8.zip, Dec 17 2026; equal to the committed files
# and to crew.json at a321023). Only these may carry a "later_pass" flag for a missing feature (Duff:
# "flagged for a later pass, not reopened now"), and a flag counts only when the flag's hash, the
# manifest's portrait hash and the verified bytes of the portrait all equal the pin below. The pins
# don't come from the candidate manifest, so editing both manifest hashes together can't move the
# exception onto new art (Codex review of a321023, finding 1). New art must meet the standard.
# Changing a pin is a reviewed change to this file.
PRE_STANDARD_PINS = {
    "Torque": "50958392998a5ee0b36a250a159b0a99e6d17be8f59846bb610b49f76ee70e5f",
    "Vig": "7727fd8557605a7dcad6d774e73be09fb32bfde2d196ef55baf5e4ab3ec8ed1d",
    "Blitzo": "a9da879dda1fb8ba6ced7aa5a9c2c01a2634f42b0a400c574905a95712337fe6",
    "Claude": "201c7d4a97e1dba02cf654e8dab795321ee71bd2e2ba49a309ecb0e1230173f3",
    "Codex": "d632cc9c772b9a34590f5a08e260499b0dbdee59c930ed11449af2d977b2e280",
    "Draper": "223b523377f9efb1e2c435f57e3d50a2bb0ba093d09260a54a4c08e9bd50490a",
    "Duet": "4393af76f16bd0abe17c1055ec4d0500a05f707f8161d865d9e448e8fd68f954",
    "Gemini": "205365c697902ed78bc0b41b9ff9a126886a6dda34c69aa2a93af5f61d960492",
}
CREW_URL = "https://raw.githubusercontent.com/duffpowell-commits/godot-game-starter/main/"


# 5 -------------------------------------------------------------------------------------------
KINDS = {"portrait": (512, 512), "thumb": (128, 128), "ref": None}  # Gemini's crew-kit contract


FIXTURES = "tests/fixtures/brand"  # this lint's stand-in fixtures
# Formats the crew scan judges (Codex review of a58af94, finding 1: BMP/TGA skipped every check).
# Location/name rule: every art format. Fingerprint: every raster format Pillow can decode, minus
# data formats and EPS/PS (decoding those shells out to Ghostscript).
NOT_RASTER = {".pdf", ".ps", ".eps", ".mpeg", ".mpg", ".h5", ".hdf", ".grib", ".bufr", ".fit", ".fits",
              ".emf", ".wmf"}


def crew_formats():
    """(art extensions for the location rule, raster extensions for the fingerprint)."""
    from PIL import Image
    raster = {e.lower() for e in Image.registered_extensions()} - NOT_RASTER
    return raster | {e.lower() for e in IMG + ART} | NOT_RASTER, raster
NEAR = 10  # dHash bits: resize/re-encode/brighten/tint of a real portrait = 0; different characters >= 14


def dhash(im):
    """64-bit difference hash of a PIL image (grayscale 9x8, left < right)."""
    from PIL import Image
    p = list(im.convert("L").resize((9, 8), Image.LANCZOS).tobytes())
    return sum(1 << i for i in range(64) if p[(i // 8) * 9 + i % 8] < p[(i // 8) * 9 + i % 8 + 1])


def dhashes(data_or_path):
    """(dhash, dhash of the mirror image), or None if it can't be decoded."""
    from PIL import Image
    try:
        im = Image.open(io.BytesIO(data_or_path) if isinstance(data_or_path, bytes) else data_or_path)
        im.load()
        return dhash(im), dhash(im.transpose(Image.FLIP_LEFT_RIGHT))
    except Exception:
        return None


def crew_bytes(a, starter, path):
    """(bytes or None, where) for a crew file: local in the starter, else master dir, else starter main."""
    if starter or a.crew_master_dir:
        full = os.path.join(a.root if starter else a.crew_master_dir, path)
        return (open(full, "rb").read() if os.path.isfile(full) else None,
                "in the starter" if starter else "in the master dir")
    try:
        return urllib.request.urlopen(CREW_URL + path, timeout=30).read(), "on the starter's main"
    except OSError:
        return None, "on the starter's main"


def crew(a):
    from PIL import Image
    repo = a.repo or check_package.repo_name(a.root)
    starter = repo.lower() == STARTER_REPO and not a.crew_master_dir
    mpath = os.path.join(a.root, "page_kit", "crew.json")
    try:
        man = json.load(open(mpath))
        entries = man["crew"]
        assert isinstance(entries, list)
    except (OSError, ValueError, KeyError, AssertionError) as e:
        return ["page_kit/crew.json is missing or has no \"crew\" list (%s)" % e]
    if a.record:  # starter only: write each local master's SHA-256 into crew.json once the art lands
        if not starter:
            return ["--record only runs where the masters live (godot-game-starter)"]
        for e in entries:
            for kind in KINDS:
                slot = e.get(kind) or {}
                full = os.path.join(a.root, str(slot.get("path", "")))
                if slot.get("path") and os.path.isfile(full):
                    slot["sha256"] = sha(full)
                    print("  recorded %s %s" % (slot["path"], slot["sha256"][:12]))
        open(mpath, "w").write(json.dumps(man, indent=2, ensure_ascii=False) + "\n")
    out, listed, masters, near = [], set(), {}, {}  # masters: (size, sha256) -> path; near: path -> dHash
    verified_portrait = {}  # name -> SHA-256 of the portrait bytes actually read
    names = [str(e.get("name", "")) for e in entries]
    for n in CREW:
        if names.count(n) == 0:
            out.append("crew member %s has no entry in crew.json" % n)
        elif names.count(n) > 1:
            out.append("crew member %s is listed %d times" % (n, names.count(n)))
    for n in sorted(set(names) - set(CREW)):
        out.append("crew.json lists %r, who isn't on the crew roster (tools/brand_lint.py CREW)" % n)
    if not starter:  # the starter's manifest is the approval record; a game can't approve its own fork
        try:
            if a.crew_master_dir:
                approved = json.load(open(os.path.join(a.crew_master_dir, "page_kit", "crew.json")))["crew"]
            else:
                approved = json.loads(urllib.request.urlopen(CREW_URL + "page_kit/crew.json", timeout=30).read())["crew"]
            appr = {(str(e.get("name")), k): (e.get(k) or {}) for e in approved for k in KINDS}
            appr_look = {str(e.get("name")): e.get("appearance") for e in approved}
        except (OSError, ValueError, KeyError, TypeError) as ex:
            appr = None
            out.append("can't read the starter's crew manifest, the approval record (%s)" % ex)
        if appr is not None:
            for e in entries:
                for k in KINDS:
                    mine, theirs = (e.get(k) or {}), appr.get((str(e.get("name")), k))
                    if theirs is None:
                        out.append("%s %s isn't in the starter's manifest (unapproved)" % (e.get("name"), k))
                    elif (mine.get("path"), str(mine.get("sha256", "")).lower()) != (theirs.get("path"), str(theirs.get("sha256", "")).lower()):
                        out.append("%s %s in crew.json differs from the starter's approved manifest (here %s %s..., approved %s %s...)"
                                   % (e.get("name"), k, mine.get("path"), str(mine.get("sha256", ""))[:12],
                                      theirs.get("path"), str(theirs.get("sha256", ""))[:12]))
                if e.get("appearance") != appr_look.get(str(e.get("name"))):
                    out.append("%s appearance in crew.json differs from the starter's approved manifest" % e.get("name"))
    for e in entries:
        n = str(e.get("name", ""))
        slug = re.sub(r"[^a-z0-9]", "", n.lower())
        if not str(e.get("role", "")).strip():
            out.append("%s: role is empty" % n)
        for kind, size in KINDS.items():
            slot = e.get(kind) if isinstance(e.get(kind), dict) else {}
            path, want = str(slot.get("path", "")), str(slot.get("sha256", "")).lower()
            if not re.match(r"^%s/studio_crew_%s_%s_v\d+\.(png|webp)$" % (CREW_DIR, re.escape(slug), kind), path):
                out.append("%s: %s path %r isn't %s/studio_crew_%s_%s_v<N>.png"
                           % (n, kind, path, CREW_DIR, slug, kind))
                continue
            listed.add(path)
            hashed = kind != "ref"  # portrait + thumb are hash-checked; ref is recorded (checked if given)
            if hashed and not re.match(r"^[0-9a-f]{64}$", want):
                out.append("%s: no master SHA-256 recorded for %s" % (n, path))
            data, where = crew_bytes(a, starter, path)
            if data is None:
                out.append("%s: %s %s doesn't exist %s" % (n, kind, path, where))
                continue
            got_sha = hashlib.sha256(data).hexdigest()
            if kind == "portrait":
                verified_portrait[n] = got_sha
            if re.match(r"^[0-9a-f]{64}$", want) and got_sha != want:
                out.append("%s: %s doesn't match its master hash (%s..., manifest %s...)"
                           % (n, path, got_sha[:12], want[:12]))
            elif got_sha == want or (kind == "ref" and not want):
                masters[(len(data), got_sha)] = path
                hs = dhashes(data)
                if hs:
                    near[path] = hs[0]
            if size:
                got = Image.open(io.BytesIO(data)).size
                if got != size:
                    out.append("%s: %s is %dx%d, needs %dx%d" % (n, path, got[0], got[1], size[0], size[1]))
    # Appearance standard: approved portraits must declare both features true (see STANDARD).
    for e in entries:
        n = str(e.get("name", ""))
        look = e.get("appearance")
        if not isinstance(look, dict):
            out.append("%s: no appearance record (needs %s)" % (n, " + ".join(STANDARD)))
            continue
        portrait_sha = str((e.get("portrait") or {}).get("sha256", "")).lower()
        approved = bool(re.match(r"^[0-9a-f]{64}$", portrait_sha))
        # Any supplied flag is validated first, whether or not a field is false (Codex review of
        # a321023, finding 2): eligibility, a real ruling, and the pinned historical digest.
        flag_ok = False
        if "later_pass" in look:
            later, pin = look["later_pass"], PRE_STANDARD_PINS.get(n)
            ruling = later.get("ruling") if isinstance(later, dict) else None
            if pin is None:
                out.append("%s: later_pass is only for the eight pre-standard masters (%s)"
                           % (n, ", ".join(PRE_STANDARD_PINS)))
            elif not isinstance(later, dict):
                out.append("%s: later_pass must be an object with ruling + portrait_sha256" % n)
            elif not isinstance(ruling, str) or not ruling.strip():
                out.append("%s: later_pass has no ruling (got %r); a flag needs the ruling as text" % (n, ruling))
            elif str(later.get("portrait_sha256", "")).lower() != pin:
                out.append("%s: later_pass names portrait %s..., not the pinned pre-standard master %s...; "
                           "new art must meet the standard" % (n, str(later.get("portrait_sha256", ""))[:12], pin[:12]))
            elif portrait_sha != pin or verified_portrait.get(n) != pin:
                out.append("%s: later_pass covers only the pinned pre-standard portrait %s..., but the portrait is "
                           "now %s... (manifest) / %s... (bytes); new art must meet the standard"
                           % (n, pin[:12], portrait_sha[:12], str(verified_portrait.get(n, "unread"))[:12]))
            else:
                flag_ok = True
        for f in STANDARD:
            v = look.get(f, None)
            if f not in look:
                out.append("%s: appearance.%s is missing (the standard applies to all ten)" % (n, f))
            elif v is True:
                continue
            elif v == "required":
                if approved:
                    out.append("%s: portrait is recorded as approved but appearance.%s is only declared "
                               "required; Torque's intake must verify it and set true" % (n, f))
            elif v is False:
                if flag_ok:
                    print("  FLAG later pass: %s lacks %s (%s)" % (n, f, look["later_pass"]["ruling"].strip()))
                elif approved:
                    out.append("%s: portrait is recorded as approved while appearance.%s is false" % (n, f))
                else:
                    out.append("%s: appearance.%s is false; declare it required until the portrait lands" % (n, f))
            else:
                out.append("%s: appearance.%s must be true, false or \"required\" (got %r)" % (n, f, v))
    # Local copies (Duff's ruling, Dec 17 2026: games may hold their own copy of the crew art).
    # A copy is LEGAL when byte-identical to an approved, verified master. It FAILS when it is:
    #   divergent/unapproved - an art file in a crew location (anywhere under branding/crew/, or
    #                          named studio_crew_*) that isn't byte-identical to an approved master;
    #                          in the starter that's an unlisted extra at any depth (Codex review of
    #                          a58af94, finding 2: nested extras used to be skipped);
    #   renamed-and-modified - any other decodable image whose dHash (or its mirror's) is within NEAR
    #                          bits of a master's but whose bytes differ (re-encoded, resized, tinted).
    # Every art format is judged; no format skips (finding 1). The content machinery from the Codex
    # round (size, then SHA-256) does the identical match. In the starter, only the manifest's listed
    # master paths are skipped (the per-entry checks above judge those); every other file is scanned.
    art_exts, raster_exts = crew_formats()
    sizes, legal = {sz for sz, _ in masters}, []
    for d, dirs, fs in os.walk(a.root):
        dirs[:] = [x for x in dirs if x not in (".git", ".godot", "node_modules")]
        rel_d = os.path.relpath(d, a.root).replace(os.sep, "/")
        in_crew_dir = rel_d == CREW_DIR or rel_d.startswith(CREW_DIR + "/")
        for f in fs:
            full = os.path.join(d, f)
            rel = os.path.relpath(full, a.root).replace(os.sep, "/")
            if starter and rel in listed:
                continue
            try:
                sz = os.path.getsize(full)
            except OSError:
                continue
            if sz in sizes:
                digest = sha(full)
                if (sz, digest) in masters:
                    legal.append((rel, masters[(sz, digest)]))
                    continue
            ext = os.path.splitext(f)[1].lower()
            crew_named = f.lower().startswith("studio_crew_")
            if ext not in art_exts and not crew_named:
                continue
            # The lint's own stand-in fixtures (inherited by every game) are fake crew art by design:
            # excused from the location/name rule only; the identical and dHash rules still scan them.
            fixture = rel.startswith(FIXTURES + "/")
            if (in_crew_dir or crew_named) and not fixture:
                why = "isn't listed in crew.json and " if starter else ""
                out.append("crew art %s %sisn't byte-identical to any approved master (divergent or unapproved)"
                           % (rel, why))
                continue
            if near and ext in raster_exts and sz <= 40 * 1024 * 1024:
                hs = dhashes(full)
                if hs:
                    best = min(((min(bin(hs[0] ^ h).count("1"), bin(hs[1] ^ h).count("1")), p)
                                for p, h in near.items()), default=None)
                    if best and best[0] <= NEAR:
                        out.append("%s is a modified copy of crew master %s (dHash distance %d); use the master "
                                   "byte-for-byte or nothing" % (rel, best[1], best[0]))
    for rel, m in legal:
        print("  legal local copy: %s == %s" % (rel, m))
    print("  crew: %d listed, roster %d, masters %s, %d legal local copies"
          % (len(entries), len(CREW), "local (starter)" if starter else (a.crew_master_dir or CREW_URL), len(legal)))
    return out


CHECKS = {"pagekit": pagekit, "logo": logo, "disclosure": disclosure, "naming": naming, "crew": crew}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("check", choices=list(CHECKS) + ["all"])
    ap.add_argument("--root", default=".")
    ap.add_argument("--repo", default=None)
    ap.add_argument("--canonical-file", default=None)
    ap.add_argument("--canonical-url", default=None)
    ap.add_argument("--crew-master-dir", default=None, help="crew: read masters here instead of the starter")
    ap.add_argument("--record", action="store_true", help="crew (starter only): record master hashes")
    ap.add_argument("--write-baseline", action="store_true", help="naming: grandfather today's violations")
    a = ap.parse_args()
    rc = 0
    for name in (CHECKS if a.check == "all" else [a.check]):
        finds = CHECKS[name](a)
        if finds:
            if len(finds) > 5:  # print every finding, so "listed above" is true for every check
                for f in finds:
                    print("  - " + f)
            more = " | ... and %d more (listed above)" % (len(finds) - 5) if len(finds) > 5 else ""
            print("BRAND %s FAIL: %s%s" % (name.upper(), " | ".join(finds[:5]), more))
            rc = 1
        else:
            print("BRAND %s PASS" % name.upper())
    return rc


if __name__ == "__main__":
    sys.exit(main())
