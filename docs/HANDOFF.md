# Handoff: rnddnd (newest first)

**State, Dec 21 2026 (Claude, builder):** slice 1 after Duff's scope lock is on
`duff/wizardly-fermat-6uzgn0`, built on top of PR #1's reviewed head `7e865b6`. Not merged.
New since PR #1: the robot-DM server with the hard $5 cap (`server/`, mock only, nothing spent), the
game's line to it with built-in lines as the fallback, the first-person fight you can feel (weapon
in hand, swings, hits, hurt), the control deck, the dice strip, the new look and the title backdrop.
Read RESULT.md first: section 0 maps the locked scope to what proves each piece, and lists what
nobody has checked on a real phone.

## What is where
| File | Job |
|---|---|
| `scripts/rnd_rules.gd` | The rules engine: room map, sight, walking, dice, turns, the fight, endings, who-may-know-what views. Pure functions over one Dictionary. |
| `scripts/rnd_table.gd` | The table = the one referee: seats, seat keys, rejoin, beats -> narration, save/restore. |
| `scripts/rnd_client.gd` | One seat: latest view, sends actions with ids, resends after a drop. |
| `scripts/rnd_host.gd` | Host phone's doors: WebSocket for seats, HTTP for the browser client, UDP "table here" card. |
| `scripts/rnd_guest.gd` | A seat's connection to someone else's table; redials by itself. |
| `scripts/rnd_net.gd` | Autoload `Net`: solo / host / guest, find-a-table, host election, Wi-Fi card, TUNE numbers. |
| `scripts/rnd_http.gd` | Tiny read-only web server for `res://webclient/`. |
| `scripts/rnd_narrator.gd` | Robot DM voice: `Stub` (built-in lines, 3 personalities) and `Remote` (asks the server, falls back to the Stub). |
| `server/` | The robot-DM server: holds the AI key, hard $5/month cap, mock providers only. Its own README. |
| `scripts/rnd_room_view.gd` | 3D room from KayKit pieces; first-person (hands, swings, hits, off-axis view above the deck), overhead map, title backdrop; tap -> tile. |
| `scripts/ui.gd` | The look: dark panels, brass trim, Cinzel + IM Fell English. |
| `scripts/rnd_qr.gd` | QR encoder (checked against reference matrices). |
| `scripts/rnd_election.gd` | Strongest phone hosts; the TV never does. |
| `scripts/rnd_bot.gd` | A player that only sees one seat's view (tests, autoplay, stand-in guests). |
| `scripts/game.gd` | The table screen: player, DM phone, TV, lobby, opening, ending. |
| `scripts/title.gd` | CONTINUE / PLAY SOLO / PLAY WITH FRIENDS. |

## Commands
`tools/test.sh` -> `TESTS PASS` (42 rule tests, 20 of them rnddnd). `tools/autoplay.sh` ->
`AUTOPLAY PASS` (about 200 s; needs node: it runs the server's tests and starts a mock server for
the bot). `python3 tools/mutation_check.py` breaks 33 rules one at a time and expects a red test
each time. `node --test --test-reporter=tap server/dm_server.test.mjs` (21) and `python3 server/mutation_check.py` (30)
do the same for the server. `python3 tools/unpack_kaykit.py --check` -> `KAYKIT UNPACK PASS`.

## Next step
Real phones (RESULT.md section 8), Duff's eye on the look, and Duff's calls on the AI provider.

## Gotchas
- First person uses an off-axis camera. `Camera3D.project_ray_normal` leaves the shift out: use
  `rv.ray_through()` / `rv.cell_at()` for anything that turns a screen point into the room.
- A check placed right after `await _shot()` in the bot resumes after a draw, before any
  `_process`: wait two frames before reading something a `_process` sets.
- The live DM answers later than the rules move. Anything that reads "the last line said" (the
  ending card) must cope with the line landing afterwards.
- Many bot seats in one process share one `user://`: stand-ins set `client.persist = false` or
  they overwrite each other's seat key file.
- A scratch `--script` run that fails to parse hangs instead of exiting: always wrap in `timeout`.
- `webclient/` is build output (git-ignored). Without it the join screen shows the Wi-Fi code only
  and says the link needs the installed build.
- CLAUDE.md still carries the template's "Starter Game" handoff text: it is a rule file, so it was
  not edited in the build PR. This file is the real handoff until that is updated.
