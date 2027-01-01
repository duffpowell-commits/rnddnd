# RESULT: rnddnd slice 1 (build lane: Claude)

**Newest first. Section A is the pass after Duff's scope lock (Dec 21 2026). Sections 0-8 below it
are the earlier pass (PR #1, Dec 20), kept as written except where a line says "updated Dec 21".**

Scope: Google Doc "rnddnd, Duet Interview #4", locked by Duff Dec 20 2026 10:07 PM CT ("lock it and
build it"). Branch `duff/wizardly-fermat-6uzgn0`, built on top of PR #1's head `7e865b6` (the head
Codex passed on Dec 20). **Not merged, not published, nothing spent, no keys or accounts.**

The exact head commit, CI run and artifact checksums are in the PR's evidence comment, because a
file cannot name the commit it is part of. Evidence kinds are kept apart: **tests** (headless
rules), **server tests** (node), **bot** (the autoplay run: real taps, real sockets, real HTTP, on
one build box), **browser** (a desktop browser on the build box), **device** (a real phone).
**There is no device evidence. None.**

## A0. Fixes after the review of `7d5ea58` (Dec 22 2026)

- **The month's count can't quietly start over.** A blank `DM_LEDGER` is refused, a missing file stops
  a server whose calls cost anything, `DM_LEDGER_NEW=yes` makes the first one and only the first one,
  every field must be there, one server per file (lock taken before the file is read, checked before
  every write), and each count is flushed to the disk before its call. Real processes, killed and
  raced: `server/ledger_restart.test.mjs`. **Second round** (review of `4a7a190`): the free mock needs
  `DM_LEDGER_NEW` too, free / pretend / paid money never share a file, an older copy put back locks
  (`<ledger>.mark`), hard links are refused, and a month must be a real month.
- **Third round** (review of `1608e43`): each ledger has its own id, every write names the one before it,
  and the mark keeps the last one's fingerprint, so no other ledger can stand in for it. Making and
  opening a ledger are separate steps, and opening never starts from zero. The AI gets hero names
  without their digits, so no digit is excused any more; number words are out, before or after a label.
  Of the game's 135 built-in lines, this rule would drop one ("Natural 20!"); it only reads AI lines.
- **Fourth round** (review of `bbf0264`): a new ledger is published only if its name is free, by the disk
  itself and not by a look beforehand, and a crash's one write ahead opens only when its sums are one of
  the five steps the server can take (hold, refusal, call back, restart, new month). 120 random steps,
  each cut off between the two files, all open. A forged step that is also a possible one can't be told
  from a real one.
- **Fifth round** (review of `56ce1e7`): a making that fails halfway deletes nothing, because the file at
  that name may be somebody else's by then. The half that stays never opens. A ledger swapped in while one
  is being made locks too, and a locked ledger is never written to (a health check in a new month did).
- **One number, once.** A narrated line may state only the damage, whole, in plain digits: no `4.4`,
  `-4`, `4%`, `９`, "twelve damage". One list of cases
  for server and phone: `server/line_cases.json`.
- **Lines on their way survive a restart** (`Table.snapshot` `pending`): spoken once, in order, in the
  built-in words. An answer that arrived but waits its turn is saved too. **A late answer can't reach the next session**: on `7d5ea58` it put the old table on
  the new one's screen (`Table.close`, called by `Net.stop`).
- **Bot**: `LIVE DM KILLED PASS` kills the real server mid-fight; `REAL BLOW PASS` takes a blow the
  host rolled, in first person; `TV BLOW PASS` reads one off the table screen; `FIGHT FEEL PASS` no
  longer counts the staged blow.
- **Proof**: `docs/proof/review_fixes_pr2_2026-12-22.txt`. **Not proven**: a power cut, two servers on
  two different files, an older ledger put back together with its older mark, a real phone, TV or Safari. "Two skeletons" and "one clean blow" are
  allowed on purpose.

## Z2. Fixes for Vig's review of `c9634a9` (Dec 22 2026)

- **The $70 promo is OpenAI's only.** The ledger now knows who it pays (`Ledger({provider})`,
  `PROMO_PROVIDER`). The same settings on Claude stop at $5, and what OpenAI already cost this month
  counts. Tests run the real Worker class and the real `start()`: `server/cap_provider.test.mjs`.
- **Only Duff can approve the paid comparison.** The gate stops unless `dm-paid` has exactly one
  required reviewer, a person, `duffpowell-commits` (`tools/test_dm_compare_gate.py`, 16 cases).
- **A name never hides a word.** Tone and made-up-thing checks read the whole line. A name excuses
  nothing, digits included. One list of cases for server and phone:
  `server/line_cases.json`.
