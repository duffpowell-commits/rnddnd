#!/usr/bin/env node
// rnddnd robot-DM server. Small on purpose: it holds the AI key so no phone ever does, and it
// enforces the monthly spending cap (lib/ledger.mjs). The host phone asks it for one or two lines
// of narration per beat. Rules and dice never come here.
//
//   POST /v1/narrate   {table, beat, persona, ctx:{who,target,dmg,hands}}
//        200 {lines:[...], source, remaining_usd}
//        400 bad request   401 wrong table pass   402 cap reached   413 too big
//        429 slow down     502 the provider failed
//   GET  /v1/health    {ok, provider, model, paid, month, cap_usd, spent_usd, remaining_usd, percent,
//                       warn, capped, resets_at, calls, refused, locked}: the read-only spend report
//   200 and 402 answers also carry `budget` {percent, warn, capped, resets_at}, so the phone can tell
//   the table when the month is nearly or fully used (Duff, Dec 21: "tell me if the budget is hit").
//
// On anything but 200 the phone falls back to its own authored lines, so the table never waits on
// this server and never stops because of it.
//
// Settings (environment):
//   PORT            default 8787
//   DM_PROVIDER     default "mock" (spends nothing); "claude" narrates on Claude (paid, needs the two below)
//   DM_MODEL        claude-opus-5-5 (default), claude-sonnet-5-5 or claude-haiku-5-5 (lib/providers.mjs)
//   DM_SPEND_OK     must be "duff-approved-spend" before a paid provider starts
//   DM_CAP_USD      monthly cap; can only LOWER the ceiling in lib/ledger.mjs: $5 (OpenAI alone: $70
//                   until the end of Dec 26 2026 Central)
//   DM_LEDGER       file that keeps the month's count; default ./dm_ledger.json
//                   A missing file stops the server (it would forget the month). Its number of writes is
//                   kept beside it in <file>.mark, so an older copy put back later locks spending
//   DM_LEDGER_NEW   "yes" on the very first start only: makes the ledger file. Refused if one exists
//   DM_TABLE_PASS   optional shared word the host phone must send (header x-table-pass)
//   DM_API_KEY      a live provider's key. Read only by that provider. Never logged or returned.
//   RELAY_HANDOFF_S seconds of host silence before another phone may take over (default 20, Duff's
//                   lock). The CI autoplay bot sets it shorter so the run stays short.
//   RELAY_IDLE_S    seconds with no play before a table falls asleep (default 1800); the bot's second
//                   server sets 5
//   RELAY_TABLES_PER_DAY  how many tables may open in a day (default 50)
//
// Remote play (slice 2, lib/relay.mjs): POST /v1/table opens a table room -> {code, host_key};
// GET /v1/table/<code>?as=host|seat|claim upgrades to a WebSocket into that room.
// The mocks need no install: `node server/dm_server.mjs`. Tests: `node --test server/`. The claude
// provider needs `npm ci` in server/ (the official SDK). On Cloudflare it runs as server/worker.mjs.

import http from "node:http";
import { timingSafeEqual } from "node:crypto";
import { pathToFileURL } from "node:url";
import fs from "node:fs";
import { Ledger, capFor, claimLedger, kindOf } from "./lib/ledger.mjs";
import { readRequest, buildPrompt, cleanLines } from "./lib/prompt.mjs";
import { load, worstCaseMicro, actualMicro } from "./lib/providers.mjs";
import { randomBytes } from "node:crypto";
import { Room, TableCounter, LIMITS, word, socketParams, codeFromPath } from "./lib/relay.mjs";
import { acceptUpgrade } from "./lib/ws_node.mjs";

export const MAX_BODY = 2048;          // bytes; a beat is tiny
export const MAX_TOKENS = 80;          // two short lines (a provider may ask for more: Opus 5.5 thinks first)
export const WARN_AT = 0.8;            // the table hears about the budget at 80% of the cap
export const PROVIDER_TIMEOUT_MS = 6000;

/** A leaky bucket per key: `burst` calls at once, then `perMinute` a minute. */
export class Limiter {
  constructor(perMinute, burst, now = () => Date.now()) {
    this.rate = perMinute / 60000;
    this.burst = burst;
    this.now = now;
    this.buckets = new Map();
  }
  take(key) {
    const t = this.now();
    const b = this.buckets.get(key) ?? { n: this.burst, at: t };
    b.n = Math.min(this.burst, b.n + (t - b.at) * this.rate);
    b.at = t;
    if (this.buckets.size > 5000) this.buckets.clear(); // never grow without bound
    this.buckets.set(key, b);
    if (b.n < 1) return false;
    b.n -= 1;
    return true;
  }
}

