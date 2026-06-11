//! Scene rendering: procedural pixel-art terrain, props, buildings,
//! creatures (sprite strips), weather, day/night, and interiors.

use crate::data::items::{self, Shape};
use crate::data::sprites_gen;
use crate::save::SaveState;
use crate::weather::Weather;
use crate::world::{BKind, Building, Tile, World};
use burrow::clock::{Phase, Season, WallClock};
use burrow::draw::{Color, DrawList, TextAlign};
use burrow::math::{tile_hash, Dir};

pub const TILE: f32 = 32.0;

pub struct Camera {
    pub x: f32, // px
    pub y: f32,
}

pub fn grass_palette(season: Season) -> [Color; 3] {
    match season {
        Season::Spring => [Color::hex("#6abe4f"), Color::hex("#5fb346"), Color::hex("#74c659")],
        Season::Summer => [Color::hex("#4caf50"), Color::hex("#43a047"), Color::hex("#57bb5b")],
        Season::Autumn => [Color::hex("#8aa84b"), Color::hex("#7d9b41"), Color::hex("#99b558")],
        Season::Winter => [Color::hex("#cfd8dc"), Color::hex("#c5cfd4"), Color::hex("#dae3e6")],
    }
}

fn tile_palette(t: Tile, season: Season) -> [Color; 3] {
    match t {
        Tile::Path => [Color::hex("#c2a878"), Color::hex("#b89e6e"), Color::hex("#cbb184")],
        Tile::Sand => [Color::hex("#e8d49a"), Color::hex("#e0cc90"), Color::hex("#efdca6")],
        Tile::River => [Color::hex("#4a90d9"), Color::hex("#4287cc"), Color::hex("#5b9ce0")],
        Tile::Ocean => [Color::hex("#2e6fb8"), Color::hex("#2966ab"), Color::hex("#3a7bc4")],
        Tile::Bridge => [Color::hex("#9a7142"), Color::hex("#8d663a"), Color::hex("#a67c4c")],
        _ => grass_palette(season),
    }
}

fn is_water(world: &World, x: i32, y: i32) -> bool {
    matches!(world.tile(x, y), Tile::River | Tile::Ocean)
}

