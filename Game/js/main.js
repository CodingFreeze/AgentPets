"use strict";
/* AgentPets Village — game loop, interactions and scene logic. */
(function () {
  const VG = window.VG;
  const { core, time, items, worldgen, state: S, fishing, npc, dialogue, render, ui, input, audio, assets } = VG;

  const SAVE_KEY = "agentpets-village-save";
  const TILE = render.TILE;
  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const SEASON_ICONS = { spring: "🌸", summer: "☀️", autumn: "🍂", winter: "❄️" };
  const WALK_SPEED = 4.2 / 1000;  // tiles per ms
  const RUN_SPEED = 7.0 / 1000;

  let canvas, ctx;
  const G = {
    state: null, world: null, ground: null, groundSeason: null,
    villagers: [], staticNpcs: [],
    scene: "village",        // "village" | "house"
    mode: "title",           // "title" | "play" | "fishing"
    fishingS: null,
    bugs: [], bugTimer: 0,
    housePos: { x: 0, y: 0 },
    swing: 0,                // net swing animation ms remaining
    rand: new core.Rand(String(Date.now())),
    lastT: 0, saveTimer: 0,
  };

  // ---- boot ---------------------------------------------------------------

  function boot() {
    canvas = document.getElementById("game");
    ctx = canvas.getContext("2d");
    function resize() {
      canvas.width = window.innerWidth;
      canvas.height = window.innerHeight;
    }
    window.addEventListener("resize", resize);
    resize();
    ui.init(document.getElementById("ui"));
    input.attach();
    input.onAny = () => audio.unlock();

    const loading = document.getElementById("loading");
    assets.load(
      (n, total) => { loading.textContent = "Loading sprites… " + n + "/" + total; },
      () => {
        loading.remove();
        const saved = loadSave();
        ui.showTitle(!!saved,
          (name, village) => {
            const st = S.newGame(String(Date.now()), name);
            st.villageName = village;
            startGame(st, true);
          },
          () => startGame(saved, false));
      });
    requestAnimationFrame(frame);
  }

  function loadSave() {
    try {
      const raw = localStorage.getItem(SAVE_KEY);
      return raw ? S.deserialize(raw) : null;
    } catch (e) { return null; }
  }

  function save() {
    if (!G.state) return;
    try { localStorage.setItem(SAVE_KEY, S.serialize(G.state)); } catch (e) { /* storage unavailable */ }
  }

  function startGame(st, isNew) {
    G.state = st;
    if (!st.villageName) st.villageName = "Maple";
    G.world = worldgen.generate(st.seed);
    if (isNew || (st.player.x === 0 && st.player.y === 0)) {
      st.player.x = G.world.spawn.x;
      st.player.y = G.world.spawn.y;
    }
    const snap = time.snapshot();
    G.groundSeason = snap.season;
    G.ground = render.prerenderGround(G.world, snap.season);
    G.villagers = npc.spawnAll(G.world, st.seed);
    G.staticNpcs = [];
    if (G.world.shop) G.staticNpcs.push({ def: npc.SHOPKEEPER, x: G.world.shop.doorX + 1, y: G.world.shop.doorY + 1, dir: "down" });
    if (G.world.bank) G.staticNpcs.push({ def: npc.BANKER, x: G.world.bank.doorX + 1, y: G.world.bank.doorY + 1, dir: "down" });
    S.dailyRefresh(st, G.world, snap.dayKey);
    G.scene = "village";
    G.mode = "play";
    ui.hideTitle();
    save();
    if (isNew) {
      ui.openDialogue("Boaris", [
        "Welcome to " + st.villageName + ", " + st.player.name + "! Snrrf! I'm Boaris — I run the shop by the plaza.",
        "Your cabin is all set up. B-4NK over at the kiosk holds the loan. Don't worry, the robot is... mostly friendly.",
        "Shake trees, catch fish and bugs, dig up fossils, sell me anything. That's the whole secret to village life!",
        "Oh, and talk to the neighbors. They're an odd bunch, but they grow on you. Especially Morel. Literally.",
      ], null);
    }
  }

  // ---- helpers --------------------------------------------------------------

  function vars() {
    const snap = time.snapshot();
    return {
      player: G.state.player.name,
      village: G.state.villageName,
      season: snap.season,
      fruitId: G.world.fruitKind,
    };
  }

  function playerPos() {
    return G.scene === "house" ? G.housePos : G.state.player;
  }

  function playerTile() {
    const pos = playerPos();
    return { x: Math.round(pos.x), y: Math.round(pos.y) };
  }

  function facingTile() {
    const p = playerTile();
    const d = core.DIRS[G.state.player.dir];
    return { x: p.x + d[0], y: p.y + d[1] };
  }

  function gainItem(id, qty, label) {
    const left = S.addItem(G.state, id, qty || 1);
    if (left > 0 && G.scene === "village") {
      const p = playerTile();
      for (let i = 0; i < left; i++) G.state.drops.push({ id, x: p.x, y: p.y });
      ui.toast("🎒 Pockets full! It fell to the ground.");
    } else if (label !== false) {
      const it = items.get(id);
      ui.toast((it.icon || "📦") + " Got " + (qty > 1 ? qty + "× " : "") + it.name + "!");
      audio.play("pickup");
    }
  }

  function activeVillagers(night) {
    return G.villagers.filter((v) => !v.def.nightOnly || night);
  }

  function npcAt(tx, ty, night) {
    for (const n of activeVillagers(night).concat(G.staticNpcs)) {
      if (Math.round(n.x) === tx && Math.round(n.y) === ty) return n;
    }
    return null;
  }

  function isOccupiedByNpc(tx, ty, self) {
    for (const n of G.villagers.concat(G.staticNpcs)) {
      if (n === self) continue;
      if (Math.round(n.x) === tx && Math.round(n.y) === ty) return true;
      if (n.moving && n.tx === tx && n.ty === ty) return true;
    }
    return false;
  }

  function findAt(list, tx, ty) {
    for (let i = 0; i < list.length; i++) {
      if (list[i].x === tx && list[i].y === ty) return i;
    }
    return -1;
  }

  // ---- interaction -----------------------------------------------------------
  // probe=true returns a {label, run} without executing, for the hint line.

  function resolveInteraction() {
    const st = G.state;
    const snap = time.snapshot();
    const night = time.isNight(snap.minuteOfDay);
    const here = playerTile();
    const face = facingTile();

    if (G.scene === "house") return resolveHouseInteraction(here, face);

    // pick up drops / shells / weeds at feet or ahead
    for (const spot of [here, face]) {
      const di = findAt(st.drops, spot.x, spot.y);
      if (di !== -1) {
        const it = items.get(st.drops[di].id);
        return { label: "Pick up " + it.name, run: () => {
          if (S.pocketsFull(st, st.drops[di].id)) { ui.toast("🎒 Pockets are full!"); audio.play("error"); return; }
          const d = st.drops.splice(di, 1)[0];
          gainItem(d.id, 1);
        } };
      }
      const si = findAt(st.daily.shells, spot.x, spot.y);
      if (si !== -1) {
        return { label: "Pick up Sea Shell", run: () => {
          if (S.pocketsFull(st, "shell")) { ui.toast("🎒 Pockets are full!"); audio.play("error"); return; }
          st.daily.shells.splice(si, 1);
          gainItem("shell", 1);
        } };
      }
      const wi = findAt(st.daily.weeds, spot.x, spot.y);
      if (wi !== -1) {
        return { label: "Pull weeds", run: () => {
          st.daily.weeds.splice(wi, 1);
          gainItem("weed", 1);
        } };
      }
    }

    // net swing
    if (st.player.tool === "net") {
      const target = nearestBug(1.8);
      if (target) {
        return { label: "Swing net", run: () => swingNet(target) };
      }
    }

    // talk to an npc ahead
    const n = npcAt(face.x, face.y, night) ||
      npcAt(face.x + core.DIRS[st.player.dir][0], face.y + core.DIRS[st.player.dir][1], night);
    if (n) {
      if (n.def.id === "boaris") return { label: "Talk to Boaris (shop)", run: openShopFlow };
      if (n.def.id === "b4nk") return { label: "Talk to B-4NK (loans)", run: openBankFlow };
      return { label: "Talk to " + n.def.name, run: () => talkTo(n) };
    }

    // notice board
    if (G.world.board.x === face.x && G.world.board.y === face.y) {
      return { label: "Read the notice board", run: () => {
        const line = dialogue.fill(G.rand.pick(dialogue.BOARD), vars());
        ui.openDialogue("Notice Board", [line], null);
      } };
    }

    // building doors
    for (const b of G.world.buildings) {
      if (b.doorX === face.x && b.doorY === face.y) {
        if (b.type === "shop") return { label: "Enter the shop", run: openShopFlow };
        if (b.type === "bank") return { label: "Visit B-4NK", run: openBankFlow };
        if (b.type === "home") return { label: "Enter your home", run: enterHouse };
        const owner = npc.VILLAGERS.find((v) => v.house === b.houseIndex);
        return { label: "Knock", run: () => {
          ui.openDialogue(owner ? owner.name + "'s House" : "A House",
            ["No answer. " + (owner ? owner.name + " must be out and about." : "It seems empty.")], null);
        } };
      }
    }

    // tree: shake
    const ti = G.world.treeMap[face.x + "," + face.y];
    if (ti !== undefined) {
      const tree = G.world.trees[ti];
      const hasFruit = tree.fruit && !st.fruitDown[ti];
      return { label: hasFruit ? "Shake the fruit tree" : "Shake the tree", run: () => {
        audio.play("shake");
        if (hasFruit) {
          st.fruitDown[ti] = st.daily.key;
          for (const [dx, dy] of [[-1, 1], [0, 1], [1, 1]]) {
            st.drops.push({ id: G.world.fruitKind, x: tree.x + dx, y: tree.y + dy });
          }
          ui.toast("🌳 Fruit tumbles down!");
        } else {
          ui.toast(G.rand.pick(["🍃 A few leaves drift down.", "🌳 Rustle rustle. Nothing.", "🐦 A startled bird flies off!"]));
        }
      } };
    }

    // rock: money rock with shovel
    const ri = G.world.rockMap[face.x + "," + face.y];
    if (ri !== undefined) {
      if (st.player.tool === "shovel" && !st.daily.rocksHit[ri]) {
        return { label: "Whack the rock", run: () => {
          st.daily.rocksHit[ri] = true;
          const amount = 100 * G.rand.int(2, 8);
          st.player.bells += amount;
          st.stats.bellsEarned += amount;
          audio.play("bells");
          ui.toast("💰 " + amount + " bells burst out of the rock!");
        } };
      }
      return { label: "A sturdy rock", run: () => {
        ui.toast(st.player.tool === "shovel" ? "🪨 This rock has given all it has today." : "🪨 Maybe a shovel could knock something loose…");
      } };
    }

    // dig spot
    for (const spot of [face, here]) {
      const gi = st.daily.digSpots.findIndex((s) => !s.taken && s.x === spot.x && s.y === spot.y);
      if (gi !== -1) {
        if (st.player.tool !== "shovel") {
          return { label: "Something's buried here…", run: () => ui.toast("⛏️ You need your shovel (press Q).") };
        }
        return { label: "Dig", run: () => {
          st.daily.digSpots[gi].taken = true;
          audio.play("dig");
          const res = fishing.digResult(G.rand);
          if (res.kind === "bells") {
            st.player.bells += res.amount;
            st.stats.bellsEarned += res.amount;
            audio.play("bells");
            ui.toast("💰 Dug up " + res.amount + " bells!");
          } else {
            st.stats.fossilsDug++;
            const isNew = S.registerCatch(st, "fossils", res.item.id);
            gainItem(res.item.id, 1, !isNew);
            if (isNew) { audio.play("fanfare"); ui.toast("🦴 NEW fossil: " + res.item.name + "!", true); }
          }
        } };
      }
    }

    // fishing
    const wk = worldgen.waterKind(G.world, face.x, face.y);
    if (wk) {
      if (st.player.tool !== "rod") {
        return { label: "The water glitters", run: () => ui.toast("🎣 Equip your fishing rod (press Q) to fish.") };
      }
      return { label: "Cast your line (" + wk + ")", run: () => startFishing(face, wk) };
    }

    return null;
  }

  function resolveHouseInteraction(here, face) {
    const st = G.state;
    const fi = st.house.furniture.findIndex((f) => f.x === face.x && f.y === face.y);
    if (fi !== -1) {
      const it = items.get(st.house.furniture[fi].id);
      return { label: "Pick up " + it.name, run: () => {
        if (S.pocketsFull(st, it.id)) { ui.toast("🎒 Pockets are full!"); audio.play("error"); return; }
        st.house.furniture.splice(fi, 1);
        gainItem(it.id, 1);
      } };
    }
    const size = S.houseSize(st);
    if (face.x >= 0 && face.y >= 0 && face.x < size.w && face.y < size.h) {
      return { label: "Place furniture here", run: () => {
        ui.openPlacePicker(st, (slotIdx, slot) => {
          const target = facingTile();
          if (st.house.furniture.some((f) => f.x === target.x && f.y === target.y)) {
            ui.toast("Something is already there."); return;
          }
          S.removeItem(st, slot.id, 1);
          st.house.furniture.push({ id: slot.id, x: target.x, y: target.y });
          ui.closePanel();
          audio.play("pickup");
        });
      } };
    }
    return null;
  }

  // ---- npc talk ----------------------------------------------------------------

  function talkTo(n) {
    n.speaking = true;
    n.dir = G.state.player.dir === "left" ? "right" : G.state.player.dir === "right" ? "left" : n.dir;
    const result = npc.converse(G.state, n, vars(), G.rand);
    ui.openDialogue(n.def.name, result.lines, () => {
      n.speaking = false;
      if (result.gift) gainItem(result.gift, 1);
      if (G.state.quest && G.state.quest.complete) {
        const reward = npc.completeQuest(G.state);
        if (reward) { audio.play("bells"); ui.toast("📜 Quest complete! +" + reward + " bells", true); }
      }
      save();
    });
  }

  // ---- shop / bank --------------------------------------------------------------

  function openShopFlow() {
    audio.play("door");
    const refresh = () => openShopPanel();
    function openShopPanel() {
      ui.openShop(G.state, G.state.daily.shopStock,
        (id) => {
          if (S.buyItem(G.state, id)) { audio.play("buy"); ui.toast("🛍️ Bought " + items.get(id).name + "!"); }
          else { audio.play("error"); ui.toast(G.state.player.bells < items.buyPrice(id) ? "🐗 Not enough bells, friend!" : "🎒 No room in your pockets!"); }
        },
        (slotIdx, slot) => {
          const it = items.get(slot.id);
          if (it && it.kind === "tool") { ui.toast("🐗 Keep your tools, you'll need them!"); return; }
          const got = S.sellSlot(G.state, slotIdx, 1);
          if (got > 0) { audio.play("bells"); ui.toast("💰 Sold for " + got + " bells"); }
        },
        refresh);
    }
    openShopPanel();
  }

  function openBankFlow() {
    const refresh = () => openBankPanel();
    function openBankPanel() {
      ui.openBank(G.state, (amt) => {
        const before = G.state.loan.tier;
        const res = S.payLoan(G.state, amt);
        if (res.paid === 0) { audio.play("error"); ui.toast("🤖 INSUFFICIENT FUNDS. BEEP."); return; }
        audio.play("bells");
        if (res.upgraded) {
          audio.play("fanfare");
          ui.toast("🏡 LOAN CLEARED! Your home grew into a " + S.houseName(G.state) + "!", true);
          if (before < G.state.loan.tier) save();
        } else {
          ui.toast("🤖 Paid " + res.paid.toLocaleString() + " bells. " + S.loanRemaining(G.state).toLocaleString() + " to go.");
        }
      }, refresh);
    }
    openBankPanel();
  }

  // ---- house ------------------------------------------------------------------

  function enterHouse() {
    audio.play("door");
    const size = S.houseSize(G.state);
    G.scene = "house";
    G.housePos = { x: Math.floor(size.w / 2), y: size.h - 1.2 };
    G.state.player.dir = "up";
  }

  function exitHouse() {
    audio.play("door");
    G.scene = "village";
    if (G.world.home) {
      G.state.player.x = G.world.home.doorX;
      G.state.player.y = G.world.home.doorY + 1;
    }
    G.state.player.dir = "down";
    save();
  }

  // ---- fishing -------------------------------------------------------------------

  function startFishing(at, kind) {
    audio.play("splash");
    G.mode = "fishing";
    G.fishingS = {
      bobberX: at.x, bobberY: at.y, kind,
      phase: "wait", waitMs: fishing.castWaitMs(G.rand),
      fish: null, windowMs: 0,
    };
  }

  function updateFishing(dt, presses) {
    const f = G.fishingS;
    const snap = time.snapshot();
    const night = time.isNight(snap.minuteOfDay);
    let acted = presses.includes(" ") || presses.includes("e") || presses.includes("Enter");
    const moved = presses.some((k) => ["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "w", "a", "s", "d", "Escape"].includes(k));
    if (moved) { endFishing(); return; }
    if (f.phase === "wait") {
      f.waitMs -= dt;
      if (acted) { ui.toast("🎣 Reeled in too early."); endFishing(); return; }
      if (f.waitMs <= 0) {
        f.fish = fishing.pickFish(G.rand, f.kind, snap.season, night);
        if (!f.fish) { endFishing(); return; }
        f.phase = "bite";
        f.windowMs = fishing.biteWindowMs(f.fish);
        audio.play("bite");
      }
    } else if (f.phase === "bite") {
      f.windowMs -= dt;
      if (acted) {
        const fish = f.fish;
        G.state.stats.fishCaught++;
        const isNew = S.registerCatch(G.state, "fish", fish.id);
        gainItem(fish.id, 1, !isNew);
        if (isNew) { audio.play("fanfare"); ui.toast("🐟 NEW catch: " + fish.name + "! (" + fish.sell + " 🔔)", true); }
        else audio.play("catch");
        endFishing();
        return;
      }
      if (f.windowMs <= 0) {
        audio.play("miss");
        ui.toast("💨 It got away…");
        endFishing();
      }
    }
  }

  function endFishing() {
    G.fishingS = null;
    G.mode = "play";
  }

  // ---- bugs --------------------------------------------------------------------

  function updateBugs(dt) {
    const snap = time.snapshot();
    const night = time.isNight(snap.minuteOfDay);
    G.bugTimer -= dt;
    if (G.bugTimer <= 0) {
      G.bugTimer = 2500 + G.rand.next() * 3000;
      if (G.bugs.length < 3 && G.scene === "village") spawnBug(snap.season, night);
    }
    const p = G.state.player;
    for (let i = G.bugs.length - 1; i >= 0; i--) {
      const b = G.bugs[i];
      b.age += dt;
      if (b.age > b.ttl || core.dist(b.x, b.y, p.x, p.y) > 22) { G.bugs.splice(i, 1); continue; }
      if (b.def.habitat === "air" || b.def.habitat === "flowers") {
        b.x = b.ax + Math.sin(b.age / 800 + b.phase) * 1.6;
        b.y = b.ay + Math.cos(b.age / 1100 + b.phase) * 1.1;
      } else if (b.def.habitat === "ground") {
        if (G.rand.chance(0.008)) { b.ax += G.rand.int(-1, 1) * 0.5; b.ay += G.rand.int(-1, 1) * 0.5; }
        b.x = b.ax; b.y = b.ay;
      } // tree bugs sit still
    }
  }

  function spawnBug(season, night) {
    const p = G.state.player;
    let habitat, ax, ay;
    const roll = G.rand.next();
    if (roll < 0.3 && G.world.flowers.length) {
      const fl = G.rand.pick(G.world.flowers);
      habitat = "flowers"; ax = fl.x; ay = fl.y - 0.4;
    } else if (roll < 0.55 && G.world.trees.length) {
      const tr = G.rand.pick(G.world.trees);
      habitat = "trees"; ax = tr.x; ay = tr.y + 0.2;
    } else if (roll < 0.8) {
      habitat = "ground";
      ax = Math.round(p.x) + G.rand.int(-8, 8); ay = Math.round(p.y) + G.rand.int(-8, 8);
      if (!worldgen.isWalkable(G.world, ax, ay)) return;
    } else {
      habitat = "air";
      ax = p.x + G.rand.int(-7, 7); ay = p.y + G.rand.int(-5, 5);
    }
    if (core.dist(ax, ay, p.x, p.y) > 16) return;
    const def = fishing.pickBug(G.rand, habitat, season, night);
    if (!def) return;
    G.bugs.push({ def, ax, ay, x: ax, y: ay, age: 0, ttl: 18000 + G.rand.next() * 18000, phase: G.rand.next() * 6.28 });
  }

  function nearestBug(maxDist) {
    const p = G.state.player;
    let best = null, bestD = maxDist;
    for (const b of G.bugs) {
      const d = core.dist(b.x, b.y, p.x, p.y);
      if (d < bestD) { best = b; bestD = d; }
    }
    return best;
  }

  function swingNet(bug) {
    G.swing = 280;
    audio.play("shake");
    setTimeout(() => {
      const idx = G.bugs.indexOf(bug);
      if (idx === -1) return;
      G.bugs.splice(idx, 1);
      if (G.rand.chance(fishing.bugCatchChance(bug.def))) {
        G.state.stats.bugsCaught++;
        const isNew = S.registerCatch(G.state, "bugs", bug.def.id);
        gainItem(bug.def.id, 1, !isNew);
        if (isNew) { audio.play("fanfare"); ui.toast("🦋 NEW catch: " + bug.def.name + "! (" + bug.def.sell + " 🔔)", true); }
        else audio.play("catch");
      } else {
        audio.play("miss");
        ui.toast("💨 The " + bug.def.name + " got away!");
      }
    }, 200);
  }

  // ---- inventory panel wiring ------------------------------------------------------

  function openInventoryFlow() {
    const st = G.state;
    const refresh = () => openInventoryFlow();
    ui.openInventory(st, [
      {
        label: "Equip",
        visible: (slot) => items.get(slot.id) && items.get(slot.id).kind === "tool",
        run: (i, slot) => { st.player.tool = slot.id; ui.toast("Equipped " + items.get(slot.id).name); },
      },
      {
        label: "Drop",
        visible: () => G.scene === "village",
        run: (i, slot) => {
          const p = playerTile();
          S.removeItem(st, slot.id, 1);
          st.drops.push({ id: slot.id, x: p.x, y: p.y });
          if (st.player.tool === slot.id && S.countItem(st, slot.id) === 0) st.player.tool = null;
        },
      },
    ], refresh);
  }

  // ---- movement ----------------------------------------------------------------------

  function walkableVillage(x, y) {
    return worldgen.isWalkable(G.world, Math.round(x), Math.round(y));
  }

  function walkableHouse(x, y) {
    const size = S.houseSize(G.state);
    const tx = Math.round(x), ty = Math.round(y);
    if (tx < 0 || ty < 0 || tx >= size.w || ty >= size.h) return false;
    for (const f of G.state.house.furniture) {
      const it = items.get(f.id);
      if (it && it.shape === "rug") continue;
      if (f.x === tx && f.y === ty) return false;
    }
    return true;
  }

  function updateMovement(dt) {
    const a = input.axis();
    if (a.dx === 0 && a.dy === 0) { G.walking = false; return; }
    const st = G.state;
    const speed = (a.run ? RUN_SPEED : WALK_SPEED) * dt;
    if (a.dx < 0) st.player.dir = "left";
    else if (a.dx > 0) st.player.dir = "right";
    else if (a.dy < 0) st.player.dir = "up";
    else if (a.dy > 0) st.player.dir = "down";
    const norm = a.dx !== 0 && a.dy !== 0 ? Math.SQRT1_2 : 1;
    const walkable = G.scene === "house" ? walkableHouse : walkableVillage;
    const pos = G.scene === "house" ? G.housePos : st.player;
    const nx = pos.x + a.dx * speed * norm;
    const ny = pos.y + a.dy * speed * norm;
    if (walkable(nx, pos.y)) pos.x = nx;
    if (walkable(pos.x, ny)) pos.y = ny;
    G.walking = true;

    // stepping onto the door mat exits the house
    if (G.scene === "house") {
      const size = S.houseSize(st);
      if (Math.round(pos.x) === Math.floor(size.w / 2) && Math.round(pos.y) === size.h - 1 && st.player.dir === "down" && pos.y > size.h - 1.1) {
        exitHouse();
      }
    }
  }

  // ---- frame ---------------------------------------------------------------------------

  function frame(t) {
    requestAnimationFrame(frame);
    const dt = Math.min(t - G.lastT || 16, 100);
    G.lastT = t;
    if (!G.state || G.mode === "title") return;

    const snap = time.snapshot();
    const night = time.isNight(snap.minuteOfDay);

    // day rollover
    if (G.state.daily.key !== snap.dayKey) {
      S.dailyRefresh(G.state, G.world, snap.dayKey);
      if (G.groundSeason !== snap.season) {
        G.groundSeason = snap.season;
        G.ground = render.prerenderGround(G.world, snap.season);
      }
      ui.toast("🌅 A new day dawns in " + G.state.villageName + "!", true);
      save();
    }

    const presses = input.drain();
    handleKeys(presses);

    const uiBlocked = ui.dialogueOpen() || ui.currentPanel();
    if (!uiBlocked) {
      if (G.mode === "fishing") updateFishing(dt, presses);
      else updateMovement(dt);
    }
    if (G.scene === "village") {
      const r = G.rand;
      for (const v of activeVillagers(night)) npc.tick(v, dt, G.world, r, isOccupiedByNpc);
      updateBugs(dt);
    }
    if (G.swing > 0) G.swing -= dt;

    // autosave
    G.saveTimer += dt;
    if (G.saveTimer > 30000) { G.saveTimer = 0; save(); }

    draw(t, snap, night, uiBlocked);
  }

  function handleKeys(presses) {
    for (const k of presses) {
      if (k === "m") {
        const muted = audio.toggleMute();
        ui.toast(muted ? "🔇 Sound off" : "🔊 Sound on");
        continue;
      }
      if (ui.dialogueOpen()) {
        if (k === " " || k === "e" || k === "Enter") ui.advanceDialogue();
        continue;
      }
      if (ui.currentPanel()) {
        if (k === "Escape" || (k === "i" && ui.currentPanel() === "inventory") || (k === "j" && ui.currentPanel() === "journal")) {
          ui.closePanel();
        }
        continue;
      }
      if (G.mode === "fishing") continue; // handled in updateFishing
      if (k === " " || k === "e") {
        const act = resolveInteraction();
        if (act) act.run();
      } else if (k === "q") {
        cycleTool();
      } else if (k === "i" || k === "Tab") {
        openInventoryFlow();
      } else if (k === "j") {
        ui.openJournal(G.state);
      } else if (k === "h") {
        ui.toast("Move WASD · Space interact · Q tool · I pockets · J journal · M mute", true);
      }
    }
  }

  function cycleTool() {
    const st = G.state;
    const owned = [null, "rod", "net", "shovel"].filter((id) => id === null || S.countItem(st, id) > 0);
    const cur = owned.indexOf(st.player.tool);
    st.player.tool = owned[(cur + 1) % owned.length];
    const it = st.player.tool ? items.get(st.player.tool) : null;
    ui.toast(it ? it.icon + " " + it.name + " equipped" : "👐 Hands free");
  }

  // ---- drawing -----------------------------------------------------------------------------

  function draw(t, snap, night, uiBlocked) {
    ctx.imageSmoothingEnabled = false;
    if (G.scene === "house") { drawHouse(t); updateHUDLine(snap); return; }

    const st = G.state;
    const camX = core.clamp(st.player.x * TILE - canvas.width / 2, 0, Math.max(0, G.world.w * TILE - canvas.width));
    const camY = core.clamp(st.player.y * TILE - canvas.height / 2, 0, Math.max(0, G.world.h * TILE - canvas.height));

    ctx.fillStyle = "#1c2733";
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(G.ground, camX, camY, canvas.width, canvas.height, 0, 0, canvas.width, canvas.height);
    render.waterShimmer(ctx, G.world, camX, camY, canvas.width, canvas.height, t);

    const sx = (x) => x * TILE - camX;
    const sy = (y) => y * TILE - camY;

    // flat props
    for (const s of st.daily.digSpots) {
      if (s.taken) render.drawHole(ctx, sx(s.x), sy(s.y));
      else render.drawDigSpot(ctx, sx(s.x), sy(s.y));
    }
    for (const f of G.world.flowers) render.drawFlower(ctx, sx(f.x), sy(f.y), f.color, t);
    for (const w of st.daily.weeds) render.drawWeed(ctx, sx(w.x), sy(w.y), t);
    for (const s of st.daily.shells) render.drawIcon(ctx, "🐚", sx(s.x) + 16, sy(s.y) + 16, 16);
    for (const d of st.drops) {
      const it = items.get(d.id);
      render.drawIcon(ctx, it && it.icon ? it.icon : "📦", sx(d.x) + 16, sy(d.y) + 18, 18);
    }
    render.drawBoard(ctx, sx(G.world.board.x), sy(G.world.board.y));

    // depth-sorted entities
    const ents = [];
    for (const b of G.world.buildings) {
      ents.push({ base: (b.y + b.h) * TILE, draw: () => render.drawBuilding(ctx, { ...b, x: b.x, y: b.y }, snap.season) });
    }
    for (let i = 0; i < G.world.trees.length; i++) {
      const tr = G.world.trees[i];
      const fruitUp = tr.fruit && !st.fruitDown[i];
      ents.push({ base: (tr.y + 1) * TILE, draw: () => render.drawTree(ctx, sx(tr.x), sy(tr.y), fruitUp, G.world.fruitKind, snap.season, t) });
    }
    for (const r of G.world.rocks) {
      ents.push({ base: (r.y + 1) * TILE, draw: () => render.drawRock(ctx, sx(r.x), sy(r.y)) });
    }
    for (const n of activeVillagers(night).concat(G.staticNpcs)) {
      const mode = n.moving ? "walk" : "idle";
      ents.push({ base: (n.y + 1) * TILE, draw: () => render.drawCreature(ctx, n.def.species, mode, n.dir, sx(n.x) + 16, sy(n.y) + 28, t) });
    }
    ents.push({
      base: (st.player.y + 1) * TILE,
      draw: () => {
        render.drawCreature(ctx, "fox", G.walking ? "walk" : "idle", st.player.dir, sx(st.player.x) + 16, sy(st.player.y) + 28, t);
        if (st.player.tool) {
          const it = items.get(st.player.tool);
          render.drawIcon(ctx, it.icon, sx(st.player.x) + 30, sy(st.player.y) - 4, 14);
        }
        if (G.swing > 0) {
          ctx.strokeStyle = "rgba(255,255,255,0.8)";
          ctx.lineWidth = 3;
          ctx.beginPath();
          ctx.arc(sx(st.player.x) + 16, sy(st.player.y) + 8, 22, -0.6, 1.2);
          ctx.stroke();
        }
      },
    });
    ents.sort((a, b) => a.base - b.base);
    for (const e of ents) e.draw();

    // bugs above scenery
    for (const b of G.bugs) drawBug(b, t, night);

    // fishing bobber
    if (G.mode === "fishing" && G.fishingS) {
      const f = G.fishingS;
      const bx = sx(f.bobberX) + 16, by = sy(f.bobberY) + 16 + Math.sin(t / 300) * 2;
      ctx.strokeStyle = "rgba(255,255,255,0.5)";
      ctx.lineWidth = 1.5;
      ctx.beginPath();
      ctx.moveTo(sx(st.player.x) + 16, sy(st.player.y) - 2);
      ctx.lineTo(bx, by);
      ctx.stroke();
      ctx.fillStyle = f.phase === "bite" ? "#ff4757" : "#fff";
      ctx.beginPath(); ctx.arc(bx, by, f.phase === "bite" ? 6 : 4.5, 0, Math.PI * 2); ctx.fill();
      if (f.phase === "bite") {
        ctx.fillStyle = "#fff";
        ctx.font = "bold 26px sans-serif";
        ctx.textAlign = "center";
        ctx.fillText("!", bx, by - 18);
      }
    }

    render.nightOverlay(ctx, canvas.width, canvas.height, time.phase(snap.minuteOfDay));

    // firefly glow after the dark overlay
    if (night) {
      for (const b of G.bugs) {
        if (b.def.id !== "firefly") continue;
        const glow = 0.4 + 0.4 * Math.sin(t / 250 + b.phase * 7);
        ctx.fillStyle = "rgba(255, 240, 120," + glow.toFixed(2) + ")";
        ctx.beginPath(); ctx.arc(sx(b.x) + 16, sy(b.y) + 10, 4, 0, Math.PI * 2); ctx.fill();
      }
    }

    updateHUDLine(snap);
    const act = uiBlocked || G.mode !== "play" ? null : resolveInteraction();
    ui.setHint(G.mode === "fishing"
      ? (G.fishingS && G.fishingS.phase === "bite" ? "‼️ Space — NOW!" : "🎣 Wait for it…")
      : (act ? "[Space] " + act.label : null));
  }

  function drawBug(b, t, night) {
    const st = G.state;
    const camX = core.clamp(st.player.x * TILE - canvas.width / 2, 0, Math.max(0, G.world.w * TILE - canvas.width));
    const camY = core.clamp(st.player.y * TILE - canvas.height / 2, 0, Math.max(0, G.world.h * TILE - canvas.height));
    const px = b.x * TILE - camX + 16, py = b.y * TILE - camY + 10;
    const flap = Math.sin(t / 80 + b.phase) * 3;
    const colors = { cabbagew: "#f5f6fa", monarch: "#e67e22", honeybee: "#f1c40f", ladybug: "#e74c3c", dragonfly: "#00cec9", cricket: "#2d3436", firefly: "#dfe6a0", cicada: "#7f6a4f", stag: "#3d2f23", atlas: "#a0522d", mantis: "#2ecc71", snowflea: "#dfe6e9", tarantula: "#2d3436" };
    ctx.fillStyle = colors[b.def.id] || "#999";
    if (b.def.habitat === "air" || b.def.habitat === "flowers") {
      ctx.beginPath(); ctx.ellipse(px - 4, py + flap, 4, 2.5, -0.5, 0, Math.PI * 2); ctx.fill();
      ctx.beginPath(); ctx.ellipse(px + 4, py - flap, 4, 2.5, 0.5, 0, Math.PI * 2); ctx.fill();
      ctx.fillStyle = "#444";
      ctx.beginPath(); ctx.ellipse(px, py, 2.5, 4, 0, 0, Math.PI * 2); ctx.fill();
    } else {
      ctx.beginPath(); ctx.ellipse(px, py + 8, 5, 3.5, 0, 0, Math.PI * 2); ctx.fill();
    }
  }

  function drawHouse(t) {
    const st = G.state;
    ctx.fillStyle = "#1b1410";
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    const size = S.houseSize(st);
    const { ox, oy } = render.drawInterior(ctx, size, st.house.furniture, canvas.width, canvas.height, t);
    render.drawCreature(ctx, "fox", G.walking ? "walk" : "idle", st.player.dir,
      ox + G.housePos.x * TILE + 16, oy + G.housePos.y * TILE + 28, t);
    const act = ui.dialogueOpen() || ui.currentPanel() ? null : resolveInteraction();
    ui.setHint(act ? "[Space] " + act.label : "Walk onto the mat to head outside");
  }

  function updateHUDLine(snap) {
    const st = G.state;
    const tool = st.player.tool ? items.get(st.player.tool) : null;
    let questText = null;
    if (st.quest && !st.quest.complete) {
      const giver = npc.VILLAGERS.find((v) => v.id === st.quest.npcId);
      questText = "📜 " + items.get(st.quest.itemId).name + " for " + (giver ? giver.name : "?");
    }
    ui.updateHUD({
      bells: st.player.bells,
      clockText: time.clock12(snap.hour, snap.minute),
      dateText: MONTHS[snap.month - 1] + " " + snap.day,
      seasonIcon: SEASON_ICONS[snap.season],
      toolText: tool ? tool.icon + " " + tool.name : "👐 Hands",
      questText,
    });
  }

  window.addEventListener("beforeunload", save);
  document.addEventListener("visibilitychange", () => { if (document.hidden) save(); });
  document.addEventListener("DOMContentLoaded", boot);
})();
