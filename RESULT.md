# RESULT: rnddnd slice 1 (build lane: Claude, Fable 5.2 high)

Dispatch: Nexus board 2, "DISPATCH → Claude (via Duet) · 2026-12-20 11:30 CT · rnddnd BUILD slice 1".
Branch `claude/rnddnd-slice1`, draft PR. Cross-review: Codex. Merge: Torque, only with Codex PASS +
CI green on the exact head. **Not merged, not published, nothing spent, no keys or accounts.**

The exact head commit, CI run and artifact checksums are in the PR's evidence comment, because a
file cannot name the commit it is part of. Every claim below names the file, test or log behind it.
Evidence kinds are kept apart: **tests** (headless rules), **bot** (the autoplay run with real taps
and real sockets on one build box), **browser** (a real Chrome on the build box), **device** (a real
phone). There is no device evidence in this PR. None.

## 0. Review round 1 (Codex review 6431914765 on head `2f0b354`: CHANGES REQUESTED)

Both blockers were real and are fixed at the referee, with the tests Codex asked for.

1. **A TV rejoin brought back a private seat.** The device recalled its seat key by table session
   alone, and the table gave back the seat's own role whatever was asked for. Now: the key is kept
   per session AND role (`rnd_client.gd` `remember` / `recall`); the table resumes a seat only when
   key and requested role both match (`rnd_table.gd` `_hello`), otherwise the caller is a new
   arrival; and a screen never adopts or draws a seat of another role (`rnd_client.gd`,
   `game.gd` `role()` no longer comes from the table). Test:
   `test_rnd_tv_rejoin_never_brings_back_a_private_seat` (player -> TV and DM -> TV, with a
   persisted key and with the private key forced; no card, bag, whisper, DM roll, prompt card,
   unseen skeleton or action rights; same-role rejoin kept). Bot: `ROLE GUARD PASS`,
   `TV REJOIN PASS` (the real app: join as player, leave, rejoin the same table as the TV).
2. **A guest could START the table.** Now START is accepted only from the host phone's own door
   (peer 0, a flag the table sets, never a message field) or from the DM seat (`rnd_rules.gd`
   `_table_action`). Test: `test_rnd_only_the_host_or_the_dm_starts_the_table` (guest refused with
   phase, dice state, seats and cards unchanged, a forged flag ignored, the door still open; host
   seat, DM seat and solo start). Bot: `START GUARD PASS`.

Seen to fail first: the three matching rule mutations are red in
`docs/proof/rule_mutations_2026-12-20.txt`; with the reviewed behaviour put back by hand the three
bot lines are red in `docs/proof/onscreen_mutations_2026-12-20.txt`.

Also in this pass, **by Duff's call (Dec 20, 1:10 PM CT):** the CI step that packs the browser
client into the APK is now in `.github/workflows/build.yml` (Android job). It has **not run yet**:
the Android job stops at "Signing key" until Duff adds `KEYSTONE_PASS`, and that step comes first.

## 1. What the dispatch asked for, and where it is

