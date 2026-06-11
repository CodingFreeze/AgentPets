//! Item catalogs. Superset of the v1 JS game: adds the axe, wood, tree
//! saplings, plantable seeds, path kits, wallpaper/flooring, and
//! unassessed fossils (the museum curator identifies them).

use burrow::clock::Season;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Kind {
    Tool,
    Fruit,
    Fish,
    Bug,
    Fossil,
    FossilRaw,
    Furniture,
    Wallpaper,
    Flooring,
    Seed,
    Sapling,
    Misc,
}

pub struct Item {
    pub id: &'static str,
    pub name: &'static str,
    pub icon: &'static str,
    pub kind: Kind,
    pub buy: i64,  // 0 = not normally sold
    pub sell: i64,
    pub stack: i32,
}

const fn item(
    id: &'static str,
    name: &'static str,
    icon: &'static str,
    kind: Kind,
    buy: i64,
    sell: i64,
    stack: i32,
) -> Item {
    Item { id, name, icon, kind, buy, sell, stack }
}

pub const ITEMS: &[Item] = &[
    // tools
    item("rod", "Fishing Rod", "🎣", Kind::Tool, 480, 120, 1),
    item("net", "Bug Net", "🥅", Kind::Tool, 480, 120, 1),
    item("shovel", "Shovel", "⛏", Kind::Tool, 580, 145, 1),
    item("axe", "Axe", "🪓", Kind::Tool, 980, 245, 1),
    item("pathkit", "Path Kit", "🧱", Kind::Tool, 1200, 300, 1),
    // fruit
    item("apple", "Apple", "🍎", Kind::Fruit, 0, 100, 10),
    item("orange", "Orange", "🍊", Kind::Fruit, 0, 100, 10),
    item("peach", "Peach", "🍑", Kind::Fruit, 0, 100, 10),
    item("pear", "Pear", "🍐", Kind::Fruit, 0, 100, 10),
    item("cherry", "Cherry", "🍒", Kind::Fruit, 0, 100, 10),
    // fish (sell prices match spawn table rarity)
    item("crucian", "Crucian Carp", "🐟", Kind::Fish, 0, 160, 1),
    item("dace", "Dace", "🐟", Kind::Fish, 0, 240, 1),
    item("carp", "Carp", "🐟", Kind::Fish, 0, 300, 1),
    item("bluegill", "Bluegill", "🐟", Kind::Fish, 0, 180, 1),
    item("catfish", "Catfish", "🐟", Kind::Fish, 0, 800, 1),
    item("salmon", "Salmon", "🐟", Kind::Fish, 0, 700, 1),
    item("rainbow", "Rainbow Trout", "🐟", Kind::Fish, 0, 900, 1),
    item("sturgeon", "Sturgeon", "🐟", Kind::Fish, 0, 4500, 1),
    item("goldtrout", "Golden Trout", "🐠", Kind::Fish, 0, 9000, 1),
    item("anchovy", "Anchovy", "🐟", Kind::Fish, 0, 200, 1),
    item("horsemack", "Horse Mackerel", "🐟", Kind::Fish, 0, 150, 1),
    item("seabass", "Sea Bass", "🐟", Kind::Fish, 0, 400, 1),
    item("snapper", "Red Snapper", "🐟", Kind::Fish, 0, 3000, 1),
    item("olive", "Olive Flounder", "🐟", Kind::Fish, 0, 800, 1),
    item("squid", "Squid", "🦑", Kind::Fish, 0, 500, 1),
    item("tuna", "Tuna", "🐟", Kind::Fish, 0, 7000, 1),
    item("shark", "Hammerhead", "🦈", Kind::Fish, 0, 8000, 1),
    item("coelacanth", "Coelacanth", "🐠", Kind::Fish, 0, 15000, 1),
    // bugs
    item("cabbagew", "Cabbage Butterfly", "🦋", Kind::Bug, 0, 160, 1),
    item("monarch", "Monarch Butterfly", "🦋", Kind::Bug, 0, 300, 1),
    item("honeybee", "Honeybee", "🐝", Kind::Bug, 0, 200, 1),
    item("ladybug", "Ladybug", "🐞", Kind::Bug, 0, 200, 1),
    item("dragonfly", "Darner Dragonfly", "🪰", Kind::Bug, 0, 230, 1),
    item("cricket", "Cricket", "🦗", Kind::Bug, 0, 130, 1),
    item("firefly", "Firefly", "✨", Kind::Bug, 0, 300, 1),
    item("cicada", "Brown Cicada", "🪲", Kind::Bug, 0, 250, 1),
    item("stag", "Stag Beetle", "🪲", Kind::Bug, 0, 2000, 1),
    item("atlas", "Atlas Moth", "🦋", Kind::Bug, 0, 3000, 1),
    item("mantis", "Praying Mantis", "🦗", Kind::Bug, 0, 430, 1),
    item("snowflea", "Snow Flea", "❄", Kind::Bug, 0, 180, 1),
    item("tarantula", "Tarantula", "🕷", Kind::Bug, 0, 8000, 1),
    // fossils
    item("fossilraw", "Unassessed Fossil", "🪨", Kind::FossilRaw, 0, 100, 10),
    item("ammonite", "Ammonite", "🐚", Kind::Fossil, 0, 1100, 1),
    item("trilobite", "Trilobite", "🦂", Kind::Fossil, 0, 1300, 1),
    item("amber", "Amber", "🟠", Kind::Fossil, 0, 1200, 1),
    item("shellfos", "Shell Fossil", "🐚", Kind::Fossil, 0, 450, 1),
    item("fern", "Fern Fossil", "🌿", Kind::Fossil, 0, 1000, 1),
    item("rexskull", "T. Rex Skull", "🦖", Kind::Fossil, 0, 6000, 1),
    item("tritorso", "Triceratops Torso", "🦕", Kind::Fossil, 0, 5500, 1),
    item("dinoegg", "Dino Egg", "🥚", Kind::Fossil, 0, 1400, 1),
    // furniture (buy / sell = buy/4)
    item("chair_red", "Cozy Chair", "🪑", Kind::Furniture, 980, 245, 1),
    item("chair_blue", "Tide Chair", "🪑", Kind::Furniture, 980, 245, 1),
    item("table_wood", "Wooden Table", "🪵", Kind::Furniture, 1400, 350, 1),
    item("table_stone", "Stone Table", "🪨", Kind::Furniture, 1800, 450, 1),
    item("bed_leaf", "Leafy Bed", "🛏", Kind::Furniture, 2300, 575, 1),
    item("bed_star", "Stardust Bed", "🛏", Kind::Furniture, 3200, 800, 1),
    item("lamp_paper", "Paper Lantern", "🏮", Kind::Furniture, 1100, 275, 1),
    item("lamp_iron", "Iron Lamp", "💡", Kind::Furniture, 1500, 375, 1),
    item("plant_palm", "Potted Palm", "🪴", Kind::Furniture, 900, 225, 1),
    item("plant_cactus", "Cactus", "🌵", Kind::Furniture, 800, 200, 1),
    item("rug_round", "Round Rug", "🟤", Kind::Furniture, 700, 175, 1),
    item("rug_snow", "Snowy Rug", "⚪", Kind::Furniture, 700, 175, 1),
    item("shelf_book", "Bookshelf", "📚", Kind::Furniture, 2100, 525, 1),
    item("tv_retro", "Retro TV", "📺", Kind::Furniture, 2600, 650, 1),
    item("piano_toy", "Toy Piano", "🎹", Kind::Furniture, 3400, 850, 1),
    item("clock_owl", "Owl Clock", "🕰", Kind::Furniture, 1300, 325, 1),
    item("bench_park", "Park Bench", "🪑", Kind::Furniture, 1600, 400, 1),
    item("lamp_street", "Street Lamp", "🛋", Kind::Furniture, 2000, 500, 1),
    item("trophy_fish", "Fish Trophy", "🏆", Kind::Furniture, 0, 1500, 1),
    item("musicbox", "Howell's Music Box", "🎵", Kind::Furniture, 0, 2500, 1),
    // wallpaper & flooring
    item("wall_cream", "Cream Wall", "🟨", Kind::Wallpaper, 900, 225, 1),
    item("wall_sky", "Sky Wall", "🟦", Kind::Wallpaper, 1200, 300, 1),
    item("wall_forest", "Forest Wall", "🟩", Kind::Wallpaper, 1200, 300, 1),
    item("wall_star", "Starry Wall", "🌌", Kind::Wallpaper, 1800, 450, 1),
    item("floor_plank", "Plank Floor", "🟫", Kind::Flooring, 900, 225, 1),
    item("floor_stone", "Stone Floor", "⬜", Kind::Flooring, 1200, 300, 1),
    item("floor_grass", "Meadow Floor", "🟢", Kind::Flooring, 1200, 300, 1),
    item("floor_snow", "Snow Floor", "❄", Kind::Flooring, 1800, 450, 1),
    // plantables & misc
    item("flowerbag", "Flower Seeds", "🌱", Kind::Seed, 240, 60, 10),
    item("sapling", "Tree Sapling", "🌳", Kind::Sapling, 280, 70, 10),
    item("weed", "Clump of Weeds", "🌿", Kind::Misc, 0, 10, 10),
    item("shell", "Sea Shell", "🐚", Kind::Misc, 0, 90, 10),
    item("wood", "Wood", "🪵", Kind::Misc, 0, 60, 10),
];

