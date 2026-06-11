import { test } from "node:test";
import assert from "node:assert/strict";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const core = require("../js/village.core.js");
const time = require("../js/village.time.js");
const items = require("../js/village.items.js");
const worldgen = require("../js/village.worldgen.js");
const state = require("../js/village.state.js");
const fishing = require("../js/village.fishing.js");
const npc = require("../js/village.npc.js");
const dialogue = require("../js/village.dialogue.js");
const sprites = require("../js/sprites.data.js");

// ---- core -----------------------------------------------------------

test("Rand is deterministic for the same seed", () => {
  const a = new core.Rand("hello"), b = new core.Rand("hello");
  for (let i = 0; i < 50; i++) assert.equal(a.next(), b.next());
});

test("Rand.int stays in range and hits both ends", () => {
  const r = new core.Rand(42);
  const seen = new Set();
  for (let i = 0; i < 2000; i++) {
    const v = r.int(2, 5);
    assert.ok(v >= 2 && v <= 5);
    seen.add(v);
  }
  assert.equal(seen.size, 4);
});

test("Rand.weighted respects zero-weight entries", () => {
  const r = new core.Rand(7);
  const entries = [{ id: "a", w: 0 }, { id: "b", w: 5 }];
  for (let i = 0; i < 200; i++) {
    assert.equal(r.weighted(entries, (e) => e.w).id, "b");
  }
});

// ---- time -----------------------------------------------------------

test("seasons map months correctly", () => {
  assert.equal(time.seasonOf(1), "winter");
  assert.equal(time.seasonOf(4), "spring");
  assert.equal(time.seasonOf(7), "summer");
  assert.equal(time.seasonOf(10), "autumn");
  assert.equal(time.seasonOf(12), "winter");
});

test("phase covers dawn/day/dusk/night", () => {
  assert.equal(time.phase(6 * 60).name, "dawn");
  assert.equal(time.phase(12 * 60).name, "day");
  assert.equal(time.phase(18 * 60).name, "dusk");
  assert.equal(time.phase(23 * 60).name, "night");
  assert.equal(time.phase(2 * 60).name, "night");
  for (const m of [0, 100, 330, 419, 420, 719, 1049, 1050, 1169, 1170, 1439]) {
    const p = time.phase(m);
    assert.ok(p.t >= 0 && p.t <= 1, `t in range at ${m}`);
  }
});

test("snapshot produces a stable dayKey", () => {
  const snap = time.snapshot(new Date(2026, 5, 11, 14, 30)); // June 11 2026
  assert.equal(snap.dayKey, "2026-06-11");
  assert.equal(snap.season, "summer");
  assert.equal(time.clock12(snap.hour, snap.minute), "2:30 PM");
  assert.equal(time.clock12(0, 5), "12:05 AM");
});

// ---- items ----------------------------------------------------------

test("every catalog entry resolves through get() with prices", () => {
  for (const f of items.FISH) {
    const it = items.get(f.id);
    assert.ok(it, f.id);
    assert.ok(items.sellPrice(f.id) > 0);
  }
  for (const b of items.BUGS) assert.ok(items.sellPrice(b.id) > 0);
  for (const f of items.FOSSILS) assert.ok(items.sellPrice(f.id) > 0);
  for (const f of items.FURNITURE) {
    assert.ok(items.buyPrice(f.id) > 0);
    assert.ok(items.sellPrice(f.id) > 0);
  }
  assert.ok(items.stackLimit("apple") > 1);
  assert.equal(items.stackLimit("rod"), 1);
});

test("catalog ids are unique across kinds", () => {
  const all = [
    ...items.FISH, ...items.BUGS, ...items.FOSSILS, ...items.FURNITURE,
    ...Object.values(items.TOOLS), ...Object.values(items.FRUIT), ...Object.values(items.MISC),
  ];
  const ids = all.map((e) => e.id);
  assert.equal(new Set(ids).size, ids.length);
});

// ---- worldgen --------------------------------------------------------

test("world generation is deterministic and well-formed", () => {
  const a = worldgen.generate("test-seed");
  const b = worldgen.generate("test-seed");
  assert.deepEqual(a.tiles, b.tiles);
  assert.equal(a.fruitKind, b.fruitKind);
  assert.ok(items.FRUIT_KINDS.includes(a.fruitKind));
  // Required buildings exist
  assert.ok(a.shop, "shop placed");
  assert.ok(a.bank, "bank placed");
  assert.ok(a.home, "player home placed");
  assert.ok(a.buildings.filter((x) => x.type === "house").length >= 3, "villager houses");
  // Spawn is walkable
  assert.ok(worldgen.isWalkable(a, a.spawn.x, a.spawn.y));
  // There are fruit trees
  assert.ok(a.trees.some((t) => t.fruit));
});

