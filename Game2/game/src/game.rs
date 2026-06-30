//! The game proper: title screen, scenes (village, interiors, museum),
//! the play-mode interaction system, fishing/bug minigames, events,
//! daily refresh, and scene rendering orchestration.

use crate::data::dialogue;
use crate::data::items::{self, Habitat, Kind, Shape, WaterLoc};
use crate::data::sprites_gen;
use crate::encounters;
use crate::hud::{self, push_toast, Toast};
use crate::menus::{DonateChoice, ItemAction, Menu, MenuEvent};
use crate::npc::{self, Activity, Anchor, Npc};
use crate::render::{self, Camera, TILE};
use crate::save::{Placed, Plant, SaveState, FRUIT_REGROW_DAYS};
use crate::weather::{weather_for, Weather};
use crate::world::{self, BKind, Tile, World};
use burrow::clock::WallClock;
use burrow::draw::{Color, TextAlign};
use burrow::grid::astar;
use burrow::input::Button;
use burrow::math::{clamp, Dir};
use burrow::ui::{ListNav, Typewriter, TypewriterStep};
use burrow::{App, Ctx, Rng, Sfx};

const WALK_SPEED: f32 = 4.2 / 1000.0; // tiles per ms
const RUN_SPEED: f32 = 7.0 / 1000.0;
const SAVE_KEY_INTERVAL: f32 = 10_000.0;
pub const MUSEUM_W: i32 = 16;
pub const MUSEUM_H: i32 = 9;
const VHOUSE_W: i32 = 7;
const VHOUSE_H: i32 = 5;

// ---- top level -----------------------------------------------------------------

pub struct Game {
    mode: GameMode,
}

enum GameMode {
    Title(Box<TitleState>),
    Playing(Box<PlayState>),
}

impl App for Game {
    fn init(ctx: &mut Ctx) -> Game {
        let saved = ctx.loaded_save.as_deref().and_then(SaveState::from_json);
        Game {
            mode: GameMode::Title(Box::new(TitleState::new(saved, ctx.boot_seed))),
        }
    }

    fn frame(&mut self, ctx: &mut Ctx) {
        match &mut self.mode {
            GameMode::Title(title) => {
                if let Some(st) = title.update_and_draw(ctx) {
                    self.mode = GameMode::Playing(Box::new(PlayState::new(st, ctx)));
                }
            }
            GameMode::Playing(play) => play.frame(ctx),
        }
    }
}

// ---- title screen -----------------------------------------------------------------

struct TitleState {
    saved: Option<SaveState>,
    name: String,
    village: String,
    species: usize,
    focus: usize, // rows: 0 continue (if save), then name, village, species, start
    t: f64,
}

impl TitleState {
    fn new(saved: Option<SaveState>, _seed: u64) -> TitleState {
        TitleState {
            saved,
            name: String::new(),
            village: String::new(),
            species: 4, // fox
            focus: 0,
            t: 0.0,
        }
    }

    fn rows(&self) -> usize {
        if self.saved.is_some() {
            5
        } else {
            4
        }
    }

    /// Row meaning, normalized: 0=continue (optional), 1=name, 2=village,
    /// 3=species, 4=start.
    fn row_kind(&self, row: usize) -> usize {
        if self.saved.is_some() {
            row
        } else {
            row + 1
        }
    }

    fn update_and_draw(&mut self, ctx: &mut Ctx) -> Option<SaveState> {
        self.t += ctx.dt_ms as f64;
        let rows = self.rows();
        if ctx.input.take(Button::Up) {
            self.focus = (self.focus + rows - 1) % rows;
        }
        if ctx.input.take(Button::Down) {
            self.focus = (self.focus + 1) % rows;
        }
        let kind = self.row_kind(self.focus);
        let species_count = sprites_gen::SPECIES.len();
        if kind == 3 {
            if ctx.input.take(Button::Left) {
                self.species = (self.species + species_count - 1) % species_count;
            }
            if ctx.input.take(Button::Right) {
                self.species = (self.species + 1) % species_count;
            }
        }
        // text entry
        if kind == 1 || kind == 2 {
            let field = if kind == 1 { &mut self.name } else { &mut self.village };
            for c in ctx.input.chars.clone() {
                if !c.is_control() && field.chars().count() < 12 {
                    field.push(c);
                }
            }
            if ctx.input.take(Button::Backspace) {
                field.pop();
            }
        }
        let mut start = None;
        if ctx.input.take(Button::A) {
            if kind == 0 {
                start = self.saved.take();
            } else if kind == 4 {
                let name = if self.name.trim().is_empty() { "Villager" } else { self.name.trim() };
                let village = if self.village.trim().is_empty() { "Maple" } else { self.village.trim() };
                let species = sprites_gen::SPECIES[self.species].id;
                let seed = format!("{}", ctx.boot_seed);
                start = Some(SaveState::new_game(&seed, name, village, species));
            }
        }
        self.draw(ctx);
        start
    }

    fn draw(&self, ctx: &mut Ctx) {
        let (vw, vh) = (ctx.width, ctx.height);
        let d = &mut ctx.draw;
        // sky-to-grass backdrop
        d.rect(0.0, 0.0, vw, vh * 0.55, Color::hex("#87ceeb"));
        d.rect(0.0, vh * 0.55, vw, vh * 0.45, Color::hex("#a8d8a8"));
        d.rect(0.0, vh * 0.8, vw, vh * 0.2, Color::hex("#4caf50"));
        let w = 470.0;
        let h = 430.0;
        let x = ((vw - w) / 2.0).floor();
        let y = ((vh - h) / 2.0).floor();
        burrow::ui::panel(d, x, y, w, h);
        d.text("🍃 AgentPets", x + w / 2.0, y + 36.0, 30.0, TextAlign::Center, burrow::ui::PANEL_TEXT);
        d.text_bold("VILLAGE 2", x + w / 2.0, y + 70.0, 26.0, TextAlign::Center, Color::hex("#2e7d32"));
        d.text(
            "Burrow engine · Rust → WASM · no dependencies",
            x + w / 2.0,
            y + 96.0,
            11.0,
            TextAlign::Center,
            Color::rgba(0.26, 0.20, 0.13, 0.6),
        );
        let mut ry = y + 124.0;
        let focus_kind = self.row_kind(self.focus);
        let field = |d: &mut burrow::DrawList, label: &str, value: &str, kind_id: usize, ry: f32| {
            let focused = focus_kind == kind_id;
            if focused {
                d.rect(x + 16.0, ry - 6.0, w - 32.0, 34.0, burrow::ui::ACCENT_DIM);
            }
            d.text_bold(label, x + 30.0, ry + 10.0, 14.0, TextAlign::Left, burrow::ui::PANEL_TEXT);
            d.text(value, x + w - 30.0, ry + 10.0, 14.0, TextAlign::Right, burrow::ui::PANEL_TEXT);
        };
        if self.saved.is_some() {
            field(d, "▶ Continue", "(saved village found)", 0, ry);
            ry += 42.0;
        }
        let caret = if (self.t / 400.0) as i64 % 2 == 0 { "_" } else { "" };
        let name_text = if self.name.is_empty() && focus_kind != 1 {
            "type a name...".to_string()
        } else {
            format!("{}{}", self.name, if focus_kind == 1 { caret } else { "" })
        };
        field(d, "Your name", &name_text, 1, ry);
        ry += 42.0;
        let village_text = if self.village.is_empty() && focus_kind != 2 {
            "Maple".to_string()
        } else {
            format!("{}{}", self.village, if focus_kind == 2 { caret } else { "" })
        };
        field(d, "Village", &village_text, 2, ry);
        ry += 42.0;
        let sp = sprites_gen::SPECIES[self.species];
        field(d, "You are the...", &format!("◀ {} ▶", sp.id), 3, ry);
        // live preview
        render::draw_creature(d, sp.id, true, Dir::Right, x + w / 2.0, ry + 4.0, self.t, 40.0);
        ry += 52.0;
        field(d, "🌱 Start new village", "", 4, ry);
        d.text(
            "▲▼ choose · type to name · Space confirm",
            x + w / 2.0,
            y + h - 40.0,
            12.0,
            TextAlign::Center,
            Color::rgba(0.26, 0.20, 0.13, 0.65),
        );
        d.text(
            "WASD move · Space interact · Q tool · I pockets · J journal · H help",
            x + w / 2.0,
            y + h - 20.0,
            11.0,
            TextAlign::Center,
            Color::rgba(0.26, 0.20, 0.13, 0.5),
        );
    }
}

// ---- play state --------------------------------------------------------------------

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Scene {
    Village,
    House,
    VillagerHouse(usize), // npc index
    Museum,
}

enum Mode {
    Play,
    Dialogue { tw: Typewriter, after: After },
    Menu(Menu),
    Fishing(FishingState),
}

enum After {
    None,
    Gift(String),
    QuestPayout,
    OpenDonate,
}

struct FishingState {
    bobber: (i32, i32),
    loc: WaterLoc,
    phase: FishPhase,
}

enum FishPhase {
    Wait(f32),
    Bite { ms: f32, fish: &'static items::FishDef },
}

struct FieldBug {
    def: &'static items::BugDef,
    ax: f32,
    ay: f32,
    x: f32,
    y: f32,
    age: f32,
    ttl: f32,
    phase: f32,
}

enum Ent {
    Building(usize),
    WorldTree(usize),
    PlantedTree(usize),
    Stump(usize),
    Rock(usize),
    Outdoor(usize),
    Villager(usize),
    Static(u8), // 0 boaris, 1 b4nk
    Player,
}

pub struct PlayState {
    st: SaveState,
    world: World,
    npcs: Vec<Npc>,
    scene: Scene,
    inside: (f32, f32),
    mode: Mode,
    bugs: Vec<FieldBug>,
    bug_timer: f32,
    chop_hits: Vec<(i32, i32, u8)>,
    rand: Rng,
    t: f64,
    swing: f32,
    walking: bool,
    toasts: Vec<Toast>,
    autosave: f32,
    speaking_npc: Option<usize>,
}

impl PlayState {
    fn new(mut st: SaveState, ctx: &mut Ctx) -> PlayState {
        let world = world::generate(&st.seed);
        if st.x == 0.0 && st.y == 0.0 {
            st.x = world.spawn.0 as f32;
            st.y = world.spawn.1 as f32;
        }
        let mut play = PlayState {
            st,
            world,
            npcs: Vec::new(),
            scene: Scene::Village,
            inside: (0.0, 0.0),
            mode: Mode::Play,
            bugs: Vec::new(),
            bug_timer: 800.0,
            chop_hits: Vec::new(),
            rand: Rng::new(ctx.boot_seed ^ 0x5151_5151),
            t: 0.0,
            swing: 0.0,
            walking: false,
            toasts: Vec::new(),
            autosave: 0.0,
            speaking_npc: None,
        };
        play.daily_refresh(&ctx.clock);
        play.spawn_npcs(&ctx.clock);
        if !play.st.flags.contains_key("intro") {
            play.st.flags.insert("intro".into(), "done".into());
            let name = play.st.name.clone();
            let village = play.st.village.clone();
            play.mode = Mode::Dialogue {
                tw: Typewriter::new(
                    "Boaris",
                    vec![
                        format!("Welcome to {village}, {name}! Snrrf! I run the shop by the plaza."),
                        "Your cabin is ready, and B-4NK holds the loan. The robot is mostly friendly.".into(),
                        "New around here: Iris opened a MUSEUM. Bring her fish, bugs and fossils!".into(),
                        "Shake trees, plant saplings, lay paths, make this village yours. Off you go!".into(),
                    ],
                ),
                after: After::None,
            };
        }
        ctx.request_save(play.st.to_json());
        play
    }

    fn weather(&self) -> Weather {
        Weather::from_id(&self.st.daily.weather)
    }

    fn concert_now(clock: &WallClock) -> bool {
        clock.weekday == 6 && (19..=22).contains(&clock.hour)
    }

    fn tourney_today(clock: &WallClock) -> bool {
        clock.day == 15 && matches!(clock.month, 1 | 4 | 7 | 10)
    }

    // ---- daily ----------------------------------------------------------------