/// Ground layer for the visible viewport.
#[allow(clippy::too_many_arguments)]
pub fn draw_ground(
    d: &mut DrawList,
    world: &World,
    st: &SaveState,
    season: Season,
    cam: &Camera,
    vw: f32,
    vh: f32,
    t_ms: f64,
) {
    let x0 = (cam.x / TILE).floor() as i32 - 1;
    let y0 = (cam.y / TILE).floor() as i32 - 1;
    let x1 = ((cam.x + vw) / TILE).ceil() as i32 + 1;
    let y1 = ((cam.y + vh) / TILE).ceil() as i32 + 1;
    for y in y0..y1 {
        for x in x0..x1 {
            let tile = world.tile(x, y);
            let laid_path = tile == Tile::Grass && st.paths.contains(&(x, y));
            let pal = if laid_path {
                [Color::hex("#d8b56f"), Color::hex("#cda75f"), Color::hex("#e2c184")]
            } else {
                tile_palette(tile, season)
            };
            let px = x as f32 * TILE - cam.x;
            let py = y as f32 * TILE - cam.y;
            d.rect(px, py, TILE, TILE, pal[0]);
            // two speckles per tile keep the command count sane
            for i in 0..2 {
                let hx = tile_hash(x * 2 + i, y, 11);
                let hy = tile_hash(x, y * 2 + i, 13);
                let ci = 1 + (tile_hash(x + i, y - i, 17) * 2.0) as usize % 2;
                d.rect(
                    px + hx * (TILE - 4.0),
                    py + hy * (TILE - 4.0),
                    3.0,
                    3.0,
                    pal[ci],
                );
            }
            match tile {
                Tile::River | Tile::Ocean => {
                    let rim = Color::rgba(1.0, 1.0, 1.0, 0.35);
                    if !is_water(world, x, y - 1) {
                        d.rect(px, py, TILE, 3.0, rim);
                    }
                    if !is_water(world, x, y + 1) {
                        d.rect(px, py + TILE - 3.0, TILE, 3.0, rim);
                    }
                    if !is_water(world, x - 1, y) {
                        d.rect(px, py, 3.0, TILE, rim);
                    }
                    if !is_water(world, x + 1, y) {
                        d.rect(px + TILE - 3.0, py, 3.0, TILE, rim);
                    }
                    // shimmer
                    let h = tile_hash(x, y, 31);
                    let ph = ((t_ms / 1400.0 + h as f64 * 6.0) % 1.0) as f32;
                    if ph < 0.18 {
                        d.rect(
                            px + 6.0 + h * 14.0,
                            py + 10.0 + (h * 37.0) % 12.0,
                            9.0,
                            2.0,
                            Color::rgba(1.0, 1.0, 1.0, 0.10),
                        );
                    }
                }
                Tile::Bridge => {
                    let joint = Color::rgba(0.0, 0.0, 0.0, 0.18);
                    for i in 1..4 {
                        d.rect(px, py + i as f32 * 8.0, TILE, 1.0, joint);
                    }
                    d.rect(px, py, 2.0, TILE, joint);
                    d.rect(px + TILE - 2.0, py, 2.0, TILE, joint);
                }
                Tile::Path => {
                    let joint = Color::rgba(0.0, 0.0, 0.0, 0.10);
                    d.rect(px, py + if y % 2 == 0 { 6.0 } else { 14.0 }, TILE, 1.0, joint);
                    d.rect(px + if (x + y) % 2 == 0 { 20.0 } else { 8.0 }, py, 1.0, TILE, joint);
                }
                Tile::Grass if laid_path => {
                    let joint = Color::rgba(0.0, 0.0, 0.0, 0.12);
                    d.rect_stroke(px + 1.0, py + 1.0, TILE - 2.0, TILE - 2.0, 1.0, joint);
                }
                Tile::Grass if season == Season::Winter && tile_hash(x, y, 23) > 0.5 => {
                    let snow = Color::rgba(1.0, 1.0, 1.0, 0.7);
                    d.rect(px + 6.0, py + 6.0, 5.0, 3.0, snow);
                    d.rect(px + 18.0, py + 16.0, 6.0, 3.0, snow);
                }
                _ => {}
            }
        }
    }
}

// ---- props -------------------------------------------------------------------

pub fn fruit_color(kind: &str) -> Color {
    Color::hex(match kind {
        "orange" => "#e67e22",
        "peach" => "#ffb6a3",
        "pear" => "#b8d437",
        "cherry" => "#c0392b",
        _ => "#e74c3c",
    })
}

pub fn draw_tree(d: &mut DrawList, px: f32, py: f32, fruit: Option<&str>, season: Season, t: f64) {
    let sway = ((t / 900.0 + px as f64 * 0.13).sin() * 1.5) as f32;
    d.ellipse(px + 16.0, py + 30.0, 13.0, 5.0, Color::rgba(0.0, 0.0, 0.0, 0.20));
    d.rect(px + 13.0, py + 8.0, 6.0, 24.0, Color::hex("#6d4c2a"));
    let (canopy, canopy2) = match season {
        Season::Autumn => (Color::hex("#d9742b"), Color::hex("#e8920f")),
        Season::Winter => (Color::hex("#86a8a0"), Color::hex("#a7c4bc")),
        Season::Spring => (Color::hex("#40b35a"), Color::hex("#56c46c")),
        Season::Summer => (Color::hex("#2f9e44"), Color::hex("#37b24d")),
    };
    d.ellipse(px + 16.0 + sway, py + 2.0, 17.0, 14.0, canopy);
    d.ellipse(px + 10.0 + sway, py - 4.0, 10.0, 8.0, canopy2);
    d.ellipse(px + 23.0 + sway, py - 2.0, 9.0, 8.0, canopy2);
    if season == Season::Winter {
        d.ellipse(px + 14.0 + sway, py - 7.0, 11.0, 4.0, Color::rgba(1.0, 1.0, 1.0, 0.8));
    }
    if let Some(kind) = fruit {
        let c = fruit_color(kind);
        for (fx, fy) in [(6.0, -2.0), (16.0, 4.0), (25.0, -4.0)] {
            d.ellipse(px + fx + sway, py + fy, 3.4, 3.4, c);
        }
    }
}

