//! Small math helpers. Tile coordinates are f32 throughout the engine.

pub fn clamp(v: f32, lo: f32, hi: f32) -> f32 {
    if v < lo {
        lo
    } else if v > hi {
        hi
    } else {
        v
    }
}

pub fn clamp_i(v: i32, lo: i32, hi: i32) -> i32 {
    v.max(lo).min(hi)
}

pub fn lerp(a: f32, b: f32, t: f32) -> f32 {
    a + (b - a) * t
}

pub fn dist(x1: f32, y1: f32, x2: f32, y2: f32) -> f32 {
    let (dx, dy) = (x2 - x1, y2 - y1);
    (dx * dx + dy * dy).sqrt()
}

/// Deterministic per-tile hash in [0, 1), for procedural texture detail.
pub fn tile_hash(x: i32, y: i32, salt: i32) -> f32 {
    let mut h = (x as i64)
        .wrapping_mul(374_761_393)
        .wrapping_add((y as i64).wrapping_mul(668_265_263))
        .wrapping_add((salt as i64).wrapping_mul(2_147_483_629)) as u64;
    h ^= h >> 13;
    h = h.wrapping_mul(0x9E37_79B9_7F4A_7C15);
    h ^= h >> 32;
    (h & 0xFFFF_FFFF) as f32 / 4_294_967_296.0
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Dir {
    Up,
    Down,
    Left,
    Right,
}

impl Dir {
    pub fn delta(self) -> (i32, i32) {
        match self {
            Dir::Up => (0, -1),
            Dir::Down => (0, 1),
            Dir::Left => (-1, 0),
            Dir::Right => (1, 0),
        }
    }

    pub fn opposite(self) -> Dir {
        match self {
            Dir::Up => Dir::Down,
            Dir::Down => Dir::Up,
            Dir::Left => Dir::Right,
            Dir::Right => Dir::Left,
        }
    }

    pub fn id(self) -> &'static str {
        match self {
            Dir::Up => "up",
            Dir::Down => "down",
            Dir::Left => "left",
            Dir::Right => "right",
        }
    }

    pub fn from_id(s: &str) -> Dir {
        match s {
            "up" => Dir::Up,
            "left" => Dir::Left,
            "right" => Dir::Right,
            _ => Dir::Down,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tile_hash_is_deterministic_and_bounded() {
        for x in -50..50 {
            for y in -50..50 {
                let h = tile_hash(x, y, 7);
                assert!((0.0..1.0).contains(&h));
                assert_eq!(h, tile_hash(x, y, 7));
            }
        }
        assert_ne!(tile_hash(1, 2, 3), tile_hash(2, 1, 3));
    }

    #[test]
    fn dir_roundtrip() {
        for d in [Dir::Up, Dir::Down, Dir::Left, Dir::Right] {
            assert_eq!(Dir::from_id(d.id()), d);
            assert_eq!(d.opposite().opposite(), d);
        }
    }
}