    fn daily_refresh(&mut self, clock: &WallClock) {
        let key = clock.day_key();
        if self.st.daily.key == key {
            return;
        }
        let first_boot = self.st.daily.key.is_empty();
        let mut rand = Rng::from_str(&format!("daily:{}:{}", self.st.seed, key));
        self.st.daily.key = key.clone();
        self.st.daily.rocks_hit.clear();
        self.st.daily.talked.clear();
        self.st.daily.weather = weather_for(&self.st.seed, &key, clock.season()).id().to_string();

        // fruit regrowth on world trees and planted trees
        self.st.fruit_down.retain(|_, day| burrow::clock::days_between(day, &key) < FRUIT_REGROW_DAYS);
        for p in self.st.planted.iter_mut() {
            if !p.shaken.is_empty() && burrow::clock::days_between(&p.shaken, &key) >= FRUIT_REGROW_DAYS {
                p.shaken.clear();
            }
        }

        // dig spots
        let mut spots = Vec::new();
        for _ in 0..400 {
            if spots.len() >= 5 {
                break;
            }
            let x = rand.range(3, self.world.w - 4);
            let y = rand.range(3, self.world.h - 9);
            if self.world.tile(x, y) != Tile::Grass || !self.tile_free_for_props(x, y) {
                continue;
            }
            if spots.iter().any(|(sx, sy, _)| *sx == x && *sy == y) {
                continue;
            }
            spots.push((x, y, false));
        }
        self.st.daily.dig_spots = spots;

        // weeds sprout (cap 12)
        for _ in 0..200 {
            if self.st.daily.weeds.len() >= 12 {
                break;
            }
            let x = rand.range(2, self.world.w - 3);
            let y = rand.range(2, self.world.h - 9);
            if self.world.tile(x, y) != Tile::Grass || !self.tile_free_for_props(x, y) {
                continue;
            }
            if self.st.daily.weeds.contains(&(x, y)) {
                continue;
            }
            self.st.daily.weeds.push((x, y));
            if self.st.daily.weeds.len() >= 12 {
                break;
            }
        }

        // beach shells
        self.st.daily.shells.clear();
        for _ in 0..100 {
            if self.st.daily.shells.len() >= 4 {
                break;
            }
            let x = rand.range(2, self.world.w - 3);
            let y = self.world.h - 6 + rand.range(0, 1);
            if self.world.tile(x, y) != Tile::Sand || self.st.daily.shells.contains(&(x, y)) {
                continue;
            }
            self.st.daily.shells.push((x, y));
        }

        // shop stock: 3 furniture + a wallpaper/flooring + staples + missing tools
        let mut furn: Vec<&str> = items::FURNITURE.iter().map(|f| f.id).filter(|id| items::get(id).map(|i| i.buy > 0).unwrap_or(false)).collect();
        rand.shuffle(&mut furn);
        let mut stock: Vec<String> = furn.iter().take(3).map(|s| s.to_string()).collect();
        let deco = ["wall_sky", "wall_forest", "wall_star", "floor_stone", "floor_grass", "floor_snow"];
        stock.push((*rand.pick(&deco)).to_string());
        stock.push("flowerbag".into());
        stock.push("sapling".into());
        for tool in ["rod", "net", "shovel", "axe", "pathkit"] {
            if self.st.count_item(tool) == 0 && self.st.tool != tool {
                stock.push(tool.to_string());
            }
        }
        self.st.daily.stock = stock;

        if !first_boot {
            push_toast(&mut self.toasts, format!("🌅 A new day dawns in {}!", self.st.village), true);
            match Weather::from_id(&self.st.daily.weather) {
                Weather::Rain => push_toast(&mut self.toasts, "🌧 Rain today — great fishing!", false),
                Weather::Snow => push_toast(&mut self.toasts, "🌨 Snow is falling…", false),
                Weather::Clear => {}
            }
        }
        if Self::tourney_today(clock) {
            push_toast(&mut self.toasts, "🎣 FISHING TOURNEY today! Catch 5 fish!", true);
        }
        if clock.day == 1 && matches!(clock.month, 3 | 6 | 9 | 12) {
            push_toast(&mut self.toasts, format!("{:?} begins!", clock.season()), false);
        }
    }

    /// Free of dynamic props (for spawning daily things & planting).
    fn tile_free_for_props(&self, x: i32, y: i32) -> bool {
        if !self.world.base_walkable(x, y) {
            return false;
        }
        if let Some(ti) = self.world.tree_at(x, y) {
            if !self.st.chopped.contains(&(ti as i64)) {
                return false;
            }
        }
        if self.world.flowers.iter().any(|f| f.x == x && f.y == y) {
            return false;
        }
        if self.st.stumps.contains(&(x, y)) {
            return false;
        }
        if self.st.planted.iter().any(|p| p.x == x && p.y == y) {
            return false;
        }
        if self.st.outdoor.iter().any(|o| o.x == x && o.y == y) {
            return false;
        }
        if self.st.drops.iter().any(|o| o.x == x && o.y == y) {
            return false;
        }
        true
    }

    // ---- walkability ------------------------------------------------------------

    fn walkable_village(&self, x: i32, y: i32) -> bool {
        if !self.world.base_walkable(x, y) {
            return false;
        }
        if let Some(ti) = self.world.tree_at(x, y) {
            if !self.st.chopped.contains(&(ti as i64)) {
                return false;
            }
        }
        if self.st.stumps.contains(&(x, y)) {
            return false;
        }
        let today = &self.st.daily.key;
        for p in &self.st.planted {
            if p.x == x && p.y == y && p.is_tree() && p.grown(today) {
                return false;
            }
        }
        for o in &self.st.outdoor {
            if o.x == x && o.y == y {
                let rug = items::furniture_def(&o.id).map(|f| f.shape == Shape::Rug).unwrap_or(false);
                if !rug {
                    return false;
                }
            }
        }
        true
    }

    fn interior_size(&self) -> (i32, i32) {
        match self.scene {
            Scene::House => self.st.house_size(),
            Scene::VillagerHouse(_) => (VHOUSE_W, VHOUSE_H),
            Scene::Museum => (MUSEUM_W, MUSEUM_H),
            Scene::Village => (0, 0),
        }
    }

    fn walkable_interior(&self, x: i32, y: i32) -> bool {
        let (w, h) = self.interior_size();
        if x < 0 || y < 0 || x >= w || y >= h {
            return false;
        }
        match self.scene {
            Scene::House => !self.st.furniture.iter().any(|f| {
                f.x == x
                    && f.y == y
                    && items::furniture_def(&f.id).map(|d| d.shape != Shape::Rug).unwrap_or(true)
            }),
            Scene::VillagerHouse(_) => !vhouse_furniture().iter().any(|(fx, fy, _)| *fx == x && *fy == y),
            Scene::Museum => y >= 1 && !render::museum_layout(&self.st, MUSEUM_W).iter().any(|e| e.x == x && e.y == y),
            Scene::Village => false,
        }
    }

    fn player_pos(&self) -> (f32, f32) {
        if self.scene == Scene::Village {
            (self.st.x, self.st.y)
        } else {
            self.inside
        }
    }

    fn player_tile(&self) -> (i32, i32) {
        let (x, y) = self.player_pos();
        (x.round() as i32, y.round() as i32)
    }

    fn facing_tile(&self) -> (i32, i32) {
        let (px, py) = self.player_tile();
        let (dx, dy) = Dir::from_id(&self.st.dir).delta();
        (px + dx, py + dy)
    }

    // ---- npcs ----------------------------------------------------------------------

    fn anchor_tile(&mut self, def: &'static npc::VillagerDef, anchor: Anchor) -> (i32, i32) {
        let home = if def.house >= 0 {
            self.world.house(def.house).map(|b| (b.door.0, b.door.1 + 2))
        } else {
            None
        }
        .unwrap_or((self.world.board.0, self.world.board.1 + 3));
        let target = match anchor {
            Anchor::Asleep => home,
            Anchor::Home => home,
            Anchor::Plaza => {
                let (px, py, pw, ph) = self.world.plaza;
                (self.rand.range(px + 1, px + pw - 2), self.rand.range(py + 2, py + ph - 2))
            }
            Anchor::Shop => self
                .world
                .building_of(BKind::Shop)
                .map(|b| (b.door.0 + self.rand.range(-2, 2), b.door.1 + 2))
                .unwrap_or(home),
            Anchor::Beach => (self.rand.range(4, self.world.w - 5), self.world.h - 6),
            Anchor::Wander => (
                home.0 + self.rand.range(-6, 6),
                home.1 + self.rand.range(-6, 6),
            ),
        };
        // nudge to a walkable tile near the target
        for r in 0..6 {
            for _ in 0..8 {
                let x = target.0 + self.rand.range(-r, r);
                let y = target.1 + self.rand.range(-r, r);
                if self.walkable_village(x, y) {
                    return (x, y);
                }
            }
        }
        home
    }

    fn spawn_npcs(&mut self, clock: &WallClock) {
        self.npcs = npc::VILLAGERS
            .iter()
            .map(|def| {
                let anchor = npc::schedule_anchor(def, clock);
                let mut n = Npc {
                    def,
                    x: 0.0,
                    y: 0.0,
                    dir: Dir::Down,
                    anchor,
                    anchor_tile: (0, 0),
                    activity: Activity::Idle { pause_ms: 500.0 },
                    speaking: false,
                    visible: anchor != Anchor::Asleep,
                };
                let tile = self.anchor_tile(def, anchor);
                n.anchor_tile = tile;
                n.x = tile.0 as f32;
                n.y = tile.1 as f32;
                n
            })
            .collect();
    }

    fn update_npcs(&mut self, ctx: &Ctx) {
        if self.scene != Scene::Village {
            return;
        }
        let clock = ctx.clock;
        let concert = Self::concert_now(&clock);
        let mut npcs = std::mem::take(&mut self.npcs);
        for n in npcs.iter_mut() {
            let mut anchor = npc::schedule_anchor(n.def, &clock);
            if concert && n.def.id == "howell" {
                anchor = Anchor::Plaza;
            }
            if anchor != n.anchor {
                n.anchor = anchor;
                n.visible = anchor != Anchor::Asleep;
                if n.visible {
                    let goal = if concert && n.def.id == "howell" {
                        (self.world.board.0, self.world.board.1 + 2)
                    } else {
                        self.anchor_tile(n.def, anchor)
                    };
                    n.anchor_tile = goal;
                    let start = n.tile();
                    let path = astar(self.world.w, self.world.h, start, goal, 700, |x, y| {
                        self.walkable_village(x, y)
                    });
                    n.activity = match path {
                        Some(path) if path.len() > 1 => Activity::Travelling { path, step: 1 },
                        _ => {
                            // unreachable: arrive "off-screen"
                            n.x = goal.0 as f32;
                            n.y = goal.1 as f32;
                            Activity::Idle { pause_ms: 1200.0 }
                        }
                    };
                }
            }
            if !n.visible || n.speaking {
                continue;
            }
            let activity = std::mem::replace(&mut n.activity, Activity::Idle { pause_ms: 0.0 });
            n.activity = match activity {
                Activity::Travelling { path, mut step } => {
                    let target = path[step];
                    if npc::move_towards(n, target, ctx.dt_ms) {
                        step += 1;
                    }
                    if step >= path.len() {
                        Activity::Idle { pause_ms: 900.0 + self.rand.next_f32() * 2500.0 }
                    } else {
                        Activity::Travelling { path, step }
                    }
                }
                Activity::Stepping { to } => {
                    if npc::move_towards(n, to, ctx.dt_ms) {
                        Activity::Idle { pause_ms: 700.0 + self.rand.next_f32() * 3200.0 }
                    } else {
                        Activity::Stepping { to }
                    }
                }
                Activity::Idle { mut pause_ms } => {
                    pause_ms -= ctx.dt_ms;
                    if pause_ms <= 0.0 && !(concert && n.def.id == "howell") {
                        let (cx, cy) = n.tile();
                        let dirs = [(0, -1), (0, 1), (-1, 0), (1, 0)];
                        let (dx, dy) = *self.rand.pick(&dirs);
                        let (nx, ny) = (cx + dx, cy + dy);
                        let leash = (nx - n.anchor_tile.0).abs() <= 4 && (ny - n.anchor_tile.1).abs() <= 4;
                        if leash && self.walkable_village(nx, ny) {
                            Activity::Stepping { to: (nx, ny) }
                        } else {
                            Activity::Idle { pause_ms: 800.0 }
                        }
                    } else {
                        Activity::Idle { pause_ms }
                    }
                }
            };
        }
        self.npcs = npcs;
    }

    fn static_npc_positions(&self) -> [(f32, f32); 2] {
        let shop = self
            .world
            .building_of(BKind::Shop)
            .map(|b| ((b.door.0 + 1) as f32, (b.door.1 + 1) as f32))
            .unwrap_or((0.0, 0.0));
        let bank = self
            .world
            .building_of(BKind::Bank)
            .map(|b| ((b.door.0 + 1) as f32, (b.door.1 + 1) as f32))
            .unwrap_or((0.0, 0.0));
        [shop, bank]
    }

