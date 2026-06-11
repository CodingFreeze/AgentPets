"use strict";
/* AgentPets Village — item, fish, bug, fossil and furniture catalogs. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));

  const TOOLS = {
    rod:    { id: "rod",    name: "Fishing Rod", icon: "🎣", price: 480 },
    net:    { id: "net",    name: "Bug Net",     icon: "🥅", price: 480 },
    shovel: { id: "shovel", name: "Shovel",      icon: "🪏", price: 580 },
  };

  const FRUIT_KINDS = ["apple", "orange", "peach", "pear", "cherry"];
  const FRUIT = {
    apple:  { id: "apple",  name: "Apple",  icon: "🍎", sell: 100 },
    orange: { id: "orange", name: "Orange", icon: "🍊", sell: 100 },
    peach:  { id: "peach",  name: "Peach",  icon: "🍑", sell: 100 },
    pear:   { id: "pear",   name: "Pear",   icon: "🍐", sell: 100 },
    cherry: { id: "cherry", name: "Cherry", icon: "🍒", sell: 100 },
  };

  // seasons: subset of [winter, spring, summer, autumn] or "all"
  // time: "day" | "night" | "all";  loc: "river" | "ocean"
  // weight: relative spawn weight (higher = more common)
  const FISH = [
    { id: "crucian",   name: "Crucian Carp",  loc: "river", seasons: "all",                time: "all",   weight: 30, sell: 160,  size: 1 },
    { id: "dace",      name: "Dace",          loc: "river", seasons: "all",                time: "night", weight: 22, sell: 240,  size: 2 },
    { id: "carp",      name: "Carp",          loc: "river", seasons: "all",                time: "all",   weight: 18, sell: 300,  size: 2 },
    { id: "bluegill",  name: "Bluegill",      loc: "river", seasons: ["spring", "summer", "autumn"], time: "day", weight: 24, sell: 180, size: 1 },
    { id: "catfish",   name: "Catfish",       loc: "river", seasons: ["spring", "summer"], time: "night", weight: 10, sell: 800,  size: 3 },
    { id: "salmon",    name: "Salmon",        loc: "river", seasons: ["autumn"],           time: "all",   weight: 12, sell: 700,  size: 3 },
    { id: "rainbow",   name: "Rainbow Trout", loc: "river", seasons: ["spring", "summer"], time: "day",   weight: 8,  sell: 900,  size: 2 },
    { id: "sturgeon",  name: "Sturgeon",      loc: "river", seasons: ["autumn", "winter"], time: "all",   weight: 3,  sell: 4500, size: 4 },
    { id: "goldtrout", name: "Golden Trout",  loc: "river", seasons: "all",                time: "all",   weight: 1,  sell: 9000, size: 2 },
    { id: "anchovy",   name: "Anchovy",       loc: "ocean", seasons: "all",                time: "day",   weight: 28, sell: 200,  size: 1 },
    { id: "horsemack", name: "Horse Mackerel",loc: "ocean", seasons: "all",                time: "all",   weight: 24, sell: 150,  size: 1 },
    { id: "seabass",   name: "Sea Bass",      loc: "ocean", seasons: "all",                time: "all",   weight: 26, sell: 400,  size: 4 },
    { id: "snapper",   name: "Red Snapper",   loc: "ocean", seasons: "all",                time: "all",   weight: 10, sell: 3000, size: 3 },
    { id: "olive",     name: "Olive Flounder",loc: "ocean", seasons: "all",                time: "all",   weight: 12, sell: 800,  size: 3 },
    { id: "squid",     name: "Squid",         loc: "ocean", seasons: ["winter", "spring"], time: "all",   weight: 14, sell: 500,  size: 2 },
    { id: "tuna",      name: "Tuna",          loc: "ocean", seasons: ["winter"],           time: "all",   weight: 4,  sell: 7000, size: 5 },
    { id: "shark",     name: "Hammerhead",    loc: "ocean", seasons: ["summer"],           time: "night", weight: 2,  sell: 8000, size: 5 },
    { id: "coelacanth",name: "Coelacanth",    loc: "ocean", seasons: "all",                time: "night", weight: 1,  sell: 15000,size: 5, rainOnly: false },
  ];

  // habitat: "flowers" | "trees" | "ground" | "air"
  const BUGS = [
    { id: "cabbagew",  name: "Cabbage Butterfly", habitat: "air",     seasons: ["spring", "summer"], time: "day",   weight: 30, sell: 160 },
    { id: "monarch",   name: "Monarch Butterfly", habitat: "flowers", seasons: ["spring", "autumn"], time: "day",   weight: 18, sell: 300 },
    { id: "honeybee",  name: "Honeybee",          habitat: "flowers", seasons: ["spring", "summer"], time: "day",   weight: 22, sell: 200 },
    { id: "ladybug",   name: "Ladybug",           habitat: "flowers", seasons: ["spring", "autumn"], time: "day",   weight: 16, sell: 200 },
    { id: "dragonfly", name: "Darner Dragonfly",  habitat: "air",     seasons: ["summer"],           time: "day",   weight: 16, sell: 230 },
    { id: "cricket",   name: "Cricket",           habitat: "ground",  seasons: ["autumn"],           time: "night", weight: 20, sell: 130 },
    { id: "firefly",   name: "Firefly",           habitat: "air",     seasons: ["summer"],           time: "night", weight: 18, sell: 300 },
    { id: "cicada",    name: "Brown Cicada",      habitat: "trees",   seasons: ["summer"],           time: "day",   weight: 24, sell: 250 },
    { id: "stag",      name: "Stag Beetle",       habitat: "trees",   seasons: ["summer"],           time: "night", weight: 8,  sell: 2000 },
    { id: "atlas",     name: "Atlas Moth",        habitat: "trees",   seasons: ["summer"],           time: "night", weight: 4,  sell: 3000 },
    { id: "mantis",    name: "Praying Mantis",    habitat: "flowers", seasons: ["summer", "autumn"], time: "day",   weight: 10, sell: 430 },
    { id: "snowflea",  name: "Snow Flea",         habitat: "ground",  seasons: ["winter"],           time: "all",   weight: 16, sell: 180 },
    { id: "tarantula", name: "Tarantula",         habitat: "ground",  seasons: ["summer"],           time: "night", weight: 2,  sell: 8000 },
  ];

  const FOSSILS = [
    { id: "ammonite",  name: "Ammonite",        sell: 1100 },
    { id: "trilobite", name: "Trilobite",       sell: 1300 },
    { id: "amber",     name: "Amber",           sell: 1200 },
    { id: "shellfos",  name: "Shell Fossil",    sell: 450 },
    { id: "fern",      name: "Fern Fossil",     sell: 1000 },
    { id: "rexskull",  name: "T. Rex Skull",    sell: 6000 },
    { id: "tritorso",  name: "Triceratops Torso", sell: 5500 },
    { id: "dinoegg",   name: "Dino Egg",        sell: 1400 },
  ];

  // Furniture is drawn procedurally in the house; shape + palette drive it.
  const FURNITURE = [
    { id: "chair_red",   name: "Cozy Chair",      price: 980,   shape: "chair", color: "#c0392b" },
    { id: "chair_blue",  name: "Tide Chair",      price: 980,   shape: "chair", color: "#2980b9" },
    { id: "table_wood",  name: "Wooden Table",    price: 1400,  shape: "table", color: "#8d6e3f" },
    { id: "table_stone", name: "Stone Table",     price: 1800,  shape: "table", color: "#95a5a6" },
    { id: "bed_leaf",    name: "Leafy Bed",       price: 2300,  shape: "bed",   color: "#27ae60" },
    { id: "bed_star",    name: "Stardust Bed",    price: 3200,  shape: "bed",   color: "#34495e" },
    { id: "lamp_paper",  name: "Paper Lantern",   price: 1100,  shape: "lamp",  color: "#f1c40f" },
    { id: "lamp_iron",   name: "Iron Lamp",       price: 1500,  shape: "lamp",  color: "#7f8c8d" },
    { id: "plant_palm",  name: "Potted Palm",     price: 900,   shape: "plant", color: "#16a085" },
    { id: "plant_cactus",name: "Cactus",          price: 800,   shape: "plant", color: "#2ecc71" },
    { id: "rug_round",   name: "Round Rug",       price: 700,   shape: "rug",   color: "#d35400" },
    { id: "rug_snow",    name: "Snowy Rug",       price: 700,   shape: "rug",   color: "#dfe6e9" },
    { id: "shelf_book",  name: "Bookshelf",       price: 2100,  shape: "shelf", color: "#a0522d" },
    { id: "tv_retro",    name: "Retro TV",        price: 2600,  shape: "tv",    color: "#2c3e50" },
    { id: "piano_toy",   name: "Toy Piano",       price: 3400,  shape: "piano", color: "#e74c3c" },
    { id: "clock_owl",   name: "Owl Clock",       price: 1300,  shape: "clock", color: "#6c5ce7" },
  ];

  const MISC = {
    weed:     { id: "weed",     name: "Clump of Weeds", icon: "🌿", sell: 10 },
    shell:    { id: "shell",    name: "Sea Shell",      icon: "🐚", sell: 90 },
    flowerbag:{ id: "flowerbag",name: "Flower Seeds",   icon: "🌱", price: 240, sell: 40 },
    medicine: { id: "medicine", name: "Medicine",       icon: "💊", price: 400, sell: 100 },
  };

  const byId = {};
  for (const t of Object.values(TOOLS)) byId[t.id] = Object.assign({ kind: "tool" }, t);
  for (const f of Object.values(FRUIT)) byId[f.id] = Object.assign({ kind: "fruit", stack: 10 }, f);
  for (const f of FISH) byId[f.id] = Object.assign({ kind: "fish", icon: "🐟" }, f);
  for (const b of BUGS) byId[b.id] = Object.assign({ kind: "bug", icon: "🦋" }, b);
  for (const f of FOSSILS) byId[f.id] = Object.assign({ kind: "fossil", icon: "🦴" }, f);
  for (const f of FURNITURE) byId[f.id] = Object.assign({ kind: "furniture", icon: "🪑", sell: Math.floor(f.price / 4) }, f);
  for (const m of Object.values(MISC)) byId[m.id] = Object.assign({ kind: "misc" }, m);

  function get(id) { return byId[id] || null; }
  function sellPrice(id) {
    const it = byId[id];
    if (!it) return 0;
    if (typeof it.sell === "number") return it.sell;
    if (typeof it.price === "number") return Math.floor(it.price / 4);
    return 0;
  }
  function buyPrice(id) {
    const it = byId[id];
    return it && typeof it.price === "number" ? it.price : 0;
  }
  function stackLimit(id) {
    const it = byId[id];
    return it && it.stack ? it.stack : 1;
  }
  function inSeason(entry, season) {
    return entry.seasons === "all" || entry.seasons.indexOf(season) !== -1;
  }
  function inTime(entry, isNight) {
    return entry.time === "all" || (entry.time === "night") === !!isNight;
  }

  const items = {
    TOOLS, FRUIT, FRUIT_KINDS, FISH, BUGS, FOSSILS, FURNITURE, MISC,
    get, sellPrice, buyPrice, stackLimit, inSeason, inTime,
  };
  VG.items = items;
  if (typeof module !== "undefined" && module.exports) module.exports = items;
})();
