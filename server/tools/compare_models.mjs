// Same rnddnd scene, same prompt, same settings, through every robot-DM model whose key is in:
// ChatGPT (GPT-6 Luna, GPT-6.1 Terra, GPT-6.2 Sol, GPT-6.3 Astra) with OPENAI_API_KEY, and Claude
// (Haiku 5.5, Sonnet 5.5, Opus 5.5) with ANTHROPIC_API_KEY, so Duff can pick the DM by ear.
// Uses the server's own prompt (lib/prompt.mjs) and the server's own per-model settings and prices
// (lib/providers.mjs), so what you read is what the game would get, and what it cost.
//
// Spends real money on Duff's accounts, so it only runs from .github/workflows/dm_compare.yml, whose
// paid job waits for Duff's Approve on the dm-paid environment. Refuses to start if the worst case
// could pass MAX_RUN_USD.
//   node tools/compare_models.mjs [--persona torch|enabler|host|all] [--dry-run]
// Output: markdown on stdout (the workflow puts it on the run's summary page).
import { pathToFileURL } from "node:url";
import { readRequest, buildPrompt, cleanLines, PERSONAS } from "../lib/prompt.mjs";
import { claudeProvider, openaiProvider, worstCaseMicro, actualMicro } from "../lib/providers.mjs";

export const MAX_RUN_USD = 1.0;
export const GPT = ["gpt-6-luna", "gpt-6.1-terra", "gpt-6.2-sol", "gpt-6.3-astra"];
export const CLAUDE = ["claude-haiku-5-5", "claude-sonnet-5-5", "claude-opus-5-5"];
const H = "Mara", S = "Skeleton", W = "Skeleton Warrior";
// One short scene of the Cellar Door: the beats a solo run sends, in order.
export const SCENE = [
  ["opening", { hands: ["torch"] }],
  ["listen_ok", { who: H }],
  ["fight_start", {}],
  ["pc_hit", { who: H, target: S, dmg: 4 }],
  ["mob_hit", { who: W, target: H, dmg: 5 }],
  ["pc_crit", { who: H, target: W, dmg: 11 }],
  ["pc_kill", { who: H, target: W }],
  ["ending_cleared", {}],
];

export function prompts(persona) {
  return SCENE.map(([beat, ctx]) => {
    const req = readRequest({ table: "compare1", beat, persona, ctx });
    return { beat, req, ...buildPrompt(req) };
  });
}

/** The providers this run would use: one per model whose key is set. */
export function providersFor({ anthropicKey = "", openaiKey = "", makeClient = null, doFetch = null }) {
  const out = [];
  if (openaiKey) for (const model of GPT) out.push(openaiProvider({ DM_API_KEY: openaiKey, DM_MODEL: model }, doFetch));
  if (anthropicKey) for (const model of CLAUDE) out.push(claudeProvider({ DM_API_KEY: anthropicKey, DM_MODEL: model }, makeClient));
  return out;
}

/** The most the whole run can cost, in dollars (every call at its model's full max_tokens). */
export function worstCaseUsd(personas, providers) {
  let micro = 0;
  for (const persona of personas) {
    for (const p of prompts(persona)) {
      for (const pr of providers) micro += worstCaseMicro(pr, p.system, p.user, pr.max_tokens);
    }
  }
  return micro / 1e6;
}

