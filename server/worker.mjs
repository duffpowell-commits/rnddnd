// The robot-DM server on Cloudflare (free Workers plan). Same brain as dm_server.mjs (createCore);
// the month's count lives in ONE Durable Object, so every call in the world goes through one
// ledger, one at a time. Deployed by .github/workflows/dm_server.yml, never by hand.
//
// Settings: wrangler.toml [vars] (DM_PROVIDER, DM_MODEL, DM_CAP_USD, DM_SPEND_OK) and two secrets
// the deploy workflow copies from GitHub: DM_API_KEY (Duff's Claude key), DM_TABLE_PASS (optional).
import { DurableObject } from "cloudflare:workers";
import { createCore, handleFetch, CORS } from "./dm_server.mjs";
import { Ledger, capFor } from "./lib/ledger.mjs";
import { load } from "./lib/providers.mjs";
import { Room, TableCounter, LIMITS, word, socketParams, codeFromPath } from "./lib/relay.mjs";

const log = (what, extra = {}) => console.log(JSON.stringify({ what, ...extra }));

export class DmLedger extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    const kv = ctx.storage.kv;                       // synchronous storage on a SQLite-backed object
    const ledger = new Ledger({ store: { read: () => kv.get("ledger"), write: (t) => kv.put("ledger", t) }, capMicro: capFor(env.DM_CAP_USD), provider: env.DM_PROVIDER });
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

const rand = (n) => crypto.getRandomValues(new Uint8Array(n));
const json = (code, obj) => new Response(JSON.stringify(obj), { status: code, headers: { "content-type": "application/json", "cache-control": "no-store", ...CORS } });

/** One table's room (remote play + host handoff, lib/relay.mjs). One object per table code. */
export class TableRoom extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    const kv = ctx.storage.kv;
    this.room = new Room({
      store: { get: (k) => kv.get(k), put: (k, v) => kv.put(k, v), delete: (k) => kv.delete(k) },
      rand, log,
      send: (ws, text) => ws.send(text),
      close: (ws, code, why) => ws.close(code, why),
    });
  }

  _wake() {
    const next = this.room.tick();
    if (next) this.ctx.storage.setAlarm(next);
  }

  async alarm() {
    this._wake();
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === "/init") {
      const { code, hostKey } = await request.json();
      const ok = this.room.init(code, hostKey);
      if (ok) this._wake();
      return json(ok ? 200 : 409, { ok });
    }
    if (request.headers.get("upgrade")?.toLowerCase() !== "websocket") return json(426, { error: "websocket only" });
    if (!this.room.live()) return json(404, { error: "no such table" });
    const [client, server] = Object.values(new WebSocketPair());
    server.accept();
    const res = this.room.attach(server, socketParams(request.url));
    if (!res.ok) {
      server.close(res.code, res.why);
    } else {
      server.addEventListener("message", (e) => {
        if (this.room.message(server, typeof e.data === "string" ? e.data : "")) this._wake();
      });
      server.addEventListener("close", () => { this.room.detach(server); this._wake(); });
      server.addEventListener("error", () => { this.room.detach(server); this._wake(); });
      this._wake();
    }
    return new Response(null, { status: 101, webSocket: client });
  }
}

/** Counts tables opened per day, so nobody can open thousands (lib/relay.mjs TableCounter). */
export class TableCount extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    const kv = ctx.storage.kv;
    this.counter = new TableCounter({ store: { get: (k) => kv.get(k), put: (k, v) => kv.put(k, v), delete: (k) => kv.delete(k) },
      perDay: Math.max(0, Math.min(200, Number(env.RELAY_TABLES_PER_DAY ?? 50) || 0)) });
  }
  async fetch() {
    return json(this.counter.take() ? 200 : 429, {});
  }
}

async function openTable(request, env) {
  const pass = String(env.DM_TABLE_PASS ?? "");
  if (pass !== "" && request.headers.get("x-table-pass") !== pass) return json(401, { error: "pass" });
  const count = await env.TABLE_COUNT.get(env.TABLE_COUNT.idFromName("the-one-counter")).fetch("https://count/take");
  if (count.status !== 200) return json(429, { error: "too_many_tables" });
  for (let i = 0; i < 5; i++) {
    const code = word(rand, 6);
    const hostKey = word(rand, 24);
    const r = await env.TABLE_ROOM.get(env.TABLE_ROOM.idFromName(code)).fetch("https://room/init", {
      method: "POST", body: JSON.stringify({ code, hostKey }) });
    if (r.status === 200) {
      log("table_opened", { code });
      return json(200, { code, host_key: hostKey });
    }
  }
  return json(503, { error: "busy" });
}

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (path === "/v1/table" && request.method === "POST") return openTable(request, env);
    const code = codeFromPath(path);
    if (code) return env.TABLE_ROOM.get(env.TABLE_ROOM.idFromName(code)).fetch(request);
    // The browser build for remote friends (/play/), when the deploy put it there.
    if ((path === "/play" || path.startsWith("/play/")) && env.ASSETS) return env.ASSETS.fetch(request);
    return env.DM_LEDGER.get(env.DM_LEDGER.idFromName("the-one-ledger")).fetch(request);
  },
};