test("different seeds give different villages", () => {
  const a = worldgen.generate("alpha");
  const b = worldgen.generate("omega");
  assert.notDeepEqual(a.tiles, b.tiles);
});

test("bridge crosses the river and is walkable", () => {
  const w = worldgen.generate("bridge-check");
  let bridgeTiles = 0;
  for (let y = 0; y < w.h; y++) {
    for (let x = 0; x < w.w; x++) {
      if (worldgen.tileAt(w, x, y) === worldgen.T.BRIDGE) {
        bridgeTiles++;
        assert.ok(worldgen.isWalkable(w, x, y));
      }
    }
  }
  assert.ok(bridgeTiles >= 4, "bridge exists");
});

test("water kinds detected for fishing", () => {
  const w = worldgen.generate("water");
  assert.equal(worldgen.waterKind(w, 0, w.h - 1), "ocean");
  let foundRiver = false;
  for (let y = 0; y < w.h && !foundRiver; y++) {
    for (let x = 0; x < w.w; x++) {
      if (worldgen.tileAt(w, x, y) === worldgen.T.RIVER) {
        assert.equal(worldgen.waterKind(w, x, y), "river");
        foundRiver = true;
        break;
      }
    }
  }
  assert.ok(foundRiver);
});

test("doors are reachable (tile in front of each door is walkable)", () => {
  const w = worldgen.generate("doors");
  for (const b of w.buildings) {
    assert.ok(worldgen.isWalkable(w, b.doorX, b.doorY + 1),
      `door approach for ${b.type} at ${b.doorX},${b.doorY + 1}`);
  }
});

// ---- state / inventory / economy --------------------------------------

test("inventory stacking and removal", () => {
  const s = state.newGame("s1", "Tester");
  assert.equal(state.addItem(s, "apple", 25), 0);
  assert.equal(state.countItem(s, "apple"), 25);
  // 25 apples at stack 10 = 3 slots + 3 starting tools
  assert.equal(s.inventory.length, 6);
  assert.ok(state.removeItem(s, "apple", 12));
  assert.equal(state.countItem(s, "apple"), 13);
  assert.ok(!state.removeItem(s, "apple", 99));
});

test("pockets overflow returns remainder", () => {
  const s = state.newGame("s2", "T");
  s.inventory = [];
  for (let i = 0; i < state.POCKET_SLOTS; i++) state.addItem(s, "rod", 1);
  assert.equal(s.inventory.length, state.POCKET_SLOTS);
  assert.ok(state.pocketsFull(s, "shovel"));
  assert.equal(state.addItem(s, "shovel", 1), 1); // nothing added
});

test("selling pays bells and tracks earnings", () => {
  const s = state.newGame("s3", "T");
  state.addItem(s, "apple", 3);
  const slot = s.inventory.findIndex((x) => x.id === "apple");
  const before = s.player.bells;
  const got = state.sellSlot(s, slot, 3);
  assert.equal(got, 300);
  assert.equal(s.player.bells, before + 300);
  assert.equal(state.countItem(s, "apple"), 0);
  assert.equal(s.stats.bellsEarned, 300);
});

test("buying checks bells and pocket space", () => {
  const s = state.newGame("s4", "T");
  s.player.bells = 100;
  assert.ok(!state.buyItem(s, "lamp_paper")); // too expensive
  s.player.bells = 5000;
  assert.ok(state.buyItem(s, "lamp_paper"));
  assert.equal(s.player.bells, 5000 - items.buyPrice("lamp_paper"));
  assert.equal(state.countItem(s, "lamp_paper"), 1);
});

test("loan tiers upgrade the house", () => {
  const s = state.newGame("s5", "T");
  s.player.bells = 10000;
  assert.equal(state.loanRemaining(s), state.LOANS[0]);
  const r1 = state.payLoan(s, 1000);
  assert.equal(r1.paid, 1000);
  assert.ok(!r1.upgraded);
  const r2 = state.payLoan(s, state.LOANS[0]); // overpay clamps to remainder
  assert.equal(r2.paid, state.LOANS[0] - 1000);
  assert.ok(r2.upgraded);
  assert.equal(s.loan.tier, 1);
  assert.equal(s.loan.paid, 0);
  const size0 = state.houseSize(state.newGame("x", "x"));
  const size1 = state.houseSize(s);
  assert.ok(size1.w > size0.w);
});

