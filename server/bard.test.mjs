// Run: node --test server/bard.test.mjs
// The fifth hero (Duff, Dec 21 2026: "Add a fifth"). The robot DM can name the bard, is told the
// song only helps the next attack, and is never asked to narrate the song itself: the phone tells
// the song from its built-in lines, so the bard adds no paid call (Codex review of PR #5).
import test from "node:test";
import assert from "node:assert/strict";
import { readRequest, buildPrompt, BEATS } from "./lib/prompt.mjs";

test("the song is not a beat the server narrates (no new paid call)", () => {
  assert.equal(BEATS.has("song"), false);
  const r = readRequest({ table: "abc234", beat: "song", persona: "torch", ctx: { who: "Bo", target: "the party" } });
  assert.equal(r.ok, false);
});

test("every prompt names the five heroes and says the song only helps the next attack", () => {
  for (const beat of ["opening", "pc_hit", "fight_won"]) {
    const p = buildPrompt(readRequest({ table: "abc234", beat, persona: "host", ctx: { who: "Bo", target: "Skeleton", dmg: 3 } }));
    assert.match(p.system, /knight, a mage, a rogue, a barbarian or a bard/);
    assert.match(p.system, /song only makes the others' next attack more likely to hit/);
    assert.match(p.system, /None has spells or powers/);
  }
});