pub fn draw_sapling(d: &mut DrawList, px: f32, py: f32, t: f64) {
    let sway = ((t / 700.0 + px as f64).sin() * 1.2) as f32;
    d.line(px + 16.0, py + 28.0, px + 16.0 + sway, py + 14.0, 3.0, Color::hex("#6d4c2a"));
    d.ellipse(px + 16.0 + sway, py + 12.0, 7.0, 6.0, Color::hex("#37b24d"));
}

pub fn draw_stump(d: &mut DrawList, px: f32, py: f32) {
    d.ellipse(px + 16.0, py + 24.0, 10.0, 5.0, Color::rgba(0.0, 0.0, 0.0, 0.18));
    d.rect(px + 10.0, py + 12.0, 12.0, 10.0, Color::hex("#6d4c2a"));
    d.ellipse(px + 16.0, py + 12.0, 7.0, 4.0, Color::hex("#caa472"));
    d.ellipse_stroke(px + 16.0, py + 12.0, 4.0, 2.2, 1.0, Color::hex("#8d663a"));
}

pub fn draw_rock(d: &mut DrawList, px: f32, py: f32) {
    d.ellipse(px + 16.0, py + 26.0, 12.0, 4.0, Color::rgba(0.0, 0.0, 0.0, 0.18));
    d.ellipse(px + 16.0, py + 17.0, 12.0, 9.0, Color::hex("#8b9298"));
    d.ellipse(px + 12.0, py + 14.0, 6.0, 4.0, Color::hex("#a3abb1"));
}

pub fn draw_flower(d: &mut DrawList, px: f32, py: f32, color: &str, t: f64, sprout: bool) {
    let sway = ((t / 700.0 + px as f64).sin()) as f32;
    if sprout {
        d.line(px + 16.0, py + 28.0, px + 14.0 + sway, py + 20.0, 2.0, Color::hex("#2d7a35"));
        d.line(px + 16.0, py + 28.0, px + 19.0 + sway, py + 21.0, 2.0, Color::hex("#3e8e41"));
        return;
    }
    d.line(px + 16.0, py + 28.0, px + 16.0 + sway, py + 16.0, 2.0, Color::hex("#2d7a35"));
    let c = Color::hex(color);
    for i in 0..5 {
        let a = i as f32 / 5.0 * core::f32::consts::TAU;
        d.ellipse(px + 16.0 + sway + a.cos() * 4.0, py + 14.0 + a.sin() * 4.0, 3.0, 3.0, c);
    }
    d.ellipse(px + 16.0 + sway, py + 14.0, 2.6, 2.6, Color::hex("#f6e58d"));
}

pub fn draw_weed(d: &mut DrawList, px: f32, py: f32, t: f64) {
    for i in -1..=1 {
        let sway = ((t / 600.0 + px as f64 + i as f64).sin() * 1.5) as f32;
        let bx = px + 16.0 + i as f32 * 5.0;
        d.line(bx, py + 28.0, bx + sway + i as f32 * 2.0, py + 18.0, 2.0, Color::hex("#3e8e41"));
        d.line(bx + sway + i as f32 * 2.0, py + 18.0, bx + sway + i as f32 * 4.0, py + 12.0, 2.0, Color::hex("#3e8e41"));
    }
}

