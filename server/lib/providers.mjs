// Narration providers. A provider is anything with:
//   name            what /v1/health reports
//   paid            true when a call costs real money
//   price           {in, out} micro-dollars per million tokens (0 for the mock)
//   async complete({system, user, max_tokens, timeout_ms}) -> {text, input_tokens, output_tokens}
//
// Providers: two free mocks, "claude" (Duff, Dec 21 2026: "plug the dnd game into your api for the
// 5 dollars a month budget") and "openai" (Duff, later Dec 21: "we're gonna plug ChatGPT into it for
// the AI"). Both are paid: load() refuses to start one unless DM_SPEND_OK says spending is approved
// and DM_API_KEY holds that provider's key (a secret Duff sets; never in the repo, never logged,
// never sent back).

const MOCK_LINES = {
  enabler: "The cellar grins back at you. Go on, then.",
  torch: "The dark shifts. It has noticed.",
  host: "Nice. Take a breath, then keep going.",
};

/** Answers at once, offline, for free. Lines start with "(mock)" so nobody mistakes them for a live model. */
export function mockProvider() {
  return {
    name: "mock",
    paid: false,
    price: { in: 0, out: 0 },
    calls: 0,
    async complete({ system, user }) {
      this.calls += 1;
      const persona = system.includes("Chaotic Enabler") ? "enabler" : system.includes("Table Host") ? "host" : "torch";
      const text = `(mock) ${user.split(".")[0].slice(0, 70)}.\n${MOCK_LINES[persona]}`;
      return { text, input_tokens: Math.ceil((system.length + user.length) / 4), output_tokens: Math.ceil(text.length / 4) };
    },
  };
}

/**
 * The mock with a PRETEND price per call, so the cap can be watched tripping end to end (the bot
 * does this on every run). The ledger counts pretend dollars; no money exists anywhere near it.
 */
export function meteredMockProvider(env = {}) {
  const usd = Number(env.DM_MOCK_PRICE_USD ?? 0.25);
  const perCallMicro = Number.isFinite(usd) && usd >= 0 ? Math.floor(usd * 1_000_000) : 250_000;
  const p = mockProvider();
  p.name = "mock-metered";
  // Billed on output tokens only, and always `max_tokens` of them: one call costs exactly the pretend price.
  p.price = { in: 0, out: Math.floor((perCallMicro * 1_000_000) / 80) };
  const answer = p.complete;
  p.complete = async function (args) {
    const r = await answer.call(this, args);
    return { ...r, input_tokens: 0, output_tokens: args.max_tokens };
  };
  return p;
}

// Claude models the robot DM may use. Prices are micro-dollars per million tokens, from
// platform.claude.com/docs/en/about-claude/pricing (read Dec 21, 2026): they are what the ledger
// charges itself, so a wrong price here is a wrong cap. Haiku 5.5's prices hold for prompts up to
// 100,000 tokens; a narration prompt is a few hundred. `max_tokens` is per model because Opus 5.5
// always thinks and its thinking counts toward max_tokens.
export const CLAUDE_MODELS = {
  "claude-opus-5-5": {
    price: { in: 4_000_000, out: 20_000_000 }, cache: { write: 5_000_000, read: 200_000 },
    max_tokens: 1024,
    params: { output_config: { effort: "low" } },               // thinking can't be turned off on Opus 5.5
  },
  "claude-sonnet-5-5": {
    price: { in: 2_000_000, out: 10_000_000 }, cache: { write: 2_500_000, read: 100_000 },
    max_tokens: 120,
    params: { thinking: { type: "between_tools" }, output_config: { effort: "low" } },   // no tools = no thinking
  },
  "claude-haiku-5-5": {
    price: { in: 100_000, out: 500_000 }, cache: { write: 125_000, read: 10_000 },
    max_tokens: 120,
    params: { thinking: { type: "disabled" }, output_config: { effort: "low" } },
  },
};
export const DEFAULT_CLAUDE_MODEL = "claude-opus-5-5";

/**
 * Narration on Claude through the official SDK. `makeClient` is for tests (a fake with
 * messages.create); the real client is only built on the first call, so the mocks and the tests
 * need no npm install.
 */
