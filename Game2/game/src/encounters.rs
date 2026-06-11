//! Fish/bug/dig encounter rules, now weather-aware.

use crate::data::items::{self, season_bit, BugDef, FishDef, Habitat, WaterLoc};
use crate::weather::Weather;
use burrow::clock::Season;
use burrow::Rng;

pub fn eligible_fish(loc: WaterLoc, season: Season, night: bool, weather: Weather) -> Vec<&'static FishDef> {
    items::FISH
        .iter()
        .filter(|f| {
            f.loc == loc
                && f.seasons & season_bit(season) != 0
                && f.time.matches(night)
                && (!f.rain_only || weather.is_precipitating())
        })
        .collect()
}

pub fn pick_fish(
    rand: &mut Rng,
    loc: WaterLoc,
    season: Season,
    night: bool,
    weather: Weather,
) -> Option<&'static FishDef> {
    let pool = eligible_fish(loc, season, night, weather);
    rand.weighted(&pool, |f| f.weight).copied()
}

/// Rarer fish give a tighter hook window.
pub fn bite_window_ms(fish: &FishDef) -> f32 {
    match fish.weight {
        w if w <= 2.0 => 420.0,
        w if w <= 6.0 => 550.0,
        w if w <= 12.0 => 700.0,
        _ => 900.0,
    }
}

/// Rain makes fish bite noticeably faster.
pub fn cast_wait_ms(rand: &mut Rng, weather: Weather) -> f32 {
    let base = 900.0 + rand.next_f32() * 4200.0;
    if weather.is_precipitating() {
        base * 0.55
    } else {
        base
    }
}

pub fn eligible_bugs(
    habitat: Option<Habitat>,
    season: Season,
    night: bool,
    weather: Weather,
) -> Vec<&'static BugDef> {
    items::BUGS
        .iter()
        .filter(|b| {
            habitat.map(|h| h == b.habitat).unwrap_or(true)
                && b.seasons & season_bit(season) != 0
                && b.time.matches(night)
                && !(b.hides_in_rain && weather.is_precipitating())
        })
        .collect()
}

pub fn pick_bug(
    rand: &mut Rng,
    habitat: Habitat,
    season: Season,
    night: bool,
    weather: Weather,
) -> Option<&'static BugDef> {
    let pool = eligible_bugs(Some(habitat), season, night, weather);
    rand.weighted(&pool, |b| b.weight).copied()
}

pub fn bug_catch_chance(bug: &BugDef) -> f64 {
    match bug.weight {
        w if w <= 2.0 => 0.45,
        w if w <= 8.0 => 0.65,
        _ => 0.85,
    }
}

pub enum DigResult {
    Bells(i64),
    Fossil, // always an unassessed fossil now; the museum identifies it
}

pub fn dig_result(rand: &mut Rng) -> DigResult {
    if rand.chance(0.22) {
        DigResult::Bells(100 * rand.range(3, 10) as i64)
    } else {
        DigResult::Fossil
    }
}

/// Curator assessment: which fossil a raw one turns out to be.
pub fn assess_fossil(rand: &mut Rng) -> &'static str {
    *rand.pick(&items::FOSSILS)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fallbacks_exist_every_context() {
        for loc in [WaterLoc::River, WaterLoc::Ocean] {
            for season in [Season::Winter, Season::Spring, Season::Summer, Season::Autumn] {
                for night in [false, true] {
                    for weather in [Weather::Clear, Weather::Rain] {
                        assert!(
                            !eligible_fish(loc, season, night, weather).is_empty(),
                            "{loc:?}/{season:?}/night={night}/{weather:?}"
                        );
                    }
                }
            }
        }
    }

    #[test]
    fn coelacanth_needs_precipitation() {
        let clear = eligible_fish(WaterLoc::Ocean, Season::Summer, true, Weather::Clear);
        assert!(!clear.iter().any(|f| f.id == "coelacanth"));
        let rain = eligible_fish(WaterLoc::Ocean, Season::Summer, true, Weather::Rain);
        assert!(rain.iter().any(|f| f.id == "coelacanth"));
    }

    #[test]
    fn butterflies_hide_in_rain() {
        let clear = eligible_bugs(Some(Habitat::Air), Season::Summer, false, Weather::Clear);
        assert!(clear.iter().any(|b| b.id == "cabbagew"));
        let rain = eligible_bugs(Some(Habitat::Air), Season::Summer, false, Weather::Rain);
        assert!(!rain.iter().any(|b| b.id == "cabbagew"));
    }

    #[test]
    fn rain_speeds_up_bites() {
        let mut r1 = Rng::new(3);
        let mut r2 = Rng::new(3);
        let dry = cast_wait_ms(&mut r1, Weather::Clear);
        let wet = cast_wait_ms(&mut r2, Weather::Rain);
        assert!(wet < dry);
    }

    #[test]
    fn picks_respect_filters() {
        let mut rand = Rng::new(11);
        for _ in 0..300 {
            let f = pick_fish(&mut rand, WaterLoc::River, Season::Winter, false, Weather::Clear).unwrap();
            assert_eq!(f.loc, WaterLoc::River);
            assert!(f.seasons & season_bit(Season::Winter) != 0);
            assert!(f.time.matches(false));
        }
        let mut fossils = 0;
        let mut bells = 0;
        for _ in 0..300 {
            match dig_result(&mut rand) {
                DigResult::Fossil => fossils += 1,
                DigResult::Bells(b) => {
                    bells += 1;
                    assert!(b >= 300);
                }
            }
        }
        assert!(fossils > 0 && bells > 0);
        assert!(items::FOSSILS.contains(&assess_fossil(&mut rand)));
    }

    #[test]
    fn rare_fish_bite_fast() {
        let tuna = items::FISH.iter().find(|f| f.id == "tuna").unwrap();
        let crucian = items::FISH.iter().find(|f| f.id == "crucian").unwrap();
        assert!(bite_window_ms(tuna) < bite_window_ms(crucian));
    }
}