- **Numbers in any script** (second look, on `c5c9544`), then **signs, decimals and split numbers**
  (third look, on `4311d19`): one strict rule now, written in #2 and merged here. See A0.
- **Proof**: `docs/proof/review_fixes_2026-12-22.txt` (each round's new tests red on the head it
  reviewed; 110 server and 50 game guards broken on purpose, all caught).
- **Known gaps**: banned words in look-alike letters still get through; a hero called Wolf or Gold gets the built-in line whenever the AI says that name,
  and that call is still paid for. Approvals can only be proven to be Duff's GitHub login: studio
  agents post under the same account, so "agents never press Approve" is a rule, not a lock. No live
  call has been made.

## Z. Claude provider + $5 budget notices (Dec 21 2026, stacked PR into this branch)

Duff, Dec 21 05:11 UTC: "plug the dnd game into your api for the 5 dollars a month budget", then
"tell me if the budget is hit". Built on this branch's server, not a second one.

- **Claude provider** `server/lib/providers.mjs` `claudeProvider`: official SDK (`server/package.json`,
  pinned), model in `DM_MODEL` (default `claude-opus-5-5`; Sonnet 5.5 and Haiku 5.5 also priced),
  per-model `max_tokens` (Opus 5.5 always thinks). Prices from the pricing page read Dec 21. Still
  refused without `DM_SPEND_OK` and `DM_API_KEY`. Tests: `server/claude.test.mjs` (fake client).
- **Spend report** `GET /v1/health` adds `model, percent, warn (80%), capped, resets_at`; `200`/`402`
  narrate answers carry `budget`. Shape in `server/README.md`.
- **On Cloudflare** `server/worker.mjs` + `server/wrangler.toml`: one Durable Object holds the
  ledger. Run on workerd locally: `docs/proof/dm_worker_local_2026-12-21.txt`.
- **Game**: `Narrator.Remote.on_budget` -> `Table.on_ai_budget` -> `view.ai`; lobby line
  (`game.gd ai_budget_note`), one table line at 80% and one at the cap. The live server is only
  reached from an exported build (`Net.url_for_build`): tests and the CI bot can't spend.
- **Deploy** `.github/workflows/dm_server.yml`: tests + all mutations + bundle check on PRs; deploy
  and one live encounter only by Run workflow, from main, after Duff's three repo secrets.
- **Proof the tests bite**: `docs/proof/server_mutations_2026-12-21.txt` (42 caught),
  `docs/proof/ai_budget_game_mutations_2026-12-21.txt` (6 caught).
- **Not done yet**: no live call has been made (no key exists); the cost per session is an
  estimate until the live encounter runs; `rnddnd/dm_server_url` stays empty until deploy.

## A. After the scope lock (Dec 21 2026)

### A1. The six pieces of slice 1

