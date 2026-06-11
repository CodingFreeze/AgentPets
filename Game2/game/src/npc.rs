//! Villagers: the roster cast, hourly schedules, A* pathfinding between
//! schedule anchors, and conversations (friendship, quests, gifts).
//!
//! v2 changes from the JS game: Iris (the floating eye) becomes the museum
//! curator; everyone else keeps their roles. Villagers now sleep at night,
//! visit the plaza/shop/beach on a daily rhythm, and walk real paths.

use crate::data::dialogue;
use crate::data::items;
use crate::save::{Quest, SaveState};
use burrow::clock::WallClock;
use burrow::math::Dir;
use burrow::Rng;

pub struct VillagerDef {
    pub id: &'static str,
    pub species: &'static str,
    pub name: &'static str,
    pub personality: &'static str,
    pub house: i32, // -1 = free spirit
    pub night_only: bool,
}

pub const VILLAGERS: &[VillagerDef] = &[
    VillagerDef { id: "howell", species: "wolf", name: "Howell", personality: "cool", house: 0, night_only: false },
    VillagerDef { id: "fawna", species: "deer", name: "Fawna", personality: "dreamy", house: 1, night_only: false },
    VillagerDef { id: "clover", species: "rabbit", name: "Clover", personality: "cheerful", house: 2, night_only: false },
    VillagerDef { id: "bruno", species: "bear", name: "Bruno", personality: "grumpy", house: 3, night_only: false },
    VillagerDef { id: "glop", species: "slime", name: "Glop", personality: "quirky", house: 4, night_only: false },
    VillagerDef { id: "pip", species: "parrot", name: "Pip", personality: "cheerful", house: -1, night_only: false },
    VillagerDef { id: "morel", species: "mushroom", name: "Morel", personality: "dreamy", house: -1, night_only: false },
    VillagerDef { id: "frostine", species: "ghost", name: "Frostine", personality: "dreamy", house: -1, night_only: true },
];

pub const SHOPKEEPER: VillagerDef = VillagerDef {
    id: "boaris", species: "boar", name: "Boaris", personality: "cheerful", house: -1, night_only: false,
};
pub const BANKER: VillagerDef = VillagerDef {
    id: "b4nk", species: "robot", name: "B-4NK", personality: "quirky", house: -1, night_only: false,
};
pub const CURATOR: VillagerDef = VillagerDef {
    id: "iris", species: "eye", name: "Iris", personality: "quirky", house: -1, night_only: false,
};

pub fn villager(id: &str) -> Option<&'static VillagerDef> {
    VILLAGERS.iter().find(|v| v.id == id)
}

pub const FRIEND_TIERS: [i64; 5] = [0, 10, 30, 60, 100];
pub const TIER_NAMES: [&str; 5] = ["Stranger", "Acquaintance", "Buddy", "Good Friend", "Best Friend"];

pub fn friendship_tier(points: i64) -> usize {
    FRIEND_TIERS.iter().rposition(|t| points >= *t).unwrap_or(0)
}

/// Where a villager wants to be for the current hour.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Anchor {
    Asleep, // not on the map
    Home,
    Plaza,
    Shop,
    Beach,
    Wander,
}

/// The daily rhythm. Free spirits treat "Home" as the plaza. A per-NPC
/// hour offset (hash of id) staggers everyone so the village breathes.
pub fn schedule_anchor(def: &VillagerDef, clock: &WallClock) -> Anchor {
    let offset = (def.id.len() as i32 * 3 + def.id.as_bytes()[0] as i32) % 3 - 1;
    let h = (clock.hour + offset).rem_euclid(24);
    if def.night_only {
        return if (20..=23).contains(&clock.hour) || clock.hour < 6 {
            Anchor::Plaza
        } else {
            Anchor::Asleep
        };
    }
    match h {
        0..=6 | 23 => Anchor::Asleep,
        7..=9 => Anchor::Home,
        10..=12 => Anchor::Plaza,
        13..=16 => Anchor::Wander,
        17..=19 => Anchor::Shop,
        20..=21 => Anchor::Beach,
        _ => Anchor::Home,
    }
}

#[derive(Clone, Debug, PartialEq)]
pub enum Activity {
    Idle { pause_ms: f32 },
    Stepping { to: (i32, i32) },
    Travelling { path: Vec<(i32, i32)>, step: usize },
}

pub struct Npc {
    pub def: &'static VillagerDef,
    pub x: f32,
    pub y: f32,
    pub dir: Dir,
    pub anchor: Anchor,
    pub anchor_tile: (i32, i32),
    pub activity: Activity,
    pub speaking: bool,
    pub visible: bool,
}