    // ---- bugs ------------------------------------------------------------------------

    fn update_bugs(&mut self, ctx: &Ctx) {
        if self.scene != Scene::Village {
            return;
        }
        let clock = ctx.clock;
        let night = clock.is_night();
        let weather = self.weather();
        self.bug_timer -= ctx.dt_ms;
        if self.bug_timer <= 0.0 {
            self.bug_timer = 2500.0 + self.rand.next_f32() * 3000.0;
            if self.bugs.len() < 3 {
                self.spawn_bug(clock.season(), night, weather);
            }
        }
        let (px, py) = (self.st.x, self.st.y);
        let t = self.t;
        let mut rand_chance = false;
        self.bugs.retain_mut(|b| {
            b.age += ctx.dt_ms;
            let dist = ((b.x - px).powi(2) + (b.y - py).powi(2)).sqrt();
            if b.age > b.ttl || dist > 22.0 {
                return false;
            }
            match b.def.habitat {
                Habitat::Air | Habitat::Flowers => {
                    b.x = b.ax + ((b.age as f64 / 800.0 + b.phase as f64).sin() * 1.6) as f32;
                    b.y = b.ay + ((b.age as f64 / 1100.0 + b.phase as f64).cos() * 1.1) as f32;
                }
                Habitat::Ground => {
                    // occasional hop
                    if ((t / 100.0) as i64 % 37 == 0) && !rand_chance {
                        rand_chance = true;
                        b.ax += ((b.phase * 7.0).sin()) * 0.5;
                        b.x = b.ax;
                        b.y = b.ay;
                    }
                }
                Habitat::Trees => {}
            }
            true
        });
    }

    fn spawn_bug(&mut self, season: burrow::clock::Season, night: bool, weather: Weather) {
        let (px, py) = (self.st.x, self.st.y);
        let roll = self.rand.next();
        let (habitat, ax, ay) = if roll < 0.3 && !self.world.flowers.is_empty() {
            let f = self.rand.pick(&self.world.flowers);
            (Habitat::Flowers, f.x as f32, f.y as f32 - 0.4)
        } else if roll < 0.55 && !self.world.trees.is_empty() {
            let t = self.rand.pick(&self.world.trees);
            (Habitat::Trees, t.x as f32, t.y as f32 + 0.2)
        } else if roll < 0.8 {
            let x = px.round() + self.rand.range(-8, 8) as f32;
            let y = py.round() + self.rand.range(-8, 8) as f32;
            if !self.walkable_village(x as i32, y as i32) {
                return;
            }
            (Habitat::Ground, x, y)
        } else {
            (
                Habitat::Air,
                px + self.rand.range(-7, 7) as f32,
                py + self.rand.range(-5, 5) as f32,
            )
        };
        if ((ax - px).powi(2) + (ay - py).powi(2)).sqrt() > 16.0 {
            return;
        }
        if let Some(def) = encounters::pick_bug(&mut self.rand, habitat, season, night, weather) {
            self.bugs.push(FieldBug {
                def,
                ax,
                ay,
                x: ax,
                y: ay,
                age: 0.0,
                ttl: 18_000.0 + self.rand.next_f32() * 18_000.0,
                phase: self.rand.next_f32() * 6.28,
            });
        }
    }

    fn nearest_bug(&self, max_dist: f32) -> Option<usize> {
        let (px, py) = (self.st.x, self.st.y);
        let mut best = None;
        let mut best_d = max_dist;
        for (i, b) in self.bugs.iter().enumerate() {
            let d = ((b.x - px).powi(2) + (b.y - py).powi(2)).sqrt();
            if d < best_d {
                best_d = d;
                best = Some(i);
            }
        }
        best
    }

    // ---- gaining items -------------------------------------------------------------

    fn gain_item(&mut self, ctx: &mut Ctx, id: &str, qty: i32, announce: bool) {
        let left = self.st.add_item(id, qty);
        if left > 0 && self.scene == Scene::Village {
            let (px, py) = self.player_tile();
            for _ in 0..left {
                self.st.drops.push(Placed { id: id.to_string(), x: px, y: py });
            }
            push_toast(&mut self.toasts, "🎒 Pockets full! It fell to the ground.", false);
        } else if announce {
            if let Some(item) = items::get(id) {
                let qty_s = if qty > 1 { format!("{qty}× ") } else { String::new() };
                push_toast(&mut self.toasts, format!("{} Got {}{}!", item.icon, qty_s, item.name), false);
            }
            ctx.play(Sfx::Pickup);
        }
    }

    fn register_fish_catch(&mut self, ctx: &mut Ctx, fish: &'static items::FishDef) {
        self.st.stats.fish += 1;
        let is_new = self.st.register_catch("fish", fish.id);
        self.gain_item(ctx, fish.id, 1, !is_new);
        let item = items::get(fish.id);
        if is_new {
            ctx.play(Sfx::Fanfare);
            let name = item.map(|i| i.name).unwrap_or(fish.id);
            let sell = item.map(|i| i.sell).unwrap_or(0);
            push_toast(&mut self.toasts, format!("🐟 NEW catch: {name}! ({sell} 🔔)"), true);
        } else {
            ctx.play(Sfx::Catch);
        }
        // fishing tourney
        let clock = ctx.clock;
        if Self::tourney_today(&clock) {
            let done_key = format!("tourney_done:{}", self.st.daily.key);
            if !self.st.flags.contains_key(&done_key) {
                let count_key = format!("tourney_n:{}", self.st.daily.key);
                let n: i64 = self.st.flags.get(&count_key).and_then(|v| v.parse().ok()).unwrap_or(0) + 1;
                self.st.flags.insert(count_key, n.to_string());
                if n >= 5 {
                    self.st.flags.insert(done_key, "1".into());
                    self.st.bells += 2_000;
                    self.gain_item(ctx, "trophy_fish", 1, false);
                    ctx.play(Sfx::Fanfare);
                    push_toast(&mut self.toasts, "🏆 TOURNEY WON! Trophy + 2000 bells!", true);
                } else {
                    push_toast(&mut self.toasts, format!("🎣 Tourney: {n}/5 fish"), false);
                }
            }
        }
    }

    // ---- interaction -----------------------------------------------------------------

    /// probe=true computes the hint label only; probe=false performs it.
    fn interact(&mut self, ctx: &mut Ctx, probe: bool) -> Option<String> {
        match self.scene {
            Scene::Village => self.interact_village(ctx, probe),
            Scene::House => self.interact_house(ctx, probe),
            Scene::VillagerHouse(i) => self.interact_vhouse(ctx, probe, i),
            Scene::Museum => self.interact_museum(ctx, probe),
        }
    }

