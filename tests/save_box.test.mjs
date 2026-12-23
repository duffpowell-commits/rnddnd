// The browser's own save store (BOX_JS in scripts/save_game.gd), driven with a stand-in IndexedDB whose
// answers only come on later turns. Run: node --test tests/save_box.test.mjs
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";

const source = fs.readFileSync(new URL("../scripts/save_game.gd", import.meta.url), "utf8")
  .split('const BOX_JS := """')[1].split('"""')[0];
const turn = () => new Promise((r) => setTimeout(r, 0));
const turns = async (n = 30) => { for (let i = 0; i < n; i++) await turn(); };

/** disk: what is really stored. aborts: how many of the next writes the browser turns down. */
function open(disk, { aborts = 0, refuse = false } = {}) {
  const log = [];
  const state = { aborts };
  const db = {
    transaction(_store, mode, options) {
      const t = { error: new Error("no space") };
      let doing = null;
      t.objectStore = () => ({
        put(text, name) { doing = { text, name }; log.push(["put", name, text, mode, options.durability]); },
        openCursor() {
          const cur = {};
          const names = Object.keys(disk);
          const step = (i) => setTimeout(() => {
            cur.result = i < names.length ? { key: names[i], value: disk[names[i]], continue: () => step(i + 1) } : null;
            cur.onsuccess();
          }, 0);
          step(0);
          return cur;
        },
      });
      t.commit = () => {
        log.push(["commit"]);
        const lost = state.aborts > 0;
        if (lost) state.aborts -= 1;
        else disk[doing.name] = doing.text;
        setTimeout(() => (lost ? t.onabort() : t.oncomplete()), 0);
      };
      return t;
    },
  };
  const warnings = [];
  const window = {};
  const indexedDB = { open() {
    if (refuse) throw new Error("private mode");
    const ask = {};
    setTimeout(() => { ask.result = db; ask.onsuccess(); }, 0);
    return ask;
  } };
  new Function("window", "location", "indexedDB", "console", source)(window, { pathname: "/game" }, indexedDB, { warn: (m) => warnings.push(m) });
  return { box: window.rndSaveBox, log, warnings, state };
}

test("a save and its commit leave in the same turn, before the browser answers anything", async () => {
  const disk = { "run.json": '{"_seq":4}' };
  const { box, log } = open(disk);
  assert.equal(box.how(), "opening");
  assert.equal(box.put("run.json", "too early"), false, "not open yet: the file has to do");
  await turns();
  assert.equal(box.how(), "ready");
  assert.equal(box.text("run.json"), '{"_seq":4}');
  assert.equal(box.seq("run.json"), 4);
  assert.equal(box.seq("none"), 0);
  assert.equal(box.put("run.json", "new"), true);
  assert.deepEqual(log, [["put", "run.json", "new", "readwrite", "strict"], ["commit"]]);
  assert.equal(box.stored("run.json"), "wait", "taken is not stored");
  await turns();
  assert.equal(box.stored("run.json"), "yes");
});

test("an aborted write is sent again until it is stored", async () => {
  const disk = {};
  const { box, warnings } = open(disk, { aborts: 3 });
  await turns();
  box.put("run.json", "clear note");
  await turns();
  assert.equal(disk["run.json"], "clear note");
  assert.equal(box.stored("run.json"), "yes");
  assert.deepEqual(warnings, []);
});

test("a browser that never takes it: said so once, and the next save tries afresh", async () => {
  const disk = { "run.json": "old" };
  const { box, warnings, state } = open(disk, { aborts: 6 });
  await turns();
  box.put("run.json", "a");
  await turns();
  assert.equal(box.stored("run.json"), "no");
  assert.equal(disk["run.json"], "old");
  assert.equal(warnings.length, 1);
  state.aborts = 0;
  box.put("run.json", "b");
  await turns();
  assert.deepEqual([disk["run.json"], box.stored("run.json")], ["b", "yes"]);
});

test("an aborted older save never comes back over a newer one", async () => {
  const disk = {};
  const { box, log } = open(disk, { aborts: 1 });
  await turns();
  box.put("run.json", "a");
  box.put("run.json", "b");
  await turns();
  assert.equal(disk["run.json"], "b");
  assert.deepEqual(log.filter((l) => l[0] === "put").map((l) => l[2]), ["a", "b"], "a is not sent again");
});

test("a browser with no store at all: every answer is a plain no", async () => {
  const { box } = open({}, { refuse: true });
  assert.equal(box.how(), "off");
  assert.equal(box.put("run.json", "a"), false);
  assert.equal(box.stored("run.json"), "no");
  assert.equal(box.text("run.json"), "");
});
