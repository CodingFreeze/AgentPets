//! Deterministic village generation. Bigger than v1 (72×52) and adds the
//! museum. Static geometry only — everything that changes (chopped trees,
//! planted things, laid paths) lives in the save and is consulted by the
//! game's walkability layer on top of this.

use crate::data::items::FRUIT_KINDS;
use burrow::grid::in_bounds;
use burrow::math::clamp_i;
use burrow::Rng;

pub const W: i32 = 72;
pub const H: i32 = 52;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Tile {
    Grass,
    Path,
    Sand,
    River,
    Ocean,
    Bridge,
    Building,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum BKind {
    Shop,
    Bank,
    Museum,
    Home,
    House,
}

#[derive(Clone, Debug)]
pub struct Building {
    pub kind: BKind,
    pub x: i32,
    pub y: i32,
    pub w: i32,
    pub h: i32,
    pub door: (i32, i32),
    pub house_index: i32,
}

#[derive(Clone, Debug)]
pub struct Tree {
    pub x: i32,
    pub y: i32,
    pub fruit: bool,
}

#[derive(Clone, Debug)]
pub struct Flower {
    pub x: i32,
    pub y: i32,
    pub color: &'static str,
}

pub struct World {
    pub w: i32,
    pub h: i32,
    pub tiles: Vec<Tile>,
    pub fruit_kind: &'static str,
    pub trees: Vec<Tree>,
    pub rocks: Vec<(i32, i32)>,
    pub flowers: Vec<Flower>,
    pub buildings: Vec<Building>,
    pub board: (i32, i32),
    pub plaza: (i32, i32, i32, i32),
    pub spawn: (i32, i32),
}

pub const FLOWER_COLORS: [&str; 6] = [
    "#e74c3c", "#f1c40f", "#ecf0f1", "#e84393", "#9b59b6", "#fd79a8",
];

impl World {
    pub fn tile(&self, x: i32, y: i32) -> Tile {
        if !in_bounds(self.w, self.h, x, y) {
            return Tile::Ocean;
        }
        self.tiles[(y * self.w + x) as usize]
    }

    pub fn building_of(&self, kind: BKind) -> Option<&Building> {
        self.buildings.iter().find(|b| b.kind == kind)
    }

    pub fn house(&self, index: i32) -> Option<&Building> {
        self.buildings
            .iter()
            .find(|b| b.kind == BKind::House && b.house_index == index)
    }

    pub fn tree_at(&self, x: i32, y: i32) -> Option<usize> {
        self.trees.iter().position(|t| t.x == x && t.y == y)
    }

    pub fn rock_at(&self, x: i32, y: i32) -> Option<usize> {
        self.rocks.iter().position(|r| r.0 == x && r.1 == y)
    }

    /// Static walkability: terrain + buildings + rocks + board. Trees are
    /// NOT included here (they can be chopped) — the game layers them in.
    pub fn base_walkable(&self, x: i32, y: i32) -> bool {
        if !matches!(
            self.tile(x, y),
            Tile::Grass | Tile::Path | Tile::Sand | Tile::Bridge
        ) {
            return false;
        }
        if self.rock_at(x, y).is_some() {
            return false;
        }
        self.board != (x, y)
    }

    pub fn water_kind(&self, x: i32, y: i32) -> Option<crate::data::items::WaterLoc> {
        match self.tile(x, y) {
            Tile::River => Some(crate::data::items::WaterLoc::River),
            Tile::Ocean => Some(crate::data::items::WaterLoc::Ocean),
            _ => None,
        }
    }
}

pub fn generate(seed: &str) -> World {
    let mut rand = Rng::from_str(&format!("world2:{seed}"));
    let mut tiles = vec![Tile::Grass; (W * H) as usize];
    let idx = |x: i32, y: i32| (y * W + x) as usize;

    // ocean + beach
    for y in H - 4..H {
        for x in 0..W {
            tiles[idx(x, y)] = Tile::Ocean;
        }
    }
    for y in H - 6..H - 4 {
        for x in 0..W {
            tiles[idx(x, y)] = Tile::Sand;
        }
    }

    // river
    let mut rx = rand.range(22, W - 22);
    let mut river_x = vec![0i32; (H - 4) as usize];
    for y in 0..H - 4 {
        rx = clamp_i(rx + rand.range(-1, 1), 6, W - 8);
        river_x[y as usize] = rx;
        for dx in 0..2 {
            tiles[idx(rx + dx, y)] = Tile::River;
        }
    }

    // bridge
    let bridge_y = rand.range(20, 28);
    for dy in 0..2 {
        let yy = bridge_y + dy;
        for dx in -1..3 {
            let xx = river_x[yy as usize] + dx;
            if matches!(tiles[idx(xx, yy)], Tile::River | Tile::Grass) {
                tiles[idx(xx, yy)] = Tile::Bridge;
            }
        }
    }

    // plaza opposite the river's center of mass
    let river_mid = river_x[10];
    let plaza_x = if river_mid > W / 2 { 13 } else { W - 26 };
    let plaza = (plaza_x, 7, 12, 8);
    for y in plaza.1..plaza.1 + plaza.3 {
        for x in plaza.0..plaza.0 + plaza.2 {
            if tiles[idx(x, y)] == Tile::Grass {
                tiles[idx(x, y)] = Tile::Path;
            }
        }
    }
    let board = (plaza.0 + plaza.2 / 2, plaza.1);

    let mut buildings: Vec<Building> = Vec::new();
    let fits = |tiles: &Vec<Tile>, buildings: &Vec<Building>, bx: i32, by: i32, bw: i32, bh: i32| {
        if bx < 2 || by < 2 || bx + bw > W - 2 || by + bh > H - 8 {
            return false;
        }
        for y in by - 1..by + bh + 2 {
            for x in bx - 1..bx + bw + 1 {
                if tiles[idx(x, y)] != Tile::Grass {
                    return false;
                }
            }
        }
        for b in buildings {
            if bx < b.x + b.w + 2 && bx + bw + 2 > b.x && by < b.y + b.h + 2 && by + bh + 2 > b.y {
                return false;
            }
        }
        true
    };
    let place = |tiles: &mut Vec<Tile>,
                     buildings: &mut Vec<Building>,
                     rand: &mut Rng,
                     kind: BKind,
                     bw: i32,
                     bh: i32,
                     ax: i32,
                     ay: i32,
                     spread: i32,
                     house_index: i32| {
        for _ in 0..600 {
            let bx = clamp_i(ax + rand.range(-spread, spread), 2, W - bw - 2);
            let by = clamp_i(ay + rand.range(-spread, spread), 2, H - bh - 9);
            if fits(tiles, buildings, bx, by, bw, bh) {
                for y in by..by + bh {
                    for x in bx..bx + bw {
                        tiles[idx(x, y)] = Tile::Building;
                    }
                }
                buildings.push(Building {
                    kind,
                    x: bx,
                    y: by,
                    w: bw,
                    h: bh,
                    door: (bx + bw / 2, by + bh - 1),
                    house_index,
                });
                return true;
            }
        }
        false
    };

    place(&mut tiles, &mut buildings, &mut rand, BKind::Shop, 6, 4, plaza.0 + plaza.2 + 3, plaza.1, 7, -1);
    place(&mut tiles, &mut buildings, &mut rand, BKind::Bank, 4, 3, plaza.0 - 7, plaza.1, 7, -1);
    place(&mut tiles, &mut buildings, &mut rand, BKind::Museum, 7, 5, plaza.0 + plaza.2 / 2, plaza.1 + plaza.3 + 5, 9, -1);
    place(&mut tiles, &mut buildings, &mut rand, BKind::Home, 5, 4, plaza.0 + 4, plaza.1 + 18, 11, -1);
    for i in 0..5 {
        let ax = rand.range(8, W - 12);
        let ay = rand.range(11, H - 16);
        place(&mut tiles, &mut buildings, &mut rand, BKind::House, 4, 3, ax, ay, 16, i);
    }

    let fruit_kind: &str = *Rng::from_str(&format!("fruit2:{seed}")).pick(&FRUIT_KINDS);

    // props on free grass, away from door approaches
    let mut occupied: Vec<(i32, i32)> = Vec::new();
    let free_grass = |tiles: &Vec<Tile>, buildings: &Vec<Building>, occupied: &Vec<(i32, i32)>, x: i32, y: i32| {
        if tiles[idx(x, y)] != Tile::Grass || occupied.contains(&(x, y)) {
            return false;
        }
        for b in buildings {
            if (x - b.door.0).abs() <= 1 && y >= b.door.1 && y <= b.door.1 + 2 {
                return false;
            }
        }
        true
    };

    let mut trees = Vec::new();
    let mut fruit_left = 16;
    for _ in 0..1100 {
        if trees.len() >= 84 {
            break;
        }
        let x = rand.range(2, W - 3);
        let y = rand.range(2, H - 9);
        if !free_grass(&tiles, &buildings, &occupied, x, y) {
            continue;
        }
        occupied.push((x, y));
        let fruit = fruit_left > 0 && rand.chance(0.3);
        if fruit {
            fruit_left -= 1;
        }
        trees.push(Tree { x, y, fruit });
    }

    let mut rocks = Vec::new();
    for _ in 0..400 {
        if rocks.len() >= 8 {
            break;
        }
        let x = rand.range(3, W - 4);
        let y = rand.range(4, H - 10);
        if !free_grass(&tiles, &buildings, &occupied, x, y) {
            continue;
        }
        occupied.push((x, y));
        rocks.push((x, y));
    }

    let mut flowers = Vec::new();
    for _ in 0..600 {
        if flowers.len() >= 48 {
            break;
        }
        let x = rand.range(2, W - 3);
        let y = rand.range(2, H - 9);
        if !free_grass(&tiles, &buildings, &occupied, x, y) {
            continue;
        }
        occupied.push((x, y));
        flowers.push(Flower {
            x,
            y,
            color: *rand.pick(&FLOWER_COLORS),
        });
    }

    let spawn = buildings
        .iter()
        .find(|b| b.kind == BKind::Home)
        .map(|b| (b.door.0, b.door.1 + 2))
        .unwrap_or((board.0, board.1 + 3));

    World {
        w: W,
        h: H,
        tiles,
        fruit_kind,
        trees,
        rocks,
        flowers,
        buildings,
        board,
        plaza,
        spawn,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deterministic_and_complete() {
        let a = generate("seed-1");
        let b = generate("seed-1");
        assert_eq!(a.tiles, b.tiles);
        assert_eq!(a.fruit_kind, b.fruit_kind);
        for kind in [BKind::Shop, BKind::Bank, BKind::Museum, BKind::Home] {
            assert!(a.building_of(kind).is_some(), "{kind:?} placed");
        }
        assert!(a.buildings.iter().filter(|b| b.kind == BKind::House).count() >= 3);
        assert!(a.trees.iter().any(|t| t.fruit));
        assert!(a.base_walkable(a.spawn.0, a.spawn.1));
        let c = generate("seed-2");
        assert_ne!(a.tiles, c.tiles);
    }

    #[test]
    fn doors_have_clear_approaches() {
        let w = generate("doors");
        for b in &w.buildings {
            assert!(
                w.base_walkable(b.door.0, b.door.1 + 1),
                "{:?} door approach",
                b.kind
            );
        }
    }

    #[test]
    fn bridge_is_walkable_water_crossing() {
        let w = generate("bridge");
        let bridges = (0..w.h)
            .flat_map(|y| (0..w.w).map(move |x| (x, y)))
            .filter(|&(x, y)| w.tile(x, y) == Tile::Bridge)
            .count();
        assert!(bridges >= 4);
    }

    #[test]
    fn village_is_connected() {
        // Every building door must be reachable from spawn.
        let w = generate("connect");
        let tree_block: Vec<(i32, i32)> = w.trees.iter().map(|t| (t.x, t.y)).collect();
        let passable = |x: i32, y: i32| w.base_walkable(x, y) && !tree_block.contains(&(x, y));
        for b in &w.buildings {
            let goal = (b.door.0, b.door.1 + 1);
            let path = burrow::grid::astar(w.w, w.h, w.spawn, goal, 4000, passable);
            assert!(path.is_some(), "{:?} unreachable from spawn", b.kind);
        }
    }
}
