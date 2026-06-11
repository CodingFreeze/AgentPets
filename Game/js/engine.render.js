"use strict";
/* AgentPets Village — canvas renderer. Ground is pre-rendered to an
 * offscreen canvas; props, buildings and creatures are drawn per frame
 * in painter's order. All scenery is procedural pixel art; creatures
 * use the AgentPets sprite strips. */
(function () {
  const VG = (window.VG = window.VG || {});
  const core = VG.core, worldgen = VG.worldgen, items = VG.items;

  const TILE = 32;

  const GRASS_PALETTES = {
    spring: ["#6abe4f", "#5fb346", "#74c659"],
    summer: ["#4caf50", "#43a047", "#57bb5b"],
    autumn: ["#8aa84b", "#7d9b41", "#99b558"],
    winter: ["#cfd8dc", "#c5cfd4", "#dae3e6"],
  };
  const COLORS = {
    path: ["#c2a878", "#b89e6e", "#cbb184"],
    sand: ["#e8d49a", "#e0cc90", "#efdca6"],
    river: ["#4a90d9", "#4287cc", "#5b9ce0"],
    ocean: ["#2e6fb8", "#2966ab", "#3a7bc4"],
    bridge: ["#9a7142", "#8d663a", "#a67c4c"],
  };

  function tileShade(palette, x, y) {
    const h = core.tileHash(x, y, 7);
    return palette[Math.floor(h * palette.length)];
  }

  function prerenderGround(world, season) {
    const cv = document.createElement("canvas");
    cv.width = world.w * TILE;
    cv.height = world.h * TILE;
    const g = cv.getContext("2d");
    const grass = GRASS_PALETTES[season] || GRASS_PALETTES.summer;
    const T = worldgen.T;
    for (let y = 0; y < world.h; y++) {
      for (let x = 0; x < world.w; x++) {
        const t = worldgen.tileAt(world, x, y);
        const px = x * TILE, py = y * TILE;
        let pal = grass;
        if (t === T.PATH) pal = COLORS.path;
        else if (t === T.SAND) pal = COLORS.sand;
        else if (t === T.RIVER) pal = COLORS.river;
        else if (t === T.OCEAN) pal = COLORS.ocean;
        else if (t === T.BRIDGE) pal = COLORS.bridge;
        else if (t === T.BUILDING) pal = grass; // building drawn on top
        g.fillStyle = pal[0];
        g.fillRect(px, py, TILE, TILE);
        // speckle detail
        for (let i = 0; i < 4; i++) {
          const hx = core.tileHash(x * 4 + i, y, 11);
          const hy = core.tileHash(x, y * 4 + i, 13);
          g.fillStyle = pal[1 + Math.floor(core.tileHash(x + i, y - i, 17) * (pal.length - 1))];
          g.fillRect(px + Math.floor(hx * (TILE - 4)), py + Math.floor(hy * (TILE - 4)), 3, 3);
        }
        // winter snow dusting on grass
        if (t === T.GRASS && season === "winter" && core.tileHash(x, y, 23) > 0.5) {
          g.fillStyle = "rgba(255,255,255,0.7)";
          g.fillRect(px + 6, py + 6, 5, 3);
          g.fillRect(px + 18, py + 16, 6, 3);
        }
        // water rim where water touches land
        if (t === T.RIVER || t === T.OCEAN) {
          g.fillStyle = "rgba(255,255,255,0.35)";
          const landUp = !isWater(world, x, y - 1), landDown = !isWater(world, x, y + 1);
          const landLeft = !isWater(world, x - 1, y), landRight = !isWater(world, x + 1, y);
          if (landUp) g.fillRect(px, py, TILE, 3);
          if (landDown) g.fillRect(px, py + TILE - 3, TILE, 3);
          if (landLeft) g.fillRect(px, py, 3, TILE);
          if (landRight) g.fillRect(px + TILE - 3, py, 3, TILE);
        }
        if (t === T.BRIDGE) { // plank lines
          g.fillStyle = "rgba(0,0,0,0.18)";
          for (let i = 1; i < 4; i++) g.fillRect(px, py + i * 8, TILE, 1);
          g.fillRect(px, py, 2, TILE);
          g.fillRect(px + TILE - 2, py, 2, TILE);
        }
        if (t === T.PATH) { // cobble joints
          g.fillStyle = "rgba(0,0,0,0.10)";
          g.fillRect(px, py + (y % 2 ? 14 : 6), TILE, 1);
          g.fillRect(px + ((x + y) % 2 ? 8 : 20), py, 1, TILE);
        }
      }
    }
    return cv;
  }

  function isWater(world, x, y) {
    const t = worldgen.tileAt(world, x, y);
    return t === worldgen.T.RIVER || t === worldgen.T.OCEAN;
  }

  // ---- props -----------------------------------------------------------

  const FRUIT_COLORS = { apple: "#e74c3c", orange: "#e67e22", peach: "#ffb6a3", pear: "#b8d437", cherry: "#c0392b" };

  function drawTree(g, px, py, hasFruit, fruitKind, season, t) {
    const sway = Math.sin(t / 900 + px * 0.13) * 1.5;
    g.fillStyle = "rgba(0,0,0,0.20)";
    g.beginPath(); g.ellipse(px + 16, py + 30, 13, 5, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = "#6d4c2a";
    g.fillRect(px + 13, py + 8, 6, 24);
    let canopy = "#2f9e44", canopy2 = "#37b24d";
    if (season === "autumn") { canopy = "#d9742b"; canopy2 = "#e8920f"; }
    if (season === "winter") { canopy = "#86a8a0"; canopy2 = "#a7c4bc"; }
    if (season === "spring") { canopy = "#40b35a"; canopy2 = "#56c46c"; }
    g.fillStyle = canopy;
    g.beginPath(); g.ellipse(px + 16 + sway, py + 2, 17, 14, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = canopy2;
    g.beginPath(); g.ellipse(px + 10 + sway, py - 4, 10, 8, 0, 0, Math.PI * 2); g.fill();
    g.beginPath(); g.ellipse(px + 23 + sway, py - 2, 9, 8, 0, 0, Math.PI * 2); g.fill();
    if (season === "winter") {
      g.fillStyle = "rgba(255,255,255,0.8)";
      g.beginPath(); g.ellipse(px + 14 + sway, py - 7, 11, 4, 0, 0, Math.PI * 2); g.fill();
    }
    if (hasFruit) {
      g.fillStyle = FRUIT_COLORS[fruitKind] || "#e74c3c";
      const spots = [[6, -2], [16, 4], [25, -4]];
      for (const [fx, fy] of spots) {
        g.beginPath(); g.arc(px + fx + sway, py + fy, 3.4, 0, Math.PI * 2); g.fill();
      }
    }
  }

  function drawRock(g, px, py) {
    g.fillStyle = "rgba(0,0,0,0.18)";
    g.beginPath(); g.ellipse(px + 16, py + 26, 12, 4, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = "#8b9298";
    g.beginPath(); g.ellipse(px + 16, py + 17, 12, 9, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = "#a3abb1";
    g.beginPath(); g.ellipse(px + 12, py + 14, 6, 4, 0, 0, Math.PI * 2); g.fill();
  }

  function drawFlower(g, px, py, color, t) {
    const sway = Math.sin(t / 700 + px) * 1;
    g.strokeStyle = "#2d7a35";
    g.lineWidth = 2;
    g.beginPath(); g.moveTo(px + 16, py + 28); g.lineTo(px + 16 + sway, py + 16); g.stroke();
    g.fillStyle = color;
    for (let i = 0; i < 5; i++) {
      const a = (i / 5) * Math.PI * 2;
      g.beginPath();
      g.arc(px + 16 + sway + Math.cos(a) * 4, py + 14 + Math.sin(a) * 4, 3, 0, Math.PI * 2);
      g.fill();
    }
    g.fillStyle = "#f6e58d";
    g.beginPath(); g.arc(px + 16 + sway, py + 14, 2.6, 0, Math.PI * 2); g.fill();
  }

  function drawWeed(g, px, py, t) {
    g.strokeStyle = "#3e8e41";
    g.lineWidth = 2;
    for (let i = -1; i <= 1; i++) {
      const sway = Math.sin(t / 600 + px + i) * 1.5;
      g.beginPath();
      g.moveTo(px + 16 + i * 5, py + 28);
      g.quadraticCurveTo(px + 16 + i * 7 + sway, py + 18, px + 16 + i * 9 + sway, py + 12);
      g.stroke();
    }
  }

  function drawDigSpot(g, px, py) {
    g.strokeStyle = "rgba(96,64,32,0.9)";
    g.lineWidth = 3;
    g.beginPath();
    g.moveTo(px + 10, py + 10); g.lineTo(px + 22, py + 22);
    g.moveTo(px + 22, py + 10); g.lineTo(px + 10, py + 22);
    g.stroke();
  }

  function drawHole(g, px, py) {
    g.fillStyle = "#5d4023";
    g.beginPath(); g.ellipse(px + 16, py + 16, 9, 6, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = "#3c2a17";
    g.beginPath(); g.ellipse(px + 16, py + 16, 6, 4, 0, 0, Math.PI * 2); g.fill();
  }

  function drawIcon(g, icon, px, py, size) {
    g.font = (size || 18) + "px serif";
    g.textAlign = "center";
    g.textBaseline = "middle";
    g.fillText(icon, px, py);
  }

  // ---- buildings ---------------------------------------------------------

  const BUILDING_STYLE = {
    shop:  { wall: "#e9c46a", roof: "#c0392b", sign: "🛍️" },
    bank:  { wall: "#bdc3c7", roof: "#34495e", sign: "🔔" },
    home:  { wall: "#f4e2c8", roof: "#2980b9", sign: "" },
    house: { wall: "#d9b48f", roof: "#7f5539", sign: "" },
  };

  function drawBuilding(g, b, season) {
    const px = b.x * TILE, py = b.y * TILE;
    const w = b.w * TILE, h = b.h * TILE;
    const style = BUILDING_STYLE[b.type] || BUILDING_STYLE.house;
    const roofH = Math.floor(h * 0.45);
    // shadow
    g.fillStyle = "rgba(0,0,0,0.15)";
    g.fillRect(px + 4, py + h - 4, w, 6);
    // wall
    g.fillStyle = style.wall;
    g.fillRect(px, py + roofH, w, h - roofH);
    g.strokeStyle = "rgba(0,0,0,0.25)";
    g.lineWidth = 2;
    g.strokeRect(px + 1, py + roofH + 1, w - 2, h - roofH - 2);
    // roof
    g.fillStyle = style.roof;
    g.beginPath();
    g.moveTo(px - 6, py + roofH);
    g.lineTo(px + w / 2, py - 6);
    g.lineTo(px + w + 6, py + roofH);
    g.closePath();
    g.fill();
    if (season === "winter") {
      g.fillStyle = "rgba(255,255,255,0.85)";
      g.beginPath();
      g.moveTo(px + 2, py + roofH - 2);
      g.lineTo(px + w / 2, py - 2);
      g.lineTo(px + w - 2, py + roofH - 2);
      g.closePath();
      g.fill();
    }
    // door
    const dx = b.doorX * TILE, dy = b.doorY * TILE;
    g.fillStyle = "#5d4023";
    g.fillRect(dx + 5, dy + 4, TILE - 10, TILE - 4);
    g.fillStyle = "#f1c40f";
    g.fillRect(dx + TILE - 12, dy + 16, 3, 3);
    // windows
    g.fillStyle = "#aee3ff";
    const wy = py + roofH + 8;
    g.fillRect(px + 8, wy, 12, 10);
    g.fillRect(px + w - 20, wy, 12, 10);
    g.strokeStyle = "rgba(0,0,0,0.3)";
    g.lineWidth = 1;
    g.strokeRect(px + 8, wy, 12, 10);
    g.strokeRect(px + w - 20, wy, 12, 10);
    // sign
    if (style.sign) drawIcon(g, style.sign, px + w / 2, py + roofH + 2, 18);
  }

  function drawBoard(g, px, py) {
    g.fillStyle = "#6d4c2a";
    g.fillRect(px + 6, py + 10, 4, 20);
    g.fillRect(px + 22, py + 10, 4, 20);
    g.fillStyle = "#9a7142";
    g.fillRect(px + 2, py - 2, 28, 16);
    g.strokeStyle = "rgba(0,0,0,0.3)";
    g.strokeRect(px + 2, py - 2, 28, 16);
    g.fillStyle = "#f5e9d0";
    g.fillRect(px + 5, py + 1, 22, 10);
  }

  // ---- creatures -----------------------------------------------------------

  const FACES_LEFT = {}; // species that face left in their source art

  function drawCreature(g, species, mode, dir, px, py, t, sizePx) {
    const size = sizePx || 46;
    g.fillStyle = "rgba(0,0,0,0.22)";
    g.beginPath(); g.ellipse(px, py + 2, size * 0.28, size * 0.10, 0, 0, Math.PI * 2); g.fill();
    const frame = VG.assets.spriteFrame(species, mode, t);
    if (!frame) { drawIcon(g, "❓", px, py - size / 2, 24); return; }
    const facesLeft = !!FACES_LEFT[species];
    const flip = (dir === "left") !== facesLeft;
    g.save();
    g.imageSmoothingEnabled = false;
    g.translate(px, py);
    if (flip) g.scale(-1, 1);
    g.drawImage(frame.img, frame.sx, frame.sy, frame.size, frame.size,
      -size / 2, -size + 6, size, size);
    g.restore();
  }

  // ---- house interior ---------------------------------------------------

  function drawInterior(g, size, furniture, canvasW, canvasH, t) {
    const w = size.w * TILE, h = size.h * TILE;
    const ox = Math.floor((canvasW - w) / 2), oy = Math.floor((canvasH - h) / 2);
    g.fillStyle = "#1b1410";
    g.fillRect(0, 0, canvasW, canvasH);
    // walls
    g.fillStyle = "#c8966a";
    g.fillRect(ox - 10, oy - 26, w + 20, 26);
    g.fillStyle = "#b07f50";
    g.fillRect(ox - 10, oy - 6, w + 20, 6);
    // floor planks
    for (let y = 0; y < size.h; y++) {
      for (let x = 0; x < size.w; x++) {
        g.fillStyle = (x + y) % 2 ? "#deb887" : "#d2a878";
        g.fillRect(ox + x * TILE, oy + y * TILE, TILE, TILE);
      }
    }
    g.strokeStyle = "rgba(0,0,0,0.35)";
    g.lineWidth = 3;
    g.strokeRect(ox - 1, oy - 1, w + 2, h + 2);
    // door mat at bottom center
    const doorTx = Math.floor(size.w / 2);
    g.fillStyle = "#a33b2e";
    g.fillRect(ox + doorTx * TILE + 3, oy + (size.h - 1) * TILE + 6, TILE - 6, TILE - 10);
    // furniture
    for (const f of furniture) {
      const item = items.get(f.id);
      if (item) drawFurniture(g, item.shape, item.color, ox + f.x * TILE, oy + f.y * TILE, t);
    }
    return { ox, oy };
  }

  function drawFurniture(g, shape, color, px, py, t) {
    g.save();
    switch (shape) {
      case "chair":
        g.fillStyle = color;
        g.fillRect(px + 7, py + 4, 18, 8);   // back
        g.fillRect(px + 7, py + 12, 18, 10); // seat
        g.fillStyle = "rgba(0,0,0,0.4)";
        g.fillRect(px + 8, py + 22, 4, 7); g.fillRect(px + 20, py + 22, 4, 7);
        break;
      case "table":
        g.fillStyle = color;
        g.fillRect(px + 3, py + 8, 26, 9);
        g.fillStyle = "rgba(0,0,0,0.4)";
        g.fillRect(px + 5, py + 17, 4, 11); g.fillRect(px + 23, py + 17, 4, 11);
        break;
      case "bed":
        g.fillStyle = "#fff";
        g.fillRect(px + 3, py + 4, 26, 10);
        g.fillStyle = color;
        g.fillRect(px + 3, py + 12, 26, 14);
        g.strokeStyle = "rgba(0,0,0,0.3)"; g.lineWidth = 2;
        g.strokeRect(px + 3, py + 4, 26, 22);
        break;
      case "lamp": {
        const glow = 0.5 + 0.2 * Math.sin((t || 0) / 500);
        g.fillStyle = "rgba(0,0,0,0.4)";
        g.fillRect(px + 14, py + 12, 4, 16);
        g.fillStyle = color;
        g.beginPath(); g.moveTo(px + 8, py + 12); g.lineTo(px + 24, py + 12); g.lineTo(px + 20, py + 2); g.lineTo(px + 12, py + 2); g.closePath(); g.fill();
        g.fillStyle = "rgba(255,236,150," + glow + ")";
        g.beginPath(); g.arc(px + 16, py + 8, 10, 0, Math.PI * 2); g.fill();
        break;
      }
      case "plant":
        g.fillStyle = "#a0522d";
        g.fillRect(px + 10, py + 18, 12, 10);
        g.fillStyle = color;
        g.beginPath(); g.ellipse(px + 16, py + 10, 9, 9, 0, 0, Math.PI * 2); g.fill();
        break;
      case "rug":
        g.fillStyle = color;
        g.beginPath(); g.ellipse(px + 16, py + 16, 14, 10, 0, 0, Math.PI * 2); g.fill();
        g.strokeStyle = "rgba(0,0,0,0.2)";
        g.beginPath(); g.ellipse(px + 16, py + 16, 9, 6, 0, 0, Math.PI * 2); g.stroke();
        break;
      case "shelf":
        g.fillStyle = color;
        g.fillRect(px + 4, py, 24, 28);
        g.fillStyle = "rgba(255,255,255,0.2)";
        g.fillRect(px + 6, py + 4, 20, 8); g.fillRect(px + 6, py + 16, 20, 8);
        for (let i = 0; i < 4; i++) {
          g.fillStyle = ["#c0392b", "#2980b9", "#27ae60", "#f1c40f"][i];
          g.fillRect(px + 7 + i * 5, py + 5, 4, 6);
        }
        break;
      case "tv":
        g.fillStyle = color;
        g.fillRect(px + 4, py + 4, 24, 18);
        g.fillStyle = "#9ad0ec";
        g.fillRect(px + 7, py + 7, 18, 12);
        g.fillStyle = "rgba(0,0,0,0.4)";
        g.fillRect(px + 12, py + 22, 8, 5);
        break;
      case "piano":
        g.fillStyle = color;
        g.fillRect(px + 2, py + 2, 28, 16);
        g.fillStyle = "#fff";
        g.fillRect(px + 4, py + 12, 24, 6);
        g.fillStyle = "#000";
        for (let i = 0; i < 5; i++) g.fillRect(px + 6 + i * 5, py + 12, 2, 4);
        break;
      case "clock":
        g.fillStyle = color;
        g.beginPath(); g.arc(px + 16, py + 12, 10, 0, Math.PI * 2); g.fill();
        g.fillStyle = "#fff";
        g.beginPath(); g.arc(px + 16, py + 12, 7, 0, Math.PI * 2); g.fill();
        g.strokeStyle = "#000"; g.lineWidth = 1.5;
        const now = new Date();
        const ha = ((now.getHours() % 12) / 12) * Math.PI * 2 - Math.PI / 2;
        const ma = (now.getMinutes() / 60) * Math.PI * 2 - Math.PI / 2;
        g.beginPath(); g.moveTo(px + 16, py + 12); g.lineTo(px + 16 + Math.cos(ha) * 4, py + 12 + Math.sin(ha) * 4); g.stroke();
        g.beginPath(); g.moveTo(px + 16, py + 12); g.lineTo(px + 16 + Math.cos(ma) * 6, py + 12 + Math.sin(ma) * 6); g.stroke();
        break;
      default:
        g.fillStyle = color;
        g.fillRect(px + 6, py + 6, 20, 20);
    }
    g.restore();
  }

  // ---- atmosphere -----------------------------------------------------------

  function nightOverlay(g, w, h, phaseInfo) {
    let alpha = 0, color = "10, 16, 60";
    if (phaseInfo.name === "night") alpha = 0.45;
    else if (phaseInfo.name === "dusk") { alpha = 0.45 * phaseInfo.t; color = "40, 18, 60"; }
    else if (phaseInfo.name === "dawn") { alpha = 0.35 * (1 - phaseInfo.t); color = "60, 30, 50"; }
    if (alpha > 0.01) {
      g.fillStyle = "rgba(" + color + "," + alpha.toFixed(3) + ")";
      g.fillRect(0, 0, w, h);
    }
  }

  function waterShimmer(g, world, camX, camY, vw, vh, t) {
    g.fillStyle = "rgba(255,255,255,0.10)";
    const x0 = Math.floor(camX / TILE), y0 = Math.floor(camY / TILE);
    for (let y = y0; y < y0 + vh / TILE + 1; y++) {
      for (let x = x0; x < x0 + vw / TILE + 1; x++) {
        if (!isWater(world, x, y)) continue;
        const h = core.tileHash(x, y, 31);
        const ph = (t / 1400 + h * 6) % 1;
        if (ph < 0.18) {
          g.fillRect(x * TILE - camX + 6 + h * 14, y * TILE - camY + 10 + ((h * 37) % 12), 9, 2);
        }
      }
    }
  }

  VG.render = {
    TILE, prerenderGround, drawTree, drawRock, drawFlower, drawWeed,
    drawDigSpot, drawHole, drawIcon, drawBuilding, drawBoard, drawCreature,
    drawInterior, drawFurniture, nightOverlay, waterShimmer, FRUIT_COLORS,
  };
})();