| Asked | Built | Proof that exists |
|---|---|---|
| Godot 4.8 scaffold, starter conventions, package `com.studio3idfox.rnddnd` | Copied from godot-game-starter `eb901f1`; `export_presets.cfg` unique_name set | `python3 tools/check_package.py` -> `PACKAGE CHECK PASS`; `python3 tools/repo_doctor.py` -> `REPO DOCTOR PASS (rnddnd)`; engine `4.8.stable.official.6b1d9928d` |
| Pack hashes verified | `tools/unpack_kaykit.py` pins the three zips it reads | All four zips equal `packs/PACKS.md` (sha256sum in my clone); `python3 tools/unpack_kaykit.py --check` -> `KAYKIT UNPACK PASS` (Hexagon pack verified, not used yet) |
| One playable dungeon room from the KayKit Dungeon pack | "The Cellar Door": hall, pillars, a closet behind a door, an east chamber, stairs out (`scripts/rnd_rules.gd` ROOM, `scripts/rnd_room_view.gd`) | bot: `docs/renders/flow_first_person.png`, `flow_squad_map.png`, `flow_fight_first_person.png`; test `test_rnd_room_is_sound` |
| Host-authoritative local session, one referee | `scripts/rnd_table.gd` holds the only state; every screen gets `Rules.view_for` | tests `test_rnd_each_screen_gets_only_its_truth`, `test_rnd_action_ids_apply_once`; bot `HOST PASS`, `JOIN PASS` |
| Host phone creates the network | **Not built, by Duff's call (Dec 20, 11:46 CT):** GDScript only, so the host uses the phone's own hotspot switch. `Net.HostNetwork` is the one place that knows | n/a |
| QR carries network + session join | Join screen draws a Wi-Fi code (from the hotspot name/password the host types once) and a table-link code; phones with the app need no link (they find the table) | test `test_rnd_qr_matches_reference` (5 reference matrices, versions 1-10); the Wi-Fi code in `docs/renders/flow_host_lobby.png` and both codes in `flow_tv_lobby.png` decode with OpenCV to the exact text (done by hand, not in CI). The link code shows only in a build that carries the browser client (CI step added in round 1, not yet run) |
| Strongest phone auto-hosts, single referee | `scripts/rnd_election.gd` + `Net.seek()`: phones looking for a table swap cards; the strongest one opens it | test `test_rnd_strongest_phone_hosts`; bot `HOST PASS` (one device only). **Two real phones electing has never run.** No host handoff after the table is open (open call 3) |
| First-person grid tap-to-move | Tap a lit tile; swipe or the arrow buttons to look | bot `FIRST PERSON PASS`, `TAP MOVE PASS`; also passed by hand at 1.5x screen scale (810x1440) |
| Overhead/squad map tap | MAP button; tiles are tappable there too | bot `MAP PASS`, `MAP MOVE PASS` |
| Turn order with off-turn spectate (active player's view + own sheet) | Off-turn the phone looks through the active hero's eyes; SHEET stays yours | test `test_rnd_turns_pass_and_only_the_active_hero_acts`; bot `SPECTATE PASS`, `SPECTATE SHEET PASS`, `docs/renders/flow_spectate.png` |
| TV table view, public truth only | Join as "table screen": map, turn order, narration, dice, the join codes. No controls. Never hosts | bot `DISCOVERY PASS`, `TV TRUTH PASS`, `TV READ-ONLY PASS`, `TV VIEW PASS`; `flow_tv_lobby.png`, `flow_tv_fight.png` |
| DM phone private view (whispers) | All truth, WHISPER, SAY (with prompt cards), TOOLS (public/private roll, start fight, skip, show health) | bot `PLAYER DM PASS`, `DM TRUTH PASS`, `WHISPER PASS`, `DM SCREEN PASS`, `PROMPT CARD PASS`; `flow_dm_phone.png` |
| SOLO with a robot-DM stub behind a provider interface | `scripts/rnd_narrator.gd`: one method to implement; `Stub` answers offline from authored lines in 3 voices | tests `test_rnd_personality_never_bends_the_dice`, `test_rnd_narration_stays_short`, `test_rnd_solo_session_finishes_and_replays_the_same`; bot `SOLO OFFLINE PASS` ... `ENDING PASS` |
| One first-person fight | Skeletons wake when seen; initiative; d20 to hit; the engine plays the skeletons | bot `FIGHT PASS`; `flow_fight_first_person.png` |
| Declared placeholders flagged | Section 4 | n/a |
| CI green; APK + web built | **Not met on `2f0b354`:** test job green; no APK (`KEYSTONE_PASS` missing, failed closed); web export built but its smoke check timed out twice on the runner. Current head: see the newest PR evidence comment | CI run #1, PR comment 7892493492 |

Counts on my last local run: `tools/test.sh` -> `TESTS PASS` (37 tests, 15 of them rnddnd);
`tools/autoplay.sh` -> `AUTOPLAY PASS`, 90 PASS lines, 0 FAIL, about 140 s.

## 2. Tests were seen to fail first

- `python3 tools/mutation_check.py` -> `MUTATIONS ALL CAUGHT (21)`: it breaks 21 rules one at a
  time (whisper leak, resend applies twice, personality rolls a die, seat key ignored, TV can
  act...) and each turns a named test red. Log: `docs/proof/rule_mutations_2026-12-20.txt`.
  The first pass found 3 mutations that stayed green; two tests were too weak and were fixed.
- Four on-screen behaviours were broken on purpose and the bot's line went red each time (tap does
  nothing -> `TAP MOVE`; phone never redials -> `REJOIN`; off-turn keeps own eyes -> `SPECTATE`; TV
  gets controls -> `TV VIEW`). Log: `docs/proof/onscreen_mutations_2026-12-20.txt`.