export async function run({ personas, providers, out = (s) => process.stdout.write(s + "\n") }) {
  const spent = Object.fromEntries(providers.map((p) => [p.model, 0]));
  const tokens = Object.fromEntries(providers.map((p) => [p.model, { in: 0, out: 0 }]));
  out(`## rnddnd robot DM: one scene, ${providers.length} models`);
  out("");
  out("Same prompt and settings the game's server uses (server/lib/prompt.mjs, server/lib/providers.mjs). Lines are shown after the game's own cleanup: 2 lines a beat (3 for the opening), and a line with a number the dice didn't give is cut.");
  for (const persona of personas) {
    out("");
    out(`### Voice: ${persona}`);
    for (const p of prompts(persona)) {
      out("");
      out(`**${p.beat}**: _${p.user}_`);
      for (const pr of providers) {
        let r;
        const t0 = Date.now();
        try {
          r = await pr.complete({ system: p.system, user: p.user, max_tokens: pr.max_tokens, timeout_ms: 30000 });
        } catch (e) {
          out(`- ${pr.model}: (error: ${String(e?.message ?? e).slice(0, 140)})`);
          continue;
        }
        const ms = Date.now() - t0;
        spent[pr.model] += actualMicro(pr, r) / 1e6;
        tokens[pr.model].in += Number(r.input_tokens) || 0;
        tokens[pr.model].out += Number(r.output_tokens) || 0;
        const lines = cleanLines(r.text, p.req.facts, p.max_lines, p.req.tone, p.req.beat);
        const raw = String(r.text ?? "").split(/\r?\n/).filter((l) => l.trim() !== "").length;
        const cut = raw > lines.length ? ` _(${raw - lines.length} line(s) cut)_` : "";
        out(`- ${pr.model} (${ms} ms): ${lines.length ? lines.join(" / ") : "(nothing usable: the game would use its built-in line)"}${cut}`);
      }
    }
  }
  const beats = SCENE.length * personas.length;
  out("");
  out("### What it cost");
  out("");
  out("| Model | Tokens in / out | This run | Per beat | Game nights per $5 (30 beats a night) |");
  out("|---|---|---|---|---|");
  for (const pr of providers) {
    const perBeat = spent[pr.model] / beats;
    const nights = perBeat > 0 ? Math.floor(5 / (perBeat * 30)) : "?";
    out(`| ${pr.model} | ${tokens[pr.model].in} / ${tokens[pr.model].out} | $${spent[pr.model].toFixed(5)} | $${perBeat.toFixed(5)} | ${nights} |`);
  }
  const total = Object.values(spent).reduce((a, b) => a + b, 0);
  out("");
  out(`Total for this run: $${total.toFixed(5)}, by the server's own price list (input charged at the cache-write price for ChatGPT, so it can read a little high). The provider's own usage page is the bill.`);
  return { spent, tokens, total };
}

async function main() {
  const arg = (k, d) => { const i = process.argv.indexOf(k); return i > 0 ? process.argv[i + 1] : d; };
  const which = arg("--persona", "torch");
  const personas = which === "all" ? Object.keys(PERSONAS) : [which];
  if (!personas.every((p) => Object.hasOwn(PERSONAS, p))) {
    console.error(`--persona must be one of ${Object.keys(PERSONAS).join(", ")} or all`);
    process.exit(2);
  }
  const dry = process.argv.includes("--dry-run");
  const keys = dry
    ? { anthropicKey: "dry", openaiKey: "dry" }
    : { anthropicKey: process.env.ANTHROPIC_API_KEY ?? "", openaiKey: process.env.OPENAI_API_KEY ?? "" };
  const providers = providersFor(keys);
  if (providers.length === 0) {
    console.error("Neither OPENAI_API_KEY nor ANTHROPIC_API_KEY is set: add one as a GitHub secret first (server/README.md).");
    process.exit(4);
  }
  const worst = worstCaseUsd(personas, providers);
  console.error(`${providers.length} models, worst case $${worst.toFixed(4)} (cap for one run: $${MAX_RUN_USD}).`);
  if (worst > MAX_RUN_USD) {
    console.error("Refusing: the worst case passes the run cap. Pick one voice instead of all.");
    process.exit(3);
  }
  if (dry) {
    for (const p of prompts(personas[0])) console.log(`${p.beat}: ${p.user}`);
    console.log(`DRY RUN: ${SCENE.length * personas.length * providers.length} calls planned across ${providers.map((p) => p.model).join(", ")}, worst case $${worst.toFixed(4)}; nothing was sent.`);
    return;
  }
  await run({ personas, providers });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
