# rnddnd robot-DM server

The small server from the slice-1 scope lock (Duff, Dec 20 2026): **the AI key never sits on a
phone, so a server holds it and enforces a hard $5-a-month cap.** AI only narrates. Rules and dice
stay in the game (`scripts/rnd_rules.gd`).

**Provider: Claude** (Duff, Dec 21 2026: "plug the dnd game into your api for the 5 dollars a
month budget"). `DM_PROVIDER=claude` narrates through the official Anthropic SDK; the mocks stay for
tests and local runs. It runs on Cloudflare Workers (free plan) as `worker.mjs`, deployed by
`.github/workflows/dm_server.yml` once Duff's key is in (steps below).

**Today it spends nothing.** Nothing is deployed, no key exists yet, and the game ships with no
server address (`rnddnd/dm_server_url` is empty). Even with an address set, only an exported build
(the APK, the web build) calls the server: the editor, the rule tests and the CI autoplay bot run
from source and never do (`Net.url_for_build`).

## Run it

```sh
DM_LEDGER_NEW=yes node server/dm_server.mjs   # first start; leave the setting off after that. mock provider, port 8787, ledger in ./dm_ledger.json
node --test --test-reporter=tap server/dm_server.test.mjs server/claude.test.mjs server/ledger_restart.test.mjs   # no network, no money
python3 server/mutation_check.py     # breaks each guard on purpose; every one must go red
(cd server && npm ci && npx wrangler deploy --dry-run --outdir dist)   # Cloudflare bundle check
```

The mocks and the tests need no install (Node 20 or newer). The Claude provider and the Cloudflare
copy use `server/package.json` (the official Anthropic SDK and wrangler, versions pinned).

| Setting | Default | What it does |
|---|---|---|
| `PORT`, `HOST` | `8787`, `0.0.0.0` | where it listens |
| `DM_PROVIDER` | `mock` | `mock` (free), `mock-metered` (a PRETEND price, to watch the cap trip), or `claude` (paid). Anything else refuses to start |
| `DM_MODEL` | `claude-opus-5-5` | for `claude`: `claude-opus-5-5`, `claude-sonnet-5-5` or `claude-haiku-5-5` (prices in `lib/providers.mjs`) |
| `DM_CAP_USD` | `5` | monthly cap. Can only LOWER the cap; `50` still means `5` |
| `DM_LEDGER` | `dm_ledger.json` | the file that keeps the month's count. Blank is refused, and a missing one stops the server, the free mock's too. Free, pretend and paid money never share a file |
| `DM_LEDGER_NEW` | none | `yes` on the very first start only: makes the ledger. Refused when one is already there, or when its `.mark` says one was, so it can't hide a lost file later |
| `DM_TABLE_PASS` | none | optional shared word the host phone must send |
| `DM_MOCK_PRICE_USD` | `0.25` | pretend price per call for `mock-metered` only |
| `DM_API_KEY` | none | a live provider's key, when one exists. Never logged, never sent back |
| `DM_SPEND_OK` | none | must be `duff-approved-spend` before any paid provider will start |

## What a phone can ask

`POST /v1/narrate` with `{"table","beat","persona","ctx":{"who","target","dmg","hands"}}`.

- `beat` must be one of the 21 beats the rules engine emits (`lib/prompt.mjs`). The phone cannot
  send a prompt. The prompt is built here, so this is not a free chat endpoint.
- Names are cut to 20 plain letters on one line, without their digits ("Bo2" is "Bo" to the AI). Damage is a whole number.
- The answer is at most 2 short lines (3 for the opening). A line may state one number, once:
  the damage the dice gave, whole, in plain digits. `4.4`, `-4`, `4%`, `９`, "twelve" or "Damage: two" drops the
  line, and a hero's name excuses nothing. Server and phone run the same cases (`line_cases.json`).
- `200 {lines}` or an error: `400` bad request, `401` wrong pass, `402` cap reached, `413` too big,
  `429` slow down, `502` provider failed. On anything but 200 the phone uses its built-in line and
  stops asking for a while (30 s after a failure, 10 min after `402`).

`GET /v1/health` is the read-only spend report (no key, no Claude call, safe to check daily):

```json
{"ok": true, "provider": "claude", "model": "claude-opus-5-5", "paid": true, "month": "2026-12",
 "cap_usd": 5, "spent_usd": 0.0123, "remaining_usd": 4.9877, "percent": 0.2, "warn": false,
 "capped": false, "resets_at": "2027-01-01T00:00:00.000Z", "calls": 14, "refused": 0, "locked": false}
```

`warn` turns true at 80% of the cap. `capped` is true when one more typical call can't fit (or the
ledger is locked). `200` and `402` answers to `/v1/narrate` carry the same four facts as `budget`
(`percent`, `warn`, `capped`, `resets_at`), so the host phone can tell the table: a line in the
lobby under the robot DM's name, and one line to everyone the first time the month passes 80% and
the first time it is capped (`scripts/rnd_table.gd` `on_ai_budget`). Without a key the Cloudflare
copy answers health with `ok: false` and the reason, and every narrate with `503`.

