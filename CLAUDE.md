@AGENTS.md

# Starter Game (godot-game-starter)

Template for every new Duff game: Godot 4.8, GDScript, portrait phone, Android APK. Milestone 0
(foundation) is done here, so a new game starts at Milestone 1. Owner: Duff. This is the handoff.
Commands, standing rules, guards and layout: AGENTS.md (imported above), shared by every coding AI.
Why the import (Nov 21): Claude Code skips AGENTS.md when CLAUDE.md exists unless it's imported.
Catch-up log: docs/DECISIONS.md.

## Where things stand
- **Any AI picking this up: start at docs/HANDOFF.md** (state, open PRs, next steps, gotchas, log). Nov 26.
- **Studio mascot (Duff, Nov 26): the three-eyed fox is in every game as a rare cameo, not a pal**: a small event
  that matters but never ruins a run. Duff OKs the fox art on a card before it's built. Rule + how each game plans its cameo: `docs/MASCOT.md`.
- Rulebook for every game and every coding AI: **AGENTS.md** (commands + standing rules) ->
  **GROK_STANDARDS.md** -> `standards/*.md` (one topic each, <= 60 lines). Change rules here, then
  copy them into the game repos (list at the bottom of AGENTS.md).
- What Milestone 0 built (items 1-19, Nov 19-21): `docs/MILESTONE0.md`. Queue: QUEUE.md. Progress: tasks/todo.md.
- Latest build: Releases -> `dev` -> `<repo>.apk`, rebuilt on every push to main.
- Waiting on Duff: tick Settings -> Template repository.
- Android builds fail if CI cannot unlock the keystone with `KEYSTONE_PASS` (docs/SIGNING.md).
- Nov 21: live tuning sliders (DEV MENU -> TUNE), push-guard hooks, fresh-eyes review gate.
- Nov 21 (Grok): Git pre-push hook for every agent (`.githooks/pre-push`, same rules as guard.py);
  rules moved into AGENTS.md, which this file imports.
- Nov 24: audio intake. Real sound goes in from Duff's phone through `assets/audio/inbox/`
  (docs/AUDIO.md); CI converts, levels, logs it and rebuilds. `Audio` plays .ogg/.mp3 before the
  placeholder .wav. Not yet proven on a real upload from his phone (first one is the test).
- Nov 24: Eyes (docs/EYES.md). A cloud session can run the game, tap buttons, read the screen,
  screenshot and query the live scene tree (godot-mcp-runtime 4.0.1, pinned). Proven on Rush.
  Not yet copied into the game repos.
- Dec 15, 2026: Moved the starter and CI to Godot 4.8 (PR #32).
  CI requires Godot 4.8 and `config/features` pinned to 4.8.
- Next: start a game from this template (docs/NEW_GAME.md); Milestone 1 = the game's core loop.

## Claude-only notes
- `.claude/settings.json` runs `.claude/hooks/guard.py` before every Bash/Write/Edit call. A blocked
  call comes back with the reason; fix the cause, don't work around it.
- In that hook `--force-with-lease` is allowed; the Git pre-push hook still blocks any push that
  rewrites the remote branch, so plan on merging, not rewriting.
- Commit and push in separate Bash calls: a commit and push in one line is checked before the commit exists.
