# Handoff: Who Brought the Torch? (repo rnddnd, newest first)

**Jan 1 2027, buttons and lettering (Duff, playing build 124 on his phone: "We need button spacing and font and design love shown to torch"),
branch `duff/torch-ui-design-h5x5ki`:** he was shown three looks on his own screenshot, picked "Mix 2 and 3", and said yes to the mix. It is on every screen:
stitched plum cloth, paper, and sealing wax with a lamp behind it. Only the look and the layout changed: no rule, number or network message.
- **How loud a button is:** lit wax is the one to press (`UI.lit`, and the round seal that rolls, strikes and opens things), cloth is everything else, a plain
  word on the ribbon is what you need least. Lit thread means you can press it, dull thread means you can't. Words are written as you'd say them, no capitals.
- **In the room, held sideways:** a ribbon hangs at the left with pause, MAP and SHEET (always left); the GM's letter and, pinned under it, a cloth with what only
  you hear (always right); two round panes turn you; END TURN's ribbon and the seal under the other thumb. Left-handed swaps the panes and the seal.
- **No turn banner there.** The seal says what it does and to what ("Attack / Skeleton", "Watching / Bo", "Skeleton / strikes"), END TURN says how many steps are
  left. The banner still shows when the table is lost, and on the GM's phone, the TV and in the lobby. The bot reads whichever the player sees (`_turn_says`).
- **Words take their colour from what they stand on:** `UI.theme("room" | "cloth" | "paper" | "lit")`. Put it on the box that changes the surface; `UI.label` with
  `ACCENT`, `DIM` or a `key()` colour then picks the shade that reads there. A rule test holds every kind of word at 4.5 to 1 or better.
- **HIGH CONTRAST** keeps plain black boxes with white lines. The upright layouts, the GM's phone and the TV use the same pieces.
- **Pictures:** `tools/town/src/ui_pieces.py` makes them all; `scripts/ui_piece.gd` cuts each in nine and sews its seam in code. docs/TOWN_KIT.md, "The interface".
- To look at every screen: `tools/town/wide_shots.gd` (its first lines say how).

