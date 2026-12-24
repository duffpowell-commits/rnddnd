#!/usr/bin/env python3
"""Proves the robot-DM server tests bite: breaks one guard at a time, runs `node --test`, expects
red, then puts the file back. Same idea as tools/mutation_check.py, for server/.
Usage: python3 server/mutation_check.py   (needs node 20+; about 3 minutes, three copies at a time)
Last line: SERVER MUTATIONS ALL CAUGHT (N)  or  SERVER MUTATIONS NOT CAUGHT: k.
It breaks copies in a temp folder, never the files here."""
import concurrent.futures, os, queue, re, shutil, signal, subprocess, sys, tempfile
R = os.path.dirname(os.path.abspath(__file__))
L, P, V, S, W = "lib/ledger.mjs", "lib/prompt.mjs", "lib/providers.mjs", "dm_server.mjs", "worker.mjs"
RL = "lib/relay.mjs"
MUTS = [
 ("the hard cap is raised in code", L, "export const HARD_CAP_MICRO = 5_000_000;", "export const HARD_CAP_MICRO = 50_000_000;"),
 ("a setting can raise the cap", L, "  return Math.min(PROMO_CAP_MICRO, Math.floor(n * 1_000_000));", "  return Math.floor(n * 1_000_000);"),
 ("a ledger can be built above the cap", L, "    return Math.min(this.requestedMicro, ceilingAt(this.now(), this.provider));", "    return Math.max(this.requestedMicro, ceilingAt(this.now(), this.provider));"),
 ("the promo never ends", L, "    return Math.min(this.requestedMicro, ceilingAt(this.now(), this.provider));", "    return this.requestedMicro;"),
 ("the promo ceiling is raised", L, "export const PROMO_CAP_MICRO = 70_000_000;", "export const PROMO_CAP_MICRO = 700_000_000;"),
 ("the promo runs a day longer", L, 'export const PROMO_UNTIL = "2026-12-27T06:00:00.000Z";', 'export const PROMO_UNTIL = "2026-12-28T06:00:00.000Z";'),
 ("an unreadable cap setting means no cap change", L, "  if (!Number.isFinite(n) || n < 0) return 0;", "  if (!Number.isFinite(n) || n < 0) return HARD_CAP_MICRO;"),
 ("the cap is never checked", L, "worst < 0 || this.spent + this._held() + worst > this.capMicro) {", "worst < 0) {"),
 ("calls in flight are not counted against the cap", L, "worst < 0 || this.spent + this._held() + worst > this.capMicro) {", "worst < 0 || this.spent + worst > this.capMicro) {"),
 ("a hold is not written down before the call", L, "held: this._held(), calls", "held: 0, calls"),
 ("holds left by a crash are forgotten", L, "      this.spent = d.spent + d.held;", "      this.spent = d.spent;"),
 ("a broken ledger file restarts from zero", L, '      this.locked = "ledger unreadable: " + e.message;', "      this.spent = 0;"),
 ("a ledger with nonsense fields is trusted", L, '      if (!ok) throw new Error("ledger fields are not what this server writes");', ""),
 ("the month never rolls over", L, "    if (m > this.month) {", "    if (false) {"),
 ("a clock set back reopens the old month", L, "    if (m > this.month) {", "    if (m !== this.month) {"),
 ("a cost nobody can read counts as free", L, "    if (!Number.isSafeInteger(cost) || cost < 0) cost = ticket.worst;", "    if (!Number.isSafeInteger(cost) || cost < 0) cost = 0;"),
 ("a failed provider call is free", S, "      ledger.settle(ticket, NaN);", "      ledger.settle(ticket, 0);"),
 ("the provider's error text is sent to the phone", S, '      return [502, { error: "provider" }];', "      return [502, { error: String(e.message) }];"),
 ("the table pass is not checked", S, '    if (tablePass !== "" && !samePass(headers["x-table-pass"] ?? "", tablePass)) return [401, { error: "pass" }];', ""),
 ("no rate limit", S, '    if (!globalLimit.take("all") || !tableLimit.take(req.table)) return [429, { error: "slow_down" }];', ""),
 ("no body size limit", S, "      if (size > MAX_BODY) tooBig = true; else chunks.push(c);", "      chunks.push(c);"),
 ("an empty answer is sent as a success", S, '    if (lines.length === 0) return [502, { error: "empty" }];', ""),
 ("any beat name is accepted", P, '  if (!BEATS.has(beat)) return { ok: false, why: "unknown beat" };', ""),
 ("a table id is not required", P, '  if (table === "") return { ok: false, why: "table is required" };', ""),
 ("names go into the prompt uncut", P, '  const s = String(v ?? "").replace(/[^\\p{L}\\p{M} \'\\-]/gu, "").replace(/\\s+/g, " ").trim().slice(0, NAME_CHARS);', '  const s = String(v ?? "");'),
 ("a name's digits reach the AI", P, "[^\\p{L}\\p{M} '", "[^\\p{L}\\p{M}\\p{N} '"),
 ("made-up numbers are kept", P, "    if (madeUpNumber(line, facts)) continue;", ""),
 # Vig's reviews (Dec 22): what a name may excuse, and what counts as a number
 ("only plain digits count as numbers", P, "matchAll(/\\p{N}+/gu)", "matchAll(/[0-9]+/g)"),
 ("only decimal digits count as numbers", P, "matchAll(/\\p{N}+/gu)", "matchAll(/\\p{Nd}+/gu)"),
 ("the damage may be said twice", P, "runs.length > 1 || facts.dmg === 0", "facts.dmg === 0"),
 ("anything may stand before the damage", P, "!BEFORE.test(before) || ", ""),
 ("a sign before the damage is ignored", P, "SIGNED.test(before) || ", ""),
 ("anything may stand after the damage", P, "!AFTER.test(after) || ", ""),
 ("a scale after the damage is ignored", P, " || SCALED.test(after)", ""),
 # Vig's review of 7d5ea58 (Dec 22): the month's count across restarts, lost files and second servers
 ("a blank ledger path counts in memory", S, 'if (String(asked).trim() === "") throw', "if (false) throw"),
 ("a lost ledger starts from zero", S, "if (!found && !wantNew) throw", "if (false) throw"),
 ("a deleted ledger can be made new", S, 'if (!found && wantNew && fs.existsSync(claim.file + ".mark")) throw', "if (false) throw"),
 ("free money and pretend money share a ledger", L, "      if (d.kind !== this.kind) throw", "      if (false) throw"),
 ("a hard link is let through", L, "fs.statSync(real).nlink > 1) throw", "false) throw"),
 ("any two digits are a month", L, "(0[1-9]|1[0-2])$/", "\\d{2}$/"),
 ("the first-start setting may stay on", S, "if (found && wantNew) throw", "if (false) throw"),
 ("the new ledger is not written before the first call", L, "    if (create) this._create(); else this._load();", "    if (!create) this._load();"),
 ("a second server may use the ledger", L, "alive(d.pid)) throw busy(", "false) throw busy("),
 ("a dead server's lock blocks the next start", L, 'return e.code !== "ESRCH";', "return true;"),
 ("the lock belongs to a path, not to the file", L, "if (fs.existsSync(file)) return fs.realpathSync(file);", "if (fs.existsSync(file)) return path.resolve(file);"),
 ("the lock is not looked at again", L, '    if (!this.mine()) {\n      this.locked = "another server took this ledger over";\n      return false;', '    if (false) {\n      return false;'),
 ("numbers in words are kept", P, "WORDS.test(line) || ", ""),
 ("Roman numbers are kept", P, "ROMAN.test(line) || ", ""),
 ("small number words are kept", P, " || SMALL_AS_AMOUNT.test(line)", ""),
 ("any ledger may stand in for this one", L, "if (!last && !next) throw", "if (false) throw"),
 ("a ledger is known by its write count alone", L, "m.seq === d.seq && m.last === fingerprint(text)", "m.seq <= d.seq"),
 ("a ledger two writes ahead is believed", L, "m.seq + 1 === d.seq && m.last", "m.seq + 1 <= d.seq && m.last"),
 ("a ledger naming another write is believed", L, " && m.last === d.prev && oneStep", " && oneStep"),
 ("a crash after the ledger and before its mark locks", L, "if (!last && !next) throw", "if (!last) throw"),
 ("the mark does not catch up when a ledger opens", L, "    if (next) putFile(", "    if (false) putFile("),
 ("a ledger that vanished opens at zero", L, '      this.locked = "ledger cannot be read: " + e.message;', '      if (this.store) this.locked = "ledger cannot be read: " + e.message;'),
 ("making a ledger writes over one that is there", L, "if (!linkNew(this.file, text)) throw", "if (putFile(this.file, text)) throw"),
 ("making a ledger writes over a mark that is there", L, 'if (!linkNew(this.file + ".mark", this._markText())) throw', 'if (putFile(this.file + ".mark", this._markText())) throw'),
 ("a failed making deletes the ledger that is there", L, 'if (!linkNew(this.file + ".mark", this._markText())) throw', 'if (!linkNew(this.file + ".mark", this._markText())) fs.rmSync(this.file); else if (false) throw'),
 ("a ledger swapped in while one is made is spent from", L, 'if (fs.readFileSync(this.file, "utf8") !== text) throw', "if (false) throw"),
 ("a mark that is already there leaves a half behind", L, 'if (fs.existsSync(this.file + ".mark")) throw new Error("the mark', 'if (false) throw new Error("the mark'),
 ("a locked ledger is still written", L, "    if (this.locked) return false;", "    if (false) return false;"),
 ("the sums after a crash are not checked", L, " && oneStep(m, d);", ";"),
 ("a hold may bring anything with it", L, 'const hold = same("month", "spent", "calls", "refused") && ', "const hold = "),
 ("a refusal may bring a refund", L, 'const refuse = same("month", "spent", "held", "calls") && ', "const refuse = "),
 ("a settled call may lower the spending", L, "b.held <= a.held && b.spent >= a.spent;", "b.held <= a.held;"),
 ("a settled call may add a hold", L, "b.held <= a.held && b.spent >= a.spent;", "b.spent >= a.spent;"),
 ("a restart may forget part of a hold", L, "b.held === 0 && b.spent === a.spent + a.held;", "b.held === 0;"),
 ("a new month may forget an open hold", L, 'b.month > a.month && same("held") && ', "b.month > a.month && "),
 ("any month counts as a new one", L, 'b.month > a.month && same("held") && ', 'same("held") && '),
 ("a restart is not a step the check knows", L, "return hold || refuse || settle || restart || newMonth;", "return hold || refuse || settle || newMonth;"),
 ("a ledger with a field missing is trusted", L, '["seq", "spent", "held", "calls", "refused"].every', '["seq", "spent"].every'),
 ("answers are not cut to two lines", P, "    if (out.length >= maxLines) break;", ""),
 ("long lines are not cut", P, "    out.push(line.slice(0, MAX_CHARS));", "    out.push(line);"),
 ("the opening gets two lines, not three", P, '  const lines = req.beat === "opening" ? 3 : MAX_LINES;', "  const lines = MAX_LINES;"),
 ("an unbuilt provider name is accepted", V, "  if (!Object.hasOwn(REGISTRY, name)) {", "  if (false) {"),
 ("the worst-case price is a guess, not a bound", V, "  const inTokens = bytes(system) + bytes(user) + 64;", "  const inTokens = Math.ceil((system.length + user.length) / 4);"),
 # Claude provider + budget report (Dec 21)
 ("a paid provider starts without Duff's spend OK", V, '  if (p.paid && env.DM_SPEND_OK !== "duff-approved-spend") {', "  if (false) {"),
 ("claude starts without a key", V, '  if (key === "") throw new Error(`"claude" needs', '  if (false) throw new Error(`"claude" needs'),
 ("ChatGPT starts without a key", V, '  if (key === "") throw new Error(`"openai" needs', '  if (false) throw new Error(`"openai" needs'),
 ("Opus is charged Haiku's output price", V, "    price: { in: 4_000_000, out: 20_000_000 }", "    price: { in: 4_000_000, out: 500_000 }"),
 ("Haiku's thinking is left on", V, '    params: { thinking: { type: "disabled" }, output_config: { effort: "low" } },', '    params: { output_config: { effort: "low" } },'),
 ("cache reads are free", V, "Math.ceil(n(u.cache_read_input_tokens) * m.cache.read / m.price.in)", "0"),
 ("a refusal's text is passed on", V, '      const text = r?.stop_reason === "refusal" ? "" :', "      const text = false ? \"\" :"),
 ("the hold ignores Opus's bigger max_tokens", S, "  const maxTokens = provider.max_tokens ?? MAX_TOKENS;", "  const maxTokens = MAX_TOKENS;"),
 ("the 80% warning never comes", S, "      warn: capMicro === 0 || usedMicro >= capMicro * WARN_AT,", "      warn: false,"),
 ("capped only after a refusal", S, '      capped: s.locked !== "" || usedMicro + typicalMicro > capMicro,', '      capped: s.locked !== "",'),
 ("the cap refusal does not carry the budget", S, '      return [402, { error: "cap", ...publicStatus(), budget: budget() }];', '      return [402, { error: "cap", ...publicStatus() }];'),
 ("the Cloudflare path has no body limit", S, "  if (raw.length > MAX_BODY) return send(413, { error: \"too_big\" });", ""),
 ("ChatGPT input charged below the cache-write price", V, "  const price = { in: Math.max(m.price.in, m.cacheWrite), out: m.price.out };", "  const price = m.price;"),
 ("Astra charged Luna's output price", V, '"gpt-6.3-astra": { price: { in: 8_000_000, out: 40_000_000 }', '"gpt-6.3-astra": { price: { in: 8_000_000, out: 500_000 }'),
 ("ChatGPT reasons on every model", V, "            reasoning_effort: m.effort,", '            reasoning_effort: "medium",'),
 ("a ChatGPT refusal's text is passed on", V, '        text: msg.refusal ? "" : String(msg.content ?? ""),', '        text: String(msg.content ?? ""),'),
 ("a ChatGPT error answer counts as a good one", V, "      if (!res.ok || j === null) throw new Error", "      if (j === null) throw new Error"),
 ("made-up monsters and loot are kept", P, "    if (NOT_IN_ROOM.test(line) || banned.test(line)) continue;", "    if (banned.test(line)) continue;"),
 ("the tone's banned words are kept", P, "    if (NOT_IN_ROOM.test(line) || banned.test(line)) continue;", "    if (NOT_IN_ROOM.test(line)) continue;"),
 ("the tone never reaches the prompt", P, "    TONES[req.tone ?? DEFAULT_TONE],", ""),
 ("any tone name is accepted", P, '  const tone = Object.hasOwn(TONES, String(body.tone ?? "")) ? String(body.tone) : DEFAULT_TONE;', '  const tone = String(body.tone ?? DEFAULT_TONE);'),
 ("Family lets blood through", P, "  family: /\\b(blood\\w*|", "  family: /\\b("),
 ("a store that can't be read starts from zero", L, '      this.locked = "ledger cannot be read: " + e.message;', '      if (this.file) this.locked = "ledger cannot be read: " + e.message;'),
 ("the pretend price is not charged to the ledger", V, "    return { ...r, input_tokens: 0, output_tokens: args.max_tokens };", "    return { ...r, input_tokens: 0, output_tokens: 0 };"),
 # Table relay: remote play + host handoff (slice 2, Dec 21)
 ("any key opens the host's door", RL, '      if (!same(p.key, this.meta.hostKey)) return { ok: false, code: 4003, why: "not_host" };', ""),
 ("no seat cap", RL, '      if (this.seatCount() >= this.L.seats) return { ok: false, code: 4009, why: "table full" };', ""),
 ("a seat's message has no size limit", RL, "    const m = parseObj(text, this.L.seatMsg);\n    if (!m) return;", "    const m = parseObj(text, Infinity);\n    if (!m) return;"),
 ("a seat can flood", RL, "    if (b.n < 1) return;                                     // too fast: dropped (the client resends)", ""),
 ("a seat's message goes to everyone", RL, "      if (target && m.m && typeof m.m === \"object\") this._send(target, m.m);", "        for (const [s2, i2] of this.socks) if (i2.kind === \"seat\") this._send(s2, m.m);"),
 ("seats are not asked to greet a new host", RL, '        this._send(s, { t: "host_back" });                                   // each says hello again, key and all', ""),
 ("any heir key may take over", RL, '      if (this.meta.heir === "" || !same(p.heir, this.meta.heir)) return { ok: false, code: 4003, why: "bad_heir" };', ""),
 ("a claim beats a host who is still there", RL, '      if (this._hostHere()) {\n        this._answer(sock, { t: "host_here" });', '      if (false) {\n        this._answer(sock, { t: "host_here" });'),
 ("an answered claim stays open forever", RL, '      if (t - i.at >= this.L.answeredMs) this._hangup(s, i.code, "answered");', "      if (false) {}"),
 ("the takeover does not wait 20 s", RL, "      const due = Math.max(this.meta.hostGoneAt + this.L.handoffMs, first + this.L.claimWindowMs);", "      const due = first;"),
 ("an open line counts as a host who is here", RL, "    if (this._hostHere() && t - this.heardAt >= this.quietMs) {", "    if (false) {"),
 ("nobody is told when a quiet host wakes up", RL, "    if (woke && this.meta && this.host === sock) this._awake();", ""),
 ("a heartbeat keeps a forgotten table open", RL, '    if (!m || m.t === "beat") return;', "    if (!m) return;"),
 ("the frozen host phone stays in the room after the takeover", RL, '    if (this.host) this._hangup(this.host, 4003, "not_host");', ""),
 ("the 20 s start only when the silence is noticed", RL, "      this._hostGone(this.heardAt);", "      this._hostGone(t);"),
 ("the alarm clock is not set for a quiet host", RL, "    if (this._hostHere()) next = Math.min(next, this.heardAt + this.quietMs);", ""),
 ("an idle table is only hung up on, not put to sleep", RL, "        this.meta.asleep = this._hostHere();", ""),
 ("a host frozen just before the idle close is taken for present", RL, "      if (this._hostHere() && this.heardAt <= idleAt) {", "      if (false) {"),
 ("nobody gets the time to replace it", RL, "      } else if (!this._hostHere() && t < replaceBy) {", "      } else if (false) {"),
 ("the alarm clock is not set for the idle close", RL, "    next = Math.min(next, idleNext, answeredNext, asked, knockNext);", "    next = Math.min(next, answeredNext, asked, knockNext);"),
 ("a host's word after the idle time doesn't settle it", RL, "    return woke || this.meta === null || (this.heardAt > this.meta.lastAt + this.L.idleMs);", "    return woke || this.meta === null;"),
 ("a redial wakes a sleeping table", RL, '      if (this.meta.asleep && p.wake !== "1") return', '      if (false) return'),
 ("a knock wakes a sleeping table", RL, '    if (this.meta.asleep && as !== "host") return { ok: false, code: 4002, why: "asleep" };', '    if (this.meta.asleep && as === "claim") return { ok: false, code: 4002, why: "asleep" };'),
 ("a phone may take a sleeping table", RL, '    if (this.meta.asleep && as !== "host") return', '    if (this.meta.asleep && as === "seat") return'),
 ("a table with no host left can never be taken over", RL, "        this.meta.asleep = this._hostHere();", "        this.meta.asleep = true;"),
 ("its host can't wake a sleeping table", RL, "      this.meta.asleep = false;", ""),
 ("a woken host is not watched again", RL, "    return woke ||", "    return false ||"),
 ("the table changes hands before the phone says yes", RL, '    this._send(win.sock, { t: "offer" });', '    this._send(win.sock, { t: "offer" });\n    this._handoff(win.sock, win);'),
 ("the question shows the checkpoint", RL, '    this._send(win.sock, { t: "offer" });', '    this._send(win.sock, { t: "offer", data: this.checkpoint() });'),
 ("a phone with no seat in the checkpoint may ask", RL, "      if (!this._hasSeat(p.seat)) {", "      if (false) {"),
 ("anything counts as a proof", RL, "    return seats.some((s) => same(s, proof));", "    return seats.length > 0;"),
 ("the seat list outlives its checkpoint", RL, "          const seats = Array.isArray(m.seats) ? m.seats : [];", "          if (!Array.isArray(m.seats)) break;\n          const seats = m.seats;"),
 ("the seat list outlives the session", RL, '    this.store.delete("seats");', ""),
 ("a yes after its time counts when the alarm is late", RL, "    if (this.now() - info.askedAt >= this.L.offerMs) this._answer", "    if (false) this._answer"),
 ("a phone that never answers blocks the takeover", RL, "        if (t - i.askedAt >= this.L.offerMs) this._answer", "        if (false) this._answer"),
 ("two phones are asked at once", RL, "    if (claims.length > 0 && asked === Infinity && !this._hostHere()", "    if (claims.length > 0 && !this._hostHere()"),
 ("a host that wakes up mid-question loses anyway", RL, '      else if (i.kind === "claim" || i.kind === "offered") this._answer(s, { t: "host_here" });', '      else if (i.kind === "claim") this._answer(s, { t: "host_here" });'),
 ("the weakest phone takes over", RL, "    if (best === null || c.score > best.score || (c.score === best.score && c.id < best.id)) best = c;", "    if (best === null || c.score < best.score) best = c;"),
 ("the old host key keeps working", RL, "    this.meta.hostKey = key;", ""),
 ("the session's end keeps the checkpoint", RL, '    this.store.delete("save");', ""),
 ("idle rooms never close", RL, "    if (t > idleAt && inside > 0) {", "    if (false) {"),
 ("checkpoints are kept forever", RL, "    const saveGone = m.savedAt === 0 || t - m.savedAt > this.L.saveKeepMs;", "    const saveGone = m.savedAt === 0;"),
 ("tables a day are not capped", RL, "    if (d.n >= this.perDay) return false;", ""),
 ("an open code can be taken over by init", RL, "    if (this.meta && !this._expired()) return false;", ""),
 # The bard (Dec 22)
 ("the server narrates the song (a new paid call)", P, '"ending_fallen", "side_note",\n]);', '"ending_fallen", "side_note", "song",\n]);'),
 ("the prompt doesn't say what the song does", P, '    "The bard\'s song only makes the others\' next attack more likely to hit: it never heals, harms, charms or summons.",', ""),
 ("the session's end closes a seat right behind its last view", RL, '          if (i.kind === "seat") this._answer(s, { t: "over" }, 4001);', "          if (false) {}"),
 ("nobody comes back for the seats that stay after the end", RL, "    if (!this.meta) return this._closeAnswered(t);", "    if (!this.meta) return null;"),
 ("a code with no table is an HTTP error no phone can read", S, '      if (!room) return ws.close(4004, "no such table");', "      if (!room) return socket.destroy();"),
 ("a dial that breaks off crashes the server", S, '      socket.on("error", () => {});', ""),
 # Vig's review of c9634a9 (Dec 22): who gets the promo, and what a name may excuse
 ("every provider gets the $70 promo", L, "  return provider === PROMO_PROVIDER && date", "  return date"),
 ("a ledger told nothing gets the promo", L, "  return provider === PROMO_PROVIDER && date", '  return (provider === PROMO_PROVIDER || provider === "") && date'),
 ("the Worker never says who it pays", W, ", provider: env.DM_PROVIDER, kind", ", kind"),
 ("the Worker always claims OpenAI", W, ", provider: env.DM_PROVIDER, kind", ', provider: "openai", kind'),
 ("the Node server never says who it pays", S, ", provider: provider.name, kind", ", kind"),
 ("an OpenAI ledger may pay Claude", S, '  if (ledger.provider !== "" && ledger.provider !== provider.name) throw', "  if (false) throw"),
 ("a name hides a made-up thing", P, "NOT_IN_ROOM.test(line) ||", "NOT_IN_ROOM.test(line.replaceAll(facts.who, " ")) ||"),
 ("a name hides a word the tone rules out", P, "|| banned.test(line)) continue;", "|| banned.test(line.replaceAll(facts.who, " "))) continue;"),
 # Vig's review of c5c9544 (Dec 22): numbers in other scripts
 # No secret in a URL (Dec 23): a host and a claim say who they are first
 ("a host is let in for knocking", RL, '    if (as !== "host" && as !== "claim") return this.attach(sock, { as });', '    if (as !== "claim") return this.attach(sock, { as, key: this.meta?.hostKey });'),
 ("the first message can change what a line dialed as", RL, "{ ...m, as: info.as }", "{ as: info.as, ...m }"),
 ("a line may skip saying who it is", RL, '    if (m?.t !== "who") {', "    if (!m) {"),
 ("a refused line is left hanging", RL, "    if (!res.ok) this._hangup(sock, res.code, res.why);\n    return true;", "    return true;"),
 ("a silent line stays open forever", RL, '      if (t - i.at >= this.L.knockMs) this._hangup(s, 4000, "said nothing");', "      if (false) {}"),
 ("a late key still opens the door", RL, "    if (this.now() - info.at >= this.L.knockMs) {", "    if (false) {"),
 ("silent lines past their time keep the door full", RL, "    this._closeSilent(this.now());", "    "),
 ("nobody looks again for a silent line", RL, "answeredNext, asked, knockNext);", "answeredNext, asked);"),
 ("anyone may hold any number of silent lines", RL, '    if (n >= this.L.knocks) return { ok: false, code: 4000, why: "busy" };', ""),
 ("a full door tells the host it is not the host", RL, 'code: 4000, why: "busy"', 'code: 4003, why: "busy"'),
 ("a host waking its table is swept away with the idle", RL, 'for (const [s, i] of [...this.socks]) if (i.kind !== "knock") this._hangup(s, 4002, "asleep");', 'for (const [s, i] of [...this.socks]) this._hangup(s, 4002, "asleep");'),
 ("a stranger's knock wakes a sleeping table", RL, 'for (const i of this.socks.values()) if (i.kind !== "knock") inside++;', "inside = this.socks.size;"),
 ("the mock does not say it is a mock", V, "      const text = `(mock) ${", "      const text = `${"),
]
TESTS = ['dm_server.test.mjs', 'ledger_restart.test.mjs', 'claude.test.mjs', 'openai.test.mjs', 'relay.test.mjs', 'bard.test.mjs', 'cap_provider.test.mjs']
WORKERS = 3                 # each in its own copy; CI has 4 cores and stops this job after 10 minutes


