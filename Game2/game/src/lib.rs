//! AgentPets Village 2 — an Animal Crossing-inspired life sim on the
//! Burrow engine. See Game2/README.md.

pub mod data {
    pub mod dialogue;
    pub mod items;
    pub mod sprites_gen;
}
pub mod encounters;
pub mod game;
pub mod hud;
pub mod menus;
pub mod npc;
pub mod render;
pub mod save;
pub mod weather;
pub mod world;

burrow::register_app!(crate::game::Game);
