#!/usr/bin/env python3
"""Rebuild the crew_* stand-in fixtures for tools/brand_lint.py crew (never real art).

Run from the repo root: python3 tests/fixtures/brand/make_crew_fixtures.py
Stand-ins are patterned (not flat) so each character has its own dHash: the near-duplicate rule
needs that. The script asserts portraits of different characters stay > NEAR bits apart.

Starter mode (masters local, --repo godot-game-starter):
  crew_pass, crew_fail_missing_file, crew_fail_hash, crew_fail_name, crew_fail_unlisted,
  crew_fail_roster, crew_fail_size,
  crew_pass_nested_copy               a byte-identical extra nested under branding/crew/ -> legal
  crew_fail_nested_divergent          that legal extra + a tinted nested PNG (Codex, a58af94 #2)
  Appearance standard (Duff, Dec 17 2026; every stand-in declares third_eye + ear_piercings true):
  crew_fail_std_false                 approved Codex entry with third_eye false, no flag
  crew_fail_std_missing               Vig's appearance has no ear_piercings field
  crew_pass_std_later_pass            Claude false + a later_pass flag, portrait = the REAL pinned
                                      Claude master (PRE_STANDARD_PINS names real bytes)
  crew_fail_std_later_pass_stale      a flag naming a hash that isn't the pin
  crew_fail_std_flag_both_hashes      portrait replaced and BOTH manifest hashes moved to the new
                                      art (Codex review of a321023, finding 1)
  crew_fail_std_flag_pin_new_art      the flag still names the pin, but the portrait is new art
  crew_fail_std_null_ruling           real pinned bytes, but the flag's ruling is JSON null (finding 2)
  crew_fail_std_flag_not_allowed      Reynard (not pre-standard) false + a later_pass flag
  crew_fail_std_flag_ninth            Reynard, both features true, carrying an inert flag (finding 2)
  crew_fail_std_required_approved     Shug approved while still only declared "required"
Game mode (masters = crew_pass via --crew-master-dir, Duff's ruling Dec 17 2026):
  crew_game_pass                      no local art
  crew_game_pass_local_copies         byte-identical copies: all 30 under branding/crew/ (what the
                                      template copies), renamed + nested extras -> legal
  crew_game_pass_unrelated_art        the game's own unrelated art -> no false positive
  crew_game_fail_divergent            a modified file at a master's own path
  crew_game_fail_unapproved           new art under branding/crew/ that no manifest approves
  crew_game_fail_renamed_modified     Codex portrait re-encoded + resized, renamed into assets/art
  crew_game_fail_mirrored             Codex portrait mirrored, renamed into assets/art
  crew_game_fail_manifest_fork        game's crew.json re-points Codex at a forked image's hash
  crew_game_fail_bmp                  Codex portrait re-encoded as BMP, renamed into assets/art
                                      (Codex review of a58af94 #1)
  crew_game_fail_tga                  tinted Codex portrait as TGA at branding/crew/ (a58af94 #1)
  crew_game_fail_tga_renamed          the same tinted TGA renamed into assets/art (fingerprint only)
  crew_game_fail_std_drift            the game edits an appearance record away from the starter's
"""
import hashlib, io, json, os, shutil, sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
import brand_lint  # noqa: E402

B = "tests/fixtures/brand"
CREW = brand_lint.CREW
SIZES = {"portrait": (512, 512), "thumb": (128, 128), "ref": (96, 64)}


def pattern(i, size, kind):
    """A distinct, compressible stand-in: an angled two-tone split plus blocks placed by index."""
    w, h = size
    im = Image.new("RGB", (512, 512), (20 + i * 20, 40, 200 - i * 15))
    d = ImageDraw.Draw(im)
    bits = [(i >> b) & 1 for b in range(4)] + [((i * 7) >> b) & 1 for b in range(4)]
    for r in range(8):  # 8 rows of 9 cells: a per-character on/off layout drives the dHash
        for c in range(9):
            on = (bits[(r + c) % 8] ^ ((r * c + i) % 3 == 0))
            if on:
                d.rectangle([c * 57, r * 64, c * 57 + 56, r * 64 + 63], fill=(240, 220 - i * 10, 60 + i * 15))
    if kind == "ref":
        d.ellipse([150, 150, 362, 362], outline=(255, 255, 255), width=12)
    return im.resize((w, h), Image.LANCZOS) if (w, h) != (512, 512) else im


def save(im, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path)


