#!/bin/sh
# Self-test for the five universal checks (Torque work order, Dec 16 2026). Each check runs on one
# fixture it must PASS and at least one it must FAIL, with the expected reason, so a check that
# stopped biting turns this red. Fixtures: tests/fixtures/universal/.
# Usage: tools/test_universal_checks.sh [--no-web]  -> last line UNIVERSAL CHECKS PASS
#   --no-web skips check 2 (needs Chromium + pip playwright pillow).
cd "$(dirname "$0")/.." || exit 1
F=tests/fixtures/universal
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
# 1. Signing completeness + fail-closed
case_ 0 "SIGNING CHECK PASS" "signing: complete + fail-closed fixture passes" python3 tools/check_signing.py $F/sig_pass
case_ 1 "succeeds with KEYSTONE_PASS unset (keytool asked to generate a key" "signing: throwaway-key unlock.sh (old starter/hunter pattern) fails" python3 tools/check_signing.py $F/sig_fail_open
case_ 1 "no SHA-256 pin" "signing: missing sha256 pin fails" python3 tools/check_signing.py $F/sig_fail_missing_pin
# 3. Package identity
case_ 0 "PACKAGE CHECK PASS" "package: preset matches declared package passes" python3 tools/check_package.py --root $F/pkg_pass --repo mygame
case_ 1 "template default unique_name com.duffpowell.starter" "package: template default (Rush) fails" python3 tools/check_package.py --root $F/pkg_fail_default --repo mygame
case_ 1 "does not match the declared package" "package: preset for another game fails" python3 tools/check_package.py --root $F/pkg_fail_mismatch --repo mygame
case_ 0 "declared package: com.studio3idfox.mygame (from repo name" "package: default is com.studio3idfox.<game> (issue #39)" python3 tools/check_package.py --root $F/pkg_pass --repo mygame
case_ 0 "PACKAGE CHECK PASS" "package: shipped package kept via GAME_PACKAGE passes" python3 tools/check_package.py --root $F/pkg_pass_shipped --repo mygame
case_ 1 "is the starter's own" "package: inherited starter GAME_PACKAGE fails" python3 tools/check_package.py --root $F/pkg_fail_inherited_starter --repo mygame
case_ 1 "no segment may start with a digit" "package: digit-start repo name fails (declare GAME_PACKAGE)" python3 tools/check_package.py --root $F/pkg_fail_digit --repo 3dgame
# 4. Gate B receipt verify
case_ 0 "RECEIPT VERIFY PASS" "receipt: matching size + sha256 passes" python3 tools/receipt.py verify $F/receipt/receipt_pass.json $F/receipt/artifact.apk
case_ 1 "sha256 is" "receipt: tampered sha256 fails" python3 tools/receipt.py verify $F/receipt/receipt_fail_tampered.json $F/receipt/artifact.apk
case_ 1 "two files given named game.apk" "receipt: same-name files fail (mismatched one first)" python3 tools/receipt.py verify $F/receipt/receipt_dup_b.json $F/receipt/dup_a/game.apk $F/receipt/dup_b/game.apk
case_ 1 "two files given named game.apk" "receipt: same-name files fail (matching one first)" python3 tools/receipt.py verify $F/receipt/receipt_dup_b.json $F/receipt/dup_b/game.apk $F/receipt/dup_a/game.apk
case_ 1 "receipt lists artifact.apk more than once" "receipt: duplicate receipt entries fail" python3 tools/receipt.py verify $F/receipt/receipt_fail_dup_entries.json $F/receipt/artifact.apk
case_ 1 "duplicate file name(s) game.apk" "receipt: make refuses same-name files" python3 tools/receipt.py make $F/receipt/dup_a/game.apk $F/receipt/dup_b/game.apk
# Mutate the passing fixture one setup step at a time.
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
cp -R "$F/doctor_pass" "$tmp/game"
cp -R "$F/sig_pass" "$tmp/signing"
setup="python3 tools/repo_doctor.py --repo mygame --root $tmp/game --signing-dir $tmp/signing"
# Distinctive paths from Godot 4.8 editor/icons/DefaultProjectIcon.svg, under a custom name.
echo '<svg xmlns="http://www.w3.org/2000/svg"><path d="M105 673v33q407 354 814 0v-33z"/><path fill="#478cbf" d="m105 673 152 14q12 1 15 14"/></svg>' > "$tmp/game/game.svg"
case_ 1 "icon: stock Godot" "doctor: renamed stock icon fails" $setup
echo '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128"><rect width="128" height="128" rx="24" fill="#1d2433"/><circle cx="64" cy="64" r="34" fill="#e8a33d"/><circle cx="64" cy="64" r="16" fill="#1d2433"/></svg>' > "$tmp/game/game.svg"
case_ 1 "icon: starter" "doctor: inherited starter icon fails" $setup
mv "$tmp/game/game.svg" "$tmp/unused.svg"
case_ 1 "icon: missing" "doctor: missing icon fails" $setup
cp "$F/doctor_pass/game.svg" "$tmp/game/"
sed -i 's/studio3idfox.mygame/studio3idfox.other/' "$tmp/game/export_presets.cfg"
case_ 1 "package: Android preset" "doctor: mismatched package fails" $setup
cp "$F/doctor_pass/export_presets.cfg" "$tmp/game/"
: > "$tmp/signing/keystone.keystore.enc"
case_ 1 "signing: keystone.keystore.enc is empty" "doctor: empty keystore fails" $setup