pub fn draw_dig_spot(d: &mut DrawList, px: f32, py: f32) {
    let c = Color::rgba(0.38, 0.25, 0.13, 0.9);
    d.line(px + 10.0, py + 10.0, px + 22.0, py + 22.0, 3.0, c);
    d.line(px + 22.0, py + 10.0, px + 10.0, py + 22.0, 3.0, c);
}

pub fn draw_hole(d: &mut DrawList, px: f32, py: f32) {
    d.ellipse(px + 16.0, py + 16.0, 9.0, 6.0, Color::hex("#5d4023"));
    d.ellipse(px + 16.0, py + 16.0, 6.0, 4.0, Color::hex("#3c2a17"));
}

pub fn draw_icon(d: &mut DrawList, icon: &str, px: f32, py: f32, size: f32) {
    d.text(icon, px, py, size, TextAlign::Center, Color::WHITE);
}

pub fn draw_board(d: &mut DrawList, px: f32, py: f32) {
    d.rect(px + 6.0, py + 10.0, 4.0, 20.0, Color::hex("#6d4c2a"));
    d.rect(px + 22.0, py + 10.0, 4.0, 20.0, Color::hex("#6d4c2a"));
    d.rect(px + 2.0, py - 2.0, 28.0, 16.0, Color::hex("#9a7142"));
    d.rect_stroke(px + 2.0, py - 2.0, 28.0, 16.0, 1.5, Color::rgba(0.0, 0.0, 0.0, 0.3));
    d.rect(px + 5.0, py + 1.0, 22.0, 10.0, Color::hex("#f5e9d0"));
}

// ---- buildings ----------------------------------------------------------------

struct BStyle {
    wall: &'static str,
    roof: &'static str,
    sign: &'static str,
}

fn building_style(kind: BKind) -> BStyle {
    match kind {
        BKind::Shop => BStyle { wall: "#e9c46a", roof: "#c0392b", sign: "🛍" },
        BKind::Bank => BStyle { wall: "#bdc3c7", roof: "#34495e", sign: "🔔" },
        BKind::Museum => BStyle { wall: "#d7c4e3", roof: "#5d3f6e", sign: "🏛" },
        BKind::Home => BStyle { wall: "#f4e2c8", roof: "#2980b9", sign: "" },
        BKind::House => BStyle { wall: "#d9b48f", roof: "#7f5539", sign: "" },
    }
}

pub fn draw_building(d: &mut DrawList, b: &Building, season: Season, cam: &Camera) {
    let px = b.x as f32 * TILE - cam.x;
    let py = b.y as f32 * TILE - cam.y;
    let w = b.w as f32 * TILE;
    let h = b.h as f32 * TILE;
    let style = building_style(b.kind);
    let roof_h = (h * 0.45).floor();
    d.rect(px + 4.0, py + h - 4.0, w, 6.0, Color::rgba(0.0, 0.0, 0.0, 0.15));
    d.rect(px, py + roof_h, w, h - roof_h, Color::hex(style.wall));
    d.rect_stroke(px + 1.0, py + roof_h + 1.0, w - 2.0, h - roof_h - 2.0, 2.0, Color::rgba(0.0, 0.0, 0.0, 0.25));
    d.triangle(px - 6.0, py + roof_h, px + w / 2.0, py - 6.0, px + w + 6.0, py + roof_h, Color::hex(style.roof));
    if season == Season::Winter {
        d.triangle(px + 2.0, py + roof_h - 2.0, px + w / 2.0, py - 2.0, px + w - 2.0, py + roof_h - 2.0, Color::rgba(1.0, 1.0, 1.0, 0.85));
    }
    // door
    let dx = b.door.0 as f32 * TILE - cam.x;
    let dy = b.door.1 as f32 * TILE - cam.y;
    d.rect(dx + 5.0, dy + 4.0, TILE - 10.0, TILE - 4.0, Color::hex("#5d4023"));
    d.rect(dx + TILE - 12.0, dy + 16.0, 3.0, 3.0, Color::hex("#f1c40f"));
    // windows
    let wy = py + roof_h + 8.0;
    for wx in [px + 8.0, px + w - 20.0] {
        d.rect(wx, wy, 12.0, 10.0, Color::hex("#aee3ff"));
        d.rect_stroke(wx, wy, 12.0, 10.0, 1.0, Color::rgba(0.0, 0.0, 0.0, 0.3));
    }
    if !style.sign.is_empty() {
        draw_icon(d, style.sign, px + w / 2.0, py + roof_h + 6.0, 18.0);
    }
}