def build(root, drop=None, bad_name=None, wrong_hash=None, orphan=False, omit=None, bad_size=None):
    entries = []
    for i, n in enumerate(CREW):
        e = {"name": n, "role": "Fixture role for %s" % n,
             "appearance": {"third_eye": True, "ear_piercings": True}}
        for k, (w, h) in SIZES.items():
            slug = n.lower()
            fn = "branding/crew/studio_crew_%s_%s_v1.png" % (slug, k)
            if (n, k) == bad_name:
                fn = "branding/crew/%s_%s.png" % (slug, k)
            size = (64, 64) if (n, k) == bad_size else (w, h)
            full = os.path.join(root, fn)
            save(pattern(i, size, k), full)
            digest = hashlib.sha256(open(full, "rb").read()).hexdigest()
            if (n, k) == drop:
                os.remove(full)
            if (n, k) == wrong_hash:
                digest = "0" * 64
            e[k] = {"path": fn, "sha256": digest}
        if n != omit:
            entries.append(e)
    if orphan:
        save(pattern(13, (512, 512), "portrait"), os.path.join(root, "branding/crew/studio_crew_mystery_portrait_v1.png"))
    os.makedirs(os.path.join(root, "page_kit"), exist_ok=True)
    open(os.path.join(root, "page_kit/crew.json"), "w").write(json.dumps({"crew": entries}, indent=2) + "\n")


def game(name, manifest_from="crew_pass"):
    root = os.path.join(B, name)
    os.makedirs(os.path.join(root, "page_kit"), exist_ok=True)
    shutil.copy(os.path.join(B, manifest_from, "page_kit/crew.json"), os.path.join(root, "page_kit/crew.json"))
    return root