test("payLoan never takes more bells than the player has", () => {
  const s = state.newGame("s6", "T");
  s.player.bells = 50;
  const r = state.payLoan(s, 5000);
  assert.equal(r.paid, 50);
  assert.equal(s.player.bells, 0);
});

test("collections register once", () => {
  const s = state.newGame("s7", "T");
  assert.ok(state.registerCatch(s, "fish", "seabass"));
  assert.ok(!state.registerCatch(s, "fish", "seabass"));
  assert.deepEqual(s.collections.fish, ["seabass"]);
});

test("daily refresh populates spots and runs once per day", () => {
  const w = worldgen.generate("daily");
  const s = state.newGame("daily", "T");
  assert.ok(state.dailyRefresh(s, w, "2026-06-11"));
  assert.ok(!state.dailyRefresh(s, w, "2026-06-11"), "idempotent same day");
  assert.equal(s.daily.key, "2026-06-11");
  assert.ok(s.daily.digSpots.length > 0);
  assert.ok(s.daily.shopStock.length >= 5);
  for (const spot of s.daily.digSpots) assert.ok(worldgen.isWalkable(w, spot.x, spot.y));
  // Tools not re-stocked when owned
  assert.ok(!s.daily.shopStock.includes("rod"));
  // ...but stocked when lost
  state.removeItem(s, "rod", 1);
  state.dailyRefresh(s, w, "2026-06-12");
  assert.ok(s.daily.shopStock.includes("rod"));
});

test("fruit regrows after three days", () => {
  const w = worldgen.generate("fruit");
  const s = state.newGame("fruit", "T");
  s.fruitDown["3"] = "2026-06-10";
  state.dailyRefresh(s, w, "2026-06-12");
  assert.ok(s.fruitDown["3"], "still down after 2 days");
  state.dailyRefresh(s, w, "2026-06-13");
  assert.ok(!s.fruitDown["3"], "regrown after 3 days");
});

test("save round-trips and tolerates missing fields", () => {
  const s = state.newGame("rt", "Rosa");
  s.player.bells = 12345;
  state.addItem(s, "apple", 4);
  const loaded = state.deserialize(state.serialize(s));
  assert.equal(loaded.player.bells, 12345);
  assert.equal(state.countItem(loaded, "apple"), 4);
  assert.equal(loaded.player.name, "Rosa");
  // Old save missing newer fields gets defaults
  const old = JSON.parse(state.serialize(s));
  delete old.stats;
  delete old.collections;
  const migrated = state.deserialize(JSON.stringify(old));
  assert.ok(migrated.stats);
  assert.deepEqual(migrated.collections.fish, []);
  // Garbage is rejected
  assert.equal(state.deserialize("not json"), null);
  assert.equal(state.deserialize("{}"), null);
});

// ---- fishing / bugs ----------------------------------------------------

test("fish pool always has a year-round fallback per location", () => {
  for (const loc of ["river", "ocean"]) {
    for (const season of time.SEASONS) {
      for (const night of [false, true]) {
        const pool = fishing.eligibleFish(loc, season, night);
        assert.ok(pool.length > 0, `${loc}/${season}/${night ? "night" : "day"}`);
      }
    }
  }
});

test("pickFish respects location, season and time", () => {
  const r = new core.Rand(1);
  for (let i = 0; i < 300; i++) {
    const f = fishing.pickFish(r, "river", "winter", false);
    assert.equal(f.loc, "river");
    assert.ok(items.inSeason(f, "winter"));
    assert.ok(items.inTime(f, false));
  }
});

test("rare fish have tighter bite windows", () => {
  const tuna = items.FISH.find((f) => f.id === "tuna");
  const crucian = items.FISH.find((f) => f.id === "crucian");
  assert.ok(fishing.biteWindowMs(tuna) < fishing.biteWindowMs(crucian));
});