// ---- creatures --------------------------------------------------------------------

pub fn draw_creature(
    d: &mut DrawList,
    species: &str,
    walking: bool,
    dir: Dir,
    px: f32,
    py: f32,
    t: f64,
    size: f32,
) {
    d.ellipse(px, py + 2.0, size * 0.28, size * 0.10, Color::rgba(0.0, 0.0, 0.0, 0.22));
    let s = sprites_gen::by_id(species);
    let clip = if walking { s.walk } else { s.idle };
    let frame = clip.at(t);
    let flip = dir == Dir::Left;
    d.sprite(frame, px - size / 2.0, py - size + 6.0, size, flip);
}

pub fn bug_color(id: &str) -> Color {
    Color::hex(match id {
        "cabbagew" => "#f5f6fa",
        "monarch" => "#e67e22",
        "honeybee" => "#f1c40f",
        "ladybug" => "#e74c3c",
        "dragonfly" => "#00cec9",
        "firefly" => "#dfe6a0",
        "cicada" => "#7f6a4f",
        "stag" => "#3d2f23",
        "atlas" => "#a0522d",
        "mantis" => "#2ecc71",
        "snowflea" => "#dfe6e9",
        _ => "#2d3436",
    })
}

pub fn draw_bug(d: &mut DrawList, id: &str, flying: bool, px: f32, py: f32, t: f64, phase: f32) {
    let c = bug_color(id);
    if flying {
        let flap = ((t / 80.0 + phase as f64).sin() * 3.0) as f32;
        d.ellipse(px - 4.0, py + flap, 4.0, 2.5, c);
        d.ellipse(px + 4.0, py - flap, 4.0, 2.5, c);
        d.ellipse(px, py, 2.5, 4.0, Color::hex("#444444"));
    } else {
        d.ellipse(px, py + 8.0, 5.0, 3.5, c);
    }
}

// ---- atmosphere ---------------------------------------------------------------------

pub fn draw_weather(d: &mut DrawList, weather: Weather, vw: f32, vh: f32, t: f64) {
    match weather {
        Weather::Clear => {}
        Weather::Rain => {
            for i in 0..90 {
                let h1 = tile_hash(i, 1, 41);
                let h2 = tile_hash(i, 2, 43);
                let speed = 600.0 + h2 * 300.0;
                let x = (h1 * vw + ((t / 1000.0) as f32 * speed * 0.18)) % vw;
                let y = ((h2 * vh) + (t / 1000.0) as f32 * speed) % vh;
                d.line(x, y, x - 2.0, y + 9.0, 1.2, Color::rgba(0.65, 0.78, 0.95, 0.55));
            }
        }
        Weather::Snow => {
            for i in 0..70 {
                let h1 = tile_hash(i, 3, 47);
                let h2 = tile_hash(i, 4, 53);
                let drift = ((t / 900.0 + i as f64).sin() * 8.0) as f32;
                let x = (h1 * vw + drift + vw) % vw;
                let y = ((h2 * vh) + (t / 1000.0) as f32 * (28.0 + h1 * 30.0)) % vh;
                d.ellipse(x, y, 2.0 + h2 * 1.5, 2.0 + h2 * 1.5, Color::rgba(1.0, 1.0, 1.0, 0.8));
            }
        }
    }
}

