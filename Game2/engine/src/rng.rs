//! Seeded PRNG (SplitMix64). Deterministic across native and wasm so the
//! same seed always generates the same village.

#[derive(Clone)]
pub struct Rng {
    state: u64,
}

fn fnv1a(s: &str) -> u64 {
    let mut h: u64 = 0xcbf2_9ce4_8422_2325;
    for b in s.as_bytes() {
        h ^= *b as u64;
        h = h.wrapping_mul(0x0000_0100_0000_01B3);
    }
    h
}

impl Rng {
    pub fn new(seed: u64) -> Rng {
        Rng {
            state: seed.wrapping_add(0x9E37_79B9_7F4A_7C15),
        }
    }

    pub fn from_str(seed: &str) -> Rng {
        Rng::new(fnv1a(seed))
    }

    fn next_u64(&mut self) -> u64 {
        self.state = self.state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.state;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    pub fn next(&mut self) -> f64 {
        (self.next_u64() >> 11) as f64 / (1u64 << 53) as f64
    }

    pub fn next_f32(&mut self) -> f32 {
        self.next() as f32
    }

    /// Inclusive integer range.
    pub fn range(&mut self, lo: i32, hi: i32) -> i32 {
        if hi <= lo {
            return lo;
        }
        lo + (self.next() * (hi - lo + 1) as f64) as i32
    }

    pub fn chance(&mut self, p: f64) -> bool {
        self.next() < p
    }

    pub fn pick<'a, T>(&mut self, items: &'a [T]) -> &'a T {
        &items[(self.next() * items.len() as f64) as usize]
    }

    pub fn shuffle<T>(&mut self, items: &mut [T]) {
        for i in (1..items.len()).rev() {
            let j = (self.next() * (i + 1) as f64) as usize;
            items.swap(i, j);
        }
    }

    /// Weighted pick; entries with weight 0 are never chosen.
    pub fn weighted<'a, T>(&mut self, items: &'a [T], weight: impl Fn(&T) -> f64) -> Option<&'a T> {
        let total: f64 = items.iter().map(&weight).sum();
        if total <= 0.0 {
            return None;
        }
        let mut roll = self.next() * total;
        for item in items {
            roll -= weight(item);
            if roll <= 0.0 {
                return Some(item);
            }
        }
        items.last()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deterministic_for_same_seed() {
        let mut a = Rng::from_str("hello");
        let mut b = Rng::from_str("hello");
        for _ in 0..100 {
            assert_eq!(a.next_u64(), b.next_u64());
        }
        let mut c = Rng::from_str("other");
        assert_ne!(a.next_u64(), c.next_u64());
    }

    #[test]
    fn range_covers_bounds() {
        let mut r = Rng::new(42);
        let mut seen = [false; 4];
        for _ in 0..1000 {
            let v = r.range(2, 5);
            assert!((2..=5).contains(&v));
            seen[(v - 2) as usize] = true;
        }
        assert!(seen.iter().all(|s| *s));
    }

    #[test]
    fn weighted_skips_zero_weights() {
        let mut r = Rng::new(7);
        let items = [("a", 0.0), ("b", 5.0)];
        for _ in 0..200 {
            assert_eq!(r.weighted(&items, |i| i.1).unwrap().0, "b");
        }
        let none: Option<&(&str, f64)> = r.weighted(&items[..0], |i| i.1);
        assert!(none.is_none());
    }

    #[test]
    fn next_is_uniformish() {
        let mut r = Rng::new(1);
        let mean: f64 = (0..10_000).map(|_| r.next()).sum::<f64>() / 10_000.0;
        assert!((mean - 0.5).abs() < 0.02, "mean {mean}");
    }
}
