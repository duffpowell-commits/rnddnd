// The robot-DM server on Cloudflare (free Workers plan). Same brain as dm_server.mjs (createCore);
// the month's count lives in ONE Durable Object, so every call in the world goes through one
// ledger, one at a time. Deployed by .github/workflows/dm_server.yml, never by hand.
//
// Settings: wrangler.toml [vars] (DM_PROVIDER, DM_MODEL, DM_CAP_USD, DM_SPEND_OK) and two secrets
// the deploy workflow copies from GitHub: DM_API_KEY (Duff's Claude key), DM_TABLE_PASS (optional).
import { DurableObject } from "cloudflare:workers";
import { createCore, handleFetch, CORS } from "./dm_server.mjs";
import { Ledger, capFor, kindOf } from "./lib/ledger.mjs";
import { load } from "./lib/providers.mjs";

const log = (what, extra = {}) => console.log(JSON.stringify({ what, ...extra }));

export class DmLedger extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    const kv = ctx.storage.kv;                       // synchronous storage on a SQLite-backed object
    const ledger = new Ledger({ store: { read: () => kv.get("ledger"), write: (t) => kv.put("ledger", t) }, capMicro: capFor(env.DM_CAP_USD), provider: env.DM_PROVIDER, kind: kindOf(env.DM_PROVIDER ?? "mock") });
    try {
      this.core = createCore({ provider: load(env), ledger, tablePass: String(env.DM_TABLE_PASS ?? ""), log });
    } catch (e) {
      this.core = null;                              // e.g. no key yet: answer, but never narrate
      this.why = String(e?.message ?? e);
      this.ledger = ledger;
    }
  }

  async fetch(request) {
    if (this.core) return handleFetch(this.core, request, log);
    const s = this.ledger.status();
    const path = new URL(request.url).pathname;
    const body = path === "/v1/health"
      ? { ok: false, provider: "none", why: this.why, month: s.month, cap_usd: s.cap_usd, spent_usd: s.spent_usd, remaining_usd: s.remaining_usd }
      : { error: "not_set_up" };
    return new Response(JSON.stringify(body), { status: path === "/v1/health" ? 200 : 503, headers: { "content-type": "application/json", ...CORS } });
  }
}

export default {
  async fetch(request, env) {
    return env.DM_LEDGER.get(env.DM_LEDGER.idFromName("the-one-ledger")).fetch(request);
  },
};