impl Npc {
    pub fn tile(&self) -> (i32, i32) {
        (self.x.round() as i32, self.y.round() as i32)
    }
}

pub const NPC_SPEED: f32 = 2.2 / 1000.0; // tiles per ms

/// Movement integration shared by stepping & travelling. Returns true when
/// the waypoint is reached.
pub fn move_towards(npc: &mut Npc, to: (i32, i32), dt_ms: f32) -> bool {
    let (tx, ty) = (to.0 as f32, to.1 as f32);
    let dx = tx - npc.x;
    let dy = ty - npc.y;
    let d = (dx * dx + dy * dy).sqrt();
    if dx.abs() > dy.abs() {
        npc.dir = if dx < 0.0 { Dir::Left } else { Dir::Right };
    } else if dy.abs() > 0.01 {
        npc.dir = if dy < 0.0 { Dir::Up } else { Dir::Down };
    }
    let step = NPC_SPEED * dt_ms;
    if d <= step {
        npc.x = tx;
        npc.y = ty;
        true
    } else {
        npc.x += dx / d * step;
        npc.y += dy / d * step;
        false
    }
}

// ---- conversations -----------------------------------------------------------

pub const QUEST_ITEMS: [&str; 10] = [
    "apple", "orange", "peach", "pear", "cherry", "crucian", "seabass", "cabbagew", "weed", "shell",
];

pub struct Conversation {
    pub lines: Vec<String>,
    pub gift: Option<String>,
}

/// One villager chat. Mutates friendship / daily-talk / quest state.
pub fn converse(
    st: &mut SaveState,
    def: &VillagerDef,
    season_id: &str,
    fruit_id: &str,
    rand: &mut Rng,
) -> Conversation {
    let set = dialogue::lines(def.personality);
    let player = st.name.clone();
    let village = st.village.clone();
    let vars: Vec<(&str, &str)> = vec![
        ("player", player.as_str()),
        ("village", village.as_str()),
        ("season", season_id),
    ];
    let pts = *st.friendships.get(def.id).unwrap_or(&0);
    let first_today = !st.daily.talked.iter().any(|t| t == def.id);
    let mut lines = vec![dialogue::fill(*rand.pick(set.greet), &vars)];
    let mut gift = None;

    // quest flow
    let quest = st.quest.clone();
    match quest {
        Some(q) if q.npc == def.id => {
            let item_name = items::get(&q.item).map(|i| i.name).unwrap_or("that thing");
            let reward = q.reward.to_string();
            let qvars: Vec<(&str, &str)> = vec![
                ("player", player.as_str()),
                ("item", item_name),
                ("reward", reward.as_str()),
            ];
            if st.count_item(&q.item) > 0 {
                lines.push(dialogue::fill(*rand.pick(dialogue::QUEST_DONE), &qvars));
                st.quest = Some(Quest { complete: true, ..q });
            } else {
                lines.push(dialogue::fill(*rand.pick(dialogue::QUEST_WAIT), &qvars));
            }
        }
        _ => {
            lines.push(dialogue::fill(*rand.pick(set.small), &vars));
            if st.quest.is_none() && first_today && rand.chance(0.3) {
                let item_id = *rand.pick(&QUEST_ITEMS);
                let reward = 300 + 100 * rand.range(1, 6) as i64;
                let item_name = items::get(item_id).map(|i| i.name).unwrap_or(item_id);
                let reward_s = reward.to_string();
                let qvars: Vec<(&str, &str)> = vec![
                    ("player", player.as_str()),
                    ("item", item_name),
                    ("reward", reward_s.as_str()),
                ];
                lines.push(dialogue::fill(*rand.pick(dialogue::QUEST_OFFER), &qvars));
                st.quest = Some(Quest {
                    npc: def.id.to_string(),
                    item: item_id.to_string(),
                    reward,
                    complete: false,
                });
            }
        }
    }

    if first_today {
        st.daily.talked.push(def.id.to_string());
        let before = friendship_tier(pts);
        let after_pts = pts + 3;
        st.friendships.insert(def.id.to_string(), after_pts);
        let after = friendship_tier(after_pts);
        if after > before && after >= 2 {
            let pool = ["shell", "flowerbag", "sapling", fruit_id];
            let g = (*rand.pick(&pool)).to_string();
            let g_name = items::get(&g).map(|i| i.name).unwrap_or("a gift");
            lines.push(format!(
                "{} (You received {}!)",
                dialogue::fill(*rand.pick(set.thanks), &vars),
                g_name
            ));
            gift = Some(g);
        }
    } else {
        st.friendships.insert(def.id.to_string(), pts + 1);
    }

    lines.push(dialogue::fill(*rand.pick(set.bye), &vars));
    Conversation { lines, gift }
}

