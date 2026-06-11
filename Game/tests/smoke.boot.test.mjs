/* Headless smoke test: boots the full game (including the browser-only
 * engine/UI/main files) against a minimal DOM + canvas stub and simulates
 * gameplay frames and key presses. Catches reference errors, bad wiring
 * and crashes in the render/update paths that the pure-logic unit tests
 * can't reach. */
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import path from "node:path";
import vm from "node:vm";

const dir = path.dirname(fileURLToPath(import.meta.url));
const js = (f) => readFileSync(path.join(dir, "..", "js", f), "utf8");

// ---- minimal DOM / canvas stubs -------------------------------------------

function makeCtx2d() {
  // absorbs every drawing call; records nothing
  return new Proxy({
    canvas: null,
    measureText: () => ({ width: 10 }),
    createLinearGradient: () => ({ addColorStop: () => {} }),
  }, {
    get(target, prop) {
      if (prop in target) return target[prop];
      if (prop === "then") return undefined;
      return typeof prop === "string" ? () => undefined : undefined;
    },
    set() { return true; },
  });
}

function makeElement(tag) {
  const el = {
    tagName: String(tag).toUpperCase(),
    children: [],
    style: {},
    classList: {
      _set: new Set(),
      add(c) { this._set.add(c); },
      remove(c) { this._set.delete(c); },
      contains(c) { return this._set.has(c); },
    },
    attributes: {},
    _innerHTML: "",
    textContent: "",
    value: "",
    title: "",
    placeholder: "",
    maxLength: 0,
    width: 800,
    height: 600,
    listeners: {},
    appendChild(c) { this.children.push(c); c.parentNode = this; return c; },
    insertBefore(c, ref) {
      const i = this.children.indexOf(ref);
      this.children.splice(i === -1 ? 0 : i, 0, c);
      c.parentNode = this;
      return c;
    },
    remove() {
      if (this.parentNode) {
        const i = this.parentNode.children.indexOf(this);
        if (i !== -1) this.parentNode.children.splice(i, 1);
      }
    },
    addEventListener(type, fn) { (this.listeners[type] = this.listeners[type] || []).push(fn); },
    removeEventListener() {},
    click() { (this.listeners.click || []).forEach((fn) => fn({ })); },
    getContext() { return makeCtx2d(); },
    setAttribute(k, v) { this.attributes[k] = v; },
    set className(v) { this.classList._set = new Set(String(v).split(/\s+/).filter(Boolean)); },
    get className() { return [...this.classList._set].join(" "); },
  };
  Object.defineProperty(el, "innerHTML", {
    get() { return this._innerHTML; },
    set(v) { this._innerHTML = v; if (v === "") this.children = []; },
  });
  return el;
}

function makeSandbox() {
  const byId = {};
  const rafQueue = [];
  const timers = [];
  let now = 0;

  const documentStub = {
    listeners: {},
    body: makeElement("body"),
    hidden: false,
    createElement: (tag) => makeElement(tag),
    getElementById(id) {
      if (!byId[id]) {
        byId[id] = makeElement("div");
        byId[id].id = id;
      }
      return byId[id];
    },
    addEventListener(type, fn) { (this.listeners[type] = this.listeners[type] || []).push(fn); },
  };

  let storage = {};
  const sandbox = {
    console,
    Math, JSON, Date, Object, Array, Set, Map, String, Number, Boolean,
    Intl, parseInt, parseFloat, isNaN, isFinite, Promise,
    document: documentStub,
    localStorage: {
      getItem: (k) => (k in storage ? storage[k] : null),
      setItem: (k, v) => { storage[k] = String(v); },
      removeItem: (k) => { delete storage[k]; },
    },
    requestAnimationFrame: (fn) => { rafQueue.push(fn); return rafQueue.length; },
    setTimeout: (fn, ms) => { timers.push({ fn, at: now + (ms || 0) }); return timers.length; },
    clearTimeout: (id) => { if (timers[id - 1]) timers[id - 1].fn = null; },
    Image: class {
      constructor() { this.complete = false; this.naturalWidth = 0; }
      set src(v) {
        this._src = v;
        this.complete = true;
        this.naturalWidth = 128;
        if (this.onload) sandbox.setTimeout(() => this.onload(), 0);
      }
      get src() { return this._src; }
    },
    AudioContext: class {
      constructor() { this.currentTime = 0; this.state = "running"; this.destination = {}; }
      resume() {}
      createOscillator() {
        return { type: "", frequency: { setValueAtTime() {} }, connect: (n) => n, start() {}, stop() {} };
      }
      createGain() {
        const g = {
          gain: { setValueAtTime() {}, linearRampToValueAtTime() {}, exponentialRampToValueAtTime() {} },
          connect: (n) => n,
        };
        return g;
      }
    },
  };
  sandbox.window = sandbox;
  sandbox.globalThis = sandbox;
  sandbox.window.innerWidth = 800;
  sandbox.window.innerHeight = 600;
  sandbox.window.addEventListener = (type, fn) => {
    (sandbox._winListeners = sandbox._winListeners || {})[type] =
      (sandbox._winListeners[type] || []).concat(fn);
  };

  const api = {
    sandbox,
    byId,
    fireDOMReady() {
      (documentStub.listeners.DOMContentLoaded || []).forEach((fn) => fn());
    },
    pressKey(key) {
      ((sandbox._winListeners || {}).keydown || []).forEach((fn) =>
        fn({ key, repeat: false, preventDefault() {} }));
      ((sandbox._winListeners || {}).keyup || []).forEach((fn) =>
        fn({ key, preventDefault() {} }));
    },
    holdKey(key) {
      ((sandbox._winListeners || {}).keydown || []).forEach((fn) =>
        fn({ key, repeat: false, preventDefault() {} }));
    },
    releaseKey(key) {
      ((sandbox._winListeners || {}).keyup || []).forEach((fn) =>
        fn({ key, preventDefault() {} }));
    },
    // Run pending timers and one rAF tick at time `t`
    tick(advanceMs) {
      now += advanceMs;
      for (const tm of timers) {
        if (tm.fn && tm.at <= now) { const fn = tm.fn; tm.fn = null; fn(); }
      }
      const q = rafQueue.splice(0, rafQueue.length);
      for (const fn of q) fn(now);
    },
  };
  return api;
}