def main():
    for d in os.listdir(B):
        if d.startswith("crew_"):
            shutil.rmtree(os.path.join(B, d))
    build(B + "/crew_pass")
    build(B + "/crew_fail_missing_file", drop=("Reynard", "portrait"))
    build(B + "/crew_fail_hash", wrong_hash=("Codex", "thumb"))
    build(B + "/crew_fail_name", bad_name=("Blitzo", "portrait"))
    build(B + "/crew_fail_unlisted", orphan=True)
    build(B + "/crew_fail_roster", omit="Draper")
    build(B + "/crew_fail_size", bad_size=("Shug", "thumb"))

    master = os.path.join(B, "crew_pass", "branding/crew/studio_crew_codex_portrait_v1.png")
    codex = Image.open(master).convert("RGB")
    game("crew_game_pass")
    root = game("crew_game_pass_local_copies")
    shutil.copytree(os.path.join(B, "crew_pass/branding"), os.path.join(root, "branding"))
    shutil.copy(master, os.path.join(root, "branding/crew/archive_avatar.png"))
    os.makedirs(os.path.join(root, "branding/crew/archive"), exist_ok=True)
    shutil.copy(master, os.path.join(root, "branding/crew/archive/avatar.png"))
    os.makedirs(os.path.join(root, "assets/art"), exist_ok=True)
    shutil.copy(master, os.path.join(root, "assets/art/mygame_ui_avatar_v1.png"))
    root = game("crew_game_pass_unrelated_art")
    hero = Image.new("RGB", (512, 512), (10, 10, 10))
    ImageDraw.Draw(hero).polygon([(0, 512), (256, 0), (512, 512)], fill=(200, 30, 30))
    save(hero, os.path.join(root, "assets/art/mygame_char_hero_v1.png"))
    root = game("crew_game_fail_divergent")
    tinted = Image.blend(codex, Image.new("RGB", codex.size, (255, 0, 0)), 0.15)
    save(tinted, os.path.join(root, "branding/crew/studio_crew_codex_portrait_v1.png"))
    root = game("crew_game_fail_unapproved")
    save(pattern(13, (512, 512), "portrait"), os.path.join(root, "branding/crew/studio_crew_mystery_portrait_v1.png"))
    root = game("crew_game_fail_renamed_modified")
    buf = io.BytesIO()
    codex.resize((300, 300), Image.LANCZOS).save(buf, "JPEG", quality=70)
    save(Image.open(io.BytesIO(buf.getvalue())), os.path.join(root, "assets/art/mygame_ui_avatar_v1.png"))
    root = game("crew_game_fail_mirrored")
    save(codex.transpose(Image.FLIP_LEFT_RIGHT), os.path.join(root, "assets/art/mygame_ui_badge_v1.png"))
    root = game("crew_game_fail_manifest_fork")
    fork = os.path.join(root, "branding/crew/studio_crew_codex_portrait_v1.png")
    save(tinted, fork)
    m = json.load(open(os.path.join(root, "page_kit/crew.json")))
    for e in m["crew"]:
        if e["name"] == "Codex":
            e["portrait"]["sha256"] = hashlib.sha256(open(fork, "rb").read()).hexdigest()
    open(os.path.join(root, "page_kit/crew.json"), "w").write(json.dumps(m, indent=2) + "\n")

    root = game("crew_game_fail_std_drift")  # the game edits Claude's appearance record
    gp = os.path.join(root, "page_kit/crew.json")
    gm = json.load(open(gp))
    for e in gm["crew"]:
        if e["name"] == "Claude":
            e["appearance"]["third_eye"] = "required"
    open(gp, "w").write(json.dumps(gm, indent=2) + "\n")
    root = game("crew_game_fail_bmp")
    save(codex.convert("RGB"), os.path.join(root, "assets/art/mygame_ui_avatar_v1.bmp"))
    root = game("crew_game_fail_tga")
    save(tinted, os.path.join(root, "branding/crew/studio_crew_codex_portrait_v1.tga"))
    root = game("crew_game_fail_tga_renamed")
    save(tinted, os.path.join(root, "assets/art/mygame_fx_glow_v1.tga"))
    for name, divergent in (("crew_pass_nested_copy", False), ("crew_fail_nested_divergent", True)):
        root = os.path.join(B, name)
        shutil.copytree(os.path.join(B, "crew_pass"), root)
        os.makedirs(os.path.join(root, "branding/crew/archive"), exist_ok=True)
        shutil.copy(master, os.path.join(root, "branding/crew/archive/codex_copy.png"))
        if divergent:
            save(tinted, os.path.join(root, "branding/crew/archive/avatar.png"))

    def std(name, edit):
        root = os.path.join(B, name)
        shutil.copytree(os.path.join(B, "crew_pass"), root)
        p = os.path.join(root, "page_kit/crew.json")
        m = json.load(open(p))
        for e in m["crew"]:
            edit(e, root)
        open(p, "w").write(json.dumps(m, indent=2) + "\n")

    real_claude = "branding/crew/studio_crew_claude_portrait_v1.png"  # the pinned master (real art)
    pin = brand_lint.PRE_STANDARD_PINS["Claude"]
    assert hashlib.sha256(open(real_claude, "rb").read()).hexdigest() == pin, "real Claude master != pin"
    RULING = "fixture: Duff, Dec 17 2026 later pass"

    def use_real_claude(e, root):  # put the pinned real portrait at Claude's path, record its hash
        shutil.copy(real_claude, os.path.join(root, e["portrait"]["path"]))
        e["portrait"]["sha256"] = pin

    def flagged(e, root, ruling=RULING):
        use_real_claude(e, root)
        e["appearance"].update(third_eye=False, ear_piercings=False,
                               later_pass={"ruling": ruling, "portrait_sha256": pin})

    std("crew_fail_std_false", lambda e, r: e["name"] == "Codex" and e["appearance"].update(third_eye=False))
    std("crew_fail_std_missing", lambda e, r: e["name"] == "Vig" and e["appearance"].pop("ear_piercings"))
    std("crew_pass_std_later_pass", lambda e, r: e["name"] == "Claude" and flagged(e, r))
    std("crew_fail_std_null_ruling", lambda e, r: e["name"] == "Claude" and flagged(e, r, None))

    def stale(e, root):  # the flag names some other hash than the pin
        if e["name"] == "Claude":
            e["appearance"].update(third_eye=False, later_pass={"ruling": RULING, "portrait_sha256": e["portrait"]["sha256"]})
    std("crew_fail_std_later_pass_stale", stale)

    def both_hashes(e, root):  # Codex's case: new art, and the manifest moves BOTH hashes to it
        if e["name"] == "Claude":
            new = os.path.join(root, e["portrait"]["path"])
            save(pattern(1, (512, 512), "ref"), new)
            h = hashlib.sha256(open(new, "rb").read()).hexdigest()
            e["portrait"]["sha256"] = h
            e["appearance"].update(third_eye=False, ear_piercings=False,
                                   later_pass={"ruling": RULING, "portrait_sha256": h})
    std("crew_fail_std_flag_both_hashes", both_hashes)

    def pin_new_art(e, root):  # the flag still names the pin, but the portrait is new art
        if e["name"] == "Claude":
            new = os.path.join(root, e["portrait"]["path"])
            save(pattern(2, (512, 512), "ref"), new)
            e["portrait"]["sha256"] = hashlib.sha256(open(new, "rb").read()).hexdigest()
            e["appearance"].update(third_eye=False, ear_piercings=False,
                                   later_pass={"ruling": RULING, "portrait_sha256": pin})
    std("crew_fail_std_flag_pin_new_art", pin_new_art)
    std("crew_fail_std_flag_not_allowed", lambda e, r: e["name"] == "Reynard" and e["appearance"].update(
        third_eye=False, later_pass={"ruling": RULING, "portrait_sha256": e["portrait"]["sha256"]}))
    std("crew_fail_std_flag_ninth", lambda e, r: e["name"] == "Reynard" and e["appearance"].update(
        later_pass={"ruling": RULING, "portrait_sha256": e["portrait"]["sha256"]}))
    std("crew_fail_std_required_approved", lambda e, r: e["name"] == "Shug" and e["appearance"].update(
        third_eye="required", ear_piercings="required"))

    # Stand-ins must be fingerprint-distinct between characters, or the near rule can't be tested.
    hs = {n: brand_lint.dhashes(os.path.join(B, "crew_pass/branding/crew/studio_crew_%s_portrait_v1.png" % n.lower()))[0]
          for n in CREW}
    worst = min(bin(hs[a] ^ hs[b]).count("1") for a in CREW for b in CREW if a < b)
    assert worst > brand_lint.NEAR, "stand-in portraits too alike (min dHash distance %d)" % worst
    print("crew fixtures rebuilt; min dHash distance between characters: %d (NEAR = %d)" % (worst, brand_lint.NEAR))


if __name__ == "__main__":
    main()
