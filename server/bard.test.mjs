// Run: node --test server/bard.test.mjs
// The fifth hero (Duff, Dec 21 2026: "Add a fifth"): the robot DM can name the bard and narrate his
// song, but can't give the song (or anyone) a power the rules don't have.
import test from "node:test";
import assert from "node:assert/strict";
import { readRequest, buildPrompt, cleanLines, BEATS } from "./lib/prompt.mjs";

const songReq = () => readRequest({ table: "abc234", beat: "song", persona: "torch", ctx: { who: "Bo", target: "the party" } });

test("the song is a beat the phone may send", () => {
  assert.ok(BEATS.has("song"));
  const r = songReq();
  assert.equal(r.ok, true);
  const p = buildPrompt(r);
  assert.match(p.user, /Bo the bard played a rousing song for the party/);
});

test("every prompt names the five heroes and says the song only helps the next attack", () => {
  for (const beat of ["opening", "pc_hit", "song"]) {
    const p = buildPrompt(readRequest({ table: "abc234", beat, persona: "host", ctx: { who: "Bo", target: "Skeleton", dmg: 3 } }));
    assert.match(p.system, /knight, a mage, a rogue, a barbarian or a bard/);
    assert.match(p.system, /song only makes the others' next attack more likely to hit/);
    assert.match(p.system, /None has spells or powers/);
  }
});

test("a song line that gives the song a power is dropped; a plain one is kept", () => {
  const facts = songReq().facts;
  const kept = cleanLines("Bo strums. The party grips tighter.\nThe song heals every wound.", facts, 2, "spooky", "song");
  assert.deepEqual(kept, ["Bo strums. The party grips tighter."]);
  assert.deepEqual(cleanLines("A spell rides the melody.\nMagic fills the room.", facts, 2, "spooky", "song"), []);
});

test("the lute is the bard's own gear, not a made-up item", () => {
  assert.deepEqual(cleanLines("Bo's lute echoes off the stone.", songReq().facts, 2, "spooky", "song"), ["Bo's lute echoes off the stone."]);
});