pub fn draw_night_overlay(d: &mut DrawList, clock: &WallClock, vw: f32, vh: f32) {
    let (phase, t) = clock.phase();
    let (alpha, color) = match phase {
        Phase::Night => (0.45, (0.04, 0.06, 0.24)),
        Phase::Dusk => (0.45 * t, (0.16, 0.07, 0.24)),
        Phase::Dawn => (0.35 * (1.0 - t), (0.24, 0.12, 0.20)),
        Phase::Day => (0.0, (0.0, 0.0, 0.0)),
    };
    if alpha > 0.01 {
        d.rect(0.0, 0.0, vw, vh, Color::rgba(color.0, color.1, color.2, alpha));
    }
}

// ---- interiors -----------------------------------------------------------------------

/// Draws a room; returns the pixel origin of tile (0, 0).
pub fn draw_room(
    d: &mut DrawList,
    w_tiles: i32,
    h_tiles: i32,
    wallpaper: &str,
    flooring: &str,
    vw: f32,
    vh: f32,
) -> (f32, f32) {
    let w = w_tiles as f32 * TILE;
    let h = h_tiles as f32 * TILE;
    let ox = ((vw - w) / 2.0).floor();
    let oy = ((vh - h) / 2.0).floor() + 10.0;
    d.rect(0.0, 0.0, vw, vh, Color::hex("#1b1410"));
    let wall = items::wall_color(wallpaper);
    d.rect(ox - 10.0, oy - 26.0, w + 20.0, 26.0, Color::hex(wall));
    if wallpaper == "wall_star" {
        for i in 0..12 {
            let hx = tile_hash(i, 9, 61);
            d.rect(ox + hx * w, oy - 22.0 + tile_hash(i, 8, 67) * 16.0, 2.0, 2.0, Color::WHITE);
        }
    }
    d.rect(ox - 10.0, oy - 6.0, w + 20.0, 6.0, Color::rgba(0.0, 0.0, 0.0, 0.25));
    let (f1, f2) = items::floor_colors(flooring);
    for y in 0..h_tiles {
        for x in 0..w_tiles {
            let c = if (x + y) % 2 == 0 { Color::hex(f1) } else { Color::hex(f2) };
            d.rect(ox + x as f32 * TILE, oy + y as f32 * TILE, TILE, TILE, c);
        }
    }
    d.rect_stroke(ox - 1.0, oy - 1.0, w + 2.0, h + 2.0, 3.0, Color::rgba(0.0, 0.0, 0.0, 0.35));
    // exit mat at bottom center
    let mat_x = (w_tiles / 2) as f32 * TILE;
    d.rect(ox + mat_x + 3.0, oy + (h_tiles - 1) as f32 * TILE + 6.0, TILE - 6.0, TILE - 10.0, Color::hex("#a33b2e"));
    (ox, oy)
}