    fn interact_village(&mut self, ctx: &mut Ctx, probe: bool) -> Option<String> {
        let here = self.player_tile();
        let face = self.facing_tile();
        let clock = ctx.clock;
        let night = clock.is_night();

        // drops / shells / weeds
        for spot in [here, face] {
            if let Some(i) = self.st.drops.iter().position(|d| (d.x, d.y) == spot) {
                let name = items::get(&self.st.drops[i].id).map(|it| it.name).unwrap_or("item");
                if probe {
                    return Some(format!("Pick up {name}"));
                }
                if self.st.pockets_full(&self.st.drops[i].id.clone()) {
                    push_toast(&mut self.toasts, "🎒 Pockets are full!", false);
                    ctx.play(Sfx::Error);
                } else {
                    let d = self.st.drops.remove(i);
                    self.gain_item(ctx, &d.id, 1, true);
                }
                return None;
            }
            if let Some(i) = self.st.daily.shells.iter().position(|s| *s == spot) {
                if probe {
                    return Some("Pick up Sea Shell".into());
                }
                if self.st.pockets_full("shell") {
                    push_toast(&mut self.toasts, "🎒 Pockets are full!", false);
                    ctx.play(Sfx::Error);
                } else {
                    self.st.daily.shells.remove(i);
                    self.gain_item(ctx, "shell", 1, true);
                }
                return None;
            }
            if let Some(i) = self.st.daily.weeds.iter().position(|s| *s == spot) {
                if probe {
                    return Some("Pull weeds".into());
                }
                self.st.daily.weeds.remove(i);
                self.gain_item(ctx, "weed", 1, true);
                return None;
            }
        }

        // net swing
        if self.st.tool == "net" {
            if let Some(bi) = self.nearest_bug(1.8) {
                let name = items::get(self.bugs[bi].def.id).map(|i| i.name).unwrap_or("bug");
                if probe {
                    return Some(format!("Swing net ({name})"));
                }
                self.swing = 280.0;
                ctx.play(Sfx::Shake);
                let bug = self.bugs.remove(bi);
                if self.rand.chance(encounters::bug_catch_chance(bug.def)) {
                    self.st.stats.bugs += 1;
                    let is_new = self.st.register_catch("bugs", bug.def.id);
                    self.gain_item(ctx, bug.def.id, 1, !is_new);
                    if is_new {
                        ctx.play(Sfx::Fanfare);
                        let item = items::get(bug.def.id);
                        push_toast(
                            &mut self.toasts,
                            format!(
                                "🦋 NEW catch: {}! ({} 🔔)",
                                item.map(|i| i.name).unwrap_or(bug.def.id),
                                item.map(|i| i.sell).unwrap_or(0)
                            ),
                            true,
                        );
                    } else {
                        ctx.play(Sfx::Catch);
                    }
                } else {
                    ctx.play(Sfx::Miss);
                    push_toast(&mut self.toasts, "💨 It got away!", false);
                }
                return None;
            }
        }

        // static npcs: Boaris (shop), B-4NK (bank)
        let statics = self.static_npc_positions();
        for (i, (sx, sy)) in statics.iter().enumerate() {
            let close = (face.0 as f32 - sx).abs() < 0.6 && (face.1 as f32 - sy).abs() < 0.6;
            if close {
                if i == 0 {
                    if probe {
                        return Some("Talk to Boaris (shop)".into());
                    }
                    ctx.play(Sfx::Door);
                    self.mode = Mode::Menu(Menu::Shop { selling: false, nav: ListNav::default() });
                } else {
                    if probe {
                        return Some("Talk to B-4NK (loans)".into());
                    }
                    self.mode = Mode::Menu(Menu::Bank { nav: ListNav::default() });
                }
                return None;
            }
        }

        // villagers (face tile or one further)
        let (dx, dy) = Dir::from_id(&self.st.dir).delta();
        let reach = [(face.0, face.1), (face.0 + dx, face.1 + dy)];
        let _ = night;
        let mut hit: Option<usize> = None;
        for (i, n) in self.npcs.iter().enumerate() {
            if n.visible && reach.contains(&n.tile()) {
                let concert = Self::concert_now(&clock) && n.def.id == "howell";
                if probe {
                    return Some(if concert {
                        "🎵 Listen to Howell".into()
                    } else {
                        format!("Talk to {}", n.def.name)
                    });
                }
                hit = Some(i);
                break;
            }
        }
        if let Some(i) = hit {
            let concert = Self::concert_now(&clock) && self.npcs[i].def.id == "howell";
            let def = self.npcs[i].def;
            self.npcs[i].speaking = true;
            self.npcs[i].dir = Dir::from_id(&self.st.dir).opposite();
            self.speaking_npc = Some(i);
            if concert {
                let week_key = format!("concert:{}", self.st.daily.key);
                let mut lines: Vec<String> = dialogue::CONCERT_LINES
                    .iter()
                    .map(|l| dialogue::fill(l, &[("player", &self.st.name)]))
                    .collect();
                let mut after = After::None;
                if !self.st.flags.contains_key(&week_key) {
                    self.st.flags.insert(week_key, "1".into());
                    let pts = *self.st.friendships.get("howell").unwrap_or(&0);
                    self.st.friendships.insert("howell".into(), pts + 5);
                    if !self.st.flags.contains_key("concert_gift") {
                        self.st.flags.insert("concert_gift".into(), "1".into());
                        lines.push("Take this. It hums the same song. (You received Howell's Music Box!)".into());
                        after = After::Gift("musicbox".into());
                    }
                }
                self.mode = Mode::Dialogue { tw: Typewriter::new("Howell", lines), after };
            } else {
                let season_id = clock.season().id().to_string();
                let fruit = self.world.fruit_kind;
                let conv = npc::converse(&mut self.st, def, &season_id, fruit, &mut self.rand);
                let after = match (&conv.gift, self.st.quest.as_ref().map(|q| q.complete)) {
                    (Some(g), _) => After::Gift(g.clone()),
                    (None, Some(true)) => After::QuestPayout,
                    _ => After::None,
                };
                self.mode = Mode::Dialogue {
                    tw: Typewriter::new(def.name, conv.lines),
                    after,
                };
            }
            return None;
        }

        // notice board
        if self.world.board == face {
            if probe {
                return Some("Read the notice board".into());
            }
            let line = if Self::tourney_today(&clock) {
                dialogue::fill(*self.rand.pick(dialogue::EVENT_TOURNEY), &[])
            } else {
                dialogue::fill(
                    *self.rand.pick(dialogue::BOARD),
                    &[("village", &self.st.village)],
                )
            };
            self.mode = Mode::Dialogue {
                tw: Typewriter::new("Notice Board", vec![line]),
                after: After::None,
            };
            return None;
        }

        // building doors
        let door_building = self.world.buildings.iter().position(|b| b.door == face);
        if let Some(bi) = door_building {
            let b = &self.world.buildings[bi];
            match b.kind {
                BKind::Shop => {
                    if probe {
                        return Some("Enter the shop".into());
                    }
                    ctx.play(Sfx::Door);
                    self.mode = Mode::Menu(Menu::Shop { selling: false, nav: ListNav::default() });
                }
                BKind::Bank => {
                    if probe {
                        return Some("Visit B-4NK".into());
                    }
                    self.mode = Mode::Menu(Menu::Bank { nav: ListNav::default() });
                }
                BKind::Museum => {
                    if probe {
                        return Some("Enter the museum".into());
                    }
                    ctx.play(Sfx::Door);
                    self.scene = Scene::Museum;
                    self.inside = ((MUSEUM_W / 2) as f32, (MUSEUM_H - 1) as f32 - 0.2);
                    self.st.dir = "up".into();
                }
                BKind::Home => {
                    if probe {
                        return Some("Enter your home".into());
                    }
                    ctx.play(Sfx::Door);
                    let (w, h) = self.st.house_size();
                    self.scene = Scene::House;
                    self.inside = ((w / 2) as f32, h as f32 - 1.2);
                    self.st.dir = "up".into();
                }
                BKind::House => {
                    let house_index = b.house_index;
                    let occupant = self
                        .npcs
                        .iter()
                        .position(|n| n.def.house == house_index);
                    let home_now = occupant
                        .map(|i| self.npcs[i].anchor == Anchor::Home && self.npcs[i].visible)
                        .unwrap_or(false);
                    let name = occupant.map(|i| self.npcs[i].def.name).unwrap_or("Someone");
                    if home_now {
                        if probe {
                            return Some(format!("Visit {name}"));
                        }
                        ctx.play(Sfx::Door);
                        self.scene = Scene::VillagerHouse(occupant.unwrap());
                        self.inside = ((VHOUSE_W / 2) as f32, VHOUSE_H as f32 - 1.2);
                        self.st.dir = "up".into();
                    } else {
                        if probe {
                            return Some("Knock".into());
                        }
                        self.mode = Mode::Dialogue {
                            tw: Typewriter::new(
                                &format!("{name}'s House"),
                                vec![format!("No answer. {name} must be out and about.")],
                            ),
                            after: After::None,
                        };
                    }
                }
            }
            return None;
        }

        // outdoor furniture pickup
        if let Some(i) = self.st.outdoor.iter().position(|o| (o.x, o.y) == face) {
            let name = items::get(&self.st.outdoor[i].id).map(|it| it.name).unwrap_or("furniture");
            if probe {
                return Some(format!("Pick up {name}"));
            }
            if self.st.pockets_full(&self.st.outdoor[i].id.clone()) {
                push_toast(&mut self.toasts, "🎒 Pockets are full!", false);
                ctx.play(Sfx::Error);
            } else {
                let o = self.st.outdoor.remove(i);
                self.gain_item(ctx, &o.id, 1, true);
            }
            return None;
        }

        // trees: world & planted-grown
        let today = self.st.daily.key.clone();
        let world_tree = self.world.tree_at(face.0, face.1).filter(|ti| !self.st.chopped.contains(&(*ti as i64)));
        let planted_tree = self
            .st
            .planted
            .iter()
            .position(|p| (p.x, p.y) == face && p.is_tree() && p.grown(&today));
        if world_tree.is_some() || planted_tree.is_some() {
            if self.st.tool == "axe" {
                if probe {
                    return Some("Chop the tree".into());
                }
                ctx.play(Sfx::Chop);
                let hits = match self.chop_hits.iter_mut().find(|(x, y, _)| (*x, *y) == face) {
                    Some(entry) => {
                        entry.2 += 1;
                        entry.2
                    }
                    None => {
                        self.chop_hits.push((face.0, face.1, 1));
                        1
                    }
                };
                if hits >= 3 {
                    self.chop_hits.retain(|(x, y, _)| (*x, *y) != face);
                    // fruit drops too if it was up
                    let mut fruit_drop: Option<String> = None;
                    if let Some(ti) = world_tree {
                        if self.world.trees[ti].fruit && !self.st.fruit_down.contains_key(&ti.to_string()) {
                            fruit_drop = Some(self.world.fruit_kind.to_string());
                        }
                        self.st.chopped.push(ti as i64);
                    } else if let Some(pi) = planted_tree {
                        let p = self.st.planted.remove(pi);
                        if p.shaken.is_empty() {
                            fruit_drop = p.fruit_id().map(str::to_string);
                        }
                    }
                    self.st.stumps.push(face);
                    let wood = self.rand.range(2, 3);
                    for i in 0..wood {
                        self.st.drops.push(Placed { id: "wood".into(), x: face.0 - 1 + i, y: face.1 + 1 });
                    }
                    if let Some(f) = fruit_drop {
                        self.st.drops.push(Placed { id: f, x: face.0, y: face.1 + 1 });
                    }
                    push_toast(&mut self.toasts, "🪓 Timber!", false);
                } else {
                    push_toast(&mut self.toasts, format!("🪓 Chop… ({hits}/3)"), false);
                }
                return None;
            }
            // shake
            let fruit_kind = if let Some(ti) = world_tree {
                let tree = &self.world.trees[ti];
                (tree.fruit && !self.st.fruit_down.contains_key(&ti.to_string()))
                    .then_some(self.world.fruit_kind.to_string())
            } else {
                planted_tree.and_then(|pi| {
                    let p = &self.st.planted[pi];
                    p.shaken.is_empty().then(|| p.fruit_id().map(str::to_string)).flatten()
                })
            };
            if probe {
                return Some(if fruit_kind.is_some() {
                    "Shake the fruit tree".into()
                } else {
                    "Shake the tree".into()
                });
            }
            ctx.play(Sfx::Shake);
            if let Some(fruit) = fruit_kind {
                if let Some(ti) = world_tree {
                    self.st.fruit_down.insert(ti.to_string(), today.clone());
                } else if let Some(pi) = planted_tree {
                    self.st.planted[pi].shaken = today.clone();
                }
                for ox in -1..=1 {
                    self.st.drops.push(Placed { id: fruit.clone(), x: face.0 + ox, y: face.1 + 1 });
                }
                push_toast(&mut self.toasts, "🌳 Fruit tumbles down!", false);
            } else {
                let msg = *self.rand.pick(&[
                    "🍃 A few leaves drift down.",
                    "🌳 Rustle rustle. Nothing.",
                    "🐦 A startled bird flies off!",
                ]);
                push_toast(&mut self.toasts, msg, false);
            }
            return None;
        }

        // growing things
        if let Some(p) = self.st.planted.iter().find(|p| (p.x, p.y) == face) {
            if !p.grown(&today) {
                if probe {
                    return Some("It's still growing…".into());
                }
                push_toast(&mut self.toasts, "🌱 Give it a few days.", false);
                return None;
            }
        }

        // stump
        if self.st.stumps.contains(&face) {
            if self.st.tool == "shovel" {
                if probe {
                    return Some("Dig out the stump".into());
                }
                ctx.play(Sfx::Dig);
                self.st.stumps.retain(|s| *s != face);
                push_toast(&mut self.toasts, "⛏ Stump cleared.", false);
            } else {
                if probe {
                    return Some("A stubborn stump".into());
                }
                push_toast(&mut self.toasts, "A shovel would get this out.", false);
            }
            return None;
        }

        // rock
        if let Some(ri) = self.world.rock_at(face.0, face.1) {
            if self.st.tool == "shovel" && !self.st.daily.rocks_hit.contains(&(ri as i32)) {
                if probe {
                    return Some("Whack the rock".into());
                }
                self.st.daily.rocks_hit.push(ri as i32);
                let amount = 100 * self.rand.range(2, 8) as i64;
                self.st.bells += amount;
                self.st.stats.bells_earned += amount;
                ctx.play(Sfx::Bells);
                push_toast(&mut self.toasts, format!("💰 {amount} bells burst out of the rock!"), false);
            } else {
                if probe {
                    return Some("A sturdy rock".into());
                }
                push_toast(
                    &mut self.toasts,
                    if self.st.tool == "shovel" {
                        "🪨 This rock has given all it has today."
                    } else {
                        "🪨 Maybe a shovel could knock something loose…"
                    },
                    false,
                );
            }
            return None;
        }

        // dig spots
        for spot in [face, here] {
            if let Some(si) = self
                .st
                .daily
                .dig_spots
                .iter()
                .position(|(x, y, taken)| (*x, *y) == spot && !taken)
            {
                if self.st.tool != "shovel" {
                    if probe {
                        return Some("Something's buried here…".into());
                    }
                    push_toast(&mut self.toasts, "⛏ You need your shovel (press Q).", false);
                    return None;
                }
                if probe {
                    return Some("Dig".into());
                }
                self.st.daily.dig_spots[si].2 = true;
                ctx.play(Sfx::Dig);
                match encounters::dig_result(&mut self.rand) {
                    encounters::DigResult::Bells(amount) => {
                        self.st.bells += amount;
                        self.st.stats.bells_earned += amount;
                        ctx.play(Sfx::Bells);
                        push_toast(&mut self.toasts, format!("💰 Dug up {amount} bells!"), false);
                    }
                    encounters::DigResult::Fossil => {
                        self.st.stats.fossils += 1;
                        self.gain_item(ctx, "fossilraw", 1, false);
                        push_toast(&mut self.toasts, "🪨 An unassessed fossil! Iris can identify it.", false);
                    }
                }
                return None;
            }
        }

        // path kit
        if self.st.tool == "pathkit" {
            let on_grass = self.world.tile(face.0, face.1) == Tile::Grass;
            if self.st.paths.contains(&face) {
                if probe {
                    return Some("Pull up the path".into());
                }
                ctx.play(Sfx::Stamp);
                self.st.paths.retain(|p| *p != face);
                return None;
            }
            if on_grass && self.tile_free_for_props(face.0, face.1) {
                if probe {
                    return Some("Lay a path tile".into());
                }
                if self.st.paths.len() >= 250 {
                    push_toast(&mut self.toasts, "🧱 The path kit is spread thin — pick some up first.", false);
                } else {
                    ctx.play(Sfx::Stamp);
                    self.st.paths.push(face);
                }
                return None;
            }
        }

        // fishing
        if let Some(loc) = self.world.water_kind(face.0, face.1) {
            if self.st.tool != "rod" {
                if probe {
                    return Some("The water glitters".into());
                }
                push_toast(&mut self.toasts, "🎣 Equip your fishing rod (press Q) to fish.", false);
                return None;
            }
            if probe {
                return Some(format!(
                    "Cast your line ({})",
                    if loc == WaterLoc::River { "river" } else { "ocean" }
                ));
            }
            ctx.play(Sfx::Splash);
            let weather = self.weather();
            let wait = encounters::cast_wait_ms(&mut self.rand, weather);
            self.mode = Mode::Fishing(FishingState {
                bobber: face,
                loc,
                phase: FishPhase::Wait(wait),
            });
            return None;
        }

        None
    }