**Dec 31 2026, the name (Duff: "Who Brought the Torch?"), branch `duff/project-thread-uy4vnv`:** the game is called
**Who Brought the Torch?**, question mark included, wherever a player reads it: the phone's home screen, the browser tab, the title,
bug reports. The title shows a logo (`assets/ui/rnddnd_ui_title_v1.webp`, made by `tools/town/src/logo.py`); HIGH CONTRAST gets plain letters.
**Kept as rnddnd on purpose:** the repo and APK file name, the package id (a new one would be a second app), the save folder
(pinned in `project.godot`; it follows the game's name otherwise, and every hero on a browser or a computer would be gone), the `"g": "rnddnd"` word on the
table card (old and new phones still find each other), the settings keys and the art's file names. Two rule tests hold that.
**The one who runs the night is the GAME MASTER, GM for short** (Duff, Dec 31, shown the logo and this swap together: "Yes to both"). A rule test reads every
line a player can see. In the code, the server and these notes the seat is still `dm`: saves and phones on an older build know it by that.
A night saved before this can still show an old "The DM rolls" line in its story; new lines say GM.

**Dec 24 2026, heroes that grow, step 2, the outfits (Duff, after seeing all fifteen: "Yes, put them in"), branch `claude/rnddnd-looks`:**
each hero has three outfits on the same body: worn (a new hero), seasoned (what they wore before, from two ranks in all, about night 3)
and grand (five ranks, about night 8). `Town.dressed(name, look)` picks the model, `Growth.look_of(actor)` says which; the room, your own
hands in first person, the lobby's buttons and the night's card all go through it. **So a new hero now starts in worn clothes.** Nothing in
the rules changed. Every hero also got a new neck (their heads sat forward on a thin post) and the barbarian's chest and arms are one skin.
**To see a grown hero without playing eight nights:** `docs/play_saves/` (made by the bot playing real nights, `tools/play_saves.gd`; that file says
where the saves go in the app and in a browser). Empty skill marks are dots on a line now: as thin frames Vig read them as missing letters.
How to make or change one: `docs/TOWN_KIT.md`, "Rebuild a piece". Pictures of all of them: `tools/town/lineup.gd -- out.png 1600 1100 pose knight`.

**Dec 24 2026, heroes that grow, step 1 (Duff: "Build growing heroes", "Use your picks"), branch `claude/rnddnd-grow`:** what a hero
does in a night leaves marks, on that player's phone. What you carry earns up to 3 a night, anything else 1; ranks at 3, 8 and 15
marks; a rank only helps while you carry the thing. Two ranks in all give the hero a move (knight GUARD, mage SPARK, rogue BACKSTAB,
barbarian FOLLOW THROUGH, bard SECOND VERSE), five make it better. Losing the night keeps half, rounded up. A newer hero's marks
count double until they catch the table's leader. The DM's phone can give one mark a night. All of it is in `scripts/rnd_growth.gd`
(pure); the screens are `scripts/hero_growth.gd`. Marks go to the table in `hello`, are frozen at START, and come back in each
seat's own `grow`; nobody sees another player's marks, only the look (`g`). **A new hero plays exactly as before**, and a grown
party meets tougher skeletons (`tough_hp_pct`, TUNE) that shove doors: `tools/growth_sim.gd` keeps the odds about level.
Pictures: `tools/growth_shot.gd`. `UI.foot()` keeps a sheet's last buttons on the screen while the rest scrolls.
In first person every hero's swing used to lift the open end of the sleeve into view; `SWING` keeps the elbow low now, the spark has
its own pose (`POINT`) and flies from the staff's stone, and the bot's WHOLE ARM check looks at 630 moments. `tools/swing_shot.gd` draws them.
Step 2, the outfits, is the entry above.

**Dec 22 2026, widescreen (Duff: "This should be widescreen"; "unless specified our games will be made widescreen as a standard"),
branch `claude/rnddnd-wide` on top of the faces:** the game is played sideways. Base canvas 960 x 540, controls in the two lower
corners (`game.gd` `_thumbs`), sheets pair their buttons up and scroll only when they must (`UI.sheet`, `UI.two_up`), and
everything keeps clear of the camera hole at either end (`UI.edge`). The table screen (TV) keeps its own finer canvas (`TV_CANVAS`).
Android: Godot writes userLandscape, so `sideways.gd` asks for sensorLandscape at boot (turns end for end with auto-rotate off).
Browser: `web/portrait_rotate.js` turns the game on an upright phone; it is inlined in `export_presets.cfg` and a test keeps the two
equal. `tools/check_orientation.py` reads the finished APK and page (CI). `tools/town/wide_shots.tscn` pictures every screen.
The upright layouts are still there for a narrow window. Never seen on a real phone or in Safari yet.
Vig on `3faa55d`: the largest text covered much of the blade, and the checks couldn't fail for it. While you play, the story now has
its own column right of the weapon (`_story_side`, `STORY_IN`), the roll sits between PAUSE and the weapon, and the corners narrow
when what you hold needs the room (`_corner_w`). The bot's WIDE VIEW projects every weapon and left-hand item of all five heroes and
fails for anything off the screen or under a panel (4 text sizes, both hands, 3 shapes, longest DM lines, a roll showing); TOUCH TURN
plays whole turns by finger. `--autoplay --only-wide` runs just these in about 2 minutes. The browser page only turns if touches and
clicks can be turned too, checks every one as it comes, and never lets a half-turned one reach the game
(`web/portrait_rotate.test.mjs`, 16 tests); it says how it went in `data-rnddnd-turn` on the html element.
From Vig's play of builds 60 and 61: your turn is announced once the blow before it has landed (`_blow_first`, "SKELETON STRIKES"
meanwhile; the buttons work at once), the story card says OFFLINE DM while the built-in lines speak (`dm_off` in every view,
`rnd_table.gd` `dm_offline`), captions stand in the left corner clear of the lantern (`Subs.dock`), and SETTINGS stays where it was
when the text size changes.

