#!/bin/sh
# Self-test for the brand hooks (tools/brand_lint.py): every check on one fixture it must PASS and
# at least one it must FAIL, with the expected reason. Fixtures: tests/fixtures/brand/.
# Usage: tools/test_brand_lint.sh -> last line BRAND LINT SELFTEST PASS   (needs pillow)
cd "$(dirname "$0")/.." || exit 1
B=tests/fixtures/brand
L="python3 tools/brand_lint.py"
FAILS=0
case_() {  # case_ <want exit> <must-contain> <label> <command...>
  WANT=$1; GREP=$2; LABEL=$3; shift 3
  OUT=$("$@" 2>&1); RC=$?
  if [ "$RC" = "$WANT" ] && printf '%s' "$OUT" | grep -q -- "$GREP"; then
    echo "PASS $LABEL"
  else
    echo "FAIL $LABEL (exit $RC, want $WANT and \"$GREP\")"; printf '%s\n' "$OUT" | tail -4 | sed 's/^/    /'
    FAILS=$((FAILS+1))
  fi
}
# 1. Page kit complete
case_ 0 "BRAND PAGEKIT PASS" "pagekit: complete kit passes" $L pagekit --root $B/pk_pass
case_ 1 "has 9 tags, needs exactly 10" "pagekit: 9 tags fails" $L pagekit --root $B/pk_fail_tags
case_ 1 "cover.png is 640x640, needs 630x500" "pagekit: wrong cover size fails" $L pagekit --root $B/pk_fail_cover
case_ 1 "has 2 phone-size screenshots" "pagekit: 2 phone shots (+1 landscape) fails" $L pagekit --root $B/pk_fail_shots
case_ 1 "description.md is missing or empty" "pagekit: emptied description (Markdown-only change) fails" $L pagekit --root $B/pk_fail_empty_description
case_ 1 "cover.png can't be decoded" "pagekit: truncated cover (header only) fails" $L pagekit --root $B/pk_fail_truncated_cover
case_ 1 "has 2 phone-size screenshots" "pagekit: truncated screenshot isn't counted" $L pagekit --root $B/pk_fail_truncated_shot
# 2. Logo canonical (a tiny stand-in master, so fixtures don't copy the real logo)
C="--repo mygame --canonical-file $B/canonical_logo.webp"
case_ 0 "BRAND LOGO PASS" "logo: identical to the master passes" $L logo --root $B/logo_pass $C
case_ 1 "differs from the canonical master" "logo: altered logo fails" $L logo --root $B/logo_fail_altered $C
case_ 1 "studio_logo.webp is missing" "logo: missing logo fails" $L logo --root $B/logo_fail_missing $C
case_ 1 "forked logo copy: assets/art/mygame_ui_game_logo_v1.png" "logo: per-repo forked copy fails" $L logo --root $B/logo_fail_forked $C
# 3. Package + disclosure
case_ 0 "BRAND DISCLOSURE PASS" "disclosure: own package + disclosure line passes" $L disclosure --root $B/disc_pass --repo mygame
case_ 1 "ai_disclosure is missing or empty" "disclosure: empty line fails" $L disclosure --root $B/disc_fail_empty --repo mygame
case_ 1 "ai_disclosure is a placeholder" "disclosure: TODO placeholder fails" $L disclosure --root $B/disc_fail_placeholder --repo mygame
case_ 1 "template default unique_name com.duffpowell.starter" "disclosure: template package fails" $L disclosure --root $B/disc_fail_template --repo mygame
# 4. Naming contract
case_ 0 "BRAND NAMING PASS" "naming: contract names + baselined legacy pass" $L naming --root $B/nm_pass --repo mygame
case_ 1 "assets/art/Hero Final.png" "naming: new off-contract asset fails" $L naming --root $B/nm_fail_new --repo mygame
# 5. Crew art (Gemini's three-file contract; stand-in images, never real art)
S="--repo godot-game-starter"
case_ 0 "BRAND CREW PASS" "crew: full roster, 3 files each, sizes + hashes match passes" $L crew --root $B/crew_pass $S
case_ 1 "Reynard: portrait branding/crew/studio_crew_reynard_portrait_v1.png doesn't exist" "crew: missing portrait fails" $L crew --root $B/crew_fail_missing_file $S
case_ 1 "studio_crew_codex_thumb_v1.png doesn't match its master hash" "crew: thumb hash mismatch fails" $L crew --root $B/crew_fail_hash $S
case_ 1 "isn't branding/crew/studio_crew_blitzo_portrait_v<N>.png" "crew: off-contract filename fails" $L crew --root $B/crew_fail_name $S
case_ 1 "studio_crew_mystery_portrait_v1.png isn't listed" "crew: art without a listing fails" $L crew --root $B/crew_fail_unlisted $S
case_ 1 "crew member Draper has no entry" "crew: character without an entry fails" $L crew --root $B/crew_fail_roster $S
case_ 1 "studio_crew_shug_thumb_v1.png is 64x64, needs 128x128" "crew: wrong thumb size fails" $L crew --root $B/crew_fail_size $S
# Game mode (Duff's ruling, Dec 17 2026): byte-identical local copies are legal; divergent,
# renamed-and-modified or unapproved copies fail. Rebuild: tests/fixtures/brand/make_crew_fixtures.py
G="--repo mygame --crew-master-dir $B/crew_pass"
case_ 0 "BRAND CREW PASS" "crew (game): manifest checked against the starter's masters passes" $L crew --root $B/crew_game_pass $G
case_ 0 "33 legal local copies" "crew (game): byte-identical copies (template folder, renamed, nested) are legal" $L crew --root $B/crew_game_pass_local_copies $G
case_ 0 "BRAND CREW PASS" "crew (game): the game's own unrelated art is no false positive" $L crew --root $B/crew_game_pass_unrelated_art $G
case_ 1 "studio_crew_codex_portrait_v1.png isn't byte-identical to any approved master" "crew (game): divergent copy at a master's path fails" $L crew --root $B/crew_game_fail_divergent $G
case_ 1 "studio_crew_mystery_portrait_v1.png isn't byte-identical to any approved master" "crew (game): unapproved crew art fails" $L crew --root $B/crew_game_fail_unapproved $G
case_ 1 "mygame_ui_avatar_v1.png is a modified copy of crew master" "crew (game): renamed + re-encoded + resized copy fails" $L crew --root $B/crew_game_fail_renamed_modified $G
case_ 1 "mygame_ui_badge_v1.png is a modified copy of crew master" "crew (game): renamed mirrored copy fails" $L crew --root $B/crew_game_fail_mirrored $G
case_ 1 "Codex portrait in crew.json differs from the starter's approved manifest" "crew (game): manifest re-pointed at a fork fails" $L crew --root $B/crew_game_fail_manifest_fork $G
case_ 1 "Claude appearance in crew.json differs from the starter's approved manifest" "crew (game): appearance record edited in the game fails" $L crew --root $B/crew_game_fail_std_drift $G
# Codex review of a58af94: every art format is judged; nested starter extras are judged too.
case_ 1 "mygame_ui_avatar_v1.bmp is a modified copy of crew master" "crew (game): re-encoded BMP copy fails (fingerprint)" $L crew --root $B/crew_game_fail_bmp $G
case_ 1 "studio_crew_codex_portrait_v1.tga isn't byte-identical to any approved master" "crew (game): tinted TGA in branding/crew fails (location)" $L crew --root $B/crew_game_fail_tga $G
case_ 1 "mygame_fx_glow_v1.tga is a modified copy of crew master" "crew (game): tinted TGA renamed elsewhere fails (fingerprint)" $L crew --root $B/crew_game_fail_tga_renamed $G
case_ 0 "legal local copy: branding/crew/archive/codex_copy.png" "crew: byte-identical nested extra in the starter is legal" $L crew --root $B/crew_pass_nested_copy $S
case_ 1 "branding/crew/archive/avatar.png isn't listed in crew.json" "crew: tinted nested PNG in the starter fails" $L crew --root $B/crew_fail_nested_divergent $S
# Appearance standard (Duff, Dec 17 2026): approved portraits declare third_eye + ear_piercings true.
case_ 1 "Codex: portrait is recorded as approved while appearance.third_eye is false" "standard: approved entry with third_eye false fails" $L crew --root $B/crew_fail_std_false $S
case_ 1 "Vig: appearance.ear_piercings is missing" "standard: missing field fails" $L crew --root $B/crew_fail_std_missing $S
case_ 0 "FLAG later pass: Claude lacks third_eye" "standard: pre-standard master flagged for its exact portrait passes with a FLAG" $L crew --root $B/crew_pass_std_later_pass $S
case_ 1 "Claude: later_pass names portrait" "standard: flag naming a non-pinned hash fails" $L crew --root $B/crew_fail_std_later_pass_stale $S
case_ 1 "Claude: later_pass names portrait" "standard: new art with BOTH manifest hashes moved fails (Codex a321023 #1)" $L crew --root $B/crew_fail_std_flag_both_hashes $S
case_ 1 "Claude: later_pass covers only the pinned pre-standard portrait" "standard: flag naming the pin can't cover new art" $L crew --root $B/crew_fail_std_flag_pin_new_art $S
case_ 1 "Claude: later_pass has no ruling (got None)" "standard: null ruling excuses nothing (Codex a321023 #2)" $L crew --root $B/crew_fail_std_null_ruling $S
case_ 1 "Reynard: later_pass is only for the eight pre-standard masters" "standard: later_pass on a non-pre-standard character fails" $L crew --root $B/crew_fail_std_flag_not_allowed $S
case_ 1 "Reynard: later_pass is only for the eight pre-standard masters" "standard: inert flag on a ninth character fails (Codex a321023 #2)" $L crew --root $B/crew_fail_std_flag_ninth $S
case_ 1 "Shug: portrait is recorded as approved but appearance.third_eye is only declared required" "standard: approved while only declared required fails" $L crew --root $B/crew_fail_std_required_approved $S
if [ "$FAILS" = 0 ]; then echo "BRAND LINT SELFTEST PASS"; else echo "BRAND LINT SELFTEST FAIL ($FAILS)"; exit 1; fi