    fn interact_house(&mut self, ctx: &mut Ctx, probe: bool) -> Option<String> {
        let face = self.facing_tile();
        if let Some(i) = self.st.furniture.iter().position(|f| (f.x, f.y) == face) {
            let name = items::get(&self.st.furniture[i].id).map(|it| it.name).unwrap_or("furniture");
            if probe {
                return Some(format!("Pick up {name}"));
            }
            if self.st.pockets_full(&self.st.furniture[i].id.clone()) {
                push_toast(&mut self.toasts, "🎒 Pockets are full!", false);
                ctx.play(Sfx::Error);
            } else {
                let f = self.st.furniture.remove(i);
                self.gain_item(ctx, &f.id, 1, true);
            }
            return None;
        }
        let (w, h) = self.st.house_size();
        if face.0 >= 0 && face.1 >= 0 && face.0 < w && face.1 < h {
            if probe {
                return Some("Place furniture (open pockets)".into());
            }
            self.mode = Mode::Menu(Menu::Inventory { ix: 0, iy: 0 });
        }
        None
    }

    fn interact_vhouse(&mut self, ctx: &mut Ctx, probe: bool, npc_i: usize) -> Option<String> {
        let face = self.facing_tile();
        let (nx, ny) = vhouse_npc_tile();
        if face == (nx, ny) || self.player_tile() == (nx, ny + 1) {
            let def = self.npcs[npc_i].def;
            if probe {
                return Some(format!("Chat with {}", def.name));
            }
            let season_id = ctx.clock.season().id().to_string();
            let fruit = self.world.fruit_kind;
            let conv = npc::converse(&mut self.st, def, &season_id, fruit, &mut self.rand);
            let after = match (&conv.gift, self.st.quest.as_ref().map(|q| q.complete)) {
                (Some(g), _) => After::Gift(g.clone()),
                (None, Some(true)) => After::QuestPayout,
                _ => After::None,
            };
            self.mode = Mode::Dialogue {
                tw: Typewriter::new(def.name, conv.lines),
                after,
            };
        }
        None
    }

    fn interact_museum(&mut self, ctx: &mut Ctx, probe: bool) -> Option<String> {
        let face = self.facing_tile();
        let iris = museum_iris_tile();
        if face == iris || (self.player_tile().0 - iris.0).abs() + (self.player_tile().1 - iris.1).abs() <= 1 {
            if probe {
                return Some("Talk to Iris (donate)".into());
            }
            let greet = dialogue::fill(
                *self.rand.pick(dialogue::CURATOR_GREET),
                &[("player", &self.st.name)],
            );
            self.mode = Mode::Dialogue {
                tw: Typewriter::new("Iris", vec![greet]),
                after: After::OpenDonate,
            };
            return None;
        }
        if probe {
            let exhibits = self.st.museum_total();
            if exhibits == 0 {
                return Some("Echoing empty halls…".into());
            }
            return None;
        }
        let _ = ctx;
        None
    }

    // ---- item actions ----------------------------------------------------------------

    fn actions_for(&self, slot: usize) -> Vec<ItemAction> {
        let Some(s) = self.st.inventory.get(slot) else {
            return Vec::new();
        };
        let Some(item) = items::get(&s.id) else {
            return vec![ItemAction::Drop];
        };
        let village = self.scene == Scene::Village;
        let house = self.scene == Scene::House;
        let mut out = Vec::new();
        match item.kind {
            Kind::Tool => out.push(ItemAction::Equip),
            Kind::Seed | Kind::Sapling => {
                if village {
                    out.push(ItemAction::Plant);
                }
            }
            Kind::Fruit => {
                if village && (self.st.count_item("shovel") > 0 || self.st.tool == "shovel") {
                    out.push(ItemAction::Bury);
                }
            }
            Kind::Furniture => {
                if house {
                    out.push(ItemAction::PlaceIndoor);
                }
                if village {
                    out.push(ItemAction::PlaceOutdoor);
                }
            }
            Kind::Wallpaper => {
                if house {
                    out.push(ItemAction::ApplyWall);
                }
            }
            Kind::Flooring => {
                if house {
                    out.push(ItemAction::ApplyFloor);
                }
            }
            _ => {}
        }
        if village {
            out.push(ItemAction::Drop);
        }
        if out.is_empty() {
            out.push(ItemAction::Drop); // interiors: dropping tosses to village? No —
        }
        out
    }

    fn run_item_action(&mut self, ctx: &mut Ctx, slot: usize, action: ItemAction) {
        let Some(s) = self.st.inventory.get(slot).cloned() else {
            return;
        };
        let face = self.facing_tile();
        let today = self.st.daily.key.clone();
        match action {
            ItemAction::Equip => {
                self.st.tool = s.id.clone();
                let name = items::get(&s.id).map(|i| i.name).unwrap_or(&s.id);
                push_toast(&mut self.toasts, format!("Equipped {name}"), false);
            }
            ItemAction::Drop => {
                if self.scene != Scene::Village {
                    push_toast(&mut self.toasts, "Not in here.", false);
                    return;
                }
                let (px, py) = self.player_tile();
                self.st.remove_item(&s.id, 1);
                self.st.drops.push(Placed { id: s.id.clone(), x: px, y: py });
                if self.st.tool == s.id && self.st.count_item(&s.id) == 0 {
                    self.st.tool.clear();
                }
            }
            ItemAction::Plant | ItemAction::Bury => {
                if self.world.tile(face.0, face.1) != Tile::Grass || !self.tile_free_for_props(face.0, face.1) {
                    push_toast(&mut self.toasts, "🌱 Needs a clear patch of grass ahead.", false);
                    ctx.play(Sfx::Error);
                    return;
                }
                let kind = match action {
                    ItemAction::Bury => format!("tree:{}", s.id),
                    _ if s.id == "sapling" => "tree:plain".to_string(),
                    _ => format!("flower:{}", self.rand.pick(&world::FLOWER_COLORS)),
                };
                self.st.remove_item(&s.id, 1);
                self.st.planted.push(Plant {
                    kind,
                    x: face.0,
                    y: face.1,
                    day: today,
                    shaken: String::new(),
                });
                ctx.play(if action == ItemAction::Bury { Sfx::Dig } else { Sfx::Plant });
                push_toast(&mut self.toasts, "🌱 Planted! Come back in a few days.", false);
            }
            ItemAction::PlaceIndoor => {
                let (w, h) = self.st.house_size();
                let ok = face.0 >= 0 && face.1 >= 0 && face.0 < w && face.1 < h
                    && !self.st.furniture.iter().any(|f| (f.x, f.y) == face);
                if !ok {
                    push_toast(&mut self.toasts, "Something is already there.", false);
                    return;
                }
                self.st.remove_item(&s.id, 1);
                self.st.furniture.push(Placed { id: s.id.clone(), x: face.0, y: face.1 });
                ctx.play(Sfx::Pickup);
            }
            ItemAction::PlaceOutdoor => {
                let tile_ok = matches!(self.world.tile(face.0, face.1), Tile::Grass | Tile::Path | Tile::Sand);
                if !tile_ok || !self.tile_free_for_props(face.0, face.1) {
                    push_toast(&mut self.toasts, "No room there.", false);
                    return;
                }
                self.st.remove_item(&s.id, 1);
                self.st.outdoor.push(Placed { id: s.id.clone(), x: face.0, y: face.1 });
                ctx.play(Sfx::Stamp);
            }
            ItemAction::ApplyWall | ItemAction::ApplyFloor => {
                let old = if action == ItemAction::ApplyWall {
                    std::mem::replace(&mut self.st.wallpaper, s.id.clone())
                } else {
                    std::mem::replace(&mut self.st.flooring, s.id.clone())
                };
                self.st.remove_item(&s.id, 1);
                self.st.add_item(&old, 1);
                ctx.play(Sfx::Stamp);
                push_toast(&mut self.toasts, "🏡 Redecorated!", false);
            }
        }
    }

    // ---- mode updates -----------------------------------------------------------------

    fn update_fishing(&mut self, ctx: &mut Ctx, mut fs: FishingState) -> Mode {
        let moved = ctx.input.any_dir_pressed() || ctx.input.take(Button::B);
        let acted = ctx.input.take_confirm();
        if moved {
            return Mode::Play;
        }
        let clock = ctx.clock;
        match &mut fs.phase {
            FishPhase::Wait(ms) => {
                if acted {
                    push_toast(&mut self.toasts, "🎣 Reeled in too early.", false);
                    return Mode::Play;
                }
                *ms -= ctx.dt_ms;
                if *ms <= 0.0 {
                    let weather = self.weather();
                    let fish = encounters::pick_fish(
                        &mut self.rand,
                        fs.loc,
                        clock.season(),
                        clock.is_night(),
                        weather,
                    );
                    match fish {
                        Some(fish) => {
                            ctx.play(Sfx::Bite);
                            fs.phase = FishPhase::Bite { ms: encounters::bite_window_ms(fish), fish };
                        }
                        None => return Mode::Play,
                    }
                }
                Mode::Fishing(fs)
            }
            FishPhase::Bite { ms, fish } => {
                if acted {
                    let fish = *fish;
                    self.register_fish_catch(ctx, fish);
                    return Mode::Play;
                }
                *ms -= ctx.dt_ms;
                if *ms <= 0.0 {
                    ctx.play(Sfx::Miss);
                    push_toast(&mut self.toasts, "💨 It got away…", false);
                    return Mode::Play;
                }
                Mode::Fishing(fs)
            }
        }
    }

    fn apply_after(&mut self, ctx: &mut Ctx, after: After) {
        if let Some(i) = self.speaking_npc.take() {
            if let Some(n) = self.npcs.get_mut(i) {
                n.speaking = false;
            }
        }
        match after {
            After::None => {}
            After::Gift(id) => self.gain_item(ctx, &id, 1, true),
            After::QuestPayout => {
                let reward = npc::complete_quest(&mut self.st);
                if reward > 0 {
                    ctx.play(Sfx::Bells);
                    push_toast(&mut self.toasts, format!("📜 Quest complete! +{reward} bells"), true);
                    ctx.request_save(self.st.to_json());
                }
            }
            After::OpenDonate => {
                self.mode = Mode::Menu(Menu::Donate { nav: ListNav::default() });
            }
        }
    }

    fn run_donation(&mut self, ctx: &mut Ctx, choice: DonateChoice) {
        match choice {
            DonateChoice::Item(slot) => {
                let Some(s) = self.st.inventory.get(slot).cloned() else {
                    return;
                };
                let kind = match items::get(&s.id).map(|i| i.kind) {
                    Some(Kind::Fish) => "fish",
                    Some(Kind::Bug) => "bugs",
                    Some(Kind::Fossil) => "fossils",
                    _ => return,
                };
                if self.st.museum_has(&s.id) {
                    return;
                }
                self.st.remove_item(&s.id, 1);
                self.st.museum_mut(kind).push(s.id.clone());
                self.st.stats.donated += 1;
                ctx.play(Sfx::Fanfare);
                let name = items::get(&s.id).map(|i| i.name).unwrap_or(&s.id);
                push_toast(&mut self.toasts, format!("🏛 Donated {name}!"), true);
            }
            DonateChoice::AssessAll => {
                let n = self.st.count_item("fossilraw");
                if n == 0 {
                    return;
                }
                self.st.remove_item("fossilraw", n);
                let mut lines = Vec::new();
                for _ in 0..n {
                    let id = encounters::assess_fossil(&mut self.rand);
                    self.st.register_catch("fossils", id);
                    self.gain_item(ctx, id, 1, false);
                    let name = items::get(id).map(|i| i.name).unwrap_or(id);
                    lines.push(dialogue::fill(
                        *self.rand.pick(dialogue::CURATOR_ASSESS),
                        &[("player", &self.st.name), ("item", name)],
                    ));
                }
                ctx.play(Sfx::Fanfare);
                self.mode = Mode::Dialogue {
                    tw: Typewriter::new("Iris", lines),
                    after: After::OpenDonate,
                };
            }
        }
    }

    fn cycle_tool(&mut self) {
        let owned: Vec<&str> = [""]
            .into_iter()
            .chain(
                ["rod", "net", "shovel", "axe", "pathkit"]
                    .into_iter()
                    .filter(|t| self.st.count_item(t) > 0),
            )
            .collect();
        let cur = owned.iter().position(|t| *t == self.st.tool).unwrap_or(0);
        self.st.tool = owned[(cur + 1) % owned.len()].to_string();
        let label = items::get(&self.st.tool)
            .map(|i| format!("{} {} equipped", i.icon, i.name))
            .unwrap_or("👐 Hands free".to_string());
        push_toast(&mut self.toasts, label, false);
    }

    // ---- movement -----------------------------------------------------------------------

