#!/usr/bin/env python3
"""Proves the robot-DM server tests bite: breaks one guard at a time, runs `node --test`, expects
red, then puts the file back. Same idea as tools/mutation_check.py, for server/.
Usage: python3 server/mutation_check.py   (needs node 20+; about 30 s)
Last line: SERVER MUTATIONS ALL CAUGHT (N)  or  SERVER MUTATIONS NOT CAUGHT: k.
Never run it with unsaved edits: it rewrites each file and restores it from memory."""
import os, re, subprocess, sys
R = os.path.dirname(os.path.abspath(__file__))
L, P, V, S, W = "lib/ledger.mjs", "lib/prompt.mjs", "lib/providers.mjs", "dm_server.mjs", "worker.mjs"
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
 ("the mock does not say it is a mock", V, "      const text = `(mock) ${", "      const text = `${"),
]
def run():
    try:
        # TAP on every node version: newer ones default to another report this parser cannot read.
        out = subprocess.run(["node", "--test", "--test-reporter=tap", os.path.join(R, "dm_server.test.mjs"), os.path.join(R, "ledger_restart.test.mjs"), os.path.join(R, "claude.test.mjs"), os.path.join(R, "openai.test.mjs"), os.path.join(R, "cap_provider.test.mjs")], capture_output=True, text=True, timeout=120).stdout
    except subprocess.TimeoutExpired:
        return ["(test run hung: counts as red)"]
    fails = [l[len("not ok "):].strip() for l in out.splitlines() if l.startswith("not ok ")]
    if not re.search(r"^# pass \d+", out, re.M) and not fails: fails = ["(no result line)"]
    return fails
base = run()
print("baseline:", "GREEN" if not base else base)
bad = 0 if not base else 1
for name, f, old, new in MUTS:
    p = os.path.join(R, f); src = open(p).read()
    if src.count(old) != 1:
        print("SKIP (pattern count %d): %s" % (src.count(old), name)); bad += 1; continue
    open(p, "w").write(src.replace(old, new))
    try:
        fails = run()
    finally:
        open(p, "w").write(src)
    print(("RED  " if fails else "STILL GREEN  ") + name + " -> " + "; ".join(f[:60] for f in fails))
    if not fails: bad += 1
print("after restore:", "GREEN" if not run() else "NOT GREEN")
print("SERVER MUTATIONS", "ALL CAUGHT (%d)" % len(MUTS) if not bad else "NOT CAUGHT: %d" % bad)
sys.exit(1 if bad else 0)