pub fn draw_furniture(d: &mut DrawList, id: &str, px: f32, py: f32, t: f64) {
    let Some(def) = items::furniture_def(id) else {
        draw_icon(d, "📦", px + 16.0, py + 16.0, 18.0);
        return;
    };
    let c = Color::hex(def.color);
    let dark = Color::rgba(0.0, 0.0, 0.0, 0.4);
    match def.shape {
        Shape::Chair => {
            d.rect(px + 7.0, py + 4.0, 18.0, 8.0, c);
            d.rect(px + 7.0, py + 12.0, 18.0, 10.0, c);
            d.rect(px + 8.0, py + 22.0, 4.0, 7.0, dark);
            d.rect(px + 20.0, py + 22.0, 4.0, 7.0, dark);
        }
        Shape::Table => {
            d.rect(px + 3.0, py + 8.0, 26.0, 9.0, c);
            d.rect(px + 5.0, py + 17.0, 4.0, 11.0, dark);
            d.rect(px + 23.0, py + 17.0, 4.0, 11.0, dark);
        }
        Shape::Bed => {
            d.rect(px + 3.0, py + 4.0, 26.0, 10.0, Color::WHITE);
            d.rect(px + 3.0, py + 12.0, 26.0, 14.0, c);
            d.rect_stroke(px + 3.0, py + 4.0, 26.0, 22.0, 2.0, Color::rgba(0.0, 0.0, 0.0, 0.3));
        }
        Shape::Lamp => {
            let glow = 0.5 + 0.2 * ((t / 500.0).sin() as f32);
            d.rect(px + 14.0, py + 12.0, 4.0, 16.0, dark);
            d.triangle(px + 8.0, py + 12.0, px + 16.0, py + 0.0, px + 24.0, py + 12.0, c);
            d.ellipse(px + 16.0, py + 8.0, 10.0, 10.0, Color::rgba(1.0, 0.92, 0.59, glow));
        }
        Shape::Plant => {
            d.rect(px + 10.0, py + 18.0, 12.0, 10.0, Color::hex("#a0522d"));
            d.ellipse(px + 16.0, py + 10.0, 9.0, 9.0, c);
        }
        Shape::Rug => {
            d.ellipse(px + 16.0, py + 16.0, 14.0, 10.0, c);
            d.ellipse_stroke(px + 16.0, py + 16.0, 9.0, 6.0, 1.0, Color::rgba(0.0, 0.0, 0.0, 0.2));
        }
        Shape::Shelf => {
            d.rect(px + 4.0, py, 24.0, 28.0, c);
            d.rect(px + 6.0, py + 4.0, 20.0, 8.0, Color::rgba(1.0, 1.0, 1.0, 0.2));
            d.rect(px + 6.0, py + 16.0, 20.0, 8.0, Color::rgba(1.0, 1.0, 1.0, 0.2));
            for (i, bc) in ["#c0392b", "#2980b9", "#27ae60", "#f1c40f"].iter().enumerate() {
                d.rect(px + 7.0 + i as f32 * 5.0, py + 5.0, 4.0, 6.0, Color::hex(bc));
            }
        }
        Shape::Tv => {
            d.rect(px + 4.0, py + 4.0, 24.0, 18.0, c);
            d.rect(px + 7.0, py + 7.0, 18.0, 12.0, Color::hex("#9ad0ec"));
            d.rect(px + 12.0, py + 22.0, 8.0, 5.0, dark);
        }
        Shape::Piano => {
            d.rect(px + 2.0, py + 2.0, 28.0, 16.0, c);
            d.rect(px + 4.0, py + 12.0, 24.0, 6.0, Color::WHITE);
            for i in 0..5 {
                d.rect(px + 6.0 + i as f32 * 5.0, py + 12.0, 2.0, 4.0, Color::BLACK);
            }
        }
        Shape::Clock => {
            d.ellipse(px + 16.0, py + 12.0, 10.0, 10.0, c);
            d.ellipse(px + 16.0, py + 12.0, 7.0, 7.0, Color::WHITE);
            let a = ((t / 60000.0) % 1.0) as f32 * core::f32::consts::TAU - core::f32::consts::FRAC_PI_2;
            d.line(px + 16.0, py + 12.0, px + 16.0 + a.cos() * 5.0, py + 12.0 + a.sin() * 5.0, 1.5, Color::BLACK);
        }
        Shape::Bench => {
            d.rect(px + 2.0, py + 10.0, 28.0, 7.0, c);
            d.rect(px + 2.0, py + 2.0, 28.0, 6.0, c);
            d.rect(px + 4.0, py + 17.0, 4.0, 11.0, dark);
            d.rect(px + 24.0, py + 17.0, 4.0, 11.0, dark);
        }
        Shape::StreetLamp => {
            d.rect(px + 14.0, py + 2.0, 4.0, 26.0, c);
            let glow = 0.45 + 0.2 * ((t / 700.0).sin() as f32);
            d.ellipse(px + 16.0, py + 2.0, 6.0, 6.0, Color::rgba(1.0, 0.92, 0.59, glow));
            d.ellipse_stroke(px + 16.0, py + 2.0, 6.0, 6.0, 1.5, Color::rgba(0.0, 0.0, 0.0, 0.4));
        }
        Shape::Trophy => {
            d.rect(px + 10.0, py + 20.0, 12.0, 6.0, Color::hex("#8d663a"));
            d.ellipse(px + 16.0, py + 10.0, 8.0, 8.0, c);
            d.rect(px + 13.0, py + 14.0, 6.0, 7.0, c);
            draw_icon(d, "🐟", px + 16.0, py + 9.0, 9.0);
        }
        Shape::MusicBox => {
            d.rect(px + 6.0, py + 12.0, 20.0, 14.0, c);
            d.rect_stroke(px + 6.0, py + 12.0, 20.0, 14.0, 1.5, Color::rgba(0.0, 0.0, 0.0, 0.35));
            let bob = ((t / 400.0).sin() * 2.0) as f32;
            draw_icon(d, "🎵", px + 16.0, py + 4.0 + bob, 12.0);
        }
    }
}