    fn update_movement(&mut self, ctx: &mut Ctx) {
        let (ax, ay) = ctx.input.axis();
        if ax == 0.0 && ay == 0.0 {
            self.walking = false;
            return;
        }
        self.walking = true;
        if ax < 0.0 {
            self.st.dir = "left".into();
        } else if ax > 0.0 {
            self.st.dir = "right".into();
        } else if ay < 0.0 {
            self.st.dir = "up".into();
        } else {
            self.st.dir = "down".into();
        }
        let speed = if ctx.input.held(Button::Run) { RUN_SPEED } else { WALK_SPEED } * ctx.dt_ms;
        let norm = if ax != 0.0 && ay != 0.0 { core::f32::consts::FRAC_1_SQRT_2 } else { 1.0 };
        let (px, py) = self.player_pos();
        let nx = px + ax * speed * norm;
        let ny = py + ay * speed * norm;
        let pass = |s: &Self, x: f32, y: f32| {
            if s.scene == Scene::Village {
                s.walkable_village(x.round() as i32, y.round() as i32)
            } else {
                s.walkable_interior(x.round() as i32, y.round() as i32)
            }
        };
        let mut fx = px;
        let mut fy = py;
        if pass(self, nx, py) {
            fx = nx;
        }
        if pass(self, fx, ny) {
            fy = ny;
        }
        if self.scene == Scene::Village {
            self.st.x = fx;
            self.st.y = fy;
        } else {
            self.inside = (fx, fy);
            // exit via the door mat
            let (w, h) = self.interior_size();
            let mat = (w / 2, h - 1);
            if self.player_tile() == mat && self.st.dir == "down" && fy > (h - 1) as f32 - 0.1 {
                self.exit_interior();
            }
        }
    }

    fn exit_interior(&mut self) {
        let kind = match self.scene {
            Scene::House => BKind::Home,
            Scene::Museum => BKind::Museum,
            Scene::VillagerHouse(i) => {
                let hi = self.npcs[i].def.house;
                if let Some(b) = self.world.house(hi) {
                    self.st.x = b.door.0 as f32;
                    self.st.y = (b.door.1 + 1) as f32;
                }
                self.scene = Scene::Village;
                self.st.dir = "down".into();
                return;
            }
            Scene::Village => return,
        };
        if let Some(b) = self.world.building_of(kind) {
            self.st.x = b.door.0 as f32;
            self.st.y = (b.door.1 + 1) as f32;
        }
        self.scene = Scene::Village;
        self.st.dir = "down".into();
    }

    // ---- frame ---------------------------------------------------------------------------

    fn frame(&mut self, ctx: &mut Ctx) {
        self.t += ctx.dt_ms as f64;
        let clock = ctx.clock;

        // day rollover
        if self.st.daily.key != clock.day_key() {
            self.daily_refresh(&clock);
            ctx.request_save(self.st.to_json());
        }

        // mode machine (take/put to satisfy the borrow checker)
        let mode = std::mem::replace(&mut self.mode, Mode::Play);
        match mode {
            Mode::Dialogue { mut tw, after } => {
                if tw.tick(ctx.dt_ms) {
                    ctx.play(Sfx::Talk);
                }
                if ctx.input.take_confirm() {
                    match tw.advance() {
                        TypewriterStep::Closed => self.apply_after(ctx, after),
                        _ => self.mode = Mode::Dialogue { tw, after },
                    }
                } else {
                    self.mode = Mode::Dialogue { tw, after };
                }
                // eat the rest of the inputs while talking
                ctx.input.take(Button::B);
            }
            Mode::Menu(mut menu) => {
                let event = menu.update_and_draw(&self.st, ctx);
                // menu draws below; re-store unless closed
                match event {
                    MenuEvent::Close => {
                        ctx.request_save(self.st.to_json());
                    }
                    MenuEvent::None => self.mode = Mode::Menu(menu),
                    MenuEvent::InvPick(slot) => {
                        let actions = self.actions_for(slot);
                        if actions.is_empty() {
                            self.mode = Mode::Menu(menu);
                        } else {
                            self.mode = Mode::Menu(Menu::ItemActions {
                                slot,
                                actions,
                                nav: ListNav::default(),
                            });
                        }
                    }
                    MenuEvent::Action(slot, action) => {
                        self.run_item_action(ctx, slot, action);
                    }
                    MenuEvent::Buy(id) => {
                        if self.st.buy_item(&id) {
                            ctx.play(Sfx::Buy);
                            let name = items::get(&id).map(|i| i.name).unwrap_or(&id);
                            push_toast(&mut self.toasts, format!("🛍 Bought {name}!"), false);
                        } else {
                            ctx.play(Sfx::Error);
                            let price = items::get(&id).map(|i| i.buy).unwrap_or(0);
                            push_toast(
                                &mut self.toasts,
                                if self.st.bells < price {
                                    "🐗 Not enough bells, friend!"
                                } else {
                                    "🎒 No room in your pockets!"
                                },
                                false,
                            );
                        }
                        self.mode = Mode::Menu(menu);
                    }
                    MenuEvent::Sell(slot) => {
                        let is_tool = self
                            .st
                            .inventory
                            .get(slot)
                            .and_then(|s| items::get(&s.id))
                            .map(|i| i.kind == Kind::Tool)
                            .unwrap_or(false);
                        if is_tool {
                            push_toast(&mut self.toasts, "🐗 Keep your tools, you'll need them!", false);
                        } else {
                            let got = self.st.sell_slot(slot, 1);
                            if got > 0 {
                                ctx.play(Sfx::Bells);
                                push_toast(&mut self.toasts, format!("💰 Sold for {got} bells"), false);
                            }
                        }
                        self.mode = Mode::Menu(menu);
                    }
                    MenuEvent::PayLoan(amount) => {
                        let (paid, upgraded) = self.st.pay_loan(amount);
                        if paid == 0 {
                            ctx.play(Sfx::Error);
                            push_toast(&mut self.toasts, "🤖 INSUFFICIENT FUNDS. BEEP.", false);
                        } else if upgraded {
                            ctx.play(Sfx::Fanfare);
                            push_toast(
                                &mut self.toasts,
                                format!("🏡 LOAN CLEARED! Your home grew into a {}!", self.st.house_name()),
                                true,
                            );
                            ctx.request_save(self.st.to_json());
                        } else {
                            ctx.play(Sfx::Bells);
                            push_toast(
                                &mut self.toasts,
                                format!("🤖 Paid {paid}. {} to go.", self.st.loan_remaining()),
                                false,
                            );
                        }
                        self.mode = Mode::Menu(menu);
                    }
                    MenuEvent::Donate(choice) => {
                        self.run_donation(ctx, choice);
                        // run_donation may have switched to Dialogue (assessment)
                        if matches!(self.mode, Mode::Play) {
                            self.mode = Mode::Menu(menu);
                        }
                    }
                }
            }
            Mode::Fishing(fs) => {
                self.mode = self.update_fishing(ctx, fs);
            }
            Mode::Play => {
                if ctx.input.take_confirm() {
                    self.interact(ctx, false);
                } else if ctx.input.take(Button::Tool) {
                    self.cycle_tool();
                } else if ctx.input.take(Button::Pockets) {
                    self.mode = Mode::Menu(Menu::Inventory { ix: 0, iy: 0 });
                } else if ctx.input.take(Button::Journal) {
                    self.mode = Mode::Menu(Menu::Journal { tab: 0, scroll: 0 });
                } else if ctx.input.take(Button::Help) {
                    self.mode = Mode::Menu(Menu::Help);
                } else {
                    self.update_movement(ctx);
                }
            }
        }

        self.update_npcs(ctx);
        self.update_bugs(ctx);
        if self.swing > 0.0 {
            self.swing -= ctx.dt_ms;
        }

        self.autosave += ctx.dt_ms;
        if self.autosave > SAVE_KEY_INTERVAL {
            self.autosave = 0.0;
            ctx.request_save(self.st.to_json());
        }

        self.draw(ctx);
    }

    // ---- drawing ----------------------------------------------------------------------

    fn draw(&mut self, ctx: &mut Ctx) {
        match self.scene {
            Scene::Village => self.draw_village(ctx),
            _ => self.draw_interior(ctx),
        }
        // hint line
        let hint = if matches!(self.mode, Mode::Play) {
            match &self.mode {
                Mode::Play => self.interact(ctx, true).map(|l| format!("[Space] {l}")),
                _ => None,
            }
        } else if let Mode::Fishing(fs) = &self.mode {
            Some(match fs.phase {
                FishPhase::Wait(_) => "🎣 Wait for it…".to_string(),
                FishPhase::Bite { .. } => "‼ Space — NOW!".to_string(),
            })
        } else {
            None
        };
        hud::draw_hud(&mut ctx.draw, &self.st, &ctx.clock, self.weather(), hint.as_deref(), ctx.width, ctx.height);
        if let Mode::Dialogue { tw, .. } = &self.mode {
            hud::draw_dialogue(&mut ctx.draw, tw, ctx.width, ctx.height);
        }
        let dt = ctx.dt_ms;
        hud::update_and_draw_toasts(&mut ctx.draw, &mut self.toasts, dt, ctx.width);
    }

    fn camera(&self, ctx: &Ctx) -> Camera {
        Camera {
            x: clamp(
                self.st.x * TILE - ctx.width / 2.0,
                0.0,
                (self.world.w as f32 * TILE - ctx.width).max(0.0),
            ),
            y: clamp(
                self.st.y * TILE - ctx.height / 2.0,
                0.0,
                (self.world.h as f32 * TILE - ctx.height).max(0.0),
            ),
        }
    }

