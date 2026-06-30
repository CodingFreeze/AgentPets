//! Immediate-mode UI primitives: cozy panels, keyboard list navigation,
//! and a typewriter dialogue state. All rendering goes through DrawList;
//! all interaction goes through Input — so this is fully testable natively.

use crate::draw::{Color, DrawList, TextAlign};
use crate::input::Input;

pub const PANEL_BG: Color = Color::rgba(0.992, 0.964, 0.890, 0.97);
pub const PANEL_BORDER: Color = Color::rgb(0.357, 0.275, 0.212);
pub const PANEL_TEXT: Color = Color::rgb(0.263, 0.204, 0.133);
pub const ACCENT: Color = Color::rgb(0.914, 0.635, 0.231);
pub const ACCENT_DIM: Color = Color::rgb(0.941, 0.894, 0.784);

/// Bordered panel with a soft drop shadow.
pub fn panel(d: &mut DrawList, x: f32, y: f32, w: f32, h: f32) {
    d.rect(x + 5.0, y + 7.0, w, h, Color::rgba(0.0, 0.0, 0.0, 0.28));
    d.rect(x, y, w, h, PANEL_BG);
    d.rect_stroke(x, y, w, h, 4.0, PANEL_BORDER);
}

/// Name tag riding the top edge of a panel.
pub fn name_tag(d: &mut DrawList, x: f32, y: f32, label: &str) {
    let w = label.chars().count() as f32 * 9.5 + 26.0;
    d.rect(x, y - 14.0, w, 28.0, ACCENT);
    d.rect_stroke(x, y - 14.0, w, 28.0, 3.0, PANEL_BORDER);
    d.text_bold(label, x + w / 2.0, y + 6.0, 15.0, TextAlign::Center, Color::WHITE);
}

/// Keyboard navigation state for a vertical list with a scroll window.
#[derive(Default, Clone)]
pub struct ListNav {
    pub index: usize,
    pub scroll: usize,
}

impl ListNav {
    /// Consumes Up/Down presses. Returns true if A was pressed (selection).
    pub fn navigate(&mut self, input: &mut Input, len: usize, visible: usize) -> bool {
        if len == 0 {
            // still consume the keys so they don't leak to gameplay
            input.take_up();
            input.take_down();
            return input.take_confirm();
        }
        if input.take_up() {
            self.index = if self.index == 0 { len - 1 } else { self.index - 1 };
        }
        if input.take_down() {
            self.index = (self.index + 1) % len;
        }
        if self.index >= len {
            self.index = len - 1;
        }
        // keep the cursor inside the visible window
        if self.index < self.scroll {
            self.scroll = self.index;
        }
        if visible > 0 && self.index >= self.scroll + visible {
            self.scroll = self.index + 1 - visible;
        }
        input.take_confirm()
    }

    pub fn reset(&mut self) {
        self.index = 0;
        self.scroll = 0;
    }
}

/// Typewriter dialogue: text reveals at a fixed character rate; A
/// fast-forwards, then advances; returns Closed after the last line.
pub struct Typewriter {
    pub speaker: String,
    pub lines: Vec<String>,
    pub line: usize,
    shown: f32,
}

#[derive(PartialEq, Eq, Debug)]
pub enum TypewriterStep {
    Typing,
    Waiting,
    Closed,
}

impl Typewriter {
    pub fn new(speaker: &str, lines: Vec<String>) -> Typewriter {
        Typewriter {
            speaker: speaker.to_string(),
            lines,
            line: 0,
            shown: 0.0,
        }
    }

    fn line_len(&self) -> usize {
        self.lines.get(self.line).map(|l| l.chars().count()).unwrap_or(0)
    }

    pub fn done_typing(&self) -> bool {
        self.shown as usize >= self.line_len()
    }

    /// Advance reveal; returns true on frames where a "talk blip" fits.
    pub fn tick(&mut self, dt_ms: f32) -> bool {
        if self.done_typing() {
            return false;
        }
        let before = self.shown as usize;
        self.shown += dt_ms * 0.055; // ~55 chars/sec
        let after = (self.shown as usize).min(self.line_len());
        after > before && after.is_multiple_of(3)
    }

