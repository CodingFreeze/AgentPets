"use strict";
/* AgentPets Village — fish & bug encounter logic. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));
  const useRequire = typeof require === "function" && typeof module !== "undefined";
  const items = useRequire ? require("./village.items.js") : VG.items;

  function eligibleFish(loc, season, night) {
    return items.FISH.filter((f) =>
      f.loc === loc && items.inSeason(f, season) && items.inTime(f, night));
  }

  // Pick what bites. Returns a fish entry (never null for valid loc —
  // crucian carp / horse mackerel are year-round fallbacks).
  function pickFish(rand, loc, season, night) {
    const pool = eligibleFish(loc, season, night);
    if (pool.length === 0) return null;
    return rand.weighted(pool, (f) => f.weight);
  }

  // Bite timing: rarer fish give a shorter reaction window.
  function biteWindowMs(fish) {
    if (fish.weight <= 2) return 420;
    if (fish.weight <= 6) return 550;
    if (fish.weight <= 12) return 700;
    return 900;
  }

  function castWaitMs(rand) {
    return 900 + Math.floor(rand.next() * 4200);
  }

  function eligibleBugs(habitat, season, night) {
    return items.BUGS.filter((b) =>
      (habitat === null || b.habitat === habitat) &&
      items.inSeason(b, season) && items.inTime(b, night));
  }

  // What bug appears at a spawn point of the given habitat right now.
  function pickBug(rand, habitat, season, night) {
    const pool = eligibleBugs(habitat, season, night);
    if (pool.length === 0) return null;
    return rand.weighted(pool, (b) => b.weight);
  }

  // Catch chance with the net: rarer bugs are jumpier.
  function bugCatchChance(bug) {
    if (bug.weight <= 2) return 0.45;
    if (bug.weight <= 8) return 0.65;
    return 0.85;
  }

  // Digging a spot: mostly fossils, sometimes bells.
  function digResult(rand) {
    if (rand.chance(0.22)) {
      return { kind: "bells", amount: 100 * rand.int(3, 10) };
    }
    return { kind: "fossil", item: rand.pick(items.FOSSILS) };
  }

  const fishing = {
    eligibleFish, pickFish, biteWindowMs, castWaitMs,
    eligibleBugs, pickBug, bugCatchChance, digResult,
  };
  VG.fishing = fishing;
  if (typeof module !== "undefined" && module.exports) module.exports = fishing;
})();
