//! The draw command buffer. The game appends typed commands; the wasm ABI
//! exposes them to the host as a flat f32 array (12 floats per command)
//! plus a UTF-8 text side-buffer. The host replays them onto a canvas.
//!
//! Command layout: [op, a, b, c, d, e, f, g, r, g, b, a]
//!   op 1 RECT        a=x b=y c=w d=h
//!   op 2 RECT_STROKE a=x b=y c=w d=h e=line_width
//!   op 3 ELLIPSE     a=cx b=cy c=rx d=ry
//!   op 4 ELLIPSE_STROKE same + e=line_width
//!   op 5 LINE        a=x1 b=y1 c=x2 d=y2 e=line_width
//!   op 6 SPRITE      a=sheet_id b=src_x c=src_size d=dst_x e=dst_y f=dst_size g=flip(0/1)
//!   op 7 TEXT        a=x b=y c=px_size d=align(0L/1C/2R) e=text_off f=text_len g=bold(0/1)
//!   op 8 TRIANGLE    a=x1 b=y1 c=x2 d=y2 e=x3 f=y3

pub const FLOATS_PER_CMD: usize = 12;

#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Color {
    pub r: f32,
    pub g: f32,
    pub b: f32,
    pub a: f32,
}

impl Color {
    pub const fn rgba(r: f32, g: f32, b: f32, a: f32) -> Color {
        Color { r, g, b, a }
    }

    pub const fn rgb(r: f32, g: f32, b: f32) -> Color {
        Color { r, g, b, a: 1.0 }
    }

    /// "#rrggbb" hex, as used all over the game palettes.
    pub fn hex(s: &str) -> Color {
        let p = |i: usize| {
            u8::from_str_radix(s.get(i..i + 2).unwrap_or("00"), 16).unwrap_or(0) as f32 / 255.0
        };
        Color::rgb(p(1), p(3), p(5))
    }

    pub fn alpha(self, a: f32) -> Color {
        Color { a, ..self }
    }

    pub const WHITE: Color = Color::rgb(1.0, 1.0, 1.0);
    pub const BLACK: Color = Color::rgb(0.0, 0.0, 0.0);
}

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum TextAlign {
    Left,
    Center,
    Right,
}

/// A sprite-sheet frame reference: sheet id + square cell index/size are
/// resolved by the game's generated sprite table.
#[derive(Clone, Copy, Debug)]
pub struct SpriteDraw {
    pub sheet: u32,
    pub src_x: f32,
    pub src_size: f32,
}

pub struct DrawList {
    pub cmds: Vec<f32>,
    pub text: Vec<u8>,
}

impl DrawList {
    pub fn new() -> DrawList {
        DrawList {
            cmds: Vec::with_capacity(4096 * FLOATS_PER_CMD),
            text: Vec::with_capacity(2048),
        }
    }

    pub fn clear(&mut self) {
        self.cmds.clear();
        self.text.clear();
    }

    pub fn len(&self) -> usize {
        self.cmds.len() / FLOATS_PER_CMD
    }

    pub fn is_empty(&self) -> bool {
        self.cmds.is_empty()
    }

    fn push(&mut self, op: f32, vals: [f32; 7], c: Color) {
        self.cmds.push(op);
        self.cmds.extend_from_slice(&vals);
        self.cmds.extend_from_slice(&[c.r, c.g, c.b, c.a]);
    }

    pub fn rect(&mut self, x: f32, y: f32, w: f32, h: f32, c: Color) {
        self.push(1.0, [x, y, w, h, 0.0, 0.0, 0.0], c);
    }

    pub fn rect_stroke(&mut self, x: f32, y: f32, w: f32, h: f32, lw: f32, c: Color) {
        self.push(2.0, [x, y, w, h, lw, 0.0, 0.0], c);
    }

    pub fn ellipse(&mut self, cx: f32, cy: f32, rx: f32, ry: f32, c: Color) {
        self.push(3.0, [cx, cy, rx, ry, 0.0, 0.0, 0.0], c);
    }

    pub fn ellipse_stroke(&mut self, cx: f32, cy: f32, rx: f32, ry: f32, lw: f32, c: Color) {
        self.push(4.0, [cx, cy, rx, ry, lw, 0.0, 0.0], c);
    }

    pub fn line(&mut self, x1: f32, y1: f32, x2: f32, y2: f32, lw: f32, c: Color) {
        self.push(5.0, [x1, y1, x2, y2, lw, 0.0, 0.0], c);
    }

    pub fn sprite(&mut self, s: SpriteDraw, dx: f32, dy: f32, dsize: f32, flip: bool) {
        self.push(
            6.0,
            [
                s.sheet as f32,
                s.src_x,
                s.src_size,
                dx,
                dy,
                dsize,
                if flip { 1.0 } else { 0.0 },
            ],
            Color::WHITE,
        );
    }

    pub fn text(&mut self, s: &str, x: f32, y: f32, size: f32, align: TextAlign, c: Color) {
        self.text_ex(s, x, y, size, align, c, false);
    }

    pub fn text_bold(&mut self, s: &str, x: f32, y: f32, size: f32, align: TextAlign, c: Color) {
        self.text_ex(s, x, y, size, align, c, true);
    }

    fn text_ex(&mut self, s: &str, x: f32, y: f32, size: f32, align: TextAlign, c: Color, bold: bool) {
        let off = self.text.len() as f32;
        self.text.extend_from_slice(s.as_bytes());
        let len = s.len() as f32;
        let a = match align {
            TextAlign::Left => 0.0,
            TextAlign::Center => 1.0,
            TextAlign::Right => 2.0,
        };
        self.push(
            7.0,
            [x, y, size, a, off, len, if bold { 1.0 } else { 0.0 }],
            c,
        );
    }

    pub fn triangle(&mut self, x1: f32, y1: f32, x2: f32, y2: f32, x3: f32, y3: f32, c: Color) {
        self.push(8.0, [x1, y1, x2, y2, x3, y3, 0.0], c);
    }
}

impl Default for DrawList {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn commands_are_fixed_width() {
        let mut d = DrawList::new();
        d.rect(1.0, 2.0, 3.0, 4.0, Color::hex("#ff8000"));
        d.text("héllo", 5.0, 6.0, 14.0, TextAlign::Center, Color::WHITE);
        d.sprite(
            SpriteDraw { sheet: 3, src_x: 128.0, src_size: 128.0 },
            10.0,
            20.0,
            48.0,
            true,
        );
        assert_eq!(d.len(), 3);
        assert_eq!(d.cmds.len(), 3 * FLOATS_PER_CMD);
        // text side-buffer holds the utf-8 bytes, command references them
        assert_eq!(d.text, "héllo".as_bytes());
        let text_cmd = &d.cmds[FLOATS_PER_CMD..2 * FLOATS_PER_CMD];
        assert_eq!(text_cmd[0], 7.0);
        assert_eq!(text_cmd[5], 0.0); // offset
        assert_eq!(text_cmd[6], "héllo".len() as f32);
    }

    #[test]
    fn hex_colors() {
        let c = Color::hex("#ff0080");
        assert!((c.r - 1.0).abs() < 1e-6);
        assert!((c.g).abs() < 1e-6);
        assert!((c.b - 128.0 / 255.0).abs() < 1e-6);
    }
}