## Table safety (Duff, Dec 21 2026: "Add all three")

- **Tone pick** in the lobby, under the robot DM's name: Family, Spooky (default) or Grim. It is a
  table setting every screen sees (`state.tone`, Rules action `tone`); every narrate request carries
  it (`tone`), the prompt gets that tone's rule (`TONES` in `lib/prompt.mjs`), and a line using a word
  the tone rules out is dropped (`TONE_BANS`), on the server and again on the phone
  (`scripts/rnd_narrator.gd` `Remote.clean`).
- **Made-up things are cut**: a line that names a creature or loot the Cellar Door doesn't hold
  (goblins, rats, gold, keys, treasure...) is dropped (`NOT_IN_ROOM`, same list on both sides). A
  hero's own gear and plain scenery pass. The prompt also tells the model what the room holds.
- **A name never hides a word.** Both word checks read the whole line. A name only excuses its own
  digits ("Bo2"), and only as a whole name. So a hero called Wolf or Gold gets the
  built-in line whenever the AI says that name. The server and the phone run the same cases
  (`line_cases.json`).
- **Skip button**: any player (their SHEET) or the DM (TOOLS) can pull the robot DM's last line.
  It leaves every screen, the table hears "A line was skipped." (not why), and the next 3 beats
  come from the built-in lines (Rules action `pull_line`, `AI_REST`). The TV can't pull.
- Every dropped line falls back to the built-in line for that beat, so the table never waits.

## How the cap holds (`lib/ledger.mjs`)

**Until the end of Dec 26, 2026 (Central): up to $70** (Duff, Dec 21: "Raise it until Dec 26", to use
OpenAI promo credits that end then). **OpenAI only**: with `DM_PROVIDER = "claude"` (or anything
else) the ceiling is $5 today too, whatever `DM_CAP_USD` says, and money already spent on OpenAI this
month counts against it. `PROMO_CAP_MICRO` / `PROMO_UNTIL` / `PROMO_PROVIDER` in `lib/ledger.mjs`; at
12:00 AM Dec 27 Central the ceiling drops back to $5 on its own. December's spend still counts, so
after Dec 26 the AI rests until Jan 1 if more than $5 was spent; January is a normal $5 month.
For this to reach $70, the OpenAI-side monthly budget has to allow it too.

1. Before a call, the server **holds the most that call can cost** (prompt bytes are an upper bound
   on input tokens, plus every output token allowed). If spent + held + this call would pass the
   cap, it answers `402` and the provider is never called.
2. The hold is written to disk before the provider is called. If the server dies mid-call, the
   next start counts the hold as spent.
3. After the call, the real cost replaces the hold. A failed call, or a cost it cannot read, is
   charged the full hold.
4. A ledger file it cannot read, or with any field missing or odd, locks spending. A missing file
   stops the server from starting. `<ledger>.mark` holds a fingerprint and the
   sums of the last write, so an older copy, another ledger or an edited one locks too. After a crash
   the ledger may be one write ahead of its mark, and only if its sums are one real step on. Making a
   ledger never writes over a file, even one that appears at that very moment, and never deletes one: if the
   making fails halfway, what is there stays and locks until a person looks. A locked ledger is never
   written to. It never restarts from zero by itself.
5. The cap is `HARD_CAP_MICRO = 5_000_000` (micro-dollars) in code. Settings can lower it only.
6. A new month (UTC) starts at zero. A clock set backwards does not reopen the old month.

Limits a reviewer should know:

- **One server per ledger file, enforced.** `<ledger>.lock` is taken before the file is read and checked
  before every write. A second server refuses to start; a lock left by a server that died on this
  machine is taken over. Anything unclear (another machine, an unreadable lock) is refused, with the
  file to delete in the message. A ledger with a second name (a hard link) is refused. Two servers on two *different* files would still each allow the full cap.
- Putting an older ledger AND its older mark back together can't be told from the truth.
- Every count is flushed to the disk before the call it pays for. That order is by design; a real power
  cut has not been tested.
- The count is this server's own arithmetic from the provider's reported token use and the price
  table in the provider. It is not the provider's invoice. When a real provider goes in, set a
  matching spend limit in that provider's own dashboard as well (Duff, on his account).
- The cap bounds what the server spends. It does not stop a stranger using up the month's budget
  if they find the address. `DM_TABLE_PASS` and the rate limits (40 calls a minute per table, 240
  overall) slow that down. Worst case is still $5.

## Which model

