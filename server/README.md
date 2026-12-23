# rnddnd robot-DM server

The small server from the slice-1 scope lock (Duff, Dec 20 2026): **the AI key never sits on a
phone, so a server holds it and enforces a hard $5-a-month cap.** AI only narrates. Rules and dice
stay in the game (`scripts/rnd_rules.gd`).

**Today it spends nothing.** No live provider is picked and no paid account exists, so the only
providers are mocks. It is not deployed anywhere. The game ships with no server address set
(`rnddnd/dm_server_url` is empty), so a phone never calls out and the robot DM uses its built-in
lines. Nothing here needs Duff's OK until a real provider goes in.

## Run it

```sh
DM_LEDGER_NEW=yes node server/dm_server.mjs   # first start; leave the setting off after that. mock provider, port 8787, ledger in ./dm_ledger.json
node --test --test-reporter=tap server/dm_server.test.mjs server/ledger_restart.test.mjs   # no network, no money
python3 server/mutation_check.py     # breaks each guard on purpose; every one must go red
```

No dependencies. Node 20 or newer.

| Setting | Default | What it does |
|---|---|---|
| `PORT`, `HOST` | `8787`, `0.0.0.0` | where it listens |
| `DM_PROVIDER` | `mock` | `mock` (free), or `mock-metered` (a PRETEND price, to watch the cap trip). Anything else refuses to start |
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

`GET /v1/health` reports provider, month, cap, spent, remaining, calls answered and refused.

## How the cap holds (`lib/ledger.mjs`)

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

## Adding the real provider (later, on Duff's OK)

1. Duff picks the provider and who holds the paid account, and says spending may start.
2. Add one entry to `REGISTRY` in `lib/providers.mjs` with `paid: true`, the real `price` per
   million tokens, and `complete()` that calls the API with `DM_API_KEY` and returns
   `{text, input_tokens, output_tokens}` from the provider's own usage numbers.
3. Tests for it run against a recorded answer, never the live API.
4. Deploy one copy, with `DM_SPEND_OK=duff-approved-spend` and the key set as a secret by Duff.
   Then set `rnddnd/dm_server_url` in the game to its https address.

Slice 2 (remote play) needs a server too. This one is shaped for that (one small HTTP service,
table ids, per-table limits) but does nothing for remote play yet.
