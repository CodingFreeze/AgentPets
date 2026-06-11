/* Headless smoke test for the SHIPPED wasm module.
 *
 * Because the Burrow ABI has zero imports, plain Node can instantiate the
 * exact binary the browser runs and drive whole play sessions: title →
 * new game → thousands of frames of walking, interacting, menus, day
 * rollover and save/restore — asserting the module never traps and keeps
 * emitting draw commands. Run `Game2/build.sh` (or cargo build) first.
 */
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync, existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import path from "node:path";

const dir = path.dirname(fileURLToPath(import.meta.url));
const REL = ["wasm32-unknown-unknown", "release", "village2.wasm"];
// The target dir can be redirected by CARGO_TARGET_DIR, so check that first,
// then fall back to the default in-tree location.
const WASM_CANDIDATES = [
  process.env.CARGO_TARGET_DIR && path.join(process.env.CARGO_TARGET_DIR, ...REL),
  path.join(dir, "..", "target", ...REL),
].filter(Boolean);
const WASM_PATH = WASM_CANDIDATES.find(existsSync) ?? WASM_CANDIDATES.at(-1);

function loadWasm() {
  assert.ok(existsSync(WASM_PATH), `missing village2.wasm (looked in ${WASM_CANDIDATES.join(", ")}) — run Game2/build.sh first`);
  const module = new WebAssembly.Module(readFileSync(WASM_PATH));
  assert.equal(WebAssembly.Module.imports(module).length, 0, "zero-import ABI");
  return new WebAssembly.Instance(module, {}).exports;
}

class Harness {
  constructor(save = null, seed = 12345n) {
    this.wasm = loadWasm();
    this.clock = { year: 2026, month: 6, day: 11, hour: 10, minute: 0, second: 0, weekday: 4 };
    this.lastSave = null;
    let saveLen = 0;
    if (save) {
      const bytes = new TextEncoder().encode(save);
      const ptr = this.wasm.vg_alloc(bytes.length);
      new Uint8Array(this.wasm.memory.buffer, ptr, bytes.length).set(bytes);
      saveLen = bytes.length;
    }
    this.wasm.vg_init(Number(seed & 0xffffffffn), Number(seed >> 32n), saveLen);
  }

  frame(dt = 16) {
    const c = this.clock;
    const count = this.wasm.vg_frame(dt, 1280, 800, c.year, c.month, c.day, c.hour, c.minute, c.second, c.weekday);
    const saveLen = this.wasm.vg_save_len();
    if (saveLen > 0) {
      const bytes = new Uint8Array(this.wasm.memory.buffer, this.wasm.vg_save_ptr(), saveLen);
      this.lastSave = new TextDecoder().decode(bytes);
    }
    return count;
  }

  frames(n, dt = 16) {
    let last = 0;
    for (let i = 0; i < n; i++) last = this.frame(dt);
    return last;
  }

  press(code) {
    this.wasm.vg_key(code, 1);
    this.frame();
    this.wasm.vg_key(code, 0);
  }

  type(text) {
    for (const ch of text) {
      this.wasm.vg_char(ch.codePointAt(0));
    }
    this.frame();
  }

  hold(code) { this.wasm.vg_key(code, 1); }
  release(code) { this.wasm.vg_key(code, 0); }

  // Title with no save: rows are name, village, species, start.
  startNewGame(name = "Tess") {
    this.frame();
    this.type(name);
    this.press(2); // down → village
    this.press(2); // down → species
    this.press(4); // right → next species (exercises the picker)
    this.press(2); // down → start
    this.press(5); // A → start!
    this.frames(5);
  }

  saveObj() {
    return this.lastSave ? JSON.parse(this.lastSave) : null;
  }
}

const KEYS = { up: 1, down: 2, left: 3, right: 4, a: 5, b: 6, run: 7, tool: 8, pockets: 9, journal: 10, help: 11 };

test("boots to a drawing title screen", () => {
  const h = new Harness();
  const count = h.frame();
  assert.ok(count > 10, `title draws (${count} cmds)`);
});