test("bug picking respects habitat and season", () => {
  const r = new core.Rand(2);
  for (let i = 0; i < 200; i++) {
    const b = fishing.pickBug(r, "trees", "summer", true);
    assert.ok(b, "summer night tree bugs exist");
    assert.equal(b.habitat, "trees");
  }
  // Winter has at least ground bugs
  assert.ok(fishing.eligibleBugs(null, "winter", false).length > 0);
});

test("dig results are fossils or bells", () => {
  const r = new core.Rand(3);
  let fossils = 0, bells = 0;
  for (let i = 0; i < 300; i++) {
    const res = fishing.digResult(r);
    if (res.kind === "fossil") { fossils++; assert.ok(items.get(res.item.id)); }
    else { bells++; assert.ok(res.amount >= 300); }
  }
  assert.ok(fossils > 0 && bells > 0);
});

// ---- npcs --------------------------------------------------------------

test("all villager species exist in the sprite data", () => {
  for (const v of [...npc.VILLAGERS, npc.SHOPKEEPER, npc.BANKER]) {
    assert.ok(sprites[v.species], v.species);
    assert.ok(sprites[v.species].default, v.species + " default clip");
  }
});

test("villagers spawn on walkable tiles", () => {
  const w = worldgen.generate("npc-spawn");
  const all = npc.spawnAll(w, "npc-spawn");
  assert.equal(all.length, npc.VILLAGERS.length);
  for (const n of all) {
    assert.ok(worldgen.isWalkable(w, Math.round(n.x), Math.round(n.y)), n.def.id);
  }
});

test("npc tick wanders without entering blocked tiles", () => {
  const w = worldgen.generate("npc-walk");
  const r = new core.Rand("walk");
  const all = npc.spawnAll(w, "npc-walk");
  const n = all[0];
  for (let t = 0; t < 5000; t++) {
    npc.tick(n, 16, w, r, null);
    if (n.moving) assert.ok(worldgen.isWalkable(w, n.tx, n.ty));
  }
});

test("conversation grants friendship and daily bonus once", () => {
  const w = worldgen.generate("talk");
  const s = state.newGame("talk", "T");
  state.dailyRefresh(s, w, "2026-06-11");
  const all = npc.spawnAll(w, "talk");
  const n = all[0];
  const r = new core.Rand("conv");
  const vars = { player: "T", village: "Test", season: "summer", fruitId: "apple" };
  const res = npc.converse(s, n, vars, r);
  assert.ok(res.lines.length >= 3);
  assert.equal(s.friendships[n.def.id], 3);
  npc.converse(s, n, vars, r);
  assert.equal(s.friendships[n.def.id], 4, "repeat talk gives +1");
});

test("fetch quests complete and pay out", () => {
  const s = state.newGame("quest", "T");
  s.quest = { npcId: "clover", itemId: "apple", reward: 500 };
  state.addItem(s, "apple", 1);
  // Simulate the conversation marking it complete
  s.quest = { complete: true, npcId: "clover", itemId: "apple", reward: 500 };
  const before = s.player.bells;
  const reward = npc.completeQuest(s);
  assert.equal(reward, 500);
  assert.equal(s.player.bells, before + 500);
  assert.equal(state.countItem(s, "apple"), 0);
  assert.equal(s.quest, null);
  assert.equal(s.friendships["clover"], 8);
});

test("quest items are all real items", () => {
  for (const id of npc.QUEST_ITEMS) assert.ok(items.get(id), id);
});

test("friendship tiers are monotonic", () => {
  assert.equal(npc.friendshipTier(0), 0);
  assert.equal(npc.friendshipTier(10), 1);
  assert.equal(npc.friendshipTier(35), 2);
  assert.equal(npc.friendshipTier(999), npc.TIER_NAMES.length - 1);
});

// ---- dialogue ------------------------------------------------------------

test("dialogue fill substitutes placeholders", () => {
  assert.equal(dialogue.fill("Hi {player}!", { player: "Mo" }), "Hi Mo!");
  assert.equal(dialogue.fill("{a} and {b}", { a: 1, b: 2 }), "1 and 2");
  assert.equal(dialogue.fill("keep {unknown}", {}), "keep {unknown}");
});

test("every personality has a complete line set", () => {
  for (const p of ["cheerful", "grumpy", "dreamy", "cool", "quirky"]) {
    const set = dialogue.LINES[p];
    assert.ok(set, p);
    for (const key of ["greet", "small", "thanks", "bye"]) {
      assert.ok(Array.isArray(set[key]) && set[key].length > 0, `${p}.${key}`);
    }
  }
});