def run(d):
    """The tests in folder d: the names that failed, or a line saying why there is no result."""
    # TAP on every node version: newer ones default to another report this parser cannot read.
    # Its own process group: node runs each test file in a child, and a hung child left behind
    # would keep a whole core busy for the rest of the run. (An honest run takes about 3 s.)
    p = subprocess.Popen(["node", "--test", "--test-reporter=tap", *[os.path.join(d, t) for t in TESTS]],
                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, start_new_session=True)
    try:
        out = p.communicate(timeout=30)[0]
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        p.communicate()
        return ["(test run hung: counts as red)"]
    fails = [l[len("not ok "):].strip() for l in out.splitlines() if l.startswith("not ok ")]
    if not re.search(r"^# pass \d+", out, re.M) and not fails: fails = ["(no result line)"]
    return fails


def check(m):
    """Break one guard in a spare copy, run the tests, put it back. True when a test went red."""
    name, f, old, new = m
    d = spare.get()
    try:
        p = os.path.join(d, f); src = open(p).read()
        if src.count(old) != 1:
            return False, "SKIP (pattern count %d): %s" % (src.count(old), name)
        open(p, "w").write(src.replace(old, new))
        try:
            fails = run(d)
        finally:
            open(p, "w").write(src)
        return bool(fails), ("RED  " if fails else "STILL GREEN  ") + name + " -> " + "; ".join(f[:60] for f in fails)
    finally:
        spare.put(d)


base = run(R)
print("baseline:", "GREEN" if not base else base, flush=True)
bad = 0 if not base else 1
with tempfile.TemporaryDirectory() as tmp:
    spare = queue.Queue()
    for k in range(WORKERS):
        d = os.path.join(tmp, str(k), "server")
        shutil.copytree(R, d, symlinks=True, ignore=shutil.ignore_patterns("node_modules"))
        if os.path.isdir(os.path.join(R, "node_modules")):
            os.symlink(os.path.join(R, "node_modules"), os.path.join(d, "node_modules"))
        spare.put(d)
    with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
        for caught, line in pool.map(check, MUTS):
            print(line, flush=True)
            bad += not caught
    after = [run(os.path.join(tmp, str(k), "server")) for k in range(WORKERS)]
print("after restore:", "GREEN" if not any(after) else after)
bad += any(after)
print("SERVER MUTATIONS", "ALL CAUGHT (%d)" % len(MUTS) if not bad else "NOT CAUGHT: %d" % bad)
sys.exit(1 if bad else 0)