function samePass(a, b) {
  const x = Buffer.from(String(a));
  const y = Buffer.from(String(b));
  return x.length === y.length && timingSafeEqual(x, y);
}

/**
 * The server's brain, with no web plumbing: narrate(body, headers) -> [status, json] and
 * health() -> json. createApp (Node http) and worker.mjs (Cloudflare) both wrap it, so tests can
 * hand it a fake provider with a price and a clock, and nothing real is ever called.
 */
export function createCore({ provider, ledger, tablePass = "", tableLimit = new Limiter(40, 20), globalLimit = new Limiter(240, 60), log = () => {} }) {
  // A ledger counting for one provider must never pay another: the $70 promo is OpenAI's alone.
  if (ledger.provider !== "" && ledger.provider !== provider.name) throw new Error(`the ledger counts for "${ledger.provider}", not "${provider.name}"`);
  const maxTokens = provider.max_tokens ?? MAX_TOKENS;
  // What a typical call holds, for "capped": the month is used up when one more can't fit.
  const sample = buildPrompt({ beat: "pc_hit", persona: "enabler", facts: { who: "Skeleton Warrior", target: "Skeleton Warrior", dmg: 12, hands: [] } });
  const typicalMicro = worstCaseMicro(provider, sample.system, sample.user, maxTokens);

  async function narrate(body, headers) {
    if (tablePass !== "" && !samePass(headers["x-table-pass"] ?? "", tablePass)) return [401, { error: "pass" }];
    const req = readRequest(body);
    if (!req.ok) return [400, { error: "bad_request", why: req.why }];
    if (!globalLimit.take("all") || !tableLimit.take(req.table)) return [429, { error: "slow_down" }];
    const prompt = buildPrompt(req);
    const ticket = ledger.reserve(worstCaseMicro(provider, prompt.system, prompt.user, maxTokens));
    if (ticket === null) {
      log("refused", { reason: ledger.locked || "cap" });
      return [402, { error: "cap", ...publicStatus(), budget: budget() }];
    }
    let result;
    try {
      result = await withTimeout(provider.complete({ system: prompt.system, user: prompt.user, max_tokens: maxTokens, timeout_ms: PROVIDER_TIMEOUT_MS }), PROVIDER_TIMEOUT_MS + 500);
    } catch (e) {
      // It may have been billed anyway: the whole hold counts as spent.
      ledger.settle(ticket, NaN);
      log("provider_error", { message: String(e?.message ?? e).slice(0, 120), status: e?.status ?? null });
      return [502, { error: "provider" }];
    }
    ledger.settle(ticket, actualMicro(provider, result));
    log("narrated", { beat: req.beat, in: result?.input_tokens, out: result?.output_tokens, spent_usd: ledger.status().spent_usd });
    const lines = cleanLines(result?.text, req.facts, prompt.max_lines, req.tone);
    if (lines.length === 0) return [502, { error: "empty" }];
    return [200, { lines, source: provider.name, remaining_usd: ledger.status().remaining_usd, budget: budget() }];
  }

  function publicStatus() {
    const s = ledger.status();
    return { month: s.month, cap_usd: s.cap_usd, spent_usd: s.spent_usd, remaining_usd: s.remaining_usd };
  }

  /** What the table may know: how much of the month is used, and whether the AI DM can still talk. */
  function budget() {
    const s = ledger.status();
    const capMicro = Math.round(s.cap_usd * 1e6);
    const usedMicro = Math.round((s.spent_usd + s.held_usd) * 1e6);
    const now = ledger.now();
    return {
      percent: capMicro > 0 ? Math.min(100, Math.round((usedMicro / capMicro) * 1000) / 10) : 100,
      warn: capMicro === 0 || usedMicro >= capMicro * WARN_AT,
      capped: s.locked !== "" || usedMicro + typicalMicro > capMicro,
      resets_at: new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1)).toISOString(),
    };
  }

  function health() {
    const s = ledger.status();
    return { ok: s.locked === "", provider: provider.name, model: provider.model ?? null, paid: provider.paid, ...publicStatus(), ...budget(), calls: s.calls, refused: s.refused, locked: s.locked !== "" };
  }

  return { narrate, health };
}