| Piece (Duff's words) | Where it stands | Proof that exists | Not proven |
|---|---|---|---|
| Two phones join by QR and see the same room | Built in PR #1, untouched here: Wi-Fi code + table-link code on the join screen; phones with the app find the table themselves | tests `test_rnd_qr_matches_reference`, `test_rnd_each_screen_gets_only_its_truth`; bot `HOST`, `JOIN`, `QR`, `WEB JOIN`, `DISCOVERY PASS` (real sockets, one box) | Two real phones. A camera reading the codes off a real screen in CI (decoded by hand once, Dec 20) |
| Turns pass cleanly; the off-turn phone spectates | Built in PR #1. New here: the spectator sees the active hero's weapon and off-hand item | test `test_rnd_turns_pass_and_only_the_active_hero_acts`; bot `SPECTATE`, `SPECTATE SHEET PASS`; `docs/renders/flow_spectate.png` | Real phones |
| AI dungeon master runs one encounter | The robot DM runs the whole cellar from built-in lines (PR #1). **New: the live path.** `server/` holds the key and the $5 cap; the game asks it per beat and falls back to the built-in lines. **Only a mock model exists; no provider is picked; nothing can spend** | server tests (21) + `server/mutation_check.py` (30 caught); tests `test_rnd_live_dm_*` (4) + `test_rnd_human_dm_table_never_calls_the_live_dm`; bot `LIVE DM LOBBY`, `LIVE DM`, `LIVE DM CAP`, `LIVE DM DOWN PASS` over real HTTP against the real server | A real model: line quality, latency per turn, real cost per session. The server running anywhere but the build box. All of that waits on Duff's provider call |
| A player can be the DM instead | Built in PR #1, untouched: DM phone with whispers, prompt cards, rolls. New rule: a human DM's prompt cards never call the paid server | bot `PLAYER DM`, `DM TRUTH`, `WHISPER`, `DM SCREEN`, `PROMPT CARD PASS`; `flow_dm_phone.png` | Real phones. `set_hp` rulings still have no button (section 5) |
| TV shows the DM screen and map | Built in PR #1: map, turn order, narration, dice, join codes; public truth only. New here: the dice strip, the lit-model map look | bot `TV TRUTH`, `TV READ-ONLY`, `TV VIEW`, `TV REJOIN PASS`; `flow_tv_lobby.png`, `flow_tv_fight.png` | A real TV or laptop browser. Reading it from a sofa |
| One first-person fight, Lethemoor style | **Reworked here.** Your weapon in your right hand, your pick in your left (a lit torch is the light); swings, skeleton step-ins, hit flash, sparks, floating damage / MISS / CRIT, a jolt and red edge when you are hit; the room framed above a solid control deck; a die that tumbles and lands | bot `FIGHT`, `FIGHT FEEL`, `HANDS`, `DECK`, `TAP AIM`, `DICE`, `HURT FEEL`, `HURT SETTLES PASS`; `flow_fight_first_person.png`, `flow_hurt_first_person.png`, `flow_first_person.png` | How it feels in the hand. Frame rate on the S26. Whether it reads as "Lethemoor style" to Duff |

### A2. The six "done when" lines

| Done when (Duff) | State | Who can close it |
|---|---|---|
| CI green with an APK | **Not met, and blocked.** On `70b5347` (build run #3) every real check in the test job passed on CI: `ALL PASS (42)`, `AUTOPLAY PASS`, all the new bot lines. The job still ended red at its last step, the upload of the `renders` screenshots: `Artifact storage quota has been hit`. Because web and android wait on test, **neither ran: no web export and no APK were even attempted.** The full artifact storage now blocks the whole build, not just the APK upload. `rule-lock` is red too, as on PR #1 (main has no rule files yet). Newest head: see the PR's evidence comment | Storage: Duff (free space or wait for the reset); nothing was deleted. Rule-lock: Torque |
| Codex cross-review PASS on the exact head | Not asked yet for this head. PR is labeled `needs-codex-review` | Codex |
| Duff plays it on his S26 | Not done | Duff (needs an APK he can install) |
| Two real phones in one room finish a session | Not done | Duff + one more phone |
| Brittany plays it on her iPhone (a working iOS web build) | Not done. Builder check only: the web export of this branch boots and draws first person in Chromium with an iPhone profile, 0 page errors (`docs/proof/web_2026-12-21/`). That is not Safari and not a phone | Brittany |
| "Would someone guess Unity or Unreal?" | Duff's eye, on his phone. What changed for it: section A3 | Duff |

### A3. What is new in this pass

- `server/`: the robot-DM server (README inside). Beats in, two short lines out. Hard cap $5 a month
  in code, held before every call, never raised by a setting. Mock providers only.
- `scripts/rnd_narrator.gd` `Remote`, `scripts/rnd_table.gd` (lines spoken in beat order even when
  late), `scripts/rnd_net.gd` (`_dm_ask`). No server address is set: nothing leaves the phone.
- `scripts/rnd_room_view.gd`: first-person hands, swing, step-in, flash, floating words, jolt;
  off-axis view above the deck and `ray_through()` for taps; flames, sparks, dust, matte stone,
  the lit-model map, the title backdrop.
- `scripts/game.gd`: control deck, dice strip, hurt edge, lit action button, labels that wrap,
  LIVE NARRATION tag, ending line that can arrive late.
- `scripts/ui.gd`, `assets/fonts/`: the look (since Jan 1 2027: cloth, paper and lit wax; Alegreya Sans).
- `scripts/title.gd`: the cellar behind the menu (not on LOW graphics).
- 7 more KayKit pieces unpacked from the pinned zips.

### A4. Counts on the last local run of this tree

`tools/test.sh` -> `TESTS PASS` (`ALL PASS (42)`). `tools/autoplay.sh` -> `AUTOPLAY PASS`, 103 PASS
lines in autoplay.log, 0 FAIL, about 200 s, after `DM SERVER TESTS PASS (21 tests)` from the script itself.
`python3 tools/mutation_check.py` -> `MUTATIONS ALL CAUGHT (33)`.
`python3 server/mutation_check.py` -> `SERVER MUTATIONS ALL CAUGHT (30)`.
Seven on-screen behaviours broken on purpose -> 8 bot lines red
(`docs/proof/onscreen_mutations_2026-12-21.txt`).

### A5. NOT checked in this pass. Read before anyone says "done"

1. **No real phone, no real TV, no Safari.** Same as before. Everything visual was judged from
   engine screenshots on a build box that draws with software (the game picks LOW graphics there).
2. **No live AI model has ever been called.** Line quality, how long a line takes, and what a
   session costs are all unknown. Duet's "2-5 cents a session" is an estimate nobody tested.
3. **The cap is this server's arithmetic, not the provider's invoice.** It is tested hard against
   fakes. Against a real provider's billing it is untested, and a matching limit should also be set
   in the provider's own dashboard.
4. **The server has only run on the build box.** Not deployed, no https, no host picked.
5. **The hurt feedback in the bot is driven directly** (`HURT FEEL PASS` says so): the bot's own
   fight may be watched on the map, so a blow on you in first person is shown by calling the
   look code with a skeleton that is really there. The dice and damage in the real fight are the
   host engine's.
6. **Eyes (`tools/eyes`) was not run.** I looked at every changed screen through the bot's renders
   and a scratch script that drives a solo table (not in the repo).
7. **Frame rate.** PERF PASS is the template's character scene. The cellar with flames, dust and a
   view model has not been timed on any phone.
8. **Fonts and colours are my pick from Lethemoor's look.** Duff has not seen them as a choice.
9. **Writing.** The robot DM's built-in lines are unchanged first drafts (Writer's Desk review is
   Torque / Blitzo). The server's persona prompts are new first drafts too (`server/lib/prompt.mjs`).
10. The 15 s clip CI records still shows the template's character test, not this game.

### A6. Open calls: only Duff (adds to section 7)

1. **Which AI provider and model, and who holds the paid account.** Not part of the lock.
2. **The OK to spend**, and where the server runs (it needs a small always-on host with https).
3. **Keep or change the look**: fonts, gold-on-dark, the control deck.
4. Everything still open in section 7 below (host handoff, CLAUDE.md handoff text).

## 0. (Dec 20 pass) Review round 1 (Codex review 6431914765 on head `2f0b354`: CHANGES REQUESTED)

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
| Robot-DM narration provider | `scripts/rnd_narrator.gd` `Stub`; `server/lib/providers.mjs` mocks (updated Dec 21) | A live model behind the server. The server, cap and phone side are built; the model is not picked. No key, account or spend exists |
| Robot-DM server address | `rnddnd/dm_server_url`, empty (Dec 21) | The https address of the deployed server, once there is one |
| Server persona prompts | `server/lib/prompt.mjs` (Dec 21) | First drafts by Claude; Writer's Desk review |
| Robot-DM lines (3 voices) | same file | First drafts by Claude; Writer's Desk review (Torque / Blitzo) |
| Secret pocket cards | `rnd_rules.gd` SECRETS | Flavour only: no rule reads them yet |
| Room dressing and lighting (updated Dec 21: flames, matte stone, dust, mood pass are in) | `rnd_room_view.gd` | Duff's eye; an art pass if he wants more |
| First-person hands | `rnd_room_view.gd` (Dec 21): the weapon and off-hand item, no hand model | A gloved-hand model through Foxboard, if Duff wants hands like Lethemoor's |
| Sounds | template placeholder `.wav` | Real sound through the audio inbox |
| App icon, page-kit cover, page text | `icon.svg`, `page_kit/` | Made from real renders; Duff approves any page before it exists |
| Game title "Who Brought the Torch?" (Duff, Dec 31 2026; "rnddnd" until then) | `project.godot`, `export_presets.cfg` | Duff's pick |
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
3. ~~**If the host phone dies mid-session.**~~ **Settled: slice 2** (Duff, Dec 21: handoff lands
   with remote play). Built on `claude/rnddnd-slice2`: with the server reachable, another app phone
   takes the table over after 20 s of host silence. A table with no internet still waits.
4. ~~`KEYSTONE_PASS` on this repo is missing.~~ **Settled: it's there and it works** (Duff, Dec 21:
   "Keystone Pass is already in the repo secrets"). Build run 50670654348 (Dec 20, 20:38 UTC, PR #1)
   printed `Signing with the keystone key, SHA-256 F4:67:23:EE:...:7A:27`; that android job failed
   only at `upload-artifact` ("Artifact storage quota has been hit"). Since then the `test` job hits
   the same quota first, so `android` is skipped. The blocker is Actions artifact storage, not the key.
5. **Live narration provider and its spend** (updated Dec 21): the server and the phone side are
   built and tested against mocks. Provider, account and the OK to spend are still Duff's: A6.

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
