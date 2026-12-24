// One encounter against the LIVE robot-DM server: the beats a solo run of the Cellar Door sends,
// in order, in one voice. Prints each line, the server's spend before and after, and what this
// encounter cost. It spends real money (a few cents at most), so it only runs from the dm-server
// workflow's "encounter" box, after Duff's key is in.
// Usage: node tools/encounter.mjs https://rnddnd-dm.<sub>.workers.dev [persona]
const url = (process.argv[2] ?? "").replace(/\/$/, "");
const persona = process.argv[3] ?? "torch";
if (!url.startsWith("https://")) { console.error("give the server's https address"); process.exit(2); }
const pass = process.env.DM_TABLE_PASS ?? "";
const table = "enc" + Math.floor(Date.now() / 1000).toString(36).slice(-6);

const H = "Mara", S = "Skeleton", W = "Skeleton Warrior";
const beats = [
  ["opening", { hands: ["torch"] }], ["side_note", {}], ["listen_ok", { who: H }], ["fight_start", {}],
  ["pc_hit", { who: H, target: S, dmg: 4 }], ["mob_miss", { who: S, target: H }], ["pc_kill", { who: H, target: S }],
  ["mob_hit", { who: W, target: H, dmg: 5 }], ["pc_crit", { who: H, target: W, dmg: 11 }], ["mob_miss", { who: W, target: H }],
  ["pc_kill", { who: H, target: W }], ["fight_won", {}], ["door", {}], ["chest_open", { who: H }], ["exit", {}], ["ending_cleared", {}],
];

const health = async () => (await fetch(`${url}/v1/health`)).json();
const before = await health();
console.log(`BEFORE: ${JSON.stringify(before)}`);
let live = 0;
for (const [beat, ctx] of beats) {
  const t0 = Date.now();
  const res = await fetch(`${url}/v1/narrate`, {
    method: "POST", headers: { "content-type": "application/json", ...(pass ? { "x-table-pass": pass } : {}) },
    body: JSON.stringify({ table, beat, persona, ctx }),
  });
  const j = await res.json().catch(() => ({}));
  if (res.status === 200) live += 1;
  console.log(`${beat.padEnd(15)} ${res.status} ${String(Date.now() - t0).padStart(5)}ms  ${(j.lines ?? [j.error ?? ""]).join(" / ")}`);
  if (res.status === 402) break;
}
const after = await health();
const cost = after.spent_usd - before.spent_usd;
console.log(`AFTER: ${JSON.stringify(after)}`);
console.log(`ENCOUNTER: ${live}/${beats.length} beats narrated by ${after.model}, measured cost $${cost.toFixed(6)} (the server's own count from Claude's reported tokens)`);
if (cost > 0) console.log(`At that rate the $${after.cap_usd} month covers about ${Math.floor(after.cap_usd / cost)} encounters like this one.`);
