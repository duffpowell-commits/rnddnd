# Handoff: rnddnd (newest first)

**State, Dec 20 2026 (Claude, builder):** slice 1 is in draft PR #1, `claude/rnddnd-slice1`. Not merged.
Review round 1 (Codex, CHANGES REQUESTED on 2f0b354) is answered: RESULT.md section 0.
Read RESULT.md first: it lists what is proven by tests, what was only seen in a browser on a build
box, and what nobody has checked on a real phone yet.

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
| `scripts/rnd_narrator.gd` | Robot DM voice: provider interface + the offline stub (3 personalities). |
| `scripts/rnd_room_view.gd` | 3D room from KayKit pieces; first-person and overhead cameras; tap -> tile. |
| `scripts/rnd_qr.gd` | QR encoder (checked against reference matrices). |
| `scripts/rnd_election.gd` | Strongest phone hosts; the TV never does. |
| `scripts/rnd_bot.gd` | A player that only sees one seat's view (tests, autoplay, stand-in guests). |
| `scripts/game.gd` | The table screen: player, DM phone, TV, lobby, opening, ending. |
| `scripts/title.gd` | CONTINUE / PLAY SOLO / PLAY WITH FRIENDS. |

## Commands
`tools/test.sh` -> `TESTS PASS` (37 rule tests, 15 of them rnddnd). `tools/autoplay.sh` ->
`AUTOPLAY PASS` (about 140 s). `python3 tools/mutation_check.py` breaks 21 rules one at a time and
expects a red test each time. `python3 tools/unpack_kaykit.py --check` -> `KAYKIT UNPACK PASS`.

## Next step
Duff's three open calls in RESULT.md, then the real-phone gate (Vig's list, in RESULT.md).

## Gotchas
- Many bot seats in one process share one `user://`: stand-ins set `client.persist = false` or
  they overwrite each other's seat key file.
- A scratch `--script` run that fails to parse hangs instead of exiting: always wrap in `timeout`.
- `webclient/` is build output (git-ignored). Without it the join screen shows the Wi-Fi code only
  and says the link needs the installed build.
- CLAUDE.md still carries the template's "Starter Game" handoff text: it is a rule file, so it was
  not edited in the build PR. This file is the real handoff until that is updated.