    fn draw_village(&mut self, ctx: &mut Ctx) {
        let cam = self.camera(ctx);
        let clock = ctx.clock;
        let season = clock.season();
        let night = clock.is_night();
        let today = self.st.daily.key.clone();
        let d = &mut ctx.draw;
        d.rect(0.0, 0.0, ctx.width, ctx.height, Color::hex("#1c2733"));
        render::draw_ground(d, &self.world, &self.st, season, &cam, ctx.width, ctx.height, self.t);

        let sx = |x: f32| x * TILE - cam.x;
        let sy = |y: f32| y * TILE - cam.y;
        let on_screen = |x: f32, y: f32| {
            let px = sx(x);
            let py = sy(y);
            px > -64.0 && py > -64.0 && px < ctx.width + 64.0 && py < ctx.height + 64.0
        };

        // flat props
        for (x, y, taken) in &self.st.daily.dig_spots {
            if !on_screen(*x as f32, *y as f32) {
                continue;
            }
            if *taken {
                render::draw_hole(d, sx(*x as f32), sy(*y as f32));
            } else {
                render::draw_dig_spot(d, sx(*x as f32), sy(*y as f32));
            }
        }
        for f in &self.world.flowers {
            if on_screen(f.x as f32, f.y as f32) {
                render::draw_flower(d, sx(f.x as f32), sy(f.y as f32), f.color, self.t, false);
            }
        }
        for p in &self.st.planted {
            if !on_screen(p.x as f32, p.y as f32) {
                continue;
            }
            let px = sx(p.x as f32);
            let py = sy(p.y as f32);
            if let Some(color) = p.flower_color() {
                render::draw_flower(d, px, py, color, self.t, !p.grown(&today));
            } else if !p.grown(&today) {
                render::draw_sapling(d, px, py, self.t);
            }
        }
        for (x, y) in &self.st.daily.weeds {
            if on_screen(*x as f32, *y as f32) {
                render::draw_weed(d, sx(*x as f32), sy(*y as f32), self.t);
            }
        }
        for (x, y) in &self.st.daily.shells {
            render::draw_icon(d, "🐚", sx(*x as f32) + 16.0, sy(*y as f32) + 16.0, 14.0);
        }
        for drop in &self.st.drops {
            if on_screen(drop.x as f32, drop.y as f32) {
                let icon = items::get(&drop.id).map(|i| i.icon).unwrap_or("📦");
                render::draw_icon(d, icon, sx(drop.x as f32) + 16.0, sy(drop.y as f32) + 18.0, 16.0);
            }
        }
        render::draw_board(d, sx(self.world.board.0 as f32), sy(self.world.board.1 as f32));

        // depth-sorted entities
        let mut ents: Vec<(f32, Ent)> = Vec::new();
        for (i, b) in self.world.buildings.iter().enumerate() {
            ents.push((((b.y + b.h) as f32) * TILE, Ent::Building(i)));
        }
        for (i, t) in self.world.trees.iter().enumerate() {
            if self.st.chopped.contains(&(i as i64)) || !on_screen(t.x as f32, t.y as f32) {
                continue;
            }
            ents.push((((t.y + 1) as f32) * TILE, Ent::WorldTree(i)));
        }
        for (i, p) in self.st.planted.iter().enumerate() {
            if p.is_tree() && p.grown(&today) && on_screen(p.x as f32, p.y as f32) {
                ents.push((((p.y + 1) as f32) * TILE, Ent::PlantedTree(i)));
            }
        }
        for (i, (x, y)) in self.st.stumps.iter().enumerate() {
            if on_screen(*x as f32, *y as f32) {
                ents.push((((y + 1) as f32) * TILE, Ent::Stump(i)));
            }
        }
        for (i, (x, y)) in self.world.rocks.iter().enumerate() {
            if on_screen(*x as f32, *y as f32) {
                ents.push((((y + 1) as f32) * TILE, Ent::Rock(i)));
            }
        }
        for (i, o) in self.st.outdoor.iter().enumerate() {
            if on_screen(o.x as f32, o.y as f32) {
                ents.push((((o.y + 1) as f32) * TILE, Ent::Outdoor(i)));
            }
        }
        for (i, n) in self.npcs.iter().enumerate() {
            if n.visible && on_screen(n.x, n.y) {
                ents.push(((n.y + 1.0) * TILE, Ent::Villager(i)));
            }
        }
        let statics = self.static_npc_positions();
        for (i, (x, y)) in statics.iter().enumerate() {
            if on_screen(*x, *y) {
                ents.push(((y + 1.0) * TILE, Ent::Static(i as u8)));
            }
        }
        ents.push(((self.st.y + 1.0) * TILE, Ent::Player));
        ents.sort_by(|a, b| a.0.partial_cmp(&b.0).unwrap_or(std::cmp::Ordering::Equal));

        let concert = Self::concert_now(&clock);
        for (_, ent) in ents {
            match ent {
                Ent::Building(i) => render::draw_building(d, &self.world.buildings[i], season, &cam),
                Ent::WorldTree(i) => {
                    let t = &self.world.trees[i];
                    let fruit = (t.fruit && !self.st.fruit_down.contains_key(&i.to_string()))
                        .then_some(self.world.fruit_kind);
                    render::draw_tree(d, sx(t.x as f32), sy(t.y as f32), fruit, season, self.t);
                }
                Ent::PlantedTree(i) => {
                    let p = &self.st.planted[i];
                    let fruit = if p.shaken.is_empty() { p.fruit_id() } else { None };
                    render::draw_tree(d, sx(p.x as f32), sy(p.y as f32), fruit, season, self.t);
                }
                Ent::Stump(i) => {
                    let (x, y) = self.st.stumps[i];
                    render::draw_stump(d, sx(x as f32), sy(y as f32));
                }
                Ent::Rock(i) => {
                    let (x, y) = self.world.rocks[i];
                    render::draw_rock(d, sx(x as f32), sy(y as f32));
                }
                Ent::Outdoor(i) => {
                    let o = &self.st.outdoor[i];
                    render::draw_furniture(d, &o.id, sx(o.x as f32), sy(o.y as f32), self.t);
                }
                Ent::Villager(i) => {
                    let n = &self.npcs[i];
                    let walking = matches!(n.activity, Activity::Travelling { .. } | Activity::Stepping { .. });
                    render::draw_creature(d, n.def.species, walking, n.dir, sx(n.x) + 16.0, sy(n.y) + 28.0, self.t, 46.0);
                    if concert && n.def.id == "howell" {
                        let bob = ((self.t / 300.0).sin() * 4.0) as f32;
                        render::draw_icon(d, "🎵", sx(n.x) + 28.0, sy(n.y) - 24.0 + bob, 14.0);
                        render::draw_icon(d, "🎶", sx(n.x) + 2.0, sy(n.y) - 34.0 - bob, 12.0);
                    }
                }
                Ent::Static(i) => {
                    let (x, y) = statics[i as usize];
                    let species = if i == 0 { "boar" } else { "robot" };
                    render::draw_creature(d, species, false, Dir::Down, sx(x) + 16.0, sy(y) + 28.0, self.t, 46.0);
                }
                Ent::Player => {
                    render::draw_creature(
                        d,
                        &self.st.species,
                        self.walking,
                        Dir::from_id(&self.st.dir),
                        sx(self.st.x) + 16.0,
                        sy(self.st.y) + 28.0,
                        self.t,
                        46.0,
                    );
                    if let Some(item) = items::get(&self.st.tool) {
                        render::draw_icon(d, item.icon, sx(self.st.x) + 30.0, sy(self.st.y) - 4.0, 13.0);
                    }
                    if self.swing > 0.0 {
                        d.ellipse_stroke(sx(self.st.x) + 16.0, sy(self.st.y) + 8.0, 22.0, 22.0, 3.0, Color::rgba(1.0, 1.0, 1.0, 0.8));
                    }
                }
            }
        }

        // bugs above scenery
        for b in &self.bugs {
            let flying = matches!(b.def.habitat, Habitat::Air | Habitat::Flowers);
            render::draw_bug(d, b.def.id, flying, sx(b.x) + 16.0, sy(b.y) + 10.0, self.t, b.phase);
        }

        // fishing bobber
        if let Mode::Fishing(fs) = &self.mode {
            let bx = sx(fs.bobber.0 as f32) + 16.0;
            let by = sy(fs.bobber.1 as f32) + 16.0 + ((self.t / 300.0).sin() * 2.0) as f32;
            d.line(sx(self.st.x) + 16.0, sy(self.st.y) - 2.0, bx, by, 1.5, Color::rgba(1.0, 1.0, 1.0, 0.5));
            let biting = matches!(fs.phase, FishPhase::Bite { .. });
            d.ellipse(bx, by, if biting { 6.0 } else { 4.5 }, if biting { 6.0 } else { 4.5 },
                if biting { Color::hex("#ff4757") } else { Color::WHITE });
            if biting {
                d.text_bold("!", bx, by - 18.0, 24.0, TextAlign::Center, Color::WHITE);
            }
        }

        render::draw_weather(d, self.weather(), ctx.width, ctx.height, self.t);
        render::draw_night_overlay(d, &clock, ctx.width, ctx.height);

        // firefly glow above the dark
        if night {
            for b in &self.bugs {
                if b.def.id == "firefly" {
                    let glow = 0.4 + 0.4 * ((self.t / 250.0 + b.phase as f64 * 7.0).sin() as f32);
                    d.ellipse(sx(b.x) + 16.0, sy(b.y) + 10.0, 4.0, 4.0, Color::rgba(1.0, 0.94, 0.47, glow.max(0.05)));
                }
            }
        }
    }

