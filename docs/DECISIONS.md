# Decisions log (catch-up file for Claude, Grok and any agent)

## 2027-01-01: new buttons and lettering, looks 2 and 3 mixed
Duff, from his own phone: "We need button spacing and font and design love shown to torch". Shown three looks on his screenshot (1 hung signs, 2 masked ball,
3 lamplight) he answered "Mix 2 and 3"; shown the mix, he said yes to building it on every screen. Builder's calls inside that:
- The roll is one idea, a wax seal with the lamp behind it, not a seal beside a lantern.
- Alegreya Sans for everything to read, because 2's Grenze Gotisch was the slowest to read; it keeps hero names.
- The floating banner is gone from the player's screen: whose turn, what the button does and the steps left stand on the two buttons themselves.
- PAUSE, MAP and SHEET stay at the left in both hands, the story at the right: the two never meet.
- On the character sheet the class, armour and bag stand in a list, and what you hold is the lit row.
- At the largest text the secret on the character sheet and the GM's letter shrink a little to fit, as the letter already did.

## 2026-12-31: the game is called Who Brought the Torch?
Duff asked for a name and picked "Who Brought the Torch?" on Dec 31, 2026. The old one, rnddnd, was the repo's name and leaned on somebody
else's brand. Checked the same day (a lookup, not legal advice): no game of that name in Steam's, itch's or Google Play's search, and no
US trademark with "brought" and "torch" or "who" and "torch" in it. Not checked: the App Store's own search and BoardGameGeek.
Builder's calls inside it:
- Only what a player reads changes. Package id, save folder, table card, repo and file names stay (docs/HANDOFF.md says why for each).
- The logo's question mark is the torch: its flame is the hook. Letters are the game's own Cinzel, hewn from old wood, painted bone, moss at the foot.
- HIGH CONTRAST shows the name in plain letters instead of the logo.

"Dungeon Master" is a live US trademark of Wizards of the Coast for role-playing games (USPTO, Dec 31, 2026). Asked "Should I use this logo and
switch to Game Master?", Duff said "Yes to both". Builder's calls inside it: "GM" replaces "DM" on every screen, in the robot GM's own instructions on
the server, and in the page text; the word `dm` stays inside the code. The draft store cover is a new picture with the logo, in today's look.

## 2026-12-24: the outfits heroes grow into
Duff saw all five heroes in all three outfits, asked for fixes (the knight's stiff head, a cloak's lining, the barbarian's green cloak
over his arms) and said "Yes, put them in". Builder's calls inside that:
- The outfit follows the look, which follows ranks, not a count of nights. "Night 3" and "night 8" are what the simulation shows.
- Your first-person sleeves change too: you mostly see your own hands, so that is where you'd notice.
- In the lobby a free hero is shown the way this phone has grown them, a taken one the way their player has.
- Paint is squeezed at export instead of being drawn smaller: the first build with the outfits was 385 MB against 225, over the locked 40 MB.
- The paint has a glow channel that has never shown: the engine reports none for packed files. Left off, because the look was approved like that.
- Cloaks hang from the back and don't follow the arms: a shawl tied to the arms flew up when he shouldered the axe.

## 2026-12-24: heroes grow between nights
Duff locked the scope on Dec 24, 2026 ("Use your picks"). Builder's calls inside it:
- Growing doesn't make the cellar easier. Skeletons get 3% more health per hero per step of the party, by simulation:
  12% made grown parties lose far more often than new ones.
- Ranks work only for the thing in your hands, so the opening choice still matters for a grown hero.
- Marks are kept on the phone and trusted up to the cap (15 a skill). This is a game among friends; there is no account.
- On a sideways phone the YOU sheet puts your secret on the left and your marks on the right, and CLOSE never scrolls away.

## 2026-12-22: the room in Duff's locked look
Duff locked rnddnd's look on Dec 21, 2026 and ruled out a lamplighter hero; the bard is the fifth hero.
Builder's calls inside that, open to his eye:
- The dead stand taller than a hero (guest 1.14, footman 1.24) and keep their chins up, so in first person you meet a
  face at eye height and not the top of a skull.
