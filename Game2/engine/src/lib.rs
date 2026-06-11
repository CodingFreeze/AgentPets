//! Burrow — a from-scratch 2D engine for AgentPets Village 2.
//!
//! Design: the game compiles to a `wasm32-unknown-unknown` module with NO
//! imports. Each frame the host (a small hand-written JS file) feeds input
//! and wall-clock time in, the game fills a flat command buffer (draw ops,
//! sound effects, an optional save payload), and the host executes it on a
//! canvas. Because the module imports nothing, plain Node can drive it
//! headlessly for tests, and `cargo test` exercises everything natively.

pub mod audio;
pub mod clock;
pub mod draw;
pub mod grid;
pub mod input;
pub mod json;
pub mod math;
pub mod platform;
pub mod rng;
pub mod ui;

pub use audio::Sfx;
pub use clock::WallClock;
pub use draw::{Color, DrawList, SpriteDraw, TextAlign};
pub use input::{Button, Input};
pub use rng::Rng;

/// Everything the game can see and touch during one frame.
pub struct Ctx {
    pub dt_ms: f32,
    pub width: f32,
    pub height: f32,
    pub clock: WallClock,
    pub input: Input,
    pub draw: DrawList,
    pub sfx: Vec<Sfx>,
    /// Seed handed in by the host at init (e.g. Date.now()).
    pub boot_seed: u64,
    /// Save payload loaded by the host at init, if any.
    pub loaded_save: Option<String>,
    /// Set by the game to request the host persist a save this frame.
    pub save_out: Option<String>,
}

impl Ctx {
    pub fn new() -> Ctx {
        Ctx {
            dt_ms: 16.0,
            width: 800.0,
            height: 600.0,
            clock: WallClock::default(),
            input: Input::new(),
            draw: DrawList::new(),
            sfx: Vec::new(),
            boot_seed: 1,
            loaded_save: None,
            save_out: None,
        }
    }

    pub fn play(&mut self, s: Sfx) {
        self.sfx.push(s);
    }

    pub fn request_save(&mut self, payload: String) {
        self.save_out = Some(payload);
    }
}

impl Default for Ctx {
    fn default() -> Self {
        Self::new()
    }
}

/// The game implements this; `register_app!` wires it to the wasm ABI.
pub trait App {
    fn init(ctx: &mut Ctx) -> Self;
    fn frame(&mut self, ctx: &mut Ctx);
}