`DM_PROVIDER` and `DM_MODEL` in `wrangler.toml`: one model at a time. Now `openai` / `gpt-6.3-astra`
(Duff, Dec 21: "we're gonna plug ChatGPT into it", then "Let's go [Astra] 6.3 for right now, just to
burn through those credits"); `claude` still works. Prices from OpenAI's and Anthropic's own pages,
read Dec 21 (per million tokens; the ledger charges ChatGPT input at the cache-write price so it
never counts low). Per-night figures are estimates (30 beats, about 300 tokens in and 40 out a beat)
until the sample run measures them:

| Model | In / out per M | About per game night | Nights per $5 |
|---|---|---|---|
| `gpt-6-luna` | $0.10 / $0.50 | $0.002 | about 2,900 |
| `gpt-6.1-terra` | $1 / $5 | $0.02 | about 290 |
| `gpt-6.2-sol` | $2 / $10 | $0.035 | about 145 |
| `gpt-6.3-astra` | $8 / $40 | $0.30-0.50 (it must reason, and reasoning bills as output) | about 10-16 |
| `claude-haiku-5-5` | $0.10 / $0.50 | $0.002 | over 2,000 |
| `claude-sonnet-5-5` | $2 / $10 | $0.04 | about 125 |
| `claude-opus-5-5` | $4 / $20 | $0.10-0.20 | 25-50 |

Changing it is one line and a redeploy. Settings per model (reasoning, `max_tokens`) are in
`OPENAI_MODELS` and `CLAUDE_MODELS` in `lib/providers.mjs`.

**Hear them first** (Duff, Dec 21): `tools/compare_models.mjs` plays one short scene (8 beats of the
Cellar Door) with this server's own prompt and settings through GPT-6 Luna, 6.1 Terra, 6.2 Sol and
6.3 Astra when `OPENAI_API_KEY` is set, and Claude Haiku, Sonnet and Opus 5.5 when
`ANTHROPIC_API_KEY` is set. Every line shows side by side after the game's own cleanup, with each
model's measured cost and game nights per $5. Worst case for one voice through all seven models is
about $0.60; it refuses anything over $1.00. These calls go straight to the providers, not through
this server's ledger. `node tools/compare_models.mjs --dry-run` shows the plan and sends nothing.

Only Duff can make it spend (`.github/workflows/dm_compare.yml`, checked by
`tools/test_dm_compare_gate.py`). Asking for a run (the label `run-dm-compare` on a PR, or Actions ->
dm-compare -> Run workflow once on main) only starts a `gate` job with no keys. The paid job runs in
the `dm-paid` environment, which GitHub holds until its required reviewer presses Approve; the gate
stops the run unless `dm-paid` exists and Duff (`duffpowell-commits`) is its one and only required
reviewer: no second person, no team. One-time setup, phone browser: Settings -> Environments -> New
environment `dm-paid` -> tick Required reviewers -> add yourself and nobody else ->
Save protection rules. Then each run waits for your Approve (Actions -> the run -> Review
deployments). The lines land on the run's summary page.

## On Cloudflare

`worker.mjs` wraps the same `createCore` as `dm_server.mjs`. The ledger lives in ONE Durable Object
(SQLite-backed, its synchronous storage), so every call in the world goes through one count, one
at a time. Checked on Cloudflare's own engine locally (`npx wrangler dev`): mock answers, the cap
tripping at $5 with pretend prices, and the no-key answer
(`docs/proof/dm_worker_local_2026-12-21.txt`).

## Duff's phone steps (one time)

Nothing here goes in a chat. The key goes from the Claude Console straight into a GitHub secret.

1. **Claude Console account** (separate from claude.ai): open platform.claude.com in your phone
   browser and sign up. If your Claude plan includes monthly API credits, claim those; otherwise
   Billing (platform.claude.com/spending/billing) takes a $5 minimum credit purchase. That spend is
   yours to make.
2. **Spend limit, the second guard**: Spend limits (platform.claude.com/spending/spend-limits) ->
   Set limit -> $5. If this server's count were ever wrong, Claude stops the spending anyway.
3. **API key**: API keys -> Create key, name it `rnddnd-dm`, copy it. It's shown once.
4. **Cloudflare token**: dash.cloudflare.com -> My Profile -> API Tokens -> Create Token ->
   "Edit Cloudflare Workers" template -> your account -> Create. Copy it. Your Account ID is on
   the Workers & Pages overview page.
5. **GitHub secrets**: github.com/duffpowell-commits/rnddnd -> Settings -> Secrets and variables
   -> Actions -> New repository secret, three times: `OPENAI_API_KEY` (ChatGPT; or
   `ANTHROPIC_API_KEY` for Claude), `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`. Paste each
   straight from where you copied it.

For ChatGPT, steps 1-3 happen on platform.openai.com instead: set a $5 monthly budget on your
organization's limits page (the second guard), then API keys -> Create new secret key, name it
`rnddnd-dm`, and copy it once.
6. Say "keys are in". Once this is on main, Actions -> dm-server -> Run workflow (tick deploy,
   then encounter) puts the server up, plays one encounter and reports the measured cost. Then
   `rnddnd/dm_server_url` in `project.godot` gets the server's https address and the next APK
   narrates live.

Slice 2 (remote play) needs a server too. This one is shaped for that (one small HTTP service,
table ids, per-table limits) but does nothing for remote play yet.


## Remote play and host handoff (slice 2, Duff's lock Dec 21 2026)

Scope contract: Google Doc "rnddnd — Slice 2 Scope Contract", locked Dec 21 10:36 AM CT ("Lock it").
The same Worker now also holds one **table room** per open table (`lib/relay.mjs`, Durable Object
`TableRoom`). The host phone stays the one referee; the room only passes messages.

| Call | What it does |
|---|---|
| `POST /v1/table` | opens a room: `{code, host_key}` (6-letter code). Capped at 50 tables a day (`TableCount`), table pass checked like `/v1/narrate`. |
| `GET /v1/table/<code>?as=host` | the host's line (WebSocket). First message `{"t":"who","key":K}`: keys never go in the URL, because URLs end up in logs. Wrong key: closed 4003. `"wake":"1"` wakes a sleeping table. |
| `GET /v1/table/<code>?as=seat` | a remote seat (WebSocket). Plain table messages both ways, as on Wi-Fi. At most 6 per table. |
| `GET /v1/table/<code>?as=claim` | an app phone asking to take the table over. First message `{"t":"who","heir":H,"seat":proof,"id":..,"score":..,"name":..}`. A line that has not said who it is after 10 s is closed. |
| `GET /play/?t=<code>` | the browser build for friends far away (copied in by the deploy). |

- **Join rule** (enforced on the host phone, `scripts/rnd_relay.gd` `admits`): a new seat from
  outside the room sits down only in the lobby with invites on; after START only a seat with its own
  key in its own role (`rnd_table.gd` `seat_by_key`, the table's own test). The invite switch is part
  of the checkpoint, so a table closed by its host stays closed after a handoff.
- **Checkpoint**: the host sends the table's save (the same one it keeps for a restart) whenever the
  table moves, at most twice a second. Deleted when the session ends, or 24 h after the last one.
- **Host silence**: the host says `{"t":"beat"}` every 3 s. A host whose line closed, or whose line is
  open but has said nothing for 8 s (a frozen phone), counts as away: the seats are told, and app
  phones may ask to take over. If it speaks again before 20 s it keeps the table. A beat is not
  play: idle rooms still fall asleep after 30 min.
- **Asleep**: after 30 min with no play everyone is hung up with 4002. If the host's line was open, only
  that host opens the room again, with its key and `wake=1`, which its phone sends after WAKE THE
  TABLE or a move at its table (`rnd_relay.gd` `play_on`). A redial or a reopened app doesn't. The
  host has to be heard from after the 30 min for this; one that froze or left just before is replaced
  as usual, and gets 2 x the takeover wait for it before anyone is hung up. Until then seats and takeovers are refused with 4002, and seats stop
  knocking (`rnd_guest.gd` `hung_up`). If the host's line was already gone, a phone that joins again
  may still take the table over.
- **Handoff**: when the host has been silent for 20 s, the room picks the strongest phone that
  asked (same rule as `scripts/rnd_election.gd`) and asks if it is still there. On `take` within 5 s
  it gets the checkpoint and a new host key, and the old key stops working; else the next phone is
  asked. Until a `take` nothing changes hands. A phone may only ask if its seat is in the checkpoint:
  the host sends a proof per seat with each save (sha256 of role and seat key, `rnd_table.gd`
  `host_proofs`), the phone sends its own, and a phone without one is shown nothing. The other seats are asked to say hello again to the new host.
- **Limits**: 8 KB per seat message, 40-message burst then 4 a second per seat, 512 KB per host
  message, rooms fall asleep after 30 min with no play. Node copy: `RELAY_HANDOFF_S` (the bot uses 3 s),
  `RELAY_IDLE_S`,
  `RELAY_TABLES_PER_DAY`.
- **Cost**: no AI call of its own; the cap is untouched. Cloudflare free plan (100,000 Durable Object
  requests and 13,000 GB-s a day; incoming WebSocket messages bill 20:1). Rooms do not use
  WebSocket hibernation yet: a room is billed for duration while phones are connected, which the
  free daily allowance covers at this game's size (estimate, not measured).
- Tests: `node --test --test-reporter=tap server/relay.test.mjs` (31, two table runs through real sockets);
  `python3 server/mutation_check.py` now breaks the relay's guards too.
