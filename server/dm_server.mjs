#!/usr/bin/env node
// rnddnd robot-DM server. Small on purpose: it holds the AI key so no phone ever does, and it
// enforces the monthly spending cap (lib/ledger.mjs). The host phone asks it for one or two lines
// of narration per beat. Rules and dice never come here.
//
//   POST /v1/narrate   {table, beat, persona, ctx:{who,target,dmg,hands}}
//        200 {lines:[...], source, remaining_usd}
//        400 bad request   401 wrong table pass   402 cap reached   413 too big
//        429 slow down     502 the provider failed
//   GET  /v1/health    {ok, provider, paid, month, cap_usd, spent_usd, remaining_usd, ...}
//
// On anything but 200 the phone falls back to its own authored lines, so the table never waits on
// this server and never stops because of it.
//
// Settings (environment):
//   PORT            default 8787
//   DM_PROVIDER     default "mock" (the only one that exists; spends nothing)
//   DM_CAP_USD      monthly cap; can only LOWER the hard $5 in lib/ledger.mjs
//   DM_LEDGER       file that keeps the month's count; default ./dm_ledger.json
//                   A missing file stops the server (it would forget the month). Its number of writes is
//                   kept beside it in <file>.mark, so an older copy put back later locks spending
//   DM_LEDGER_NEW   "yes" on the very first start only: makes the ledger file. Refused if one exists
//   DM_TABLE_PASS   optional shared word the host phone must send (header x-table-pass)
//   DM_API_KEY      a live provider's key. Read only by that provider. Never logged or returned.
// No dependencies: `node server/dm_server.mjs`. Tests: `node --test server/`.

import http from "node:http";
import { timingSafeEqual } from "node:crypto";
import { pathToFileURL } from "node:url";
import fs from "node:fs";
import { Ledger, capFor, claimLedger, kindOf } from "./lib/ledger.mjs";
import { readRequest, buildPrompt, cleanLines } from "./lib/prompt.mjs";
import { load, worstCaseMicro, actualMicro } from "./lib/providers.mjs";

export const MAX_BODY = 2048;          // bytes; a beat is tiny
export const MAX_TOKENS = 80;          // two short lines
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
 * Build the request handler. Everything it needs is passed in, so tests can hand it a fake
 * provider with a price and a clock, and nothing real is ever called.
 */
export function createApp({ provider, ledger, tablePass = "", tableLimit = new Limiter(40, 20), globalLimit = new Limiter(240, 60), log = () => {} }) {
  async function narrate(body, headers) {
    if (tablePass !== "" && !samePass(headers["x-table-pass"] ?? "", tablePass)) return [401, { error: "pass" }];
    const req = readRequest(body);
    if (!req.ok) return [400, { error: "bad_request", why: req.why }];
    if (!globalLimit.take("all") || !tableLimit.take(req.table)) return [429, { error: "slow_down" }];
    const prompt = buildPrompt(req);
    const ticket = ledger.reserve(worstCaseMicro(provider, prompt.system, prompt.user, MAX_TOKENS));
    if (ticket === null) {
      log("refused", { reason: ledger.locked || "cap" });
      return [402, { error: "cap", ...publicStatus() }];
    }
    let result;
    try {
      result = await withTimeout(provider.complete({ system: prompt.system, user: prompt.user, max_tokens: MAX_TOKENS, timeout_ms: PROVIDER_TIMEOUT_MS }), PROVIDER_TIMEOUT_MS + 500);
    } catch (e) {
      // It may have been billed anyway: the whole hold counts as spent.
      ledger.settle(ticket, NaN);
      log("provider_error", { message: String(e?.message ?? e).slice(0, 120) });
      return [502, { error: "provider" }];
    }
    ledger.settle(ticket, actualMicro(provider, result));
    const lines = cleanLines(result?.text, req.facts, prompt.max_lines);
    if (lines.length === 0) return [502, { error: "empty" }];
    return [200, { lines, source: provider.name, remaining_usd: ledger.status().remaining_usd }];
  }

  function publicStatus() {
    const s = ledger.status();
    return { month: s.month, cap_usd: s.cap_usd, spent_usd: s.spent_usd, remaining_usd: s.remaining_usd };
  }

  return async function handle(req, res) {
    const send = (code, obj) => {
      const text = JSON.stringify(obj);
      res.writeHead(code, {
        "content-type": "application/json", "content-length": Buffer.byteLength(text), "cache-control": "no-store",
        "access-control-allow-origin": "*", "access-control-allow-headers": "content-type, x-table-pass",
        "access-control-allow-methods": "POST, GET, OPTIONS",
      });
      res.end(text);
    };
    const url = (req.url ?? "").split("?")[0];
    if (req.method === "OPTIONS") {
      res.writeHead(204, { "access-control-allow-origin": "*", "access-control-allow-headers": "content-type, x-table-pass", "access-control-allow-methods": "POST, GET, OPTIONS" });
      return res.end();
    }
    if (req.method === "GET" && url === "/v1/health") {
      const s = ledger.status();
      return send(200, { ok: s.locked === "", provider: provider.name, paid: provider.paid, ...publicStatus(), calls: s.calls, refused: s.refused, locked: s.locked !== "" });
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
    const ledger = new Ledger({ file: claim.file, create: wantNew, capMicro: capFor(env.DM_CAP_USD), kind: kindOf(provider.name), mine: claim.mine });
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
  const server = http.createServer(createApp({ provider, ledger, tablePass: String(env.DM_TABLE_PASS ?? ""), log }));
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