export const CORS = {
  "access-control-allow-origin": "*", "access-control-allow-headers": "content-type, x-table-pass",
  "access-control-allow-methods": "POST, GET, OPTIONS",
};

/** The Node copy of the table relay: rooms in memory, ticked twice a second. */
export function createRelay({ limits = LIMITS, perDay = 50, now = () => Date.now(), log = () => {} } = {}) {
  const rooms = new Map();                       // code -> Room
  const counter = new TableCounter({ store: memStore(), now, perDay });
  const rand = (n) => randomBytes(n);
  const roomFor = (code) => {
    let r = rooms.get(code);
    if (!r) {
      r = new Room({ store: memStore(), now, rand, limits, log,
        send: (ws, text) => ws.send(text), close: (ws, code, why) => ws.close(code, why) });
      rooms.set(code, r);
    }
    return r;
  };
  const timer = setInterval(() => {
    for (const [code, r] of rooms) {
      r.tick();
      if (!r.live() && r.socks.size === 0) rooms.delete(code);
    }
  }, 250);
  timer.unref?.();
  return {
    rooms,
    stop: () => clearInterval(timer),
    create() {
      if (!counter.take()) return [429, { error: "too_many_tables" }];
      for (let i = 0; i < 5; i++) {
        const code = word(rand, 6);
        const hostKey = word(rand, 24);
        if (roomFor(code).init(code, hostKey)) {
          log("table_opened", { code });
          return [200, { code, host_key: hostKey }];
        }
      }
      return [503, { error: "busy" }];
    },
    upgrade(req, socket) {
      socket.on("error", () => {});              // a phone gone mid-refusal is no reason to crash (Dec 22)
      const code = codeFromPath((req.url ?? "").split("?")[0]);
      if (!code) {
        socket.end("HTTP/1.1 404 Not Found\r\n\r\n");
        return;
      }
      const ws = acceptUpgrade(req, socket, limits.hostMsg + 1024);
      if (!ws) return;
      const room = rooms.get(code);
      if (!room) return ws.close(4004, "no such table");
      const res = room.attach(ws, socketParams(req.url ?? ""));
      if (!res.ok) return ws.close(res.code, res.why);
      ws.onmessage = (text) => room.message(ws, text);
      ws.onclose = () => room.detach(ws);
    },
  };
}

function memStore() {
  const m = new Map();
  return { get: (k) => m.get(k), put: (k, v) => m.set(k, v), delete: (k) => m.delete(k) };
}

/** Node http handler around createCore (this file run with `node`, and the tests). */
export function createApp(opts) {
  const { narrate, health } = createCore(opts);
  const log = opts.log ?? (() => {});

  return async function handle(req, res) {
    const send = (code, obj) => {
      const text = JSON.stringify(obj);
      res.writeHead(code, { "content-type": "application/json", "content-length": Buffer.byteLength(text), "cache-control": "no-store", ...CORS });
      res.end(text);
    };
    const url = (req.url ?? "").split("?")[0];
    if (req.method === "OPTIONS") {
      res.writeHead(204, CORS);
      return res.end();
    }
    if (req.method === "GET" && url === "/v1/health") return send(200, health());
    if (req.method === "POST" && url === "/v1/table" && opts.relay) {
      req.resume();
      if (opts.tablePass && !samePass(req.headers["x-table-pass"] ?? "", opts.tablePass)) return send(401, { error: "pass" });
      const [code, obj] = opts.relay.create();
      return send(code, obj);
    }
    if (req.method !== "POST" || url !== "/v1/narrate") return send(404, { error: "not_found" });
    const chunks = [];
    let size = 0;
    let tooBig = false;
    req.on("data", (c) => {
      size += c.length;
      if (size > MAX_BODY) tooBig = true; else chunks.push(c);
    });
    req.on("end", async () => {
      if (tooBig) return send(413, { error: "too_big" });
      let body;
      try {
        body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
      } catch {
        return send(400, { error: "bad_request", why: "not json" });
      }
      try {
        const [code, obj] = await narrate(body, req.headers);
        send(code, obj);
      } catch (e) {
        log("crash", { message: String(e?.message ?? e).slice(0, 120) });
        send(500, { error: "server" });
      }
    });
  };
}

