"use strict";
/* AgentPets Village — deterministic village map generation from a seed.
 * The map is regenerated each launch from state.seed; only dynamic things
 * (fruit, weeds, dig spots, drops) live in the save. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));
  const useRequire = typeof require === "function" && typeof module !== "undefined";
  const core = useRequire ? require("./village.core.js") : VG.core;
  const items = useRequire ? require("./village.items.js") : VG.items;

  const T = { GRASS: 0, PATH: 1, SAND: 2, RIVER: 3, OCEAN: 4, BRIDGE: 5, BUILDING: 6 };
  const W = 64, H = 48;

  function idx(x, y) { return y * W + x; }

  function generate(seed) {
    const rand = new core.Rand("world:" + seed);
    const tiles = new Array(W * H).fill(T.GRASS);

    // Ocean + beach along the south edge
    for (let y = H - 4; y < H; y++) for (let x = 0; x < W; x++) tiles[idx(x, y)] = T.OCEAN;
    for (let y = H - 6; y < H - 4; y++) for (let x = 0; x < W; x++) tiles[idx(x, y)] = T.SAND;

    // River meanders from the north edge into the ocean
    let rx = rand.int(20, W - 20);
    const riverXAt = [];
    for (let y = 0; y < H - 4; y++) {
      rx += rand.int(-1, 1);
      rx = core.clamp(rx, 6, W - 8);
      riverXAt[y] = rx;
      for (let dx = 0; dx < 2; dx++) tiles[idx(rx + dx, y)] = T.RIVER;
    }

    // Bridge somewhere mid-village
    const bridgeY = rand.int(18, 26);
    for (let dy = 0; dy < 2; dy++) {
      for (let dx = -1; dx < 3; dx++) {
        const t = idx(riverXAt[bridgeY + dy] + dx, bridgeY + dy);
        if (tiles[t] === T.RIVER || tiles[t] === T.GRASS) tiles[t] = T.BRIDGE;
      }
    }

    // Plaza on whichever side of the river has more room
    const riverMid = riverXAt[10];
    const plazaX = riverMid > W / 2 ? 12 : W - 24;
    const plaza = { x: plazaX, y: 7, w: 11, h: 7 };
    for (let y = plaza.y; y < plaza.y + plaza.h; y++) {
      for (let x = plaza.x; x < plaza.x + plaza.w; x++) {
        if (tiles[idx(x, y)] === T.GRASS) tiles[idx(x, y)] = T.PATH;
      }
    }
    const board = { x: plaza.x + Math.floor(plaza.w / 2), y: plaza.y };

    const buildings = [];
    function fits(bx, by, bw, bh) {
      if (bx < 2 || by < 2 || bx + bw > W - 2 || by + bh > H - 8) return false;
      for (let y = by - 1; y < by + bh + 2; y++) { // margin + door clearance row
        for (let x = bx - 1; x < bx + bw + 1; x++) {
          if (tiles[idx(x, y)] !== T.GRASS) return false;
        }
      }
      for (const b of buildings) {
        if (bx < b.x + b.w + 2 && bx + bw + 2 > b.x && by < b.y + b.h + 2 && by + bh + 2 > b.y) return false;
      }
      return true;
    }
    function stamp(type, bx, by, bw, bh, extra) {
      for (let y = by; y < by + bh; y++) for (let x = bx; x < bx + bw; x++) tiles[idx(x, y)] = T.BUILDING;
      const b = Object.assign({
        type, x: bx, y: by, w: bw, h: bh,
        doorX: bx + Math.floor(bw / 2), doorY: by + bh - 1,
      }, extra || {});
      buildings.push(b);
      return b;
    }
    function placeNear(type, bw, bh, anchorX, anchorY, spread, extra) {
      for (let tries = 0; tries < 400; tries++) {
        const bx = core.clamp(anchorX + rand.int(-spread, spread), 2, W - bw - 2);
        const by = core.clamp(anchorY + rand.int(-spread, spread), 2, H - bh - 9);
        if (fits(bx, by, bw, bh)) return stamp(type, bx, by, bw, bh, extra);
      }
      return null;
    }

    const shop = placeNear("shop", 6, 4, plaza.x + plaza.w + 2, plaza.y, 6);
    const bank = placeNear("bank", 4, 3, plaza.x - 6, plaza.y, 6);
    const home = placeNear("home", 5, 4, plaza.x + 4, plaza.y + 16, 10);
    const houseCount = 5;
    for (let i = 0; i < houseCount; i++) {
      placeNear("house", 4, 3, rand.int(8, W - 12), rand.int(10, H - 16), 14, { houseIndex: i });
    }

    // Native fruit for this village
    const fruitKind = new core.Rand("fruit:" + seed).pick(items.FRUIT_KINDS);

    // Trees, rocks, flowers on free grass
    const trees = [], rocks = [], flowers = [];
    const occupied = new Set();
    function freeGrass(x, y) {
      if (tiles[idx(x, y)] !== T.GRASS || occupied.has(x + "," + y)) return false;
      // keep door approaches clear
      for (const b of buildings) {
        if (b && Math.abs(x - b.doorX) <= 1 && y >= b.doorY && y <= b.doorY + 2) return false;
      }
      return true;
    }
    let fruitLeft = 14;
    for (let tries = 0; tries < 900 && trees.length < 72; tries++) {
      const x = rand.int(2, W - 3), y = rand.int(2, H - 9);
      if (!freeGrass(x, y)) continue;
      occupied.add(x + "," + y);
      const fruit = fruitLeft > 0 && rand.chance(0.3);
      if (fruit) fruitLeft--;
      trees.push({ x, y, fruit });
    }
    for (let tries = 0; tries < 300 && rocks.length < 7; tries++) {
      const x = rand.int(3, W - 4), y = rand.int(4, H - 10);
      if (!freeGrass(x, y)) continue;
      occupied.add(x + "," + y);
      rocks.push({ x, y });
    }
    const flowerColors = ["#e74c3c", "#f1c40f", "#ecf0f1", "#e84393", "#9b59b6", "#fd79a8"];
    for (let tries = 0; tries < 500 && flowers.length < 42; tries++) {
      const x = rand.int(2, W - 3), y = rand.int(2, H - 9);
      if (!freeGrass(x, y)) continue;
      occupied.add(x + "," + y);
      flowers.push({ x, y, color: rand.pick(flowerColors) });
    }

    const spawn = home ? { x: home.doorX, y: home.doorY + 2 } : { x: board.x, y: board.y + 3 };

    return {
      w: W, h: H, tiles, plaza, board, buildings, shop, bank, home,
      trees, rocks, flowers, fruitKind, spawn, bridgeY,
      treeMap: buildPosMap(trees), rockMap: buildPosMap(rocks),
    };
  }

  function buildPosMap(list) {
    const m = {};
    for (let i = 0; i < list.length; i++) m[list[i].x + "," + list[i].y] = i;
    return m;
  }

  function tileAt(world, x, y) {
    if (x < 0 || y < 0 || x >= world.w || y >= world.h) return T.OCEAN;
    return world.tiles[y * world.w + x];
  }

  function isWalkable(world, x, y) {
    const t = tileAt(world, x, y);
    if (t === T.RIVER || t === T.OCEAN || t === T.BUILDING) return false;
    if (world.treeMap[x + "," + y] !== undefined) return false;
    if (world.rockMap[x + "," + y] !== undefined) return false;
    if (world.board && world.board.x === x && world.board.y === y) return false;
    return true;
  }

  // What kind of water is at (x, y), for fishing.
  function waterKind(world, x, y) {
    const t = tileAt(world, x, y);
    if (t === T.RIVER) return "river";
    if (t === T.OCEAN) return "ocean";
    return null;
  }

  const worldgen = { T, W, H, generate, tileAt, isWalkable, waterKind };
  VG.worldgen = worldgen;
  if (typeof module !== "undefined" && module.exports) module.exports = worldgen;
})();
