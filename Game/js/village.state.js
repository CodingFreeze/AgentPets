"use strict";
/* AgentPets Village — game state: inventory, bells, loans, collections,
 * daily refresh and save serialization. Pure logic, no DOM. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));
  const useRequire = typeof require === "function" && typeof module !== "undefined";
  const core = useRequire ? require("./village.core.js") : VG.core;
  const items = useRequire ? require("./village.items.js") : VG.items;
  const worldgen = useRequire ? require("./village.worldgen.js") : VG.worldgen;

  const SAVE_VERSION = 1;
  const POCKET_SLOTS = 20;
  // Loan tiers, in bells. Paying one off upgrades the house.
  const LOANS = [5800, 49800, 198000];
  const HOUSE_NAMES = ["Tiny Cabin", "Cozy Cottage", "Village Manor", "Dream Estate"];

  function newGame(seed, playerName) {
    return {
      version: SAVE_VERSION,
      seed: String(seed),
      createdAt: Date.now(),
      player: {
        name: playerName || "Villager",
        bells: 500,
        x: 0, y: 0, // set from world.spawn on boot
        dir: "down",
        tool: null, // "rod" | "net" | "shovel" | null
      },
      inventory: [
        { id: "rod", qty: 1 },
        { id: "net", qty: 1 },
        { id: "shovel", qty: 1 },
      ],
      loan: { tier: 0, paid: 0 },
      house: { furniture: [] }, // [{id, x, y}] on the interior grid
      friendships: {},          // npcId -> points
      collections: { fish: [], bugs: [], fossils: [] },
      quest: null,              // { npcId, itemId, reward }
      // dynamic world bits
      fruitDown: {},            // treeIndex -> dayKey when shaken (regrows after FRUIT_REGROW_DAYS)
      drops: [],                // [{id, x, y}] items on the ground
      daily: {
        key: "",
        shopStock: [],
        digSpots: [],           // [{x, y, taken}]
        weeds: [],              // [{x, y}]
        shells: [],             // [{x, y}]
        rocksHit: {},           // rockIndex -> true (money rock)
        talked: {},             // npcId -> true
      },
      stats: { fishCaught: 0, bugsCaught: 0, fossilsDug: 0, bellsEarned: 0 },
    };
  }

  // ---- Inventory ------------------------------------------------------

  function findSlot(state, id, wantSpace) {
    const limit = items.stackLimit(id);
    for (let i = 0; i < state.inventory.length; i++) {
      const s = state.inventory[i];
      if (s.id === id && (!wantSpace || s.qty < limit)) return i;
    }
    return -1;
  }

  function addItem(state, id, qty) {
    let left = qty || 1;
    const limit = items.stackLimit(id);
    while (left > 0) {
      let i = limit > 1 ? findSlot(state, id, true) : -1;
      if (i === -1) {
        if (state.inventory.length >= POCKET_SLOTS) return left; // pockets full, return remainder
        state.inventory.push({ id, qty: 0 });
        i = state.inventory.length - 1;
      }
      const take = Math.min(left, limit - state.inventory[i].qty);
      state.inventory[i].qty += take;
      left -= take;
    }
    return 0;
  }

  function removeItem(state, id, qty) {
    let left = qty || 1;
    for (let i = state.inventory.length - 1; i >= 0 && left > 0; i--) {
      const s = state.inventory[i];
      if (s.id !== id) continue;
      const take = Math.min(left, s.qty);
      s.qty -= take;
      left -= take;
      if (s.qty <= 0) state.inventory.splice(i, 1);
    }
    return left === 0;
  }

  function countItem(state, id) {
    let n = 0;
    for (const s of state.inventory) if (s.id === id) n += s.qty;
    return n;
  }

  function pocketsFull(state, id) {
    if (state.inventory.length < POCKET_SLOTS) return false;
    return !(items.stackLimit(id) > 1 && findSlot(state, id, true) !== -1);
  }

  // ---- Economy --------------------------------------------------------

  function sellSlot(state, slotIndex, qty) {
    const s = state.inventory[slotIndex];
    if (!s) return 0;
    const n = Math.min(qty || s.qty, s.qty);
    const value = items.sellPrice(s.id) * n;
    s.qty -= n;
    if (s.qty <= 0) state.inventory.splice(slotIndex, 1);
    state.player.bells += value;
    state.stats.bellsEarned += value;
    return value;
  }

  function buyItem(state, id) {
    const price = items.buyPrice(id);
    if (price <= 0 || state.player.bells < price) return false;
    if (pocketsFull(state, id)) return false;
    state.player.bells -= price;
    addItem(state, id, 1);
    return true;
  }

  // ---- Loan / house ---------------------------------------------------

  function loanRemaining(state) {
    if (state.loan.tier >= LOANS.length) return 0;
    return LOANS[state.loan.tier] - state.loan.paid;
  }

  function houseName(state) {
    return HOUSE_NAMES[Math.min(state.loan.tier, HOUSE_NAMES.length - 1)];
  }

  // Returns { paid, upgraded }
  function payLoan(state, amount) {
    const remaining = loanRemaining(state);
    if (remaining <= 0) return { paid: 0, upgraded: false };
    const pay = Math.min(amount, remaining, state.player.bells);
    if (pay <= 0) return { paid: 0, upgraded: false };
    state.player.bells -= pay;
    state.loan.paid += pay;
    let upgraded = false;
    if (state.loan.paid >= LOANS[state.loan.tier]) {
      state.loan.tier += 1;
      state.loan.paid = 0;
      upgraded = true;
    }
    return { paid: pay, upgraded };
  }

  // Interior grows with each paid-off loan.
  function houseSize(state) {
    const lv = Math.min(state.loan.tier, 3);
    return { w: 7 + lv * 2, h: 6 + lv };
  }

  // ---- Collections ----------------------------------------------------

  function registerCatch(state, kind, id) {
    const list = state.collections[kind];
    if (!list) return false;
    if (list.indexOf(id) !== -1) return false;
    list.push(id);
    return true;
  }

  // ---- Daily refresh ----------------------------------------------------
  // Runs once per real-world day (and on first boot).

  const FRUIT_REGROW_DAYS = 3;

  function daysBetween(keyA, keyB) {
    const a = new Date(keyA + "T12:00:00"), b = new Date(keyB + "T12:00:00");
    return Math.round((b - a) / 86400000);
  }

  function dailyRefresh(state, world, dayKey) {
    if (state.daily.key === dayKey) return false;
    const rand = new core.Rand("daily:" + state.seed + ":" + dayKey);
    state.daily.key = dayKey;
    state.daily.rocksHit = {};
    state.daily.talked = {};

    // Fruit regrowth
    for (const k of Object.keys(state.fruitDown)) {
      if (daysBetween(state.fruitDown[k], dayKey) >= FRUIT_REGROW_DAYS) delete state.fruitDown[k];
    }

    // Fresh dig spots on open grass
    const spots = [];
    for (let tries = 0; tries < 300 && spots.length < 5; tries++) {
      const x = rand.int(3, world.w - 4), y = rand.int(3, world.h - 9);
      if (!worldgen.isWalkable(world, x, y)) continue;
      if (worldgen.tileAt(world, x, y) !== worldgen.T.GRASS) continue;
      if (spots.some((s) => s.x === x && s.y === y)) continue;
      spots.push({ x, y, taken: false });
    }
    state.daily.digSpots = spots;

    // A few weeds sprout (cap total)
    const weeds = state.daily.weeds || [];
    for (let tries = 0; tries < 200 && weeds.length < 12; tries++) {
      if (weeds.length >= (state.daily.weeds || []).length + 4) break;
      const x = rand.int(2, world.w - 3), y = rand.int(2, world.h - 9);
      if (!worldgen.isWalkable(world, x, y)) continue;
      if (worldgen.tileAt(world, x, y) !== worldgen.T.GRASS) continue;
      if (weeds.some((s) => s.x === x && s.y === y)) continue;
      weeds.push({ x, y });
    }
    state.daily.weeds = weeds;

    // Shells wash up on the beach
    const shells = [];
    for (let tries = 0; tries < 100 && shells.length < 4; tries++) {
      const x = rand.int(2, world.w - 3);
      const y = world.h - 6 + rand.int(0, 1);
      if (worldgen.tileAt(world, x, y) !== worldgen.T.SAND) continue;
      if (shells.some((s) => s.x === x && s.y === y)) continue;
      shells.push({ x, y });
    }
    state.daily.shells = shells;

    // Shop stock: 3 furniture + staples
    const furn = rand.shuffle(items.FURNITURE).slice(0, 3).map((f) => f.id);
    state.daily.shopStock = furn.concat(["flowerbag", "medicine"]);
    for (const tool of ["rod", "net", "shovel"]) {
      if (countItem(state, tool) === 0) state.daily.shopStock.push(tool);
    }
    return true;
  }

  // ---- Save / load ------------------------------------------------------

  function serialize(state) {
    return JSON.stringify(state);
  }

  function deserialize(json) {
    let raw;
    try { raw = JSON.parse(json); } catch (e) { return null; }
    if (!raw || typeof raw !== "object" || !raw.seed || !raw.player) return null;
    // Merge over a fresh state so new fields get safe defaults.
    const base = newGame(raw.seed, raw.player.name);
    const merged = Object.assign(base, raw);
    merged.player = Object.assign(base.player, raw.player);
    merged.daily = Object.assign(base.daily, raw.daily || {});
    merged.collections = Object.assign(base.collections, raw.collections || {});
    merged.stats = Object.assign(base.stats, raw.stats || {});
    merged.version = SAVE_VERSION;
    return merged;
  }

  const state = {
    SAVE_VERSION, POCKET_SLOTS, LOANS, FRUIT_REGROW_DAYS, HOUSE_NAMES,
    newGame, addItem, removeItem, countItem, pocketsFull,
    sellSlot, buyItem, loanRemaining, payLoan, houseName, houseSize,
    registerCatch, dailyRefresh, daysBetween, serialize, deserialize,
  };
  VG.state = state;
  if (typeof module !== "undefined" && module.exports) module.exports = state;
})();
