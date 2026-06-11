"use strict";
/* AgentPets Village — villager roster, wandering AI and conversation flow. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));
  const useRequire = typeof require === "function" && typeof module !== "undefined";
  const core = useRequire ? require("./village.core.js") : VG.core;
  const items = useRequire ? require("./village.items.js") : VG.items;
  const dialogue = useRequire ? require("./village.dialogue.js") : VG.dialogue;
  const worldgen = useRequire ? require("./village.worldgen.js") : VG.worldgen;

  // The cast — every creature from the AgentPets roster has a role.
  // Houses are assigned by index for the first five; the rest are free
  // spirits who roam (Frostine only appears at night).
  const VILLAGERS = [
    { id: "howell",   species: "wolf",     name: "Howell",   personality: "cool",     house: 0 },
    { id: "fawna",    species: "deer",     name: "Fawna",    personality: "dreamy",   house: 1 },
    { id: "clover",   species: "rabbit",   name: "Clover",   personality: "cheerful", house: 2 },
    { id: "bruno",    species: "bear",     name: "Bruno",    personality: "grumpy",   house: 3 },
    { id: "glop",     species: "slime",    name: "Glop",     personality: "quirky",   house: 4 },
    { id: "pip",      species: "parrot",   name: "Pip",      personality: "cheerful", house: null },
    { id: "morel",    species: "mushroom", name: "Morel",    personality: "dreamy",   house: null },
    { id: "iris",     species: "eye",      name: "Iris",     personality: "quirky",   house: null },
    { id: "frostine", species: "ghost",    name: "Frostine", personality: "dreamy",   house: null, nightOnly: true },
  ];
  const SHOPKEEPER = { id: "boaris", species: "boar",  name: "Boaris", personality: "cheerful" };
  const BANKER     = { id: "b4nk",   species: "robot", name: "B-4NK",  personality: "quirky" };

  const FRIEND_TIERS = [0, 10, 30, 60, 100]; // points → tier
  const TIER_NAMES = ["Stranger", "Acquaintance", "Buddy", "Good Friend", "Best Friend"];

  function friendshipTier(points) {
    let tier = 0;
    for (let i = 0; i < FRIEND_TIERS.length; i++) if (points >= FRIEND_TIERS[i]) tier = i;
    return tier;
  }

  // Spawn wandering villagers at deterministic spots near their homes
  // (or the plaza for the free spirits).
  function spawnAll(world, seed) {
    const rand = new core.Rand("npcs:" + seed);
    const houses = world.buildings.filter((b) => b.type === "house");
    return VILLAGERS.map((def) => {
      const home = def.house !== null && houses[def.house] ? houses[def.house] : null;
      const ax = home ? home.doorX : world.board.x;
      const ay = home ? home.doorY + 2 : world.board.y + 3;
      let x = ax, y = ay;
      for (let tries = 0; tries < 60; tries++) {
        const tx = core.clamp(ax + rand.int(-4, 4), 1, world.w - 2);
        const ty = core.clamp(ay + rand.int(-4, 4), 1, world.h - 8);
        if (worldgen.isWalkable(world, tx, ty)) { x = tx; y = ty; break; }
      }
      return {
        def, x, y, dir: "down",
        homeX: ax, homeY: ay,
        moving: false, tx: x, ty: y, // tile move target
        pauseMs: 800 + rand.int(0, 2400),
        speaking: false,
      };
    });
  }

  // One AI tick. Mutates npc. speed in tiles/sec.
  function tick(npc, dtMs, world, rand, isOccupied) {
    if (npc.speaking) return;
    if (npc.moving) {
      const speed = 2.2 / 1000; // tiles per ms
      const step = speed * dtMs;
      const dx = npc.tx - npc.x, dy = npc.ty - npc.y;
      const d = Math.hypot(dx, dy);
      if (d <= step) {
        npc.x = npc.tx; npc.y = npc.ty;
        npc.moving = false;
        npc.pauseMs = 600 + rand.next() * 3500;
      } else {
        npc.x += (dx / d) * step;
        npc.y += (dy / d) * step;
      }
      return;
    }
    npc.pauseMs -= dtMs;
    if (npc.pauseMs > 0) return;
    // Choose an adjacent walkable tile, leashed to home anchor.
    const dirs = [["left", -1, 0], ["right", 1, 0], ["up", 0, -1], ["down", 0, 1]];
    const options = [];
    for (const [name, dx, dy] of dirs) {
      const nx = Math.round(npc.x) + dx, ny = Math.round(npc.y) + dy;
      if (!worldgen.isWalkable(world, nx, ny)) continue;
      if (Math.abs(nx - npc.homeX) > 7 || Math.abs(ny - npc.homeY) > 7) continue;
      if (isOccupied && isOccupied(nx, ny, npc)) continue;
      options.push([name, nx, ny]);
    }
    if (options.length === 0) { npc.pauseMs = 1000; return; }
    const [dir, nx, ny] = options[Math.floor(rand.next() * options.length)];
    npc.dir = dir;
    npc.tx = nx; npc.ty = ny;
    npc.moving = true;
  }

  // ---- Conversation ----------------------------------------------------
  // Builds the lines for one chat. Mutates state (friendship, daily.talked,
  // quest). Returns { lines: [...], gift: itemId|null }.

  const QUEST_ITEMS = ["apple", "orange", "peach", "pear", "cherry", "crucian", "seabass", "cabbagew", "weed", "shell"];

  function converse(state, npc, vars, rand) {
    const def = npc.def;
    const set = dialogue.LINES[def.personality];
    const pts = state.friendships[def.id] || 0;
    const firstToday = !state.daily.talked[def.id];
    const lines = [];
    let gift = null;

    lines.push(dialogue.fill(rand.pick(set.greet), vars));

    // Quest resolution / progress
    const q = state.quest;
    if (q && q.npcId === def.id) {
      const qVars = Object.assign({}, vars, { item: items.get(q.itemId).name, reward: q.reward });
      const has = state.inventory.some((s) => s.id === q.itemId && s.qty > 0);
      if (has) {
        lines.push(dialogue.fill(rand.pick(dialogue.QUEST.done), qVars));
        state.quest = { complete: true, npcId: def.id, itemId: q.itemId, reward: q.reward };
      } else {
        lines.push(dialogue.fill(rand.pick(dialogue.QUEST.wait), qVars));
      }
    } else {
      lines.push(dialogue.fill(rand.pick(set.small), vars));
      // Maybe offer a quest
      if (!q && firstToday && rand.chance(0.3)) {
        const itemId = rand.pick(QUEST_ITEMS);
        const reward = 300 + 100 * rand.int(1, 6);
        state.quest = { npcId: def.id, itemId, reward };
        lines.push(dialogue.fill(rand.pick(dialogue.QUEST.offer),
          Object.assign({}, vars, { item: items.get(itemId).name, reward })));
      }
    }

    if (firstToday) {
      state.daily.talked[def.id] = true;
      const before = friendshipTier(pts);
      state.friendships[def.id] = pts + 3;
      const after = friendshipTier(state.friendships[def.id]);
      if (after > before && after >= 2) {
        // Friendship milestone: a little gift
        gift = rand.pick(["shell", "flowerbag", "medicine", vars.fruitId || "apple"]);
        lines.push(dialogue.fill(rand.pick(set.thanks), vars) +
          " (You received " + items.get(gift).name + "!)");
      }
    } else {
      state.friendships[def.id] = pts + 1;
    }

    lines.push(dialogue.fill(rand.pick(set.bye), vars));
    return { lines, gift };
  }

  // Apply a completed quest hand-in. Returns reward or 0.
  function completeQuest(state) {
    const q = state.quest;
    if (!q || !q.complete) return 0;
    for (let i = 0; i < state.inventory.length; i++) {
      const s = state.inventory[i];
      if (s.id === q.itemId) {
        s.qty -= 1;
        if (s.qty <= 0) state.inventory.splice(i, 1);
        break;
      }
    }
    state.player.bells += q.reward;
    state.friendships[q.npcId] = (state.friendships[q.npcId] || 0) + 8;
    state.quest = null;
    return q.reward;
  }

  const npc = {
    VILLAGERS, SHOPKEEPER, BANKER, FRIEND_TIERS, TIER_NAMES,
    friendshipTier, spawnAll, tick, converse, completeQuest, QUEST_ITEMS,
  };
  VG.npc = npc;
  if (typeof module !== "undefined" && module.exports) module.exports = npc;
})();