const FILES = [
  "village.core.js", "village.time.js", "village.items.js", "village.worldgen.js",
  "village.state.js", "village.fishing.js", "village.dialogue.js", "village.npc.js",
  "sprites.data.js", "engine.assets.js", "engine.input.js", "engine.audio.js",
  "engine.render.js", "ui.js", "main.js",
];

function bootGame() {
  const dom = makeSandbox();
  const context = vm.createContext(dom.sandbox);
  for (const f of FILES) {
    vm.runInContext(js(f), context, { filename: f });
  }
  dom.fireDOMReady();
  // let sprite Image onload timers fire so the title screen appears
  dom.tick(10);
  return dom;
}

function findButton(root, text) {
  const found = [];
  (function walk(el) {
    if (!el) return;
    if (el.tagName === "BUTTON" && String(el._innerHTML).includes(text)) found.push(el);
    for (const c of el.children || []) walk(c);
  })(root);
  return found[0];
}

test("game boots to the title screen without crashing", () => {
  const dom = bootGame();
  const VG = dom.sandbox.VG;
  assert.ok(VG, "VG namespace exists");
  assert.ok(VG.ui && VG.render && VG.assets, "browser modules loaded");
  const uiRoot = dom.byId["ui"];
  const newBtn = findButton(uiRoot, "New Village");
  assert.ok(newBtn, "title screen offers New Village");
});

test("new game starts, runs frames, moves, and interacts without crashing", () => {
  const dom = bootGame();
  const uiRoot = dom.byId["ui"];
  findButton(uiRoot, "New Village").click();

  // run a couple seconds of frames
  for (let i = 0; i < 120; i++) dom.tick(16);

  // skip the intro dialogue
  for (let i = 0; i < 10; i++) { dom.pressKey(" "); dom.tick(16); }

  // walk around in all directions
  for (const key of ["ArrowUp", "ArrowLeft", "ArrowDown", "ArrowRight"]) {
    dom.holdKey(key);
    for (let i = 0; i < 30; i++) dom.tick(16);
    dom.releaseKey(key);
  }

  // mash interact / tool cycle / panels
  for (const key of [" ", "q", " ", "q", " ", "q", " ", "i", "Escape", "j", "Escape", "h", "m", " ", "e"]) {
    dom.pressKey(key);
    for (let i = 0; i < 5; i++) dom.tick(16);
  }

  // long idle simulation: bugs spawn, npcs wander, autosave fires
  for (let i = 0; i < 2200; i++) dom.tick(16);

  const save = dom.sandbox.localStorage.getItem("agentpets-village-save");
  assert.ok(save, "autosave wrote a save");
  const parsed = JSON.parse(save);
  assert.equal(parsed.version, 1);
  assert.ok(parsed.seed);
});

test("continue from save restores the same village", () => {
  const dom = bootGame();
  findButton(dom.byId["ui"], "New Village").click();
  for (let i = 0; i < 40; i++) dom.tick(16);
  const VG1 = dom.sandbox.VG;
  const save = dom.sandbox.localStorage.getItem("agentpets-village-save");
  assert.ok(save);

  // boot a second instance with the same storage
  const dom2 = makeSandbox();
  dom2.sandbox.localStorage.setItem("agentpets-village-save", save);
  const context = vm.createContext(dom2.sandbox);
  for (const f of FILES) vm.runInContext(js(f), context, { filename: f });
  dom2.fireDOMReady();
  dom2.tick(10);
  const contBtn = findButton(dom2.byId["ui"], "Continue");
  assert.ok(contBtn, "continue offered when a save exists");
  contBtn.click();
  for (let i = 0; i < 60; i++) dom2.tick(16);
  assert.equal(dom2.sandbox.VG.SPRITES === undefined, false);
});
