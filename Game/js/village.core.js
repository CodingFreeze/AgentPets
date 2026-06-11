"use strict";
/* AgentPets Village — core utilities: seeded RNG + math helpers.
 * Loads as a classic <script> in the browser (namespace VG) and as a
 * CommonJS module under Node for unit tests. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));

  // xmur3 string hash -> 32-bit seed
  function hashSeed(str) {
    let h = 1779033703 ^ str.length;
    for (let i = 0; i < str.length; i++) {
      h = Math.imul(h ^ str.charCodeAt(i), 3432918353);
      h = (h << 13) | (h >>> 19);
    }
    h = Math.imul(h ^ (h >>> 16), 2246822507);
    h = Math.imul(h ^ (h >>> 13), 3266489909);
    return (h ^= h >>> 16) >>> 0;
  }

  // mulberry32 PRNG
  function Rand(seed) {
    this.s = typeof seed === "string" ? hashSeed(seed) : (seed >>> 0);
  }
  Rand.prototype.next = function () {
    let t = (this.s += 0x6D2B79F5);
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  Rand.prototype.int = function (min, max) { // inclusive
    return min + Math.floor(this.next() * (max - min + 1));
  };
  Rand.prototype.pick = function (arr) {
    return arr[Math.floor(this.next() * arr.length)];
  };
  Rand.prototype.chance = function (p) { return this.next() < p; };
  Rand.prototype.shuffle = function (arr) {
    const a = arr.slice();
    for (let i = a.length - 1; i > 0; i--) {
      const j = Math.floor(this.next() * (i + 1));
      const t = a[i]; a[i] = a[j]; a[j] = t;
    }
    return a;
  };
  Rand.prototype.weighted = function (entries, weightOf) {
    let total = 0;
    for (const e of entries) total += weightOf(e);
    if (total <= 0) return null;
    let roll = this.next() * total;
    for (const e of entries) {
      roll -= weightOf(e);
      if (roll <= 0) return e;
    }
    return entries[entries.length - 1];
  };

  const core = {
    hashSeed,
    Rand,
    clamp: (v, lo, hi) => (v < lo ? lo : v > hi ? hi : v),
    lerp: (a, b, t) => a + (b - a) * t,
    dist: (x1, y1, x2, y2) => Math.hypot(x2 - x1, y2 - y1),
    // Deterministic per-tile hash for procedural texture detail
    tileHash: (x, y, salt) => {
      let h = Math.imul(x | 0, 374761393) + Math.imul(y | 0, 668265263) + Math.imul(salt | 0, 2147483647 ^ 374761);
      h = Math.imul(h ^ (h >>> 13), 1274126177);
      return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
    },
    DIRS: { down: [0, 1], up: [0, -1], left: [-1, 0], right: [1, 0] },
  };

  VG.core = core;
  if (typeof module !== "undefined" && module.exports) module.exports = core;
})();
