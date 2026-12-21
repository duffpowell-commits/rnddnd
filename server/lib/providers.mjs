// Narration providers. A provider is anything with:
//   name            what /v1/health reports
//   paid            true when a call costs real money
//   price           {in, out} micro-dollars per million tokens (0 for the mock)
//   async complete({system, user, max_tokens, timeout_ms}) -> {text, input_tokens, output_tokens}
//
// Providers: two free mocks, and "claude" (Duff, Dec 21 2026: "plug the dnd game into your api for
// the 5 dollars a month budget"). claude is paid: load() still refuses to start it unless
// DM_SPEND_OK says spending is approved and DM_API_KEY holds the key (a secret Duff sets; never in
// the repo, never logged, never sent back).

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

const REGISTRY = { mock: mockProvider, "mock-metered": meteredMockProvider, claude: claudeProvider };

/** The provider named by the settings. Throws with a plain sentence when it cannot be used.
 *  `makeClient` reaches the claude provider only (tests hand it a fake Claude client). */
export function load(env = process.env, { makeClient = null } = {}) {
  const name = String(env.DM_PROVIDER ?? "mock");
  if (!Object.hasOwn(REGISTRY, name)) {
    throw new Error(`No "${name}" provider is built. Choose "mock", "mock-metered" or "claude".`);
  }
  const p = REGISTRY[name](env, makeClient);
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