    /// Player pressed A.
    pub fn advance(&mut self) -> TypewriterStep {
        if !self.done_typing() {
            self.shown = self.line_len() as f32;
            return TypewriterStep::Waiting;
        }
        self.line += 1;
        self.shown = 0.0;
        if self.line >= self.lines.len() {
            TypewriterStep::Closed
        } else {
            TypewriterStep::Typing
        }
    }

    pub fn visible_text(&self) -> String {
        match self.lines.get(self.line) {
            Some(l) => l.chars().take(self.shown as usize).collect(),
            None => String::new(),
        }
    }
}

/// Word-wrap for canvas text (approximate: average glyph width factor).
pub fn wrap_text(s: &str, max_chars: usize) -> Vec<String> {
    let mut out = Vec::new();
    let mut line = String::new();
    for word in s.split(' ') {
        let candidate_len = line.chars().count() + word.chars().count() + 1;
        if !line.is_empty() && candidate_len > max_chars {
            out.push(std::mem::take(&mut line));
        }
        if !line.is_empty() {
            line.push(' ');
        }
        line.push_str(word);
    }
    if !line.is_empty() {
        out.push(line);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn list_nav_wraps_and_scrolls() {
        let mut nav = ListNav::default();
        let mut input = Input::new();
        input.key_event(1, true); // Up from 0 wraps to end
        nav.navigate(&mut input, 5, 3);
        assert_eq!(nav.index, 4);
        assert_eq!(nav.scroll, 2, "scrolled so index visible");
        input.key_event(1, false);
        input.key_event(2, true);
        nav.navigate(&mut input, 5, 3);
        assert_eq!(nav.index, 0);
        assert_eq!(nav.scroll, 0);
    }

    #[test]
    fn typewriter_lifecycle() {
        let mut tw = Typewriter::new("Boaris", vec!["Hi!".into(), "Bye.".into()]);
        assert!(!tw.done_typing());
        assert_eq!(tw.advance(), TypewriterStep::Waiting, "fast-forward first");
        assert!(tw.done_typing());
        assert_eq!(tw.visible_text(), "Hi!");
        assert_eq!(tw.advance(), TypewriterStep::Typing);
        for _ in 0..200 {
            tw.tick(16.0);
        }
        assert_eq!(tw.visible_text(), "Bye.");
        assert_eq!(tw.advance(), TypewriterStep::Closed);
    }

    #[test]
    fn wrapping_respects_width() {
        let lines = wrap_text("the quick brown fox jumps over the lazy dog", 12);
        assert!(lines.len() >= 3);
        for l in &lines {
            assert!(l.chars().count() <= 15, "line too long: {l}");
        }
        assert_eq!(lines.join(" "), "the quick brown fox jumps over the lazy dog");
    }

    /// G2-007 characterization: `after % 3 == 0` was replaced by
    /// `after.is_multiple_of(3)` — identical for usize. Pin the observable
    /// cadence: at 20 ms/tick the delta is 20 * 0.055 = 1.1 chars (floor→1),
    /// so blips must fire at chars 3 and 6 and be silent at 1, 2, 4, 5.
    #[test]
    fn typewriter_tick_fires_at_multiples_of_three_g2_007() {
        let mut tw = Typewriter::new("Speaker", vec!["abcdefghij".into()]); // 10 chars
        let dt = 20.0_f32; // 1.1 chars/tick → floored to 1 per tick

        let r1 = tw.tick(dt); // before=0, after=1  → 1 % 3 ≠ 0
        let r2 = tw.tick(dt); // before=1, after=2  → 2 % 3 ≠ 0
        let r3 = tw.tick(dt); // before=2, after=3  → 3 % 3 = 0 ← blip
        let r4 = tw.tick(dt); // before=3, after=4  → 4 % 3 ≠ 0
        let r5 = tw.tick(dt); // before=4, after=5  → 5 % 3 ≠ 0
        let r6 = tw.tick(dt); // before=5, after=6  → 6 % 3 = 0 ← blip

        assert!(!r1, "char 1: no sound blip");
        assert!(!r2, "char 2: no sound blip");
        assert!(r3, "char 3: blip fires at first multiple-of-3");
        assert!(!r4, "char 4: no blip");
        assert!(!r5, "char 5: no blip");
        assert!(r6, "char 6: blip fires at second multiple-of-3");
    }
}