- The bot itself caught a real bug: seat keys were made from the dice seed, so a device walked into
  another table's seat. Fixed; `test_rnd_seat_keys_are_not_guessable_from_the_dice` guards it.

## 3. NOT checked. Read this before anyone says "done"

1. **No real phone has run this build.** Not Duff's S26, not an iPhone, not two phones in a room.
2. **Android hotspot + UDP "table here" card.** Some Android phones drop broadcast packets unless
   an app holds a lock that needs native code. If app guests do not find the table, they can still
   scan the link code and play in the browser, once open call 1 is settled.
3. **iPhone Safari.** The browser client was loaded from the host over plain `http` on a non-local
   name in desktop Chrome (not a secure context): it booted, joined over `ws://`, got its hero and
   secret card. That is Chrome on a build box, not Safari on a phone. Not in CI either.
4. **No APK exists yet, so nothing shows it carries the browser client.** The CI step is in, but
   it has never run (the Android job stops at signing first). Its last line fails the build if the
   APK lacks `webclient/`, so the first signed build will settle it either way.
5. **Phone asleep 30-60 s, then back** (Vig's test). The bot cuts a socket and watches it redial;
   it cannot make a phone sleep. Host app in the background on Android: unknown.
6. **Dead host.** Only "host closes and reopens the app" is built (bot `HOST RESTART PASS`): that is
   restart recovery, not failover. If the host phone dies, the table waits for it.
7. **The "Unity or Unreal?" look** is Duff's eye on his own phone. Lighting and dressing are a
   first pass.
8. **The 15 s clip** CI records still shows the template's character test, not this game.
9. **CI minutes:** rnddnd is private, so its runs use the free monthly minutes. I cannot read how
   many are left.
10. **Why the web smoke check hangs on the CI runner.** `tools/web_smoke.py` times out taking its
    screenshot there (twice on `2f0b354`); the same check passes on my build box on a fresh,
    byte-count-identical export. Unverified cause. Deciding check: does another game's web job pass
    on runner image `ubuntu-26.04` 20261214.36.1 today?

## 4. Declared placeholders

| Placeholder | Where | Real thing later |
|---|---|---|
| Robot-DM narration provider | `scripts/rnd_narrator.gd` `Stub` | The live provider from Duff's plan, behind the same method. No key, account or spend exists |
| Robot-DM lines (3 voices) | same file | First drafts by Claude; Writer's Desk review (Torque / Blitzo) |
| Secret pocket cards | `rnd_rules.gd` SECRETS | Flavour only: no rule reads them yet |
| Room dressing, lighting, torch without a flame | `rnd_room_view.gd` | Art pass |
| Sounds | template placeholder `.wav` | Real sound through the audio inbox |
| App icon, page-kit cover, page text | `icon.svg`, `page_kit/` | Made from real renders; Duff approves any page before it exists |
| Game title "rnddnd" | `project.godot` | The repo name; no title was given |
| Fox cameo | not in slice 1 | `docs/MASCOT.md` rule; Duff OKs fox art on a card first |

## 5. Left out on purpose or not reached

- **Opening minute (Blitzo #3):** built: secret card (B), what's-in-your-hand (F), three opening
  lines (C), a live first roll (A), TV map with heroes appearing in the lobby (E, without a drawing
  animation or ambience sound). Not timed on real phones.
- **Off-script (Blitzo #3):** built: a real alternate ending (leave by the stairs with the
  skeletons still standing) plus cleared and fallen, each with an epilogue line. Not built: room
  shifts, side-door discoveries, NPC memory (they need more than one room).
- **Three robot voices** are in (Duff approved three; Vig's gate asked for two).
- **Human DM:** `set_hp` rulings work in the engine (tested) but have no button yet.
- **One QR for everything** is not possible without the game making the network. Today: Wi-Fi
  code, then (browser guests only) the table link. Phones with the app need only the Wi-Fi.

## 6. Where I left the template's rules

- KayKit heroes and skeletons use the pack's own rig and clips, not `Character3D` on the shared
  mannequin (AGENTS.md standing rule). Reason in `docs/DECISIONS.md`. Reviewer's call.
- Autoplay time limits raised (bot 240 -> 420 s, `tools/autoplay.sh` 300 -> 540 s).
- `scripts/subs.gd` gained `place()` so captions sit above the two rows of thumb buttons.
- `CLAUDE.md` and `AGENTS.md` are unchanged template text (rule files). CLAUDE.md still says
  "Starter Game" in its handoff; `docs/HANDOFF.md` is the real handoff until that is settled.
- `.github/workflows/build.yml`: one step + one check added to the Android job in round 1, on
  Duff's yes (Dec 20, 1:10 PM CT). No rule file or signing file was changed. Every other workflow
  is the template's, byte for byte.

## 7. Open calls: only Duff

1. ~~One CI step so the APK carries the browser client.~~ **Settled: Duff said yes (Dec 20,
   1:10 PM CT); applied in round 1.** Record: `docs/proposals/build_yml_browser_client.md`.
2. **CLAUDE.md handoff text** still describes the template. Same block. Options: (a) I update it in
   its own PR, (b) leave it, `docs/HANDOFF.md` carries the handoff.
3. **If the host phone dies mid-session:** today the table waits for that phone. A handoff to
   another phone is real work and was not in the dispatch's list. Slice 1 or later?
4. **`KEYSTONE_PASS` on this repo is missing** (CI run #1, android job: "KEYSTONE_PASS is not set
   in this repo"). Only Duff can add it (GitHub app -> repo Settings -> Secrets and variables ->
   Actions). Until then there is no APK and the browser-client step never runs.
5. **Live narration provider and its spend:** nothing started. The stub is the whole robot today.

## 8. Real-phone gate (Vig, Dec 20), ready to run once open call 1 and CI are settled

1. Host phone: turn on the hotspot. Open rnddnd -> PLAY WITH FRIENDS -> I'M A PLAYER (or DM).
   ADD THE WI-FI CODE once.
2. Android guest with the app: scan the Wi-Fi code with the camera, open rnddnd -> PLAY WITH
   FRIENDS. It should find the table with nothing typed.
3. iPhone guest: scan the Wi-Fi code, then the table code. Safari opens the game from the host.
4. Laptop or TV browser: open the same table link, choose THIS IS THE TABLE SCREEN.
5. START. Play to an ending. Then again solo, in airplane mode.
6. Vig's sleep test: one public roll, one bag change, one whisper; lock the iPhone 30-60 s; on
   return note whether Wi-Fi or only the game dropped, whether a tap was needed, and that seat,
   bag, turn and roll are the same. Check the other guest and the TV never saw the whisper.
7. Score separately: guest returns while host stays up / host restarts / host stays off.
