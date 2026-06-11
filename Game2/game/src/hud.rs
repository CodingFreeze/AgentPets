//! HUD chips, toasts, hint line and the dialogue box.

use crate::data::items;
use crate::npc;
use crate::save::SaveState;
use crate::weather::Weather;
use burrow::clock::{Season, WallClock};
use burrow::draw::{Color, DrawList, TextAlign};
use burrow::ui::{self, Typewriter};

pub struct Toast {
    pub text: String,
    pub ttl: f32,
    pub big: bool,
}

pub fn push_toast(toasts: &mut Vec<Toast>, text: impl Into<String>, big: bool) {
    toasts.push(Toast {
        text: text.into(),
        ttl: if big { 3600.0 } else { 2400.0 },
        big,
    });
    if toasts.len() > 5 {
        toasts.remove(0);
    }
}

pub fn update_and_draw_toasts(d: &mut DrawList, toasts: &mut Vec<Toast>, dt: f32, vw: f32) {
    toasts.retain_mut(|t| {
        t.ttl -= dt;
        t.ttl > 0.0
    });
    let mut y = 64.0;
    for t in toasts.iter() {
        let size = if t.big { 16.0 } else { 14.0 };
        let w = t.text.chars().count() as f32 * size * 0.62 + 28.0;
        let h = size + 16.0;
        let alpha = (t.ttl / 400.0).min(1.0);
        let bg = if t.big {
            Color::rgba(0.32, 0.23, 0.10, 0.95 * alpha)
        } else {
            Color::rgba(0.13, 0.19, 0.15, 0.92 * alpha)
        };
        d.rect(vw - w - 14.0, y, w, h, bg);
        d.rect_stroke(vw - w - 14.0, y, w, h, 2.0, Color::rgba(0.95, 0.94, 0.85, 0.35 * alpha));
        d.text(
            &t.text,
            vw - w / 2.0 - 14.0,
            y + h / 2.0,
            size,
            TextAlign::Center,
            Color::rgba(0.95, 0.94, 0.85, alpha),
        );
        y += h + 8.0;
    }
}

fn season_icon(s: Season) -> &'static str {
    match s {
        Season::Spring => "🌸",
        Season::Summer => "☀",
        Season::Autumn => "🍂",
        Season::Winter => "❄",
    }
}

fn weather_icon(w: Weather) -> &'static str {
    match w {
        Weather::Clear => "",
        Weather::Rain => "🌧",
        Weather::Snow => "🌨",
    }
}

fn chip(d: &mut DrawList, x: f32, y: f32, text: &str, accent: bool) -> f32 {
    let w = text.chars().count() as f32 * 9.0 + 26.0;
    let bg = if accent {
        Color::rgba(0.32, 0.23, 0.10, 0.9)
    } else {
        Color::rgba(0.13, 0.19, 0.15, 0.85)
    };
    d.rect(x, y, w, 28.0, bg);
    d.rect_stroke(x, y, w, 28.0, 2.0, Color::rgba(0.95, 0.94, 0.85, 0.35));
    d.text_bold(text, x + w / 2.0, y + 14.0, 14.0, TextAlign::Center, Color::hex("#f3efda"));
    w
}

pub fn draw_hud(
    d: &mut DrawList,
    st: &SaveState,
    clock: &WallClock,
    weather: Weather,
    hint: Option<&str>,
    vw: f32,
    vh: f32,
) {
    let mut x = 12.0;
    x += chip(d, x, 12.0, &format!("🔔 {}", st.bells), false) + 8.0;
    let wicon = weather_icon(weather);
    let clock_text = format!(
        "{} {} {} · {}{}",
        season_icon(clock.season()),
        clock.month_name(),
        clock.day,
        clock.clock12(),
        if wicon.is_empty() { String::new() } else { format!(" {wicon}") },
    );
    x += chip(d, x, 12.0, &clock_text, false) + 8.0;
    let tool_text = match items::get(&st.tool) {
        Some(t) => format!("{} {}", t.icon, t.name),
        None => "👐 Hands".to_string(),
    };
    x += chip(d, x, 12.0, &tool_text, false) + 8.0;
    if let Some(q) = &st.quest {
        if !q.complete {
            let item = items::get(&q.item).map(|i| i.name).unwrap_or(q.item.as_str());
            let who = npc::villager(&q.npc).map(|v| v.name).unwrap_or("?");
            chip(d, x, 12.0, &format!("📜 {item} for {who}"), true);
        }
    }
    if let Some(h) = hint {
        let w = h.chars().count() as f32 * 8.0 + 30.0;
        d.rect(vw / 2.0 - w / 2.0, vh - 150.0, w, 26.0, Color::rgba(0.13, 0.19, 0.15, 0.82));
        d.text(h, vw / 2.0, vh - 137.0, 13.0, TextAlign::Center, Color::hex("#f3efda"));
    }
}

pub fn draw_dialogue(d: &mut DrawList, tw: &Typewriter, vw: f32, vh: f32) {
    let w = (vw * 0.92).min(680.0);
    let h = 110.0;
    let x = (vw - w) / 2.0;
    let y = vh - h - 24.0;
    ui::panel(d, x, y, w, h);
    ui::name_tag(d, x + 18.0, y, &tw.speaker);
    let wrapped = ui::wrap_text(&tw.visible_text(), (w / 9.0) as usize);
    for (i, line) in wrapped.iter().take(3).enumerate() {
        d.text(
            line,
            x + 22.0,
            y + 34.0 + i as f32 * 22.0,
            16.0,
            TextAlign::Left,
            ui::PANEL_TEXT,
        );
    }
    if tw.done_typing() {
        d.text("▼", x + w - 22.0, y + h - 16.0, 14.0, TextAlign::Center, ui::PANEL_BORDER);
    }
}
