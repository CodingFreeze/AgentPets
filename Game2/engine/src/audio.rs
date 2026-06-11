//! Sound effects are just ids; the host owns a tiny WebAudio synth. The
//! enum is `repr(u32)` so the queue can be handed to the host as raw u32s.

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
#[repr(u32)]
pub enum Sfx {
    Talk = 1,
    Pickup = 2,
    Shake = 3,
    Splash = 4,
    Bite = 5,
    Catch = 6,
    Miss = 7,
    Dig = 8,
    Bells = 9,
    Buy = 10,
    Error = 11,
    Door = 12,
    Fanfare = 13,
    Plant = 14,
    Chop = 15,
    Stamp = 16,
}