- The torch item looks like a lantern on a hooked rod. The item, its name and its rules are the same.
- The footman swings a candlestick. His numbers are the old warrior's.
- Who the four are is the builder's pick: the knight is a red-haired guard with a scar, the mage an old tide reader in a
  reed hat, the rogue a mask thief, the barbarian a peat cutter in a moss cape. Names and rules are unchanged.
- The KayKit files stay in the repo but out of both exports.

## 2026-12-18: duff-ok label retired
Duff retired the `duff-ok` label on Dec 17, 2026 and confirmed it to Claude in chat on Dec 18
("retired the duff-ok label on Dec 17. Remove the label requirement from the starter's rule lock").
What: `rule_lock.yml` no longer fails a rule change for want of the label. It still runs main's copy
of `tools/rule_lock.py` on every PR and sets `rule-lock`: success "No rule changes", success
"RULE CHANGE: ..." (the hit list goes in the job summary), or failure if the judge errors. No more
label creation or removal. Rule changes ride on cross-review (FRESH_EYES.md: reviewer names each rule
file) + CI + Torque's merge call. Starter first; the game repos still carry the old lock until copied.
"Main's copy" means exactly that (Codex review of 9fd6e7a): the step fetches the main branch,
resolves its head commit and loads `tools/rule_lock.py` from it. It never takes the judge from the PR
base (a stacked PR's base is its parent branch, which can carry an unmerged judge) or from the
checked-out tree, and if main's judge can't be loaded the status fails closed. The diff judged is
still the PR's own (base...head). `tools/test_rule_lock.sh` runs the real step against a stacked
base carrying a different judge.
Left as is: guard.py rule 6 (blocks agents adding `duff-ok`) is now moot and harmless.

## 2026-11-25 — Godot 4.7.x only, enforced in CI
Duff, Nov 25: "Lets only build on 4.7." Audit the same day: every game repo (starter, Hunter, DuffQuest,
Lethemoor, Rush, Chaos, Pocket Fight) is already on 4.7.2 in CI and `config/features`.

**What changed**
- `build.yml` Install Godot steps fail if `godot --version` isn't 4.7.x or `project.godot`'s
  `config/features` isn't "4.7", so a new game can't drift off it. Downloads use
  `curl -fsSL --retry 5 --retry-all-errors` (DuffQuest PR #192: a bad download unzipped an error page).
- standards/00-core.md and 11-build-release.md say 4.7.x only, never downgrade.

## 2026-11-24 — Eyes: Claude drives the running game (tools/eyes)
Approved by Duff on Nov 24 ("Yes" to adding the Godot agent loop to the starter and proving it on Rush).

**What changed**
- `tools/eyes/eyes.mjs` runs the game through godot-mcp-runtime 4.0.1 (MIT, pinned) under xvfb and
  takes JSON steps: list UI, click by text, keys, waits, screenshots, live GDScript. `EYES PASS/FAIL`.
- `tools/test_eyes.sh` self-test: smoke passes, a missing button and broken GDScript fail.
- `.mcp.json` registers the same server for sessions that load project MCP servers.

**Why / where from**: Nov 24 web research on streamlining game dev. Autoplay replays a script; this
lets a session explore and judge screens itself.

**Review**: first pick, godot-agent-loop, failed vetting (pulled from npm, repo gone). godot-mcp-runtime
passed: one dependency, localhost-only, no telemetry, no committed addon. First Rush run found the
template intro text left in and no hint after FIRE.

**Follow-up (PR after #22)**: eyes.mjs waits for Godot to exit so xvfb-run no longer leaves a stray
Xvfb after runs with game errors (was 1 in 3, now 0 in 6); allowErrors scope documented.
Review caught that a step carrying allowErrors was silently skipped (false PASS); fixed, with a
test_eyes.sh case shown red first. The exit wait matches only `<godot> --path <project>`.

**Follow-up (Nov 24, Lethemoor)**: warnings no longer fail a run, only errors do (Lethemoor prints
a harmless HUD anchor warning on every launch). Problems are grouped by their head line; bare stderr (printerr, crash text) is an error, a crash or
quit right after the last step fails, and two-line warnings stay warnings.

**Open**: copy into the game repos; whether project `.mcp.json` loads in cloud sessions is untested
(the script works either way).

## 2026-11-24: Rule lock (duff-ok label)

What: `.github/workflows/rule_lock.yml` + `tools/rule_lock.py` set a `rule-lock` status on every PR:
failure if it changes the rules and has no `duff-ok` label. guard.py rule 6 blocks Claude from adding
that label. Self-test `tools/test_rule_lock.sh` runs in CI.
Why: Duff asked (Nov 24) for ways to keep agents on track after Foxboard #7, where an agent changed
the no-likeness rule on its own and wrote that Duff had okayed it.
Limit: every agent uses Duff's GitHub account, so GitHub can't prove who added the label. This stops
rule changes slipped in by accident or in passing, not an agent breaking the rule on purpose.

## 2026-11-23 — Studio publisher

Startup shows the approved weathered 3 Eyed Fox Studios logo from the studio Drive folder
during the existing boot. The player can skip the card with the button, Enter, Escape, or
Android Back. Settings → Credits names the publisher.

Newest first. Dates are America/Chicago. Each entry: what changed, why, where the idea came from,
what review found, and what is still open. Add an entry whenever a session changes how agents
work in this repo. AGENTS.md lists this file in its reading order.

## 2026-11-21: Git pre-push hook for every agent; AGENTS.md is the one rulebook (PR #11)
Approved by Duff on Nov 21 ("Build the pre-push hook", "Build the shared rulebook and fix the docs").

**What changed**
- `.githooks/pre-push` runs `.claude/hooks/guard.py --pre-push`. It blocks force pushes (any push
  that rewrites a remote branch), pushes to or deleting main/master, secret or plain key files in
  the pushed commits, and code `tools/test.sh` didn't pass on. Setup per clone:
  `git config core.hooksPath .githooks` (first step in AGENTS.md). `tools/test_push_guard.sh`
  tests it against a local bare remote (14 checks, `PUSH GUARD PASS`).
- AGENTS.md now holds the commands, standing rules, guards and layout. CLAUDE.md starts with
  `@AGENTS.md` and keeps only where things stand plus Claude-only notes. GROK_STANDARDS.md,
  standards/12-testing.md and docs/FRESH_EYES.md point to AGENTS.md and the hook.
- Short "Why" notes were added in every changed file (Duff: "write why in all files for better memory").

**Why**
- Claude Code hooks (`.claude/settings.json`) only fire inside Claude Code. Grok and other agents
  could push to main or force-push without anything stopping them. A Git hook binds every agent.
- Claude Code skips AGENTS.md when a CLAUDE.md exists unless CLAUDE.md imports it with `@AGENTS.md`.
  Rules were split: some only Claude saw, some only other agents saw. Now there's one source.
- `--no-verify` still skips the hook, so CI and the fresh-eyes gate stay the backstop.

**Research behind it** (Grok, Nov 21: X, Reddit, dev blogs on AI coding setups)
- Common advice: rules that keep getting broken become hooks, not prose (r/ClaudeCode,
  "corrected twice = a hook"; already the idea behind guard.py).
- AGENTS.md as the shared file, CLAUDE.md importing it:
  https://codexguild.com/blog/claude-md-agents-md-best-practices and Claude Code memory docs
  https://code.claude.com/docs/en/memory (the `@path` import syntax).
- Keep always-loaded files short (under about 200 lines) and point to topic files instead of copying them.
- Skipped: live Godot-editor connectors for AIs. They need a desktop editor, and Duff is phone-only.
- Ideas ranked but not built yet: a GitHub ruleset that blocks merges until CI + fresh-eyes pass
  (with an exception for the art bots that push to main), skill files for repeated chores, and
  screenshot comparison in CI.

**Review findings** (fresh-eyes, PASS on 6449e33)
- No blockers. Non-blocking notes, not fixed yet:
  - A push that only deletes code files skips the hook's test gate (`--diff-filter=ACMRT`). CI catches it.
  - If `.claude/hooks/guard.py` is missing, the hook warns and lets the push through (on purpose).
  - Pushing a new branch to a bare URL instead of a named remote counts the whole history as new,
    so the test gate may ask for tests on a doc-only branch. Rare, and it errs on the safe side.
  - In Claude Code's mode `--force-with-lease` still gets through. AGENTS.md now says so; the Git hook blocks it.

**Still open (Duff decides)**
- Hunter's Godot version: its BUILD_SPEC says 4.5-stable, while this template and standards/ use 4.6.3.
- Is Hunter the active game? Hunter's docs/PITCH.md says Lethemoor is; its QUEUE.md says Hunter
  coding was greenlit Nov 20. Both logged in hunter's QUEUE.md; nothing changed until Duff says.

## 2026-11-24: audio intake (Claude)
**What:** `assets/audio/inbox/<source>/` + `tools/audio_intake.py` + `audio_intake.yml`. `Audio` now
looks for `.ogg`, `.mp3`, then `.wav`, and loops `music_*` ogg/mp3 itself. `SOURCES.md` is one row per sound.
**Why:** Duff asked what his game pipeline was missing. The sound plumbing was done, but there was no
phone-only way to get a real ElevenLabs/Suno file in: `Audio` only loaded `.wav`, nothing levelled
clips, and the licence log was by hand.
**Found on the way:** `build.yml`'s rule-test step passed when a test crashed (a crash stops the
test without failing a check, and `ALL PASS` still printed). It now also fails on `SCRIPT ERROR`,
like `tools/test.sh` already did. Levelling and ogg encoding in one ffmpeg call clipped short
clips to 0 dB; the intake test caught it, so they are two steps.
**Open:** the first real upload from Duff's phone is the live test (GitHub's phone upload page and
the robot's push + build start can't be proven from a session). Copy this into the game repos
after it works once. The robot does not commit Godot `.import` files for new clips; the build
makes them, and the next session commits them.

## 2026-11-24: Godot 4.7.2 for every game

- Duff: "Lets go 4.7 for all of our games." 4.7.2 is the latest stable; 4.7 adds a stable Godot Android Build Environment (GABE) for exporting from the phone, HDR output and AreaLight3D. CI `GODOT_VERSION`, `config/features` and the engine lines in AGENTS.md / standards moved from 4.6.3 to 4.7.2. Older entries below keep their original version numbers as history.

## 2026-12-20 rnddnd slice 1 (Claude, builder lane; scope from Duff's four interviews)

- **One referee.** The host phone holds the only game state (`scripts/rnd_table.gd`); every screen,
  the host's own included, gets a filtered view (`Rules.view_for`). Why: Duff's lock "single
  referee"; phones cannot disagree and a seat cannot read what it should not know.
- **Every action carries an id and applies once.** Why: Vig's gate "no duplicate move or reroll"
  after a drop. A phone resends what the host never answered; the host ignores ids it has seen.
- **Seat keys are random, never from the dice seed.** Found by the bot on Dec 20: two tables with
  the same seed handed out the same keys, so one device walked into another's seat. Fixed + test.
- **Robot DM = narration provider behind one method** (`scripts/rnd_narrator.gd`). Slice 1 ships an
  offline stub with authored lines; no key, no account, no spend. The provider gets a copy of the
  facts and returns text only, so personality cannot touch dice.
- **Human table: the robot's line becomes a prompt card on the DM phone**, not speech. Why: at a
  human-run table the human has final authority (Vig #2).
- **A lone hero meets one skeleton, not two.** Why: Duff's 1B lock, solo must not be punished. A
  60-seed bot run had a solo hero losing 43% of sessions against two.
- **Host network (Duff, Dec 20 11:46 CT): GDScript only stands.** The game cannot switch a hotspot
  on; the host uses the phone's own switch and types the name/password once for the Wi-Fi code.
  One place knows this (`Net.HostNetwork`), so a later build can swap it.
- **Browser guests load the game from the host phone** (`scripts/rnd_http.gd` serves
  `res://webclient/`). Why: with no internet, an iPhone or TV has nowhere else to get it, and a
  page loaded over https could not talk to a phone on the local network anyway.
- **KayKit characters keep KayKit's rig and clips** instead of the template's `Character3D` on the
  UAL mannequin. Why: the pack's models are skinned to their own skeleton; retargeting is art-lane
  work (Codex, under direction), not slice 1. Open for review.
- **Autoplay limits raised** (bot timer 240 -> 420 s, `tools/autoplay.sh` 300 -> 540 s). The run
  takes about 135 s here; the bot now also hosts, joins, drops and rejoins over real sockets.

Open questions for Duff are in RESULT.md, not here.

## 2026-12-20 review round 1 (Codex review 6431914765 on 2f0b354)

- **A seat comes back only when key AND role match.** Why: a phone that had been a player or the DM
  rejoined as the table screen and got its private seat back, on a screen meant for the whole room.
  Keys are now stored per session and role, the table checks both, and a screen refuses a seat of
  another role.
- **START belongs to the host phone's own seat or the DM seat.** Why: any guest could start, which
  dealt the cards and shut the door on late players. The table marks the host's own door itself;
  nothing a message says can claim it.
- **Browser client goes into the APK in CI** (Duff, Dec 20 1:10 PM CT). One step + one fail-closed
  check in the Android job. Unproven until the first signed build.

## 2026-12-21 slice 1 after the scope lock (Claude, builder; Duff's lock Dec 20 10:07 PM CT)

Scope: Google Doc "rnddnd, Duet Interview #4" with the lock line. Built on top of the reviewed head
`7e865b6` (PR #1), not from zero: the card said "build slice 1", the work already there was slice 1,
and Codex had passed that head. Branch `duff/wizardly-fermat-6uzgn0`.

- **The robot DM's server is a small Node service with no dependencies** (`server/`). Why Node and
  not GDScript: it is not the game; it runs on a host, not a phone, and the studio already runs Node
  (AI-nexus). Why no framework: the cap logic has to be read and trusted, and it is 150 lines.
- **The phone sends a beat's name, never a prompt.** The server builds the prompt. Why: the scope
  says AI only narrates; if the phone could send a prompt, the endpoint would be a free model for
  anyone who found it, and a player's name could steer it.
- **The cap is held before the call, not counted after.** Each call first reserves the most it can
  cost; a call that could pass the cap is refused without calling the provider. Failed calls and
  unreadable costs are charged in full; a ledger that cannot be read locks spending. Why: "hard
  cap" has to hold when things go wrong, and those are the ways it goes wrong.
- **$5 is a constant in code; a setting can only lower it.** Why: a typo in a setting must not be
  able to raise Duff's cap.
- **Only mock providers exist, and no server address is set in the game.** Why: provider and paid
  account are not picked (not part of the lock). Nothing can spend. `mock-metered` has a pretend
  price so the bot can watch the cap trip through the real server on every run.
- **Late lines are spoken in beat order and change nothing.** A live line can arrive after the
  rules have moved on. The table keeps a queue; a line is only ever text. Tested with every answer
  arriving after the game is over, backwards.
- **A human DM's prompt cards never call the server.** Why: "robot advice for a human DM" is a
  maybe in QUEUE IDEAS, not in the lock, and it would spend money at a table with no robot DM.
- **First person shows your weapon and off-hand item, not hands.** The hero's own sword/axe/knife/
  staff mesh is lifted out of the KayKit model; the grip runs off the bottom of the view. Tried
  first: the hero's own skinned arms as a view model. They are mitten-shaped pauldrons up close and
  looked wrong, so they are not used. No glove model was brought over from Lethemoor: that art
  belongs to Lethemoor and new art comes through Foxboard.
- **The room is drawn above a solid control deck** (off-axis camera). Why: Lethemoor frames the view
  above its controls; with the old see-through buttons the hands sat behind them. The engine's
  `project_ray_normal` ignores the off-axis shift, so taps use `ray_through()`; the bot checks a tap
  reads back as the tile it is drawn on (`TAP AIM PASS`).
- **Fonts: Cinzel and IM Fell English** (OFL), the same files Lethemoor ships, renamed to the asset
  contract. Why: the brief is "Lethemoor style". Duff has not been shown this as a font choice.
- **Stone is matte** (`_matte`): the pack ships every material half-glossy, which reads as plastic
  under a torch. Changed at load, in memory; the GLBs are still byte-for-byte the pack's.
- **LOW graphics keeps the title plain and drops dust and sparks.** Why: the web build's first
  frames run on software rendering in CI and on weak phones; the menu must come up fast there.