pub fn get(id: &str) -> Option<&'static Item> {
    ITEMS.iter().find(|i| i.id == id)
}

pub fn stack_limit(id: &str) -> i32 {
    get(id).map(|i| i.stack).unwrap_or(1)
}

pub const FRUIT_KINDS: [&str; 5] = ["apple", "orange", "peach", "pear", "cherry"];

// ---- spawn tables ---------------------------------------------------------

pub const ALL_SEASONS: u8 = 0b1111;

pub const fn seasons(winter: bool, spring: bool, summer: bool, autumn: bool) -> u8 {
    (winter as u8) | ((spring as u8) << 1) | ((summer as u8) << 2) | ((autumn as u8) << 3)
}

pub fn season_bit(s: Season) -> u8 {
    match s {
        Season::Winter => 1,
        Season::Spring => 2,
        Season::Summer => 4,
        Season::Autumn => 8,
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum WaterLoc {
    River,
    Ocean,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum TimeBand {
    Day,
    Night,
    All,
}

impl TimeBand {
    pub fn matches(self, night: bool) -> bool {
        match self {
            TimeBand::All => true,
            TimeBand::Day => !night,
            TimeBand::Night => night,
        }
    }
}

pub struct FishDef {
    pub id: &'static str,
    pub loc: WaterLoc,
    pub seasons: u8,
    pub time: TimeBand,
    pub weight: f64,
    pub size: i32, // shadow size 1-5
    pub rain_only: bool,
}

const fn fish(
    id: &'static str,
    loc: WaterLoc,
    s: u8,
    time: TimeBand,
    weight: f64,
    size: i32,
    rain_only: bool,
) -> FishDef {
    FishDef { id, loc, seasons: s, time, weight, size, rain_only }
}

use TimeBand::{All, Day, Night};
use WaterLoc::{Ocean, River};

pub const FISH: &[FishDef] = &[
    fish("crucian", River, ALL_SEASONS, All, 30.0, 1, false),
    fish("dace", River, ALL_SEASONS, Night, 22.0, 2, false),
    fish("carp", River, ALL_SEASONS, All, 18.0, 2, false),
    fish("bluegill", River, seasons(false, true, true, true), Day, 24.0, 1, false),
    fish("catfish", River, seasons(false, true, true, false), Night, 10.0, 3, false),
    fish("salmon", River, seasons(false, false, false, true), All, 12.0, 3, false),
    fish("rainbow", River, seasons(false, true, true, false), Day, 8.0, 2, false),
    fish("sturgeon", River, seasons(true, false, false, true), All, 3.0, 4, false),
    fish("goldtrout", River, ALL_SEASONS, All, 1.0, 2, false),
    fish("anchovy", Ocean, ALL_SEASONS, Day, 28.0, 1, false),
    fish("horsemack", Ocean, ALL_SEASONS, All, 24.0, 1, false),
    fish("seabass", Ocean, ALL_SEASONS, All, 26.0, 4, false),
    fish("snapper", Ocean, ALL_SEASONS, All, 10.0, 3, false),
    fish("olive", Ocean, ALL_SEASONS, All, 12.0, 3, false),
    fish("squid", Ocean, seasons(true, true, false, false), All, 14.0, 2, false),
    fish("tuna", Ocean, seasons(true, false, false, false), All, 4.0, 5, false),
    fish("shark", Ocean, seasons(false, false, true, false), Night, 2.0, 5, false),
    fish("coelacanth", Ocean, ALL_SEASONS, All, 2.0, 5, true), // rain or snow only
];

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Habitat {
    Flowers,
    Trees,
    Ground,
    Air,
}

pub struct BugDef {
    pub id: &'static str,
    pub habitat: Habitat,
    pub seasons: u8,
    pub time: TimeBand,
    pub weight: f64,
    /// Butterflies and bees shelter when it rains or snows.
    pub hides_in_rain: bool,
}

const fn bug(
    id: &'static str,
    habitat: Habitat,
    s: u8,
    time: TimeBand,
    weight: f64,
    hides_in_rain: bool,
) -> BugDef {
    BugDef { id, habitat, seasons: s, time, weight, hides_in_rain }
}

use Habitat::{Air, Flowers, Ground, Trees};

pub const BUGS: &[BugDef] = &[
    bug("cabbagew", Air, seasons(false, true, true, false), Day, 30.0, true),
    bug("monarch", Flowers, seasons(false, true, false, true), Day, 18.0, true),
    bug("honeybee", Flowers, seasons(false, true, true, false), Day, 22.0, true),
    bug("ladybug", Flowers, seasons(false, true, false, true), Day, 16.0, false),
    bug("dragonfly", Air, seasons(false, false, true, false), Day, 16.0, false),
    bug("cricket", Ground, seasons(false, false, false, true), Night, 20.0, false),
    bug("firefly", Air, seasons(false, false, true, false), Night, 18.0, false),
    bug("cicada", Trees, seasons(false, false, true, false), Day, 24.0, false),
    bug("stag", Trees, seasons(false, false, true, false), Night, 8.0, false),
    bug("atlas", Trees, seasons(false, false, true, false), Night, 4.0, false),
    bug("mantis", Flowers, seasons(false, false, true, true), Day, 10.0, false),
    bug("snowflea", Ground, seasons(true, false, false, false), All, 16.0, false),
    bug("tarantula", Ground, seasons(false, false, true, false), Night, 2.0, false),
];

pub const FOSSILS: [&str; 8] = [
    "ammonite", "trilobite", "amber", "shellfos", "fern", "rexskull", "tritorso", "dinoegg",
];

// ---- furniture visuals ------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Shape {
    Chair,
    Table,
    Bed,
    Lamp,
    Plant,
    Rug,
    Shelf,
    Tv,
    Piano,
    Clock,
    Bench,
    StreetLamp,
    Trophy,
    MusicBox,
}

pub struct FurnitureDef {
    pub id: &'static str,
    pub shape: Shape,
    pub color: &'static str,
}

pub const FURNITURE: &[FurnitureDef] = &[
    FurnitureDef { id: "chair_red", shape: Shape::Chair, color: "#c0392b" },
    FurnitureDef { id: "chair_blue", shape: Shape::Chair, color: "#2980b9" },
    FurnitureDef { id: "table_wood", shape: Shape::Table, color: "#8d6e3f" },
    FurnitureDef { id: "table_stone", shape: Shape::Table, color: "#95a5a6" },
    FurnitureDef { id: "bed_leaf", shape: Shape::Bed, color: "#27ae60" },
    FurnitureDef { id: "bed_star", shape: Shape::Bed, color: "#34495e" },
    FurnitureDef { id: "lamp_paper", shape: Shape::Lamp, color: "#f1c40f" },
    FurnitureDef { id: "lamp_iron", shape: Shape::Lamp, color: "#7f8c8d" },
    FurnitureDef { id: "plant_palm", shape: Shape::Plant, color: "#16a085" },
    FurnitureDef { id: "plant_cactus", shape: Shape::Plant, color: "#2ecc71" },
    FurnitureDef { id: "rug_round", shape: Shape::Rug, color: "#d35400" },
    FurnitureDef { id: "rug_snow", shape: Shape::Rug, color: "#dfe6e9" },
    FurnitureDef { id: "shelf_book", shape: Shape::Shelf, color: "#a0522d" },
    FurnitureDef { id: "tv_retro", shape: Shape::Tv, color: "#2c3e50" },
    FurnitureDef { id: "piano_toy", shape: Shape::Piano, color: "#e74c3c" },
    FurnitureDef { id: "clock_owl", shape: Shape::Clock, color: "#6c5ce7" },
    FurnitureDef { id: "bench_park", shape: Shape::Bench, color: "#8d6e3f" },
    FurnitureDef { id: "lamp_street", shape: Shape::StreetLamp, color: "#34495e" },
    FurnitureDef { id: "trophy_fish", shape: Shape::Trophy, color: "#f1c40f" },
    FurnitureDef { id: "musicbox", shape: Shape::MusicBox, color: "#6c5ce7" },
];

pub fn furniture_def(id: &str) -> Option<&'static FurnitureDef> {
    FURNITURE.iter().find(|f| f.id == id)
}

pub fn wall_color(id: &str) -> &'static str {
    match id {
        "wall_sky" => "#aed6f1",
        "wall_forest" => "#a9dfbf",
        "wall_star" => "#2c3e50",
        _ => "#c8966a",
    }
}

