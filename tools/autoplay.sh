#!/bin/sh
# Plays the whole flow with the autoplay bot and saves screenshots to docs/renders/, plus a 15 s widescreen (16:9)
# gameplay clip (gameplay.mp4 in the same folder; needs ffmpeg, which CI has).
# Usage: tools/autoplay.sh [shots_dir]   (needs godot + xvfb-run; CI runs this on every push)
# RESOLUTION=960x540 tools/autoplay.sh /tmp/shots   plays it on an old 16:9 phone (sideways, like every phone)
set -e
SHOTS=${1:-$(pwd)/docs/renders}
XDG=$(mktemp -d)
CLIP=$(mktemp -d)
# The robot-DM server (server/): its own tests first, then a real copy for the bot to talk to.
# Mock model with a PRETEND price ($0.34 a call under a $1 cap), so the bot sees two live answers
# and then the cap. No key, no account, no money.
command -v node >/dev/null || { echo "autoplay failed: node is needed for the robot-DM server checks"; exit 1; }
# --test-reporter=tap: newer node prints a different report by default, and the count below reads TAP.
node --test --test-reporter=tap server/dm_server.test.mjs server/claude.test.mjs server/ledger_restart.test.mjs server/relay.test.mjs server/bard.test.mjs > dm_server_tests.log 2>&1 || { tail -40 dm_server_tests.log; echo "autoplay failed: robot-DM server tests"; exit 1; }
DM_TESTS=$(sed -n 's/^# pass //p' dm_server_tests.log)
DM_FAILS=$(sed -n 's/^# fail //p' dm_server_tests.log)
[ -n "$DM_TESTS" ] && [ "$DM_TESTS" -gt 0 ] && [ "$DM_FAILS" = "0" ] || { tail -40 dm_server_tests.log; echo "autoplay failed: could not read the robot-DM server test count (pass '$DM_TESTS', fail '$DM_FAILS')"; exit 1; }
echo "DM SERVER TESTS PASS ($DM_TESTS tests, node $(node --version))"
# The page script that turns the game on an upright phone, in made-up browsers that can and can't turn a touch.
node --test --test-reporter=tap web/portrait_rotate.test.mjs > page_tests.log 2>&1 || { tail -40 page_tests.log; echo "autoplay failed: web/portrait_rotate.js tests"; exit 1; }
grep -q '^# pass 16$' page_tests.log && echo "PAGE TURN TESTS PASS (16 tests)" || { tail -40 page_tests.log; echo "autoplay failed: could not read the page test count"; exit 1; }
rm -f page_tests.log
DM_PORT=$((20000 + $$ % 20000))
DM_DIR=$(mktemp -d)
# RELAY_HANDOFF_S=3: the table relay's takeover wait is 20 s on the real server (Duff's lock); the
# bot waits 3 s so the run stays short. Everything else about the handoff is the real code.
PORT=$DM_PORT HOST=127.0.0.1 RELAY_HANDOFF_S=3 DM_PROVIDER=mock-metered DM_MOCK_PRICE_USD=0.34 DM_CAP_USD=1 DM_LEDGER="$DM_DIR/ledger.json" DM_LEDGER_NEW=yes \
  node server/dm_server.mjs > "$DM_DIR/server.log" 2>&1 &
DM_PID=$!
# A second, free one for the bot to kill in the middle of a fight.
PORT=$((DM_PORT + 1)) HOST=127.0.0.1 DM_PROVIDER=mock DM_LEDGER="$DM_DIR/doomed.json" DM_LEDGER_NEW=yes node server/dm_server.mjs > "$DM_DIR/doomed.log" 2>&1 &
DOOMED_PID=$!
# A third copy whose tables fall asleep after 5 s with no play (30 minutes on the real server).
IDLE_PORT=$((DM_PORT + 2))
PORT=$IDLE_PORT HOST=127.0.0.1 RELAY_HANDOFF_S=3 RELAY_IDLE_S=5 DM_CAP_USD=0 DM_LEDGER="$DM_DIR/idle_ledger.json" DM_LEDGER_NEW=yes \
  node server/dm_server.mjs > "$DM_DIR/idle_server.log" 2>&1 &
IDLE_PID=$!
trap 'kill $DM_PID $DOOMED_PID $IDLE_PID 2>/dev/null || true' EXIT
for i in 1 2 3 4 5 6 7 8 9 10; do
  node -e "Promise.all([$DM_PORT,$((DM_PORT + 1))].map(p=>fetch('http://127.0.0.1:'+p+'/v1/health'))).then(r=>process.exit(r.every(x=>x.ok)?0:1)).catch(()=>process.exit(1))" && break
  sleep 0.5
done
XDG_DATA_HOME=$XDG timeout 1020 xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
  --rendering-driver opengl3 --resolution "${RESOLUTION:-1170x540}" -- --autoplay --shots="$SHOTS" --clip="$CLIP" \
  --dm-test-url="http://127.0.0.1:$DM_PORT" --idle-test-url="http://127.0.0.1:$IDLE_PORT" \
  --dm-kill-url="http://127.0.0.1:$((DM_PORT + 1))" --dm-kill-pid="$DOOMED_PID" 2>&1 | tee autoplay.log
# What the server itself counted (pretend dollars), next to what the bot saw from the phone's side.
node -e "fetch('http://127.0.0.1:$DM_PORT/v1/health').then(r=>r.json()).then(h=>console.log('DM SERVER LEDGER: provider '+h.provider+', paid '+h.paid+', spent \$'+h.spent_usd+' of \$'+h.cap_usd+' (pretend), '+h.calls+' answered, '+h.refused+' refused at the cap'))" | tee -a autoplay.log || true
kill $DM_PID $DOOMED_PID $IDLE_PID 2>/dev/null || true
rm -rf "$XDG" "$DM_DIR" dm_server_tests.log
if command -v ffmpeg >/dev/null && [ -f "$CLIP/fps.txt" ]; then
  ffmpeg -loglevel error -y -framerate "$(cat "$CLIP/fps.txt")" -i "$CLIP/f%04d.jpg" \
    -vf "fps=30,scale=-2:720:flags=lanczos,crop=1280:720,setsar=1" -c:v libx264 -pix_fmt yuv420p -crf 26 -movflags +faststart "$SHOTS/gameplay.mp4" \
    && echo "CLIP VIDEO $SHOTS/gameplay.mp4"
fi
rm -rf "$CLIP"
grep -q "^AUTOPLAY PASS" autoplay.log && ! grep -qE "^FAIL|^AUTOPLAY FAIL|SCRIPT ERROR" autoplay.log || { echo "autoplay failed"; exit 1; }
