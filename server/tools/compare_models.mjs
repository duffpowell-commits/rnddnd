// Same rnddnd scene, same prompt, same settings, through Claude Haiku 5.5, Sonnet 5.5 and Opus 5.5
// (and GPT if an OpenAI key and model name are given), so Duff can pick the robot DM by ear.
// Uses the server's own prompt (lib/prompt.mjs) and the server's own Claude settings
// (lib/providers.mjs CLAUDE_MODELS), so what you read is what the game would get.
//
// Spends real money on Duff's accounts, so it only runs from .github/workflows/dm_compare.yml, whose
// paid job waits for Duff's Approve on the dm-paid environment. Refuses to start if the worst case
// could pass MAX_RUN_USD.
//   node tools/compare_models.mjs [--persona torch|enabler|host|all] [--dry-run]
// Env: ANTHROPIC_API_KEY (needed unless --dry-run), OPENAI_API_KEY + OPENAI_MODEL (both optional).
// Output: markdown on stdout (the workflow puts it on the run's summary page).
import { pathToFileURL } from "node:url";
import { readRequest, buildPrompt, cleanLines, PERSONAS } from "../lib/prompt.mjs";
import { CLAUDE_MODELS, claudeProvider, worstCaseMicro, actualMicro } from "../lib/providers.mjs";

export const MAX_RUN_USD = 0.75;
export const MODELS = ["claude-haiku-5-5", "claude-sonnet-5-5", "claude-opus-5-5"];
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

/** The most the whole Claude run can cost, in dollars (every call at its model's full max_tokens). */
export function worstCaseUsd(personas) {
  let micro = 0;
  for (const persona of personas) {
    for (const p of prompts(persona)) {
      for (const model of MODELS) {
        const m = CLAUDE_MODELS[model];
        micro += worstCaseMicro({ price: m.price }, p.system, p.user, m.max_tokens);
      }
    }
  }
  return micro / 1e6;
}

async function openai(key, model, system, user) {
  const r = await fetch("https://api.openai.com/v1/chat/completions", {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${key}` },
    body: JSON.stringify({ model, messages: [{ role: "system", content: system }, { role: "user", content: user }], max_completion_tokens: 600 }),
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`OpenAI ${r.status}: ${String(j?.error?.message ?? "").slice(0, 120)}`);
  return { text: j?.choices?.[0]?.message?.content ?? "", input_tokens: j?.usage?.prompt_tokens, output_tokens: j?.usage?.completion_tokens };
}

export async function run({ personas, anthropicKey, openaiKey = "", openaiModel = "", makeClient = null, callOpenai = openai, out = (s) => process.stdout.write(s + "\n") }) {
  const providers = MODELS.map((model) => claudeProvider({ DM_API_KEY: anthropicKey, DM_MODEL: model }, makeClient));
  const gpt = openaiKey && openaiModel ? openaiModel : "";
  const spent = Object.fromEntries(MODELS.map((m) => [m, 0]));
  const tokens = {};
  out(`## rnddnd robot DM: one scene, ${MODELS.length + (gpt ? 1 : 0)} models`);
  out("");
  out("Same prompt and settings the game's server uses (server/lib/prompt.mjs, CLAUDE_MODELS). Lines are shown after the game's own cleanup: 2 lines a beat (3 for the opening), and a line with a number the dice didn't give is cut.");
  for (const persona of personas) {
    out("");
    out(`### Voice: ${persona}`);
    for (const p of prompts(persona)) {
      out("");
      out(`**${p.beat}**: _${p.user}_`);
      const who = [...providers.map((pr) => [pr.model, pr]), ...(gpt ? [[gpt, null]] : [])];
      for (const [name, pr] of who) {
        let r;
        const t0 = Date.now();
        try {
          r = pr ? await pr.complete({ system: p.system, user: p.user, max_tokens: pr.max_tokens, timeout_ms: 30000 }) : await callOpenai(openaiKey, gpt, p.system, p.user);
        } catch (e) {
          out(`- ${name}: (error: ${String(e?.message ?? e).slice(0, 140)})`);
          continue;
        }
        const ms = Date.now() - t0;
        if (pr) spent[name] += actualMicro(pr, r) / 1e6;
        tokens[name] = tokens[name] ?? { in: 0, out: 0 };
        tokens[name].in += Number(r.input_tokens) || 0;
        tokens[name].out += Number(r.output_tokens) || 0;
        const lines = cleanLines(r.text, p.req.facts, p.max_lines);
        const raw = String(r.text ?? "").split(/\r?\n/).filter((l) => l.trim() !== "").length;
        const cut = raw > lines.length ? ` _(${raw - lines.length} line(s) cut)_` : "";
        out(`- ${name} (${ms} ms): ${lines.length ? lines.join(" / ") : "(nothing usable: the game would use its built-in line)"}${cut}`);
      }
    }
  }
  out("");
  out("### What it cost");
  out("");
  out("| Model | Tokens in / out | Cost |");
  out("|---|---|---|");
  for (const m of MODELS) out(`| ${m} | ${tokens[m]?.in ?? 0} / ${tokens[m]?.out ?? 0} | $${spent[m].toFixed(5)} |`);
  if (gpt) out(`| ${gpt} | ${tokens[gpt]?.in ?? 0} / ${tokens[gpt]?.out ?? 0} | see OpenAI's usage page |`);
  const total = Object.values(spent).reduce((a, b) => a + b, 0);
  const beats = SCENE.length * personas.length;
  out("");
  out(`Claude total for this run: $${total.toFixed(5)}. Per beat: ${MODELS.map((m) => `${m} $${(spent[m] / beats).toFixed(5)}`).join(", ")}.`);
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
  const worst = worstCaseUsd(personas);
  console.error(`Worst case for the Claude calls: $${worst.toFixed(4)} (cap for one run: $${MAX_RUN_USD}).`);
  if (worst > MAX_RUN_USD) {
    console.error("Refusing: the worst case passes the run cap.");
    process.exit(3);
  }
  if (process.argv.includes("--dry-run")) {
    for (const p of prompts(personas[0])) console.log(`${p.beat}: ${p.user}`);
    console.log(`DRY RUN: ${SCENE.length * personas.length * MODELS.length} Claude calls planned, worst case $${worst.toFixed(4)}; nothing was sent.`);
    return;
  }
  const anthropicKey = process.env.ANTHROPIC_API_KEY ?? "";
  if (!anthropicKey) {
    console.error("ANTHROPIC_API_KEY is not set: add it as a GitHub secret first (server/README.md).");
    process.exit(4);
  }
  await run({ personas, anthropicKey, openaiKey: process.env.OPENAI_API_KEY ?? "", openaiModel: process.env.OPENAI_MODEL ?? "" });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