export function claudeProvider(env = {}, makeClient = null) {
  const model = String(env.DM_MODEL || DEFAULT_CLAUDE_MODEL);
  if (!Object.hasOwn(CLAUDE_MODELS, model)) throw new Error(`DM_MODEL "${model}" is not one of: ${Object.keys(CLAUDE_MODELS).join(", ")}.`);
  const key = String(env.DM_API_KEY ?? "");
  if (key === "") throw new Error(`"claude" needs DM_API_KEY. Duff sets it as a secret (server/README.md).`);
  const m = CLAUDE_MODELS[model];
  let client = makeClient ? makeClient(key) : null;
  return {
    name: "claude",
    model,
    paid: true,
    price: m.price,
    max_tokens: m.max_tokens,
    calls: 0,
    async complete({ system, user, max_tokens, timeout_ms }) {
      if (client === null) {
        const { default: Anthropic } = await import("@anthropic-ai/sdk");
        client = new Anthropic({ apiKey: key, maxRetries: 0, timeout: timeout_ms ?? 6000 });
      }
      this.calls += 1;
      const r = await client.messages.create({
        model, max_tokens, system, messages: [{ role: "user", content: user }], ...m.params,
      });
      const u = r?.usage ?? {};
      // Cache tokens are not used (prompts are too small to cache); if any ever show up they are
      // charged at the higher of their rates, folded into input tokens at the input price.
      const n = (v) => (Number.isFinite(v) && v > 0 ? v : 0);
      const input_tokens = Number.isFinite(u.input_tokens)
        ? u.input_tokens + Math.ceil(n(u.cache_creation_input_tokens) * m.cache.write / m.price.in) + Math.ceil(n(u.cache_read_input_tokens) * m.cache.read / m.price.in)
        : NaN;
      const text = r?.stop_reason === "refusal" ? "" : (r?.content ?? []).filter((b) => b.type === "text").map((b) => b.text).join("\n");
      return { text, input_tokens, output_tokens: Number.isFinite(u.output_tokens) ? u.output_tokens : NaN };
    },
  };
}

// ChatGPT models the robot DM may use (Duff, Dec 21 2026: "we're gonna plug ChatGPT into it for
// the AI"). Prices are micro-dollars per million tokens from OpenAI's own model pages
// (developers.openai.com/api/docs/models/<id>, read Dec 21, 2026). `cacheWrite` is OpenAI's
// cache-write price (1.25x input): every input token is charged at that higher rate, because the
// usage report doesn't split writes out and the ledger must never count low. Prompts over 272K
// tokens cost more; a narration prompt is a few hundred.
// `effort` is reasoning_effort: "none" where the model allows it (two short lines need no reasoning);
// GPT-6.3 Astra is a reasoning-only model whose lowest effort is "low", and its reasoning tokens bill
// as output, so it gets room for them in max_tokens.
export const OPENAI_MODELS = {
  "gpt-6.1-terra": { price: { in: 1_000_000, out: 5_000_000 }, cacheWrite: 1_250_000, max_tokens: 160, effort: "none" },
  "gpt-6-luna": { price: { in: 100_000, out: 500_000 }, cacheWrite: 125_000, max_tokens: 160, effort: "none" },
  "gpt-6.2-sol": { price: { in: 2_000_000, out: 10_000_000 }, cacheWrite: 2_500_000, max_tokens: 160, effort: "none" },
  "gpt-6.3-astra": { price: { in: 8_000_000, out: 40_000_000 }, cacheWrite: 10_000_000, max_tokens: 1024, effort: "low" },
};
export const DEFAULT_OPENAI_MODEL = "gpt-6.1-terra";        // OpenAI: "clear, natural writing"
export const OPENAI_URL = "https://api.openai.com/v1/chat/completions";

/**
 * Narration on ChatGPT through OpenAI's Chat Completions endpoint (plain fetch, no extra package).
 * reasoning_effort from the model's row ("none" where allowed: reasoning tokens bill as output).
 * `doFetch` is for tests; the real fetch is used otherwise.
 */
