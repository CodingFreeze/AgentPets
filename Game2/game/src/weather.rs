//! Daily weather, deterministic from seed + day so everyone's village
//! agrees with itself across reloads. Rain/snow changes fish and bug
//! behavior and unlocks the coelacanth.

use burrow::clock::Season;
use burrow::Rng;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Weather {
    Clear,
    Rain,
    Snow,
}

impl Weather {
    pub fn id(self) -> &'static str {
        match self {
            Weather::Clear => "clear",
            Weather::Rain => "rain",
            Weather::Snow => "snow",
        }
    }

    pub fn from_id(s: &str) -> Weather {
        match s {
            "rain" => Weather::Rain,
            "snow" => Weather::Snow,
            _ => Weather::Clear,
        }
    }

    pub fn is_precipitating(self) -> bool {
        self != Weather::Clear
    }
}

pub fn weather_for(seed: &str, day_key: &str, season: Season) -> Weather {
    let mut r = Rng::from_str(&format!("weather:{seed}:{day_key}"));
    match season {
        Season::Winter => {
            if r.chance(0.30) {
                Weather::Snow
            } else if r.chance(0.08) {
                Weather::Rain
            } else {
                Weather::Clear
            }
        }
        _ => {
            if r.chance(0.25) {
                Weather::Rain
            } else {
                Weather::Clear
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn deterministic_per_day() {
        for season in [Season::Winter, Season::Summer] {
            let a = weather_for("s", "2026-06-11", season);
            let b = weather_for("s", "2026-06-11", season);
            assert_eq!(a, b);
        }
    }

    #[test]
    fn snow_only_in_winter_rain_elsewhere() {
        let mut saw_rain = false;
        let mut saw_snow = false;
        let mut saw_clear = false;
        for day in 1..=200 {
            let key = format!("2026-01-{:02}", (day % 28) + 1);
            match weather_for(&format!("seed{day}"), &key, Season::Winter) {
                Weather::Snow => saw_snow = true,
                Weather::Rain => saw_rain = true,
                Weather::Clear => saw_clear = true,
            }
            assert_ne!(
                weather_for(&format!("seed{day}"), &key, Season::Summer),
                Weather::Snow,
                "no snow in summer"
            );
        }
        assert!(saw_snow && saw_clear && saw_rain);
    }
}
