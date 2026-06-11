/* AgentPets Village 2 — JS host for the Burrow engine.
 *
 * The wasm module (built from Rust, zero imports) does ALL game logic and
 * fills a flat draw-command buffer each frame. This file is the entire
 * platform layer: it decodes the embedded wasm, forwards input + wall-clock
 * time, replays draw commands onto a canvas, synthesizes sound effects, and
 * persists saves to localStorage.
 */
"use strict";

const SAVE_KEY = "agentpets-village2-save";
const FLOATS_PER_CMD = 12;

// ---- boot -------------------------------------------------------------------

function decodeB64(b64) {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

const images = []; // sheet id -> Image
let wasm = null;
let canvas, g2d;
let textDecoder = new TextDecoder();
let muted = false;

function loadImages(onDone) {
  let left = SPRITE_SHEETS.length;
  SPRITE_SHEETS.forEach((src, i) => {
    const img = new Image();
    img.onload = img.onerror = () => {
      if (--left === 0) onDone();
    };
    img.src = src;
    images[i] = img;
  });
}

function writeBytesToWasm(bytes) {
  const ptr = wasm.vg_alloc(bytes.length);
  new Uint8Array(wasm.memory.buffer, ptr, bytes.length).set(bytes);
  return bytes.length;
}

function boot() {
  canvas = document.getElementById("game");
  g2d = canvas.getContext("2d");
  const resize = () => {
    canvas.width = window.innerWidth;
    canvas.height = window.innerHeight;
  };
  window.addEventListener("resize", resize);
  resize();

  const module = new WebAssembly.Module(decodeB64(WASM_B64));
  const instance = new WebAssembly.Instance(module, {});
  wasm = instance.exports;

  let saveLen = 0;
  try {
    const save = localStorage.getItem(SAVE_KEY);
    if (save) saveLen = writeBytesToWasm(new TextEncoder().encode(save));
  } catch (e) { /* storage unavailable */ }

  const seed = BigInt(Date.now());
  wasm.vg_init(Number(seed & 0xffffffffn), Number(seed >> 32n), saveLen);

  attachInput();
  loadImages(() => {
    document.getElementById("loading").remove();
    requestAnimationFrame(frame);
  });
}

// ---- input -------------------------------------------------------------------

// Codes must match burrow::input::Button::from_code.
const KEY_CODES = {
  ArrowUp: 1, ArrowDown: 2, ArrowLeft: 3, ArrowRight: 4,
  " ": 5, Enter: 5, Escape: 6, x: 6, Shift: 7,
  q: 8, i: 9, Tab: 9, j: 10, h: 11, Backspace: 12,
  w: 13, s: 14, a: 15, d: 16, e: 17,
};
const CAPTURE = new Set(["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", " ", "Tab", "Backspace"]);

function attachInput() {
  window.addEventListener("keydown", (e) => {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    if (CAPTURE.has(e.key)) e.preventDefault();
    unlockAudio();
    if (e.key === "`") {
      if (!e.repeat) {
        muted = !muted;
        toastHost(muted ? "🔇 sound off" : "🔊 sound on");
      }
      return;
    }
    if (e.repeat) return;
    const key = e.key.length === 1 ? e.key.toLowerCase() : e.key;
    const code = KEY_CODES[key];
    if (code) wasm.vg_key(code, 1);
    if (e.key.length === 1) wasm.vg_char(e.key.codePointAt(0));
  });
  window.addEventListener("keyup", (e) => {
    const key = e.key.length === 1 ? e.key.toLowerCase() : e.key;
    const code = KEY_CODES[key];
    if (code) wasm.vg_key(code, 0);
  });
  window.addEventListener("blur", () => {
    for (const code of new Set(Object.values(KEY_CODES))) wasm.vg_key(code, 0);
  });
}

// host-level toast (only used for the mute toggle)
let hostToastEl = null;
function toastHost(text) {
  if (!hostToastEl) {
    hostToastEl = document.createElement("div");
    hostToastEl.id = "host-toast";
    document.body.appendChild(hostToastEl);
  }
  hostToastEl.textContent = text;
  hostToastEl.style.opacity = "1";
  setTimeout(() => { hostToastEl.style.opacity = "0"; }, 1200);
}

// ---- frame loop -----------------------------------------------------------------

let lastT = 0;

function frame(t) {
  requestAnimationFrame(frame);
  const dt = Math.min(t - lastT || 16, 100);
  lastT = t;
  const now = new Date();
  const count = wasm.vg_frame(
    dt, canvas.width, canvas.height,
    now.getFullYear(), now.getMonth() + 1, now.getDate(),
    now.getHours(), now.getMinutes(), now.getSeconds(), now.getDay(),
  );
  // views must be rebuilt each frame: wasm memory may grow
  const mem = wasm.memory.buffer;
  const cmds = new Float32Array(mem, wasm.vg_cmds(), count * FLOATS_PER_CMD);
  const textBytes = new Uint8Array(mem, wasm.vg_text_ptr(), wasm.vg_text_len());
  replay(cmds, count, textBytes);

  const sfxCount = wasm.vg_sfx_len();
  if (sfxCount > 0) {
    const sfx = new Uint32Array(mem, wasm.vg_sfx_ptr(), sfxCount);
    for (let i = 0; i < sfxCount; i++) playSfx(sfx[i]);
  }

  const saveLen = wasm.vg_save_len();
  if (saveLen > 0) {
    const bytes = new Uint8Array(mem, wasm.vg_save_ptr(), saveLen);
    try {
      localStorage.setItem(SAVE_KEY, textDecoder.decode(bytes));
    } catch (e) { /* storage unavailable */ }
  }
}

function rgba(c, off) {
  const r = (c[off] * 255) | 0, g = (c[off + 1] * 255) | 0, b = (c[off + 2] * 255) | 0;
  return `rgba(${r},${g},${b},${c[off + 3]})`;
}

function replay(c, count, textBytes) {
  const g = g2d;
  g.imageSmoothingEnabled = false;
  g.clearRect(0, 0, canvas.width, canvas.height);
  for (let i = 0; i < count; i++) {
    const o = i * FLOATS_PER_CMD;
    const op = c[o];
    switch (op) {
      case 1: // rect
        g.fillStyle = rgba(c, o + 8);
        g.fillRect(c[o + 1], c[o + 2], c[o + 3], c[o + 4]);
        break;
      case 2: // rect stroke
        g.strokeStyle = rgba(c, o + 8);
        g.lineWidth = c[o + 5];
        g.strokeRect(c[o + 1], c[o + 2], c[o + 3], c[o + 4]);
        break;
      case 3: // ellipse
        g.fillStyle = rgba(c, o + 8);
        g.beginPath();
        g.ellipse(c[o + 1], c[o + 2], Math.max(c[o + 3], 0.1), Math.max(c[o + 4], 0.1), 0, 0, 6.2832);
        g.fill();
        break;
      case 4: // ellipse stroke
        g.strokeStyle = rgba(c, o + 8);
        g.lineWidth = c[o + 5];
        g.beginPath();
        g.ellipse(c[o + 1], c[o + 2], Math.max(c[o + 3], 0.1), Math.max(c[o + 4], 0.1), 0, 0, 6.2832);
        g.stroke();
        break;
      case 5: // line
        g.strokeStyle = rgba(c, o + 8);
        g.lineWidth = c[o + 5];
        g.beginPath();
        g.moveTo(c[o + 1], c[o + 2]);
        g.lineTo(c[o + 3], c[o + 4]);
        g.stroke();
        break;
      case 6: { // sprite: sheet, src_x, src_size, dx, dy, dsize, flip
        const img = images[c[o + 1] | 0];
        if (!img || !img.complete || img.naturalWidth === 0) break;
        const size = c[o + 6];
        const flip = c[o + 7] > 0.5;
        if (flip) {
          g.save();
          g.translate(c[o + 4] + size, c[o + 5]);
          g.scale(-1, 1);
          g.drawImage(img, c[o + 2], 0, c[o + 3], c[o + 3], 0, 0, size, size);
          g.restore();
        } else {
          g.drawImage(img, c[o + 2], 0, c[o + 3], c[o + 3], c[o + 4], c[o + 5], size, size);
        }
        break;
      }
      case 7: { // text: x, y, size, align, off, len, bold
        const off = c[o + 5] | 0;
        const len = c[o + 6] | 0;
        const str = textDecoder.decode(textBytes.subarray(off, off + len));
        g.fillStyle = rgba(c, o + 8);
        g.font = `${c[o + 7] > 0.5 ? "700" : "400"} ${c[o + 3]}px "Trebuchet MS", "Segoe UI", sans-serif`;
        g.textAlign = ["left", "center", "right"][c[o + 4] | 0] || "left";
        g.textBaseline = "middle";
        g.fillText(str, c[o + 1], c[o + 2]);
        break;
      }
      case 8: // triangle
        g.fillStyle = rgba(c, o + 8);
        g.beginPath();
        g.moveTo(c[o + 1], c[o + 2]);
        g.lineTo(c[o + 3], c[o + 4]);
        g.lineTo(c[o + 5], c[o + 6]);
        g.closePath();
        g.fill();
        break;
    }
  }
}

// ---- audio (same tiny synth as Village v1) -----------------------------------------

let actx = null;

function unlockAudio() {
  if (!actx) {
    const AC = window.AudioContext || window.webkitAudioContext;
    if (AC) actx = new AC();
  }
  if (actx && actx.state === "suspended") actx.resume();
}

function tone(freq, startIn, dur, type, vol) {
  if (!actx || muted) return;
  const t0 = actx.currentTime + (startIn || 0);
  const osc = actx.createOscillator();
  const gain = actx.createGain();
  osc.type = type || "square";
  osc.frequency.setValueAtTime(freq, t0);
  gain.gain.setValueAtTime(0, t0);
  gain.gain.linearRampToValueAtTime(vol || 0.08, t0 + 0.01);
  gain.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
  osc.connect(gain).connect(actx.destination);
  osc.start(t0);
  osc.stop(t0 + dur + 0.05);
}

// Ids must match burrow::audio::Sfx.
const SFX = {
  1: () => tone(520, 0, 0.06, "square", 0.05), // talk
  2: () => { tone(660, 0, 0.07, "triangle", 0.09); tone(990, 0.07, 0.09, "triangle", 0.09); }, // pickup
  3: () => tone(220, 0, 0.1, "sawtooth", 0.05), // shake
  4: () => { tone(300, 0, 0.12, "sine", 0.1); tone(180, 0.05, 0.18, "sine", 0.08); }, // splash
  5: () => tone(880, 0, 0.09, "square", 0.12), // bite
  6: () => { tone(523, 0, 0.1, "triangle", 0.1); tone(659, 0.1, 0.1, "triangle", 0.1); tone(784, 0.2, 0.18, "triangle", 0.1); }, // catch
  7: () => { tone(330, 0, 0.12, "sawtooth", 0.07); tone(220, 0.12, 0.2, "sawtooth", 0.07); }, // miss
  8: () => tone(150, 0, 0.1, "sawtooth", 0.09), // dig
  9: () => { tone(987, 0, 0.07, "triangle", 0.08); tone(1318, 0.07, 0.12, "triangle", 0.08); }, // bells
  10: () => { tone(740, 0, 0.08, "square", 0.07); tone(988, 0.08, 0.1, "square", 0.07); }, // buy
  11: () => tone(196, 0, 0.18, "square", 0.08), // error
  12: () => { tone(392, 0, 0.08, "triangle", 0.08); tone(294, 0.08, 0.1, "triangle", 0.08); }, // door
  13: () => { [523, 659, 784, 1047].forEach((f, i) => tone(f, i * 0.11, 0.14, "triangle", 0.1)); tone(1319, 0.46, 0.3, "triangle", 0.1); }, // fanfare
  14: () => { tone(440, 0, 0.08, "triangle", 0.08); tone(587, 0.08, 0.12, "triangle", 0.08); }, // plant
  15: () => { tone(180, 0, 0.07, "square", 0.1); tone(120, 0.05, 0.08, "square", 0.08); }, // chop
  16: () => tone(330, 0, 0.07, "square", 0.08), // stamp
};

function playSfx(id) {
  const fn = SFX[id];
  if (fn) fn();
}

document.addEventListener("DOMContentLoaded", boot);