**Dec 22 2026, faces you can tell apart and hands that hold on (Vig's review: "Similar faces and awkward weapon grips"), branch
`claude/rnddnd-faces-2` on top of the hands:** each hero has their own skull, jaw, nose, brow and expression; the bard is the same man,
less cross. Every carrying hand closes round its piece in every move; the knight, mage and barbarian have new pick-screen grips.
Vig on `de8b10f`: fingers still sank 10 to 17 mm into the axe and sword. Hands now close by touch (`tools/town/grip.gd`): no skin goes
more than 3 mm in, none hides in a guard, no thumb folds through its palm, in both sets, every move and the whole breath. Before and
after: `docs/renders/town_grips.jpg`.

**Dec 22 2026, new hands (Duff, playing on his phone: "Hands are pretty bony looking"), branch `claude/rnddnd-hands`
on top of the faces:** one real fist per hero (`tools/town/src/hands.py`) round separate weapons, blades seated in their
guards, bottles and the alcove whole in the light set, no more flat brown patches (the dirt plane sat above the dips in the
flagstones). His phone was drawing the light set: the start-up test took the mean, so one hitch made it LOW. It now takes
the middle frame, and a phone the old test put on LOW is tried once more.

**Dec 22 2026, grown-up faces and pick-screen poses, branch `claude/rnddnd-hero-faces` on top of the heroes:**
all five heroes have new heads built on bone (`tools/town/src/people.py`) and their own standing pose (`Town.pose()`, clip
`Pose`); the barbarian's empty stomach is filled in. The lobby's hero buttons show the hero (`Town.portrait()`,
`game.gd` `_hero_pick`), three to a row with the last two in the middle. No rule or number changed.

**Dec 22 2026, the town kit (Duff: "Lock in rnddnd's look"), branch `claude/rnddnd-art` on top of the bard:**
the cellar, the first-person hands, both skeletons and the bard are now our own handmade art. Rules, map and
numbers are untouched. Read `docs/TOWN_KIT.md`. Branch `claude/rnddnd-heroes` on top of it adds the knight, mage,
rogue and barbarian, so no KayKit model is drawn any more. Never seen on a real phone yet; every picture is
from a computer.

**Dec 22 2026, the bard (Duff: "Add a fifth"), branch `claude/rnddnd-bard` on top of slice 2:**
five heroes (`Rules.HEROES`, each with a one-line `line`), four seats, no two alike. Lobby pick
(`game.gd` `_hero_pick`, rule action `pick`): a phone that never picks keeps the first free hero in
order; first tap wins a hero; only a player's own phone, only in the lobby. The bard's job:
`song` (SING button, context action in a fight) gives every other standing hero in his sight
+`song_hit_bonus` (2) on their next attack roll, once, as his action; he hits with a d`bard_dmg_sides`
(6) instead of d8. `tools/bard_sim.gd` plays seeded tables with and without him (BARD SIM PASS).
Robot DM: the prompt names the five heroes and the song's limits; the song itself is always told
from the built-in lines (`rnd_table.gd` `LOCAL_BEATS`), and the server refuses a `song` beat, so the
bard adds no paid call (server/bard.test.mjs). Model: stand-in rogue body (`STAND_IN` in
`rnd_room_view.gd`) until the art thread's bard lands.

**State, Dec 21 2026 (Claude, builder), slice 2:** remote play + host handoff, per Duff's locked
scope contract (Google Doc "rnddnd — Slice 2 Scope Contract", locked 10:36 AM CT). Branch
`claude/rnddnd-slice2`, stacked on PR #3. Not merged, not deployed.
- Server: `server/lib/relay.mjs` (one room per table: relay, checkpoint, takeover pick),
  `server/lib/ws_node.mjs` (WebSocket for the Node copy), `worker.mjs` (`TableRoom`, `TableCount`,
  `/play/` assets), `relay.test.mjs`. README "Remote play and host handoff".
- Game: `scripts/rnd_relay.gd` (host's line to its room: remote seats become table peers, join
  rule, checkpoints), `Net` (`_start_relay`, `join_remote`, `_start_claim`, `_take_over`,
  `set_invites`), `rnd_table.gd` (`remote` + heir key in app player/DM views only),
  `rnd_guest.gd` (`host_gone_for`, `host_back`), lobby code + toggle in `game.gd`, table code field
  and `?t=` link in `title.gd`.
- Proof: rule tests (4 new), `tools/mutation_check.py` (7 new + 4 stale patterns fixed),
  server tests (20) + mutations, autoplay `REMOTE ... / HANDOFF / OLD HOST / REMOTE SESSION` lines.
- Dec 22 fixes (Duff's yes to "fix the stuck turn and the screens that get cut off"): at a robot-DM
  table a hero whose phone is gone on its own turn holds the table for `away_pass` s (TUNE, default
  60), then the table passes that turn (`Table._away_tick`; in the opening that hero gets empty
  hands); a human DM's table never does (the DM has SKIP). Lobby join codes are sized to the card
  (`_code_col`, toggle reads TURN OFF). Phone banner: turn order on its own line (`order_label`),
  `_fit_words` shrinks a heading so no word splits. Autoplay: DM FIGHT LAYOUT, LOBBY FIT (3 codes via
  `Net.lan_ip_override`, a bot-only stand-in address), RECONNECT BANNER, AWAY TURN.
- Dec 22, second pass: the lobby card sits in `LobbyScroll` (game.gd `_fit_lobby`): never taller than
  the room under PAUSE and the title, scrolls to START when the card is taller; lobby buttons wrap;
  join-code labels shrink instead of splitting a word. Autoplay LOBBY FIT fills the table (4 players +
  TV, 3 codes) and checks NORMAL/HUGE/SMALL/LARGE text for top-bar overlap, sides, split words and START.
- Dec 22, PR #4 review fixes: (1) a FROZEN host phone (line open, nothing said) is replaced like a dead
  one: the host beats every 3 s to its room (`rnd_relay.gd`) and to Wi-Fi phones (`rnd_host.gd`), the room
  calls it away after 8 s (`relay.mjs` `quiet`) and hands over 20 s after its last word, hanging up on it
  with 4003 (Wi-Fi phones time the silence themselves from the moment their line opens, `rnd_guest.gd`
  `direct`); if it speaks in time it keeps the table (`host_awake`). A phone that is only in the
  background counts as silent too. (2) The invite switch lives on the table (`rnd_table.gd` `invites`) and in its
  checkpoint, so a closed table stays closed on the next host; a NEW
  table opens with invites on. (3) One question for both doors: `rnd_table.gd` `seat_by_key` (key AND
  role); `rnd_relay.gd` `admits` asks it. Also: the lobby redraws when a phone goes away or comes back
  (`game.gd` `_on_view`), and the Node server survives a phone vanishing mid-refusal. Autoplay: FROZEN HOST,
  LOBBY PRESENCE, CLOSED TABLE HANDOFF, SLEEPING TABLE, TABLE WAKES; LOBBY FIT really scrolls to START; `RESOLUTION=540x1170`.
- Dec 22, second review: a table nobody played for 30 minutes falls ASLEEP (close code 4002): seats stop
  knocking and say so, no phone may take it over, and only its own host opens it again, by a move at its
  table (`rnd_table.gd` `acted` -> `rnd_relay.gd` `play_on`). The bot's second server sleeps after 5 s
  (`RELAY_IDLE_S`). Third review: (1) an app phone keeps its takeover key on the device (`rnd_client.gd`
  `_keep_heir`, `rnd_net.gd` `heir_card`), so a player who joins again by the code can take over a
  table whose host is gone; (2) the room puts a table to sleep only on a word heard from the host
  AFTER the quiet time, and a host that just went away gets replaced first; (3) a host line that only
  redials, or CONTINUE after closing the app, wakes nothing: the host gets a WAKE THE TABLE sheet
  (`game.gd` `_sleep_sheet`), and that or a move dials with `wake=1`. Autoplay: FROZEN AT THE IDLE
  CLOSE, JOIN AGAIN NO HOST, HOST WAKES IT. Fourth review: the kept takeover key belongs to one seat
  (same table code, role and seat key; a Wi-Fi seat's key is kept under the code too), and a phone
  hosts a checkpoint only if its own seat is in it (`rnd_net.gd` `table_for`). A finished table (4001)
  and a code with no table (4004, sent on an opened socket) stop the knocking like a sleeping one does
  (`rnd_guest.gd` `FINAL`). The end of a session reaches far phones as `{"t":"over"}` behind the last
  view, and the phone hangs up itself: a close right behind that view swallowed it, so they never saw
  the ending. Fifth and sixth review: a phone may ask for the table only with a proof
  that its seat is in the last checkpoint (`rnd_table.gd` `host_proofs`, `relay.mjs` `_hasSeat`); the room
  asks the picked one if it is still there (`offer` -> `take`, 5 s) before the old host loses its key,
  and shows the checkpoint only then; and a new seat is saved before it is welcomed (`rnd_table.gd` `sat`). Autoplay NO SEAT NO
  TAKEOVER. Autoplay: WRONG CODE, FINISHED TABLE. The local save still skips the lobby, so a host app restarted in the lobby starts over.
- Not done / not checked: real phones; deploy (and then `rnddnd/dm_server_url` in project.godot,
  which also turns on the live DM); an Android link that opens the app (the link opens the browser
  build; app users type the code); rooms don't hibernate yet; a modified client could claim to be
  an app and learn the heir key.
- No key, proof or name is ever in a room's URL (Cloudflare logs URLs): a host and a claim dial with `?as=` only and say
  who they are in their first message (`Relay.who`, `Net.claim_who`, `Room.dial` / `_fromKnock`), within 10 s.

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
| `scripts/rnd_growth.gd` | Heroes that grow: marks, ranks, moves, catching up, what a lost night keeps. Pure. |
| `scripts/hero_growth.gd` | The end-of-night card and the marks on the YOU sheet. |
| `scripts/rnd_table.gd` | The table = the one referee: seats, seat keys, rejoin, beats -> narration, save/restore. |
| `scripts/rnd_client.gd` | One seat: latest view, sends actions with ids, resends after a drop. |
| `scripts/rnd_host.gd` | Host phone's doors: WebSocket for seats, HTTP for the browser client, UDP "table here" card. |
| `scripts/rnd_guest.gd` | A seat's connection to someone else's table; redials by itself. |
| `scripts/rnd_net.gd` | Autoload `Net`: solo / host / guest, find-a-table, host election, Wi-Fi card, TUNE numbers. |
| `scripts/rnd_http.gd` | Tiny read-only web server for `res://webclient/`. |
| `scripts/rnd_narrator.gd` | Robot DM voice: `Stub` (built-in lines, 3 personalities) and `Remote` (asks the server, falls back to the Stub). |
| `server/` | The robot-DM server: holds the AI key, hard $5/month cap, mock providers only. Its own README. |
| `scripts/rnd_room_view.gd` | 3D room from KayKit pieces; first-person (hands, swings, hits, off-axis view above the deck), overhead map, title backdrop; tap -> tile. |
| `scripts/ui.gd`, `ui_piece.gd` | The look: stitched cloth, paper, lit wax; Alegreya Sans + Grenze Gotisch. |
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
