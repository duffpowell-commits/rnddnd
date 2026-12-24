// Narration providers. A provider is anything with:
//   name            what /v1/health reports
//   paid            true when a call costs real money
//   price           {in, out} micro-dollars per million tokens (0 for the mock)
//   async complete({system, user, max_tokens, timeout_ms}) -> {text, input_tokens, output_tokens}
//
// DECLARED PLACEHOLDER: the only providers that exist are mocks. Duff has not picked a live
// provider or a paid account (scope lock, Dec 20 2026), so no code here can spend anything.
// When he picks one, it is added to REGISTRY with paid: true, and load() will still refuse to
// start it unless DM_SPEND_OK says, in his words, that spending is approved.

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

const REGISTRY = { mock: mockProvider, "mock-metered": meteredMockProvider };

/** The provider named by the settings. Throws with a plain sentence when it cannot be used. */
export function load(env = process.env) {
  const name = String(env.DM_PROVIDER ?? "mock");
  if (!Object.hasOwn(REGISTRY, name)) {
    throw new Error(`No "${name}" provider is built. Duff has not picked a live provider yet; only "mock" exists.`);
  }
  const p = REGISTRY[name](env);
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
  const inTokens = Buffer.byteLength(system, "utf8") + Buffer.byteLength(user, "utf8") + 64;
  return Math.ceil((inTokens * provider.price.in + maxTokens * provider.price.out) / 1_000_000);
}

export function actualMicro(provider, usage) {
  const i = Number(usage?.input_tokens);
  const o = Number(usage?.output_tokens);
  if (!Number.isFinite(i) || !Number.isFinite(o) || i < 0 || o < 0) return NaN; // unreadable: the ledger keeps the hold
  return Math.ceil((i * provider.price.in + o * provider.price.out) / 1_000_000);
}