/// Hand in a completed quest. Returns the reward (0 if none).
pub fn complete_quest(st: &mut SaveState) -> i64 {
    let Some(q) = st.quest.clone() else {
        return 0;
    };
    if !q.complete {
        return 0;
    }
    st.remove_item(&q.item, 1);
    st.bells += q.reward;
    let pts = *st.friendships.get(&q.npc).unwrap_or(&0);
    st.friendships.insert(q.npc.clone(), pts + 8);
    st.quest = None;
    q.reward
}

#[cfg(test)]
mod tests {
    use super::*;

    fn clock_at(hour: i32) -> WallClock {
        WallClock { year: 2026, month: 6, day: 11, hour, minute: 0, second: 0, weekday: 4 }
    }

    #[test]
    fn schedules_put_everyone_to_bed() {
        for def in VILLAGERS {
            let anchor = schedule_anchor(def, &clock_at(3));
            if def.night_only {
                assert_eq!(anchor, Anchor::Plaza, "{} is nocturnal", def.id);
            } else {
                assert_eq!(anchor, Anchor::Asleep, "{} sleeps at 3am", def.id);
            }
        }
    }

    #[test]
    fn schedules_vary_through_the_day() {
        use std::collections::BTreeSet;
        let mut anchors = BTreeSet::new();
        for hour in 0..24 {
            anchors.insert(format!("{:?}", schedule_anchor(&VILLAGERS[0], &clock_at(hour))));
        }
        assert!(anchors.len() >= 4, "rich daily rhythm: {anchors:?}");
    }

    #[test]
    fn conversation_grants_friendship_once_daily() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        let mut rand = Rng::new(5);
        let def = &VILLAGERS[2]; // clover
        let c = converse(&mut st, def, "summer", "apple", &mut rand);
        assert!(c.lines.len() >= 3);
        assert_eq!(st.friendships.get("clover"), Some(&3));
        converse(&mut st, def, "summer", "apple", &mut rand);
        assert_eq!(st.friendships.get("clover"), Some(&4), "repeat = +1");
    }

    #[test]
    fn quests_offer_resolve_and_pay() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        let mut rand = Rng::new(1);
        let def = &VILLAGERS[0];
        // grind conversations until a quest appears (30% on first talk/day)
        for day in 0..50 {
            if st.quest.is_some() {
                break;
            }
            st.daily.talked.clear();
            st.daily.key = format!("2026-01-{:02}", day + 1);
            converse(&mut st, def, "winter", "apple", &mut rand);
        }
        let q = st.quest.clone().expect("a quest was offered");
        assert!(QUEST_ITEMS.contains(&q.item.as_str()));
        st.add_item(&q.item, 1);
        st.daily.talked.clear();
        converse(&mut st, def, "winter", "apple", &mut rand);
        assert!(st.quest.as_ref().unwrap().complete);
        let bells_before = st.bells;
        let reward = complete_quest(&mut st);
        assert_eq!(reward, q.reward);
        assert_eq!(st.bells, bells_before + reward);
        assert_eq!(st.count_item(&q.item), 0);
        assert!(st.quest.is_none());
    }

    #[test]
    fn gift_arrives_at_buddy_tier() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        let mut rand = Rng::new(9);
        let def = &VILLAGERS[1];
        st.friendships.insert(def.id.to_string(), 28); // next first-talk crosses 30
        let c = converse(&mut st, def, "spring", "pear", &mut rand);
        assert!(c.gift.is_some(), "tier-up gift");
        assert!(items::get(c.gift.as_ref().unwrap()).is_some());
    }

    #[test]
    fn movement_faces_travel_direction() {
        let mut npc = Npc {
            def: &VILLAGERS[0],
            x: 0.0,
            y: 0.0,
            dir: Dir::Down,
            anchor: Anchor::Wander,
            anchor_tile: (0, 0),
            activity: Activity::Idle { pause_ms: 0.0 },
            speaking: false,
            visible: true,
        };
        assert!(!move_towards(&mut npc, (5, 0), 16.0));
        assert_eq!(npc.dir, Dir::Right);
        for _ in 0..10_000 {
            if move_towards(&mut npc, (5, 0), 16.0) {
                break;
            }
        }
        assert_eq!((npc.x, npc.y), (5.0, 0.0));
    }
}