/// One museum exhibit: kind 0 = fish tank, 1 = bug case, 2 = fossil pedestal.
pub struct Exhibit {
    pub kind: u8,
    pub id: String,
    pub x: i32,
    pub y: i32,
}

/// Deterministic exhibit layout from the donation lists. Used both for
/// drawing and for interior collision, so they can never disagree.
/// Tanks line the top wall; bug cases fill the left floor zone; fossil
/// pedestals fill the right floor zone.
pub fn museum_layout(st: &SaveState, room_w: i32) -> Vec<Exhibit> {
    let mut out = Vec::new();
    let span = room_w - 2;
    for (i, id) in st.museum_fish.iter().enumerate() {
        let i = i as i32;
        out.push(Exhibit {
            kind: 0,
            id: id.clone(),
            x: 1 + i % span,
            y: 1 + (i / span) * 2,
        });
    }
    for (i, id) in st.museum_bugs.iter().enumerate() {
        let i = i as i32;
        out.push(Exhibit {
            kind: 1,
            id: id.clone(),
            x: 1 + (i % 4),
            y: 5 + (i / 4),
        });
    }
    for (i, id) in st.museum_fossils.iter().enumerate() {
        let i = i as i32;
        out.push(Exhibit {
            kind: 2,
            id: id.clone(),
            x: room_w - 2 - (i % 4),
            y: 5 + (i / 4),
        });
    }
    out
}

pub fn draw_exhibit(d: &mut DrawList, e: &Exhibit, ox: f32, oy: f32, t: f64) {
    let px = ox + e.x as f32 * TILE;
    let py = oy + e.y as f32 * TILE;
    let icon = items::get(&e.id).map(|it| it.icon).unwrap_or("❔");
    match e.kind {
        0 => {
            d.rect(px + 2.0, py + 2.0, TILE - 4.0, TILE - 6.0, Color::hex("#5dade2"));
            d.rect(px + 2.0, py + 2.0, TILE - 4.0, 5.0, Color::rgba(1.0, 1.0, 1.0, 0.35));
            d.rect_stroke(px + 2.0, py + 2.0, TILE - 4.0, TILE - 6.0, 2.0, Color::hex("#2c3e50"));
            let swim = ((t / 600.0 + e.x as f64).sin() * 5.0) as f32;
            draw_icon(d, icon, px + 16.0 + swim, py + 17.0, 12.0);
        }
        1 => {
            d.rect(px + 4.0, py + 4.0, TILE - 8.0, TILE - 8.0, Color::hex("#fdf6e3"));
            d.rect_stroke(px + 4.0, py + 4.0, TILE - 8.0, TILE - 8.0, 2.0, Color::hex("#8d663a"));
            draw_icon(d, icon, px + 16.0, py + 16.0, 12.0);
        }
        _ => {
            d.rect(px + 8.0, py + 16.0, TILE - 16.0, TILE - 18.0, Color::hex("#aab7b8"));
            d.rect(px + 6.0, py + 13.0, TILE - 12.0, 4.0, Color::hex("#85929e"));
            draw_icon(d, icon, px + 16.0, py + 6.0, 13.0);
        }
    }
}