pub fn floor_colors(id: &str) -> (&'static str, &'static str) {
    match id {
        "floor_stone" => ("#b2babb", "#a6acaf"),
        "floor_grass" => ("#7dcea0", "#73c697"),
        "floor_snow" => ("#eaf2f8", "#d6eaf8"),
        _ => ("#deb887", "#d2a878"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    #[test]
    fn ids_unique_and_resolvable() {
        let mut seen = BTreeSet::new();
        for i in ITEMS {
            assert!(seen.insert(i.id), "duplicate id {}", i.id);
            assert!(i.sell >= 0);
        }
        for f in FISH {
            assert!(get(f.id).is_some(), "fish item {}", f.id);
        }
        for b in BUGS {
            assert!(get(b.id).is_some(), "bug item {}", b.id);
        }
        for f in FOSSILS {
            assert_eq!(get(f).unwrap().kind, Kind::Fossil);
        }
        for f in FURNITURE {
            assert_eq!(get(f.id).unwrap().kind, Kind::Furniture, "{}", f.id);
        }
    }

    #[test]
    fn every_furniture_item_has_a_visual() {
        for i in ITEMS.iter().filter(|i| i.kind == Kind::Furniture) {
            assert!(furniture_def(i.id).is_some(), "{} missing visual", i.id);
        }
    }

    #[test]
    fn fallback_fish_exist_everywhere() {
        use burrow::clock::Season::*;
        for loc in [WaterLoc::River, WaterLoc::Ocean] {
            for season in [Winter, Spring, Summer, Autumn] {
                for night in [false, true] {
                    let n = FISH
                        .iter()
                        .filter(|f| {
                            f.loc == loc
                                && f.seasons & season_bit(season) != 0
                                && f.time.matches(night)
                                && !f.rain_only
                        })
                        .count();
                    assert!(n > 0, "{loc:?} {season:?} night={night}");
                }
            }
        }
    }
}