test("full session: new game, dialogue, walking, menus, tools", () => {
  const h = new Harness();
  h.startNewGame("Mira");
  const save0 = h.saveObj();
  assert.ok(save0, "starting a game saves immediately");
  assert.equal(save0.version, 2);
  assert.equal(save0.name, "Mira");
  assert.ok(save0.daily.key === "2026-06-11");
  assert.ok(["clear", "rain", "snow"].includes(save0.daily.weather));

  // intro dialogue: advance through (A presses; typewriter double-taps)
  for (let i = 0; i < 16; i++) h.press(KEYS.a);
  // walk in all four directions
  for (const dirKey of [KEYS.up, KEYS.left, KEYS.down, KEYS.right]) {
    h.hold(dirKey);
    h.frames(40);
    h.release(dirKey);
  }
  // sprint
  h.hold(KEYS.run);
  h.hold(KEYS.right);
  h.frames(40);
  h.release(KEYS.right);
  h.release(KEYS.run);
  // tool cycling
  for (let i = 0; i < 5; i++) h.press(KEYS.tool);
  // menus open/close
  h.press(KEYS.pockets);
  h.press(KEYS.down);
  h.press(KEYS.right);
  h.press(KEYS.b);
  h.press(KEYS.journal);
  h.press(KEYS.right);
  h.press(KEYS.right);
  h.press(KEYS.b);
  h.press(KEYS.help);
  h.press(KEYS.b);
  // mash interact while wandering
  for (let i = 0; i < 30; i++) {
    h.press(KEYS.a);
    h.frames(6);
    h.press(i % 2 === 0 ? KEYS.down : KEYS.left);
  }
  const count = h.frame();
  assert.ok(count > 100, `village scene draws richly (${count} cmds)`);
});

test("long idle simulation across day/night with NPC schedules", () => {
  const h = new Harness();
  h.startNewGame();
  for (let i = 0; i < 16; i++) h.press(KEYS.a);
  // simulate the same wall-clock minute advancing through a full day
  for (let hour = 0; hour < 24; hour += 2) {
    h.clock.hour = hour;
    const count = h.frames(120);
    assert.ok(count > 10, `draws at ${hour}:00 (${count})`);
  }
  // Saturday concert hour
  h.clock.weekday = 6;
  h.clock.hour = 20;
  h.frames(200);
  assert.ok(h.frame() > 10, "concert evening draws");
});

test("day rollover refreshes dailies and saves", () => {
  const h = new Harness();
  h.startNewGame();
  for (let i = 0; i < 16; i++) h.press(KEYS.a);
  h.frames(700); // pass the autosave interval
  const before = h.saveObj();
  assert.equal(before.daily.key, "2026-06-11");
  h.clock.day = 12;
  h.frames(3);
  const after = h.saveObj();
  assert.equal(after.daily.key, "2026-06-12", "daily state rolled");
  assert.ok(Array.isArray(after.daily.digSpots) && after.daily.digSpots.length > 0);
});

test("save → reload → continue restores the village", () => {
  const h1 = new Harness();
  h1.startNewGame("Echo");
  for (let i = 0; i < 16; i++) h1.press(KEYS.a);
  h1.hold(KEYS.up);
  h1.frames(50);
  h1.release(KEYS.up);
  h1.frames(700); // autosave
  const save = h1.lastSave;
  assert.ok(save);
  const parsed = JSON.parse(save);

  // second boot with the save: title gains a Continue row at focus 0
  const h2 = new Harness(save, 999n);
  h2.frame();
  h2.press(KEYS.a); // A on Continue
  h2.frames(700);
  const restored = h2.saveObj();
  assert.equal(restored.name, "Echo");
  assert.equal(restored.seed, parsed.seed, "same village");
  assert.ok(Math.abs(restored.x - parsed.x) < 2, "position survives");
});

test("garbage save is rejected gracefully (fresh title)", () => {
  const h = new Harness("{not json", 7n);
  const count = h.frame();
  assert.ok(count > 10, "title still draws");
  // no continue row: down x3 reaches start; A starts a new game
  h.startNewGame("Redo");
  assert.equal(h.saveObj().name, "Redo");
});

test("60 seconds of chaos input never traps", () => {
  const h = new Harness();
  h.startNewGame();
  const codes = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 14, 15, 16, 17];
  let x = 88172645463325252n;
  const rnd = () => {
    x ^= x << 13n; x ^= x >> 7n; x ^= x << 17n; x &= 0xffffffffffffffffn;
    return Number(x % 1000n) / 1000;
  };
  for (let i = 0; i < 3600; i++) {
    if (rnd() < 0.2) h.wasm.vg_key(codes[(rnd() * codes.length) | 0], 1);
    if (rnd() < 0.2) h.wasm.vg_key(codes[(rnd() * codes.length) | 0], 0);
    if (rnd() < 0.05) h.wasm.vg_char(97 + ((rnd() * 26) | 0));
    if (rnd() < 0.01) h.clock.hour = (rnd() * 24) | 0;
    h.frame();
  }
  assert.ok(h.frame() > 0, "still alive after chaos");
});
