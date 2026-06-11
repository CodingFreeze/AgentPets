//! Input state. The host translates browser key events to abstract buttons
//! (numeric codes in the ABI) plus raw character input for text fields.

/// Arrow keys and WASD get distinct codes: text fields (the title screen)
/// listen to arrows only, so typing a name containing "wasd" doesn't move
/// the focus. Likewise A (Space/Enter) vs AltA (E).
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Button {
    Up,
    Down,
    Left,
    Right,
    A,      // confirm / interact (Space, Enter)
    B,      // cancel / back (Esc, X)
    Run,    // Shift
    Tool,   // Q
    Pockets, // I, Tab
    Journal, // J
    Help,   // H
    Backspace,
    AltUp,    // W
    AltDown,  // S
    AltLeft,  // A key
    AltRight, // D
    AltA,     // E
}

pub const BUTTON_COUNT: usize = 17;

impl Button {
    pub fn from_code(code: u32) -> Option<Button> {
        Some(match code {
            1 => Button::Up,
            2 => Button::Down,
            3 => Button::Left,
            4 => Button::Right,
            5 => Button::A,
            6 => Button::B,
            7 => Button::Run,
            8 => Button::Tool,
            9 => Button::Pockets,
            10 => Button::Journal,
            11 => Button::Help,
            12 => Button::Backspace,
            13 => Button::AltUp,
            14 => Button::AltDown,
            15 => Button::AltLeft,
            16 => Button::AltRight,
            17 => Button::AltA,
            _ => return None,
        })
    }

    fn index(self) -> usize {
        match self {
            Button::Up => 0,
            Button::Down => 1,
            Button::Left => 2,
            Button::Right => 3,
            Button::A => 4,
            Button::B => 5,
            Button::Run => 6,
            Button::Tool => 7,
            Button::Pockets => 8,
            Button::Journal => 9,
            Button::Help => 10,
            Button::Backspace => 11,
            Button::AltUp => 12,
            Button::AltDown => 13,
            Button::AltLeft => 14,
            Button::AltRight => 15,
            Button::AltA => 16,
        }
    }
}

pub struct Input {
    down: [bool; BUTTON_COUNT],
    pressed: [bool; BUTTON_COUNT],
    pub chars: Vec<char>,
}

impl Input {
    pub fn new() -> Input {
        Input {
            down: [false; BUTTON_COUNT],
            pressed: [false; BUTTON_COUNT],
            chars: Vec::new(),
        }
    }

    /// Host event entry point.
    pub fn key_event(&mut self, code: u32, is_down: bool) {
        if let Some(b) = Button::from_code(code) {
            let i = b.index();
            if is_down && !self.down[i] {
                self.pressed[i] = true;
            }
            self.down[i] = is_down;
        }
    }

    pub fn char_event(&mut self, c: char) {
        self.chars.push(c);
    }

    /// Called at end of frame: pressed-edges and chars are one-frame events.
    pub fn end_frame(&mut self) {
        self.pressed = [false; BUTTON_COUNT];
        self.chars.clear();
    }

    pub fn release_all(&mut self) {
        self.down = [false; BUTTON_COUNT];
    }

    pub fn held(&self, b: Button) -> bool {
        self.down[b.index()]
    }

    pub fn pressed(&self, b: Button) -> bool {
        self.pressed[b.index()]
    }

    /// Consume a press so lower-priority handlers don't also react.
    pub fn take(&mut self, b: Button) -> bool {
        let i = b.index();
        let was = self.pressed[i];
        self.pressed[i] = false;
        was
    }

    /// Movement axis from held arrows or WASD. (dx, dy) each in -1/0/1.
    pub fn axis(&self) -> (f32, f32) {
        let mut dx = 0.0;
        let mut dy = 0.0;
        if self.held(Button::Left) || self.held(Button::AltLeft) {
            dx -= 1.0;
        }
        if self.held(Button::Right) || self.held(Button::AltRight) {
            dx += 1.0;
        }
        if self.held(Button::Up) || self.held(Button::AltUp) {
            dy -= 1.0;
        }
        if self.held(Button::Down) || self.held(Button::AltDown) {
            dy += 1.0;
        }
        (dx, dy)
    }

    // Directional takes that accept arrows AND WASD — for menus and play.
    pub fn take_up(&mut self) -> bool {
        let a = self.take(Button::Up);
        let b = self.take(Button::AltUp);
        a || b
    }

    pub fn take_down(&mut self) -> bool {
        let a = self.take(Button::Down);
        let b = self.take(Button::AltDown);
        a || b
    }

    pub fn take_left(&mut self) -> bool {
        let a = self.take(Button::Left);
        let b = self.take(Button::AltLeft);
        a || b
    }

    pub fn take_right(&mut self) -> bool {
        let a = self.take(Button::Right);
        let b = self.take(Button::AltRight);
        a || b
    }

    /// Confirm/interact from Space, Enter or E.
    pub fn take_confirm(&mut self) -> bool {
        let a = self.take(Button::A);
        let b = self.take(Button::AltA);
        a || b
    }

    pub fn any_dir_pressed(&self) -> bool {
        [
            Button::Up,
            Button::Down,
            Button::Left,
            Button::Right,
            Button::AltUp,
            Button::AltDown,
            Button::AltLeft,
            Button::AltRight,
        ]
        .iter()
        .any(|b| self.pressed(*b))
    }
}

impl Default for Input {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pressed_is_edge_triggered() {
        let mut input = Input::new();
        input.key_event(5, true);
        assert!(input.pressed(Button::A));
        assert!(input.held(Button::A));
        input.end_frame();
        assert!(!input.pressed(Button::A), "edge clears");
        assert!(input.held(Button::A), "hold persists");
        input.key_event(5, true); // repeat while held: no new edge
        assert!(!input.pressed(Button::A));
        input.key_event(5, false);
        input.key_event(5, true);
        assert!(input.pressed(Button::A));
    }

    #[test]
    fn take_consumes() {
        let mut input = Input::new();
        input.key_event(6, true);
        assert!(input.take(Button::B));
        assert!(!input.take(Button::B));
    }

    #[test]
    fn axis_combines_holds() {
        let mut input = Input::new();
        input.key_event(1, true);
        input.key_event(4, true);
        assert_eq!(input.axis(), (1.0, -1.0));
    }
}