/** Fetch-API handler around createCore (Cloudflare Workers / Durable Objects, see worker.mjs). */
export async function handleFetch(core, request, log = () => {}) {
  const send = (code, obj) => new Response(JSON.stringify(obj), { status: code, headers: { "content-type": "application/json", "cache-control": "no-store", ...CORS } });
  const url = new URL(request.url).pathname;
  if (request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  if (request.method === "GET" && url === "/v1/health") return send(200, core.health());
  if (request.method !== "POST" || url !== "/v1/narrate") return send(404, { error: "not_found" });
  const raw = new Uint8Array(await request.arrayBuffer());
  if (raw.length > MAX_BODY) return send(413, { error: "too_big" });
  let body;
  try {
    body = JSON.parse(new TextDecoder().decode(raw));
  } catch {
    return send(400, { error: "bad_request", why: "not json" });
  }
  const headers = { "x-table-pass": request.headers.get("x-table-pass") ?? undefined };
  try {
    const [code, obj] = await core.narrate(body, headers);
    return send(code, obj);
  } catch (e) {
    log("crash", { message: String(e?.message ?? e).slice(0, 120) });
    return send(500, { error: "server" });
  }
}

function withTimeout(promise, ms) {
  let timer;
  return Promise.race([
    promise,
    new Promise((_, reject) => { timer = setTimeout(() => reject(new Error("provider timed out")), ms); }),
  ]).finally(() => clearTimeout(timer));
}

/** The month's ledger file, for this server alone. Throws a plain sentence instead of counting from
 *  zero: a blank path, a file that has gone missing, or another server already on it. */
function openLedger(env, provider) {
  const asked = env.DM_LEDGER ?? "dm_ledger.json";
  if (String(asked).trim() === "") throw new Error("DM_LEDGER is blank. Give the ledger a file: without one the month's count would be lost at every restart.");
  const wantNew = String(env.DM_LEDGER_NEW ?? "") === "yes";
  const claim = claimLedger(asked);
  try {
    const found = fs.existsSync(claim.file);
    if (found && wantNew) throw new Error(`There is already a ledger at ${claim.file}. Take DM_LEDGER_NEW away: it only makes the first one.`);
    if (!found && wantNew && fs.existsSync(claim.file + ".mark")) throw new Error(`A ledger was here before (${claim.file}.mark is still there), so this is not a first start. Put the ledger back, or delete the mark if you really mean to count from zero.`);
    if (!found && !wantNew) throw new Error(`No ledger at ${claim.file}. If this is the very first start, use DM_LEDGER_NEW=yes once. If it isn't, this month's count is lost: put the file back.`);
    const ledger = new Ledger({ file: claim.file, create: wantNew, capMicro: capFor(env.DM_CAP_USD), provider: provider.name, kind: kindOf(provider.name), mine: claim.mine });
    if (wantNew && ledger.locked !== "") throw new Error(`The ledger cannot be made: ${ledger.locked}`);
    return { ledger, release: claim.release };
  } catch (e) {
    claim.release();
    throw e;
  }
}

/** Start from settings. Returns the http.Server (tests close it). */
export function start(env = process.env) {
  const provider = load(env);
  const { ledger, release } = openLedger(env, provider);
  const log = (what, extra = {}) => console.log(JSON.stringify({ at: new Date().toISOString(), what, ...extra }));
  const handoff = Number(env.RELAY_HANDOFF_S ?? 20);
  const relay = createRelay({ log, perDay: Number(env.RELAY_TABLES_PER_DAY ?? 50),
    limits: { ...LIMITS, idleMs: Number(env.RELAY_IDLE_S) > 0 ? Math.round(Number(env.RELAY_IDLE_S) * 1000) : LIMITS.idleMs, handoffMs: Number.isFinite(handoff) && handoff > 0 ? Math.round(handoff * 1000) : LIMITS.handoffMs } });
  const server = http.createServer(createApp({ provider, ledger, tablePass: String(env.DM_TABLE_PASS ?? ""), log, relay }));
  server.on("upgrade", (req, socket) => relay.upgrade(req, socket));
  server.on("close", () => relay.stop());
  server.requestTimeout = 10000;
  server.on("close", release);
  process.once("exit", release);
  server.listen(Number(env.PORT ?? 8787), env.HOST ?? "0.0.0.0", () => {
    const s = ledger.status();
    log("listening", { port: server.address().port, provider: provider.name, paid: provider.paid, cap_usd: s.cap_usd, spent_usd: s.spent_usd, month: s.month, locked: s.locked !== "" });
  });
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    start();
  } catch (e) {
    console.error(String(e.message ?? e));
    process.exit(1);
  }
}
