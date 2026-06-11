//! Wall-clock time, fed in from the host every frame (the host knows the
//! local timezone; the engine never guesses). Seasons and day phases match
//! the v1 JS game so both games agree on what "now" means.

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct WallClock {
    pub year: i32,
    pub month: i32, // 1-12
    pub day: i32,   // 1-31
    pub hour: i32,
    pub minute: i32,
    pub second: i32,
    pub weekday: i32, // 0 = Sunday
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Season {
    Winter,
    Spring,
    Summer,
    Autumn,
}

impl Season {
    pub fn id(self) -> &'static str {
        match self {
            Season::Winter => "winter",
            Season::Spring => "spring",
            Season::Summer => "summer",
            Season::Autumn => "autumn",
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Dawn,
    Day,
    Dusk,
    Night,
}

/// Phase boundaries in minutes-of-day: dawn 5:30-7:00, day 7:00-17:30,
/// dusk 17:30-19:30, night otherwise.
const DAWN0: i32 = 330;
const DAWN1: i32 = 420;
const DUSK0: i32 = 1050;
const DUSK1: i32 = 1170;

impl WallClock {
    pub fn minute_of_day(&self) -> i32 {
        self.hour * 60 + self.minute
    }

    pub fn season(&self) -> Season {
        match self.month {
            12 | 1 | 2 => Season::Winter,
            3..=5 => Season::Spring,
            6..=8 => Season::Summer,
            _ => Season::Autumn,
        }
    }

    pub fn day_key(&self) -> String {
        format!("{:04}-{:02}-{:02}", self.year, self.month, self.day)
    }

    /// (phase, progress 0..1 through that phase)
    pub fn phase(&self) -> (Phase, f32) {
        let m = self.minute_of_day().rem_euclid(1440);
        if (DAWN0..DAWN1).contains(&m) {
            (Phase::Dawn, (m - DAWN0) as f32 / (DAWN1 - DAWN0) as f32)
        } else if (DAWN1..DUSK0).contains(&m) {
            (Phase::Day, (m - DAWN1) as f32 / (DUSK0 - DAWN1) as f32)
        } else if (DUSK0..DUSK1).contains(&m) {
            (Phase::Dusk, (m - DUSK0) as f32 / (DUSK1 - DUSK0) as f32)
        } else {
            let span = (1440 - DUSK1 + DAWN0) as f32;
            let into = if m >= DUSK1 { m - DUSK1 } else { m + (1440 - DUSK1) } as f32;
            (Phase::Night, into / span)
        }
    }

    pub fn is_night(&self) -> bool {
        matches!(self.phase().0, Phase::Night | Phase::Dusk)
    }

    pub fn clock12(&self) -> String {
        let h12 = if self.hour % 12 == 0 { 12 } else { self.hour % 12 };
        let ampm = if self.hour < 12 { "AM" } else { "PM" };
        format!("{}:{:02} {}", h12, self.minute, ampm)
    }

    pub fn month_name(&self) -> &'static str {
        const NAMES: [&str; 12] = [
            "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
        ];
        NAMES[((self.month - 1).clamp(0, 11)) as usize]
    }
}

/// Whole days between two "YYYY-MM-DD" keys (b - a), tolerating bad input.
pub fn days_between(a: &str, b: &str) -> i64 {
    fn to_days(key: &str) -> Option<i64> {
        let mut parts = key.split('-');
        let y: i64 = parts.next()?.parse().ok()?;
        let m: i64 = parts.next()?.parse().ok()?;
        let d: i64 = parts.next()?.parse().ok()?;
        // Civil-date algorithm (Howard Hinnant's days_from_civil)
        let y_adj = if m <= 2 { y - 1 } else { y };
        let era = if y_adj >= 0 { y_adj } else { y_adj - 399 } / 400;
        let yoe = y_adj - era * 400;
        let mp = (m + 9) % 12;
        let doy = (153 * mp + 2) / 5 + d - 1;
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
        Some(era * 146_097 + doe - 719_468)
    }
    match (to_days(a), to_days(b)) {
        (Some(da), Some(db)) => db - da,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(month: i32, hour: i32, minute: i32) -> WallClock {
        WallClock {
            year: 2026,
            month,
            day: 11,
            hour,
            minute,
            second: 0,
            weekday: 4,
        }
    }

    #[test]
    fn seasons() {
        assert_eq!(at(1, 0, 0).season(), Season::Winter);
        assert_eq!(at(4, 0, 0).season(), Season::Spring);
        assert_eq!(at(7, 0, 0).season(), Season::Summer);
        assert_eq!(at(10, 0, 0).season(), Season::Autumn);
        assert_eq!(at(12, 0, 0).season(), Season::Winter);
    }

    #[test]
    fn phases_cover_the_day() {
        assert_eq!(at(6, 6, 0).phase().0, Phase::Dawn);
        assert_eq!(at(6, 12, 0).phase().0, Phase::Day);
        assert_eq!(at(6, 18, 0).phase().0, Phase::Dusk);
        assert_eq!(at(6, 23, 0).phase().0, Phase::Night);
        assert_eq!(at(6, 2, 0).phase().0, Phase::Night);
        for m in [0, 329, 330, 419, 420, 1049, 1050, 1169, 1170, 1439] {
            let c = at(6, m / 60, m % 60);
            let (_, t) = c.phase();
            assert!((0.0..=1.0).contains(&t), "t at {m}");
        }
    }

    #[test]
    fn clock_formats() {
        assert_eq!(at(6, 14, 30).clock12(), "2:30 PM");
        assert_eq!(at(6, 0, 5).clock12(), "12:05 AM");
        assert_eq!(at(6, 9, 0).day_key(), "2026-06-11");
    }

    #[test]
    fn day_arithmetic() {
        assert_eq!(days_between("2026-06-10", "2026-06-13"), 3);
        assert_eq!(days_between("2026-02-28", "2026-03-01"), 1); // not a leap year
        assert_eq!(days_between("2024-02-28", "2024-03-01"), 2); // leap year
        assert_eq!(days_between("2026-12-31", "2027-01-01"), 1);
        assert_eq!(days_between("garbage", "2027-01-01"), 0);
    }
}