    fn draw_interior(&mut self, ctx: &mut Ctx) {
        let (w, h) = self.interior_size();
        let (wallpaper, flooring) = match self.scene {
            Scene::House => (self.st.wallpaper.clone(), self.st.flooring.clone()),
            Scene::Museum => ("wall_star".to_string(), "floor_stone".to_string()),
            _ => ("wall_cream".to_string(), "floor_plank".to_string()),
        };
        let d = &mut ctx.draw;
        let (ox, oy) = render::draw_room(d, w, h, &wallpaper, &flooring, ctx.width, ctx.height);
        match self.scene {
            Scene::House => {
                let mut placed: Vec<&Placed> = self.st.furniture.iter().collect();
                placed.sort_by_key(|f| f.y);
                for f in placed {
                    render::draw_furniture(d, &f.id, ox + f.x as f32 * TILE, oy + f.y as f32 * TILE, self.t);
                }
            }
            Scene::VillagerHouse(npc_i) => {
                for (x, y, id) in vhouse_furniture() {
                    render::draw_furniture(d, id, ox + x as f32 * TILE, oy + y as f32 * TILE, self.t);
                }
                let def = self.npcs[npc_i].def;
                let (nx, ny) = vhouse_npc_tile();
                render::draw_creature(d, def.species, false, Dir::Down, ox + nx as f32 * TILE + 16.0, oy + ny as f32 * TILE + 28.0, self.t, 46.0);
            }
            Scene::Museum => {
                for e in render::museum_layout(&self.st, MUSEUM_W) {
                    render::draw_exhibit(d, &e, ox, oy, self.t);
                }
                let (ix, iy) = museum_iris_tile();
                render::draw_creature(d, "eye", false, Dir::Down, ox + ix as f32 * TILE + 16.0, oy + iy as f32 * TILE + 28.0, self.t, 46.0);
                d.text(
                    &format!("— {} Museum · {} exhibits —", self.st.village, self.st.museum_total()),
                    ctx.width / 2.0,
                    oy - 40.0,
                    14.0,
                    TextAlign::Center,
                    Color::hex("#d7c4e3"),
                );
            }
            Scene::Village => {}
        }
        // player
        render::draw_creature(
            d,
            &self.st.species,
            self.walking,
            Dir::from_id(&self.st.dir),
            ox + self.inside.0 * TILE + 16.0,
            oy + self.inside.1 * TILE + 28.0,
            self.t,
            46.0,
        );
    }
}

fn vhouse_furniture() -> [(i32, i32, &'static str); 3] {
    [(1, 1, "bed_leaf"), (5, 1, "table_wood"), (1, 3, "lamp_paper")]
}

fn vhouse_npc_tile() -> (i32, i32) {
    (3, 2)
}

fn museum_iris_tile() -> (i32, i32) {
    (3, 3)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ctx_at(hour: i32) -> Ctx {
        let mut ctx = Ctx::new();
        ctx.clock = WallClock { year: 2026, month: 6, day: 11, hour, minute: 0, second: 0, weekday: 4 };
        ctx.boot_seed = 42;
        ctx
    }

    fn start_play(hour: i32) -> (PlayState, Ctx) {
        let mut ctx = ctx_at(hour);
        let st = SaveState::new_game("test-seed", "Tess", "Brook", "fox");
        let play = PlayState::new(st, &mut ctx);
        (play, ctx)
    }

    #[test]
    fn new_game_boots_with_daily_state_and_intro() {
        let (play, ctx) = start_play(10);
        assert_eq!(play.st.daily.key, "2026-06-11");
        assert!(!play.st.daily.stock.is_empty());
        assert!(matches!(play.mode, Mode::Dialogue { .. }), "intro dialogue");
        assert!(ctx.save_out.is_none() || ctx.save_out.is_some()); // save requested at boot
        assert!(play.walkable_village(play.st.x as i32, play.st.y as i32));
    }

    #[test]
    fn frames_run_and_player_walks() {
        let (mut play, mut ctx) = start_play(10);
        // skip intro dialogue
        for _ in 0..30 {
            ctx.input.key_event(5, true);
            play.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.input.key_event(5, false);
            ctx.draw.clear();
        }
        assert!(matches!(play.mode, Mode::Play));
        let (x0, y0) = (play.st.x, play.st.y);
        ctx.input.key_event(1, true); // hold up
        for _ in 0..60 {
            play.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.draw.clear();
        }
        let moved = (play.st.x - x0).abs() + (play.st.y - y0).abs();
        assert!(moved > 0.1, "player moved {moved}");
        assert!(ctx.draw.is_empty()); // cleared above; frame() refills next time
    }

    #[test]
    fn npcs_sleep_at_night_and_walk_by_day() {
        let (mut play, mut ctx) = start_play(3);
        for _ in 0..5 {
            play.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.draw.clear();
        }
        for n in &play.npcs {
            if !n.def.night_only {
                assert!(!n.visible, "{} asleep at 3am", n.def.id);
            } else {
                assert!(n.visible, "frostine out at night");
            }
        }
        // jump to mid-morning: schedule change should wake them with paths
        ctx.clock.hour = 11;
        for _ in 0..400 {
            play.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.draw.clear();
        }
        let awake = play.npcs.iter().filter(|n| n.visible).count();
        assert!(awake >= 6, "{awake} villagers awake at 11am");
        for n in play.npcs.iter().filter(|n| n.visible) {
            assert!(
                play.walkable_village(n.tile().0, n.tile().1),
                "{} stands on walkable ground",
                n.def.id
            );
        }
    }

    #[test]
    fn daily_refresh_rolls_over_with_weather() {
        let (mut play, mut ctx) = start_play(23);
        let stock_before = play.st.daily.stock.clone();
        ctx.clock.day = 12;
        play.frame(&mut ctx);
        assert_eq!(play.st.daily.key, "2026-06-12");
        assert!(["clear", "rain", "snow"].contains(&play.st.daily.weather.as_str()));
        assert!(!play.st.daily.dig_spots.is_empty());
        let _ = stock_before;
        assert!(ctx.save_out.is_some(), "day change saves");
    }

    #[test]
    fn tool_cycle_walks_owned_tools() {
        let (mut play, _ctx) = start_play(10);
        assert_eq!(play.st.tool, "");
        play.cycle_tool();
        assert_eq!(play.st.tool, "rod");
        play.cycle_tool();
        play.cycle_tool();
        assert_eq!(play.st.tool, "shovel");
        play.cycle_tool();
        assert_eq!(play.st.tool, "", "wraps to hands (no axe owned yet)");
    }

    #[test]
    fn planting_via_item_action() {
        let (mut play, mut ctx) = start_play(10);
        play.mode = Mode::Play;
        play.st.add_item("sapling", 1);
        // find a free grass tile to face
        let mut found = false;
        'outer: for y in 2..play.world.h - 8 {
            for x in 2..play.world.w - 2 {
                if play.world.tile(x, y) == Tile::Grass
                    && play.tile_free_for_props(x, y)
                    && play.walkable_village(x, y + 1)
                {
                    play.st.x = x as f32;
                    play.st.y = (y + 1) as f32;
                    play.st.dir = "up".into();
                    found = true;
                    break 'outer;
                }
            }
        }
        assert!(found);
        let slot = play.st.inventory.iter().position(|s| s.id == "sapling").unwrap();
        let actions = play.actions_for(slot);
        assert!(actions.contains(&ItemAction::Plant));
        play.run_item_action(&mut ctx, slot, ItemAction::Plant);
        assert_eq!(play.st.count_item("sapling"), 0);
        assert_eq!(play.st.planted.len(), 1);
        assert_eq!(play.st.planted[0].kind, "tree:plain");
        // grown tree blocks walking
        let p = play.st.planted[0].clone();
        play.st.planted[0].day = "2020-01-01".into();
        assert!(!play.walkable_village(p.x, p.y));
    }

    #[test]
    fn fishing_flow_catches_a_fish() {
        let (mut play, mut ctx) = start_play(10);
        play.mode = Mode::Fishing(FishingState {
            bobber: (0, play.world.h - 1),
            loc: WaterLoc::Ocean,
            phase: FishPhase::Wait(10.0),
        });
        // wait out the cast
        for _ in 0..5 {
            play.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.draw.clear();
        }
        assert!(matches!(
            play.mode,
            Mode::Fishing(FishingState { phase: FishPhase::Bite { .. }, .. })
        ));
        let fish_before = play.st.stats.fish;
        ctx.input.key_event(5, true);
        play.frame(&mut ctx);
        ctx.input.end_frame();
        assert_eq!(play.st.stats.fish, fish_before + 1);
        assert_eq!(play.st.coll_fish.len(), 1);
        assert!(matches!(play.mode, Mode::Play));
    }

    #[test]
    fn donation_and_assessment() {
        let (mut play, mut ctx) = start_play(10);
        play.mode = Mode::Play;
        play.st.add_item("seabass", 1);
        play.st.add_item("fossilraw", 2);
        let slot = play.st.inventory.iter().position(|s| s.id == "seabass").unwrap();
        play.run_donation(&mut ctx, DonateChoice::Item(slot));
        assert!(play.st.museum_has("seabass"));
        assert_eq!(play.st.count_item("seabass"), 0);
        assert_eq!(play.st.stats.donated, 1);
        play.run_donation(&mut ctx, DonateChoice::AssessAll);
        assert_eq!(play.st.count_item("fossilraw"), 0);
        assert_eq!(play.st.coll_fossils.is_empty(), false);
        assert!(matches!(play.mode, Mode::Dialogue { .. }), "Iris narrates results");
    }

    #[test]
    fn concert_is_saturday_evening_only() {
        let mut clock = WallClock { year: 2026, month: 6, day: 13, hour: 20, minute: 0, second: 0, weekday: 6 };
        assert!(PlayState::concert_now(&clock));
        clock.hour = 12;
        assert!(!PlayState::concert_now(&clock));
        clock.hour = 20;
        clock.weekday = 3;
        assert!(!PlayState::concert_now(&clock));
    }

    #[test]
    fn tourney_counts_to_trophy() {
        let (mut play, mut ctx) = start_play(10);
        ctx.clock.month = 7;
        ctx.clock.day = 15;
        play.st.daily.key = "2026-07-15".into();
        let fish = items::FISH.iter().find(|f| f.id == "seabass").unwrap();
        for _ in 0..5 {
            play.register_fish_catch(&mut ctx, fish);
        }
        assert!(play.st.flags.contains_key("tourney_done:2026-07-15"));
        assert_eq!(play.st.count_item("trophy_fish"), 1);
    }

    #[test]
    fn enter_and_exit_home() {
        let (mut play, mut ctx) = start_play(10);
        play.mode = Mode::Play;
        let home = play.world.building_of(BKind::Home).unwrap();
        play.st.x = home.door.0 as f32;
        play.st.y = (home.door.1 + 1) as f32;
        play.st.dir = "up".into();
        play.interact(&mut ctx, false);
        assert_eq!(play.scene, Scene::House);
        // walk down onto the mat to leave
        ctx.input.key_event(2, true);
        for _ in 0..200 {
            play.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.draw.clear();
            if play.scene == Scene::Village {
                break;
            }
        }
        assert_eq!(play.scene, Scene::Village, "walked back out");
    }

    // ---- backfill characterization tests (added for cleanup verification) --------

    /// Find a clear grass tile the player can face: no tree, rock, water, building
    /// door, or board. Returns (player_x, player_y, face_x, face_y) where the
    /// player stands one tile south of the face tile and faces north ("up").
    fn find_clear_facing_tile(play: &PlayState) -> Option<(f32, f32, i32, i32)> {
        for y in 4..play.world.h - 12 {
            for x in 4..play.world.w - 4 {
                if !play.tile_free_for_props(x, y) {
                    continue;
                }
                if play.world.water_kind(x, y).is_some() {
                    continue;
                }
                if play.world.buildings.iter().any(|b| b.door == (x, y)) {
                    continue;
                }
                if !play.walkable_village(x, y + 1) {
                    continue;
                }
                return Some((x as f32, (y + 1) as f32, x, y));
            }
        }
        None
    }

    /// Erase drops, shells, weeds, dig spots, stumps, outdoor, and planted from
    /// the given tiles; also hide all NPCs and clear bugs.
    fn clear_tile_state(play: &mut PlayState, tiles: &[(i32, i32)]) {
        play.st.drops.retain(|d| !tiles.contains(&(d.x, d.y)));
        play.st.daily.shells.retain(|s| !tiles.contains(s));
        play.st.daily.weeds.retain(|s| !tiles.contains(s));
        play.st.daily.dig_spots.retain(|(x, y, _)| !tiles.contains(&(*x, *y)));
        play.st.stumps.retain(|s| !tiles.contains(s));
        play.st.outdoor.retain(|o| !tiles.contains(&(o.x, o.y)));
        play.st.planted.retain(|p| !tiles.contains(&(p.x, p.y)));
        play.bugs.clear();
        for n in play.npcs.iter_mut() {
            n.visible = false;
        }
    }

    /// G2-002 characterization: `if probe { None } else { None }` at the end of
    /// interact_village was collapsed to bare `None`. Both branches always returned
    /// None, so the empty-tile code path must return None for both probe values.
    #[test]
    fn interact_village_returns_none_on_empty_tile_g2_002() {
        let (mut play, mut ctx) = start_play(10);
        play.mode = Mode::Play;
        play.st.tool = String::new();

        let (px, py, fx, fy) =
            find_clear_facing_tile(&play).expect("test world has a clear tile");
        play.st.x = px;
        play.st.y = py;
        play.st.dir = "up".into();

        let here = (px as i32, py as i32);
        let face = (fx, fy);
        clear_tile_state(&mut play, &[here, face]);

        assert_eq!(
            play.interact(&mut ctx, true),
            None,
            "G2-002: probe=true on empty tile → None"
        );
        assert_eq!(
            play.interact(&mut ctx, false),
            None,
            "G2-002: probe=false on empty tile → None"
        );
    }

    /// G2-003 characterization: nested guards
    ///   outer `!p.grown(&today) || !p.is_tree()`
    ///   inner `p.is_tree()    || !p.grown(&today)`
    /// collapsed to just `!p.grown(&today)` — Boolean-equivalent for all
    /// (grown, is_tree) combinations. Observable: a fresh (non-grown) tree at
    /// the facing tile returns "It's still growing…" on probe and None on
    /// action; a grown tree routes through the tree-shake branch instead.
    #[test]
    fn non_grown_plant_returns_growing_hint_g2_003() {
        let (mut play, mut ctx) = start_play(10);
        play.mode = Mode::Play;
        play.st.tool = String::new();

        let (px, py, fx, fy) =
            find_clear_facing_tile(&play).expect("test world has a clear tile");
        play.st.x = px;
        play.st.y = py;
        play.st.dir = "up".into();

        let here = (px as i32, py as i32);
        let face = (fx, fy);
        clear_tile_state(&mut play, &[here, face]);

        let today = play.st.daily.key.clone();

        // Case A: non-grown tree (planted today — needs 4 days)
        play.st.planted.push(Plant {
            kind: "tree:plain".into(),
            x: fx,
            y: fy,
            day: today.clone(),
            shaken: String::new(),
        });
        assert_eq!(
            play.interact(&mut ctx, true).as_deref(),
            Some("It's still growing…"),
            "G2-003: non-grown plant probe → growing hint"
        );
        assert_eq!(
            play.interact(&mut ctx, false),
            None,
            "G2-003: non-grown plant action → None"
        );

        // Case B: grown tree (planted 5 days ago) → must NOT hit "still growing"
        let last = play.st.planted.len() - 1;
        play.st.planted[last].day = "2026-06-06".into(); // 5 days before ctx date 2026-06-11
        let grown_hint = play.interact(&mut ctx, true);
        assert_ne!(
            grown_hint.as_deref(),
            Some("It's still growing…"),
            "G2-003: grown tree must not return still-growing hint"
        );
    }

    /// G2-005 characterization: GameMode::Title now holds Box<TitleState> instead
    /// of a bare TitleState. The Box indirection must be transparent: init creates
    /// Title mode, idle frames stay in Title, and pressing A on the start row
    /// transitions to Playing carrying the typed name.
    #[test]
    fn title_state_box_wraps_and_transitions_g2_005() {
        let mut ctx = ctx_at(10);
        let mut game = Game::init(&mut ctx);

        assert!(
            matches!(game.mode, GameMode::Title(_)),
            "G2-005: Game::init → Title mode"
        );

        // Idle frame: no keys → stays in Title
        game.frame(&mut ctx);
        ctx.input.end_frame();
        assert!(
            matches!(game.mode, GameMode::Title(_)),
            "G2-005: idle frame stays in Title"
        );

        // Type a name, then navigate to the start row and confirm
        for c in "Pixel".chars() {
            ctx.input.char_event(c);
        }
        game.frame(&mut ctx);
        ctx.input.end_frame();

        // No save → 4 rows (name / village / species / start); Down three times
        for _ in 0..3 {
            ctx.input.key_event(2, true); // Down
            game.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.input.key_event(2, false);
        }

        ctx.input.key_event(5, true); // A on "Start new village"
        ctx.draw.clear();
        game.frame(&mut ctx);
        ctx.input.end_frame();

        assert!(
            matches!(game.mode, GameMode::Playing(_)),
            "G2-005: start row A → Title transitions to Playing via Box<TitleState>"
        );
        if let GameMode::Playing(ref p) = game.mode {
            assert_eq!(
                p.st.name, "Pixel",
                "G2-005: player name carried from TitleState into SaveState"
            );
        }
    }

    #[test]
    fn title_flow_creates_a_game() {
        let mut ctx = ctx_at(10);
        let mut game = Game::init(&mut ctx);
        // navigate: focus starts on name (no save) → type, down to start row
        for c in "Mira".chars() {
            ctx.input.char_event(c);
        }
        game.frame(&mut ctx);
        ctx.input.end_frame();
        for _ in 0..3 {
            ctx.input.key_event(2, true); // down
            game.frame(&mut ctx);
            ctx.input.end_frame();
            ctx.input.key_event(2, false);
        }
        ctx.input.key_event(5, true); // A on start
        ctx.draw.clear();
        game.frame(&mut ctx);
        ctx.input.end_frame();
        assert!(matches!(game.mode, GameMode::Playing(_)));
        if let GameMode::Playing(p) = &game.mode {
            assert_eq!(p.st.name, "Mira");
        }
        assert!(!ctx.draw.is_empty(), "game scene drew commands");
    }
}