# 5. Repo doctor (Discussion #1): one passing repo, one failing repo per finding kind
D="python3 tools/repo_doctor.py --repo mygame"
case_ 0 "REPO DOCTOR PASS" "doctor: clean game repo passes" $D --root $F/doctor_pass --signing-dir $F/sig_pass
case_ 1 "template: export_presets.cfg still contains the template package" "doctor: template package + Starter Game fails" $D --root $F/doctor_fail_template --signing-dir $F/sig_pass
case_ 1 "engine: build.yml GODOT_VERSION is '4.7.2-stable'" "doctor: engine not pinned to 4.8 fails" $D --root $F/doctor_fail_engine --signing-dir $F/sig_pass
case_ 1 "presets: export_presets.cfg is missing" "doctor: missing export presets fails" $D --root $F/doctor_fail_presets --signing-dir $F/sig_pass
case_ 1 "naming: signing/mygame.keystore.enc doesn't follow the shared naming" "doctor: off-name signing references fail" $D --root $F/doctor_fail_naming --signing-dir $F/sig_bad_names
case_ 1 "fail-open: unlock.sh succeeds with KEYSTONE_PASS unset" "doctor: fail-open unlock.sh fails" $D --root $F/doctor_pass --signing-dir $F/sig_fail_open
# 2. Web export smoke
if [ "$1" != "--no-web" ]; then
  case_ 0 "WEB SMOKE PASS" "web: canvas with a real first frame passes" python3 tools/web_smoke.py $F/web_pass --timeout 20
  case_ 1 "one colour" "web: canvas-dead page (Lethemoor) fails" python3 tools/web_smoke.py $F/web_fail_blank --timeout 8
  case_ 1 "one colour" "web: dead canvas behind a gradient loading overlay fails" python3 tools/web_smoke.py $F/web_fail_overlay --timeout 8
  case_ 1 "one colour" "web: dead canvas with a CSS gradient background fails" python3 tools/web_smoke.py $F/web_fail_css_background --timeout 8
else
  echo "SKIP web smoke fixtures (--no-web)"
fi
if [ "$FAILS" = 0 ]; then echo "UNIVERSAL CHECKS PASS"; else echo "UNIVERSAL CHECKS FAIL ($FAILS)"; exit 1; fi