export function openaiProvider(env = {}, doFetch = null) {
  const model = String(env.DM_MODEL || DEFAULT_OPENAI_MODEL);
  if (!Object.hasOwn(OPENAI_MODELS, model)) throw new Error(`DM_MODEL "${model}" is not one of: ${Object.keys(OPENAI_MODELS).join(", ")}.`);
  const key = String(env.DM_API_KEY ?? "");
  if (key === "") throw new Error(`"openai" needs DM_API_KEY. Duff sets it as a secret (server/README.md).`);
  const m = OPENAI_MODELS[model];
  const send = doFetch ?? ((url, init) => fetch(url, init));
  // Billing as the ledger sees it: input at the cache-write price (never lower than what OpenAI charges).
  const price = { in: Math.max(m.price.in, m.cacheWrite), out: m.price.out };
  return {
    name: "openai",
    model,
    paid: true,
    price,
    max_tokens: m.max_tokens,
    calls: 0,
    async complete({ system, user, max_tokens, timeout_ms }) {
      this.calls += 1;
      const ctl = typeof AbortController === "function" ? new AbortController() : null;
      const timer = ctl ? setTimeout(() => ctl.abort(), timeout_ms ?? 6000) : null;
      let res;
      try {
        res = await send(OPENAI_URL, {
          method: "POST",
          headers: { "content-type": "application/json", authorization: `Bearer ${key}` },
          body: JSON.stringify({
            model,
            messages: [{ role: "system", content: system }, { role: "user", content: user }],
            max_completion_tokens: max_tokens,
            reasoning_effort: m.effort,
            verbosity: "low",
            store: false,
          }),
          signal: ctl?.signal,
        });
      } finally {
        if (timer) clearTimeout(timer);
      }
      const j = await res.json().catch(() => null);
      if (!res.ok || j === null) throw new Error(`OpenAI answered ${res.status}`);
      const msg = j?.choices?.[0]?.message ?? {};
      const u = j?.usage ?? {};
      return {
        text: msg.refusal ? "" : String(msg.content ?? ""),
        input_tokens: Number.isFinite(u.prompt_tokens) ? u.prompt_tokens : NaN,
        output_tokens: Number.isFinite(u.completion_tokens) ? u.completion_tokens : NaN,   // includes reasoning tokens
      };
    },
  };
}

const REGISTRY = { mock: mockProvider, "mock-metered": meteredMockProvider, claude: claudeProvider, openai: openaiProvider };

/** The provider named by the settings. Throws with a plain sentence when it cannot be used.
 *  `makeClient` reaches the claude provider only (tests hand it a fake Claude client). */
export function load(env = process.env, { makeClient = null, doFetch = null } = {}) {
  const name = String(env.DM_PROVIDER ?? "mock");
  if (!Object.hasOwn(REGISTRY, name)) {
    throw new Error(`No "${name}" provider is built. Choose "mock", "mock-metered", "claude" or "openai".`);
  }
  const p = REGISTRY[name](env, name === "openai" ? doFetch : makeClient);
  if (p.paid && env.DM_SPEND_OK !== "duff-approved-spend") {
    throw new Error(`"${name}" costs money. It stays off until Duff approves spending (DM_SPEND_OK).`);
  }
  return p;
}

/**
 * The most one call can cost, in micro-dollars. A token is at least one byte, so the prompt's byte
 * length (plus a pad for message framing) is a true upper bound on input tokens.
 */
export function worstCaseMicro(provider, system, user, maxTokens) {
  const bytes = (t) => new TextEncoder().encode(t).length;
  const inTokens = bytes(system) + bytes(user) + 64;
  return Math.ceil((inTokens * provider.price.in + maxTokens * provider.price.out) / 1_000_000);
}

export function actualMicro(provider, usage) {
  const i = Number(usage?.input_tokens);
  const o = Number(usage?.output_tokens);
  if (!Number.isFinite(i) || !Number.isFinite(o) || i < 0 || o < 0) return NaN; // unreadable: the ledger keeps the hold
  return Math.ceil((i * provider.price.in + o * provider.price.out) / 1_000_000);
}
