//! The save state: everything dynamic, serialized to JSON by hand (the
//! engine's zero-dependency json module). Loading merges over defaults so
//! older saves keep working as fields are added.

use crate::data::items;
use burrow::json::{parse, Value};
use std::collections::BTreeMap;

pub const SAVE_VERSION: i64 = 2;
pub const POCKET_SLOTS: usize = 20;
pub const LOANS: [i64; 3] = [5_800, 49_800, 198_000];
pub const HOUSE_NAMES: [&str; 4] = ["Tiny Cabin", "Cozy Cottage", "Village Manor", "Dream Estate"];
pub const FRUIT_REGROW_DAYS: i64 = 3;

#[derive(Clone, Debug, PartialEq)]
pub struct Slot {
    pub id: String,
    pub qty: i32,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Placed {
    pub id: String,
    pub x: i32,
    pub y: i32,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Quest {
    pub npc: String,
    pub item: String,
    pub reward: i64,
    pub complete: bool,
}

/// A planted thing: kind is "flower:<#color>" or "tree:<fruit-id-or-plain>".
#[derive(Clone, Debug, PartialEq)]
pub struct Plant {
    pub kind: String,
    pub x: i32,
    pub y: i32,
    pub day: String,    // planted day-key
    pub shaken: String, // for grown fruit trees: last shaken day-key ("" = fruit up)
}

impl Plant {
    pub fn is_tree(&self) -> bool {
        self.kind.starts_with("tree:")
    }

    pub fn grown(&self, today: &str) -> bool {
        let need = if self.is_tree() { 4 } else { 2 };
        burrow::clock::days_between(&self.day, today) >= need
    }

    pub fn fruit_id(&self) -> Option<&str> {
        let rest = self.kind.strip_prefix("tree:")?;
        if rest == "plain" {
            None
        } else {
            Some(rest)
        }
    }

    pub fn flower_color(&self) -> Option<&str> {
        self.kind.strip_prefix("flower:")
    }
}

#[derive(Clone, Debug, Default)]
pub struct Daily {
    pub key: String,
    pub weather: String, // "clear" | "rain" | "snow"
    pub stock: Vec<String>,
    pub dig_spots: Vec<(i32, i32, bool)>, // x, y, taken
    pub weeds: Vec<(i32, i32)>,
    pub shells: Vec<(i32, i32)>,
    pub rocks_hit: Vec<i32>,
    pub talked: Vec<String>,
}

#[derive(Clone, Debug, Default)]
pub struct Stats {
    pub fish: i64,
    pub bugs: i64,
    pub fossils: i64,
    pub bells_earned: i64,
    pub donated: i64,
}

#[derive(Clone, Debug)]
pub struct SaveState {
    pub seed: String,
    pub name: String,
    pub village: String,
    pub species: String,
    pub bells: i64,
    pub x: f32,
    pub y: f32,
    pub dir: String,
    pub tool: String, // "" = hands
    pub inventory: Vec<Slot>,
    pub loan_tier: i32,
    pub loan_paid: i64,
    pub furniture: Vec<Placed>, // player-house interior
    pub outdoor: Vec<Placed>,   // village decoration
    pub wallpaper: String,
    pub flooring: String,
    pub paths: Vec<(i32, i32)>, // player-laid path tiles
    pub friendships: BTreeMap<String, i64>,
    pub coll_fish: Vec<String>,
    pub coll_bugs: Vec<String>,
    pub coll_fossils: Vec<String>,
    pub museum_fish: Vec<String>,
    pub museum_bugs: Vec<String>,
    pub museum_fossils: Vec<String>,
    pub quest: Option<Quest>,
    pub fruit_down: BTreeMap<String, String>, // world tree index -> shaken day
    pub chopped: Vec<i64>,                    // world tree indices removed
    pub stumps: Vec<(i32, i32)>,
    pub planted: Vec<Plant>,
    pub drops: Vec<Placed>,
    pub daily: Daily,
    pub stats: Stats,
    pub flags: BTreeMap<String, String>, // intro/event one-shots
}

impl SaveState {
    pub fn new_game(seed: &str, name: &str, village: &str, species: &str) -> SaveState {
        SaveState {
            seed: seed.to_string(),
            name: name.to_string(),
            village: village.to_string(),
            species: species.to_string(),
            bells: 500,
            x: 0.0,
            y: 0.0,
            dir: "down".into(),
            tool: String::new(),
            inventory: vec![
                Slot { id: "rod".into(), qty: 1 },
                Slot { id: "net".into(), qty: 1 },
                Slot { id: "shovel".into(), qty: 1 },
            ],
            loan_tier: 0,
            loan_paid: 0,
            furniture: Vec::new(),
            outdoor: Vec::new(),
            wallpaper: "wall_cream".into(),
            flooring: "floor_plank".into(),
            paths: Vec::new(),
            friendships: BTreeMap::new(),
            coll_fish: Vec::new(),
            coll_bugs: Vec::new(),
            coll_fossils: Vec::new(),
            museum_fish: Vec::new(),
            museum_bugs: Vec::new(),
            museum_fossils: Vec::new(),
            quest: None,
            fruit_down: BTreeMap::new(),
            chopped: Vec::new(),
            stumps: Vec::new(),
            planted: Vec::new(),
            drops: Vec::new(),
            daily: Daily::default(),
            stats: Stats::default(),
            flags: BTreeMap::new(),
        }
    }

    // ---- inventory -------------------------------------------------------

    pub fn count_item(&self, id: &str) -> i32 {
        self.inventory.iter().filter(|s| s.id == id).map(|s| s.qty).sum()
    }

    pub fn pockets_full(&self, id: &str) -> bool {
        if self.inventory.len() < POCKET_SLOTS {
            return false;
        }
        let limit = items::stack_limit(id);
        !(limit > 1 && self.inventory.iter().any(|s| s.id == id && s.qty < limit))
    }

    /// Adds qty, stacking; returns the remainder that didn't fit.
    pub fn add_item(&mut self, id: &str, qty: i32) -> i32 {
        let limit = items::stack_limit(id);
        let mut left = qty;
        while left > 0 {
            let slot = if limit > 1 {
                self.inventory.iter_mut().find(|s| s.id == id && s.qty < limit)
            } else {
                None
            };
            match slot {
                Some(s) => {
                    let take = left.min(limit - s.qty);
                    s.qty += take;
                    left -= take;
                }
                None => {
                    if self.inventory.len() >= POCKET_SLOTS {
                        return left;
                    }
                    let take = left.min(limit);
                    self.inventory.push(Slot { id: id.to_string(), qty: take });
                    left -= take;
                }
            }
        }
        0
    }

    pub fn remove_item(&mut self, id: &str, qty: i32) -> bool {
        if self.count_item(id) < qty {
            return false;
        }
        let mut left = qty;
        for i in (0..self.inventory.len()).rev() {
            if left == 0 {
                break;
            }
            if self.inventory[i].id == id {
                let take = left.min(self.inventory[i].qty);
                self.inventory[i].qty -= take;
                left -= take;
                if self.inventory[i].qty <= 0 {
                    self.inventory.remove(i);
                }
            }
        }
        true
    }

    // ---- economy ----------------------------------------------------------

    pub fn sell_slot(&mut self, index: usize, qty: i32) -> i64 {
        let Some(slot) = self.inventory.get_mut(index) else {
            return 0;
        };
        let n = qty.min(slot.qty);
        let value = items::get(&slot.id).map(|i| i.sell).unwrap_or(0) * n as i64;
        slot.qty -= n;
        if slot.qty <= 0 {
            self.inventory.remove(index);
        }
        self.bells += value;
        self.stats.bells_earned += value;
        value
    }

    pub fn buy_item(&mut self, id: &str) -> bool {
        let Some(item) = items::get(id) else {
            return false;
        };
        if item.buy <= 0 || self.bells < item.buy || self.pockets_full(id) {
            return false;
        }
        self.bells -= item.buy;
        self.add_item(id, 1);
        true
    }

    // ---- loan --------------------------------------------------------------

    pub fn loan_remaining(&self) -> i64 {
        if self.loan_tier as usize >= LOANS.len() {
            return 0;
        }
        LOANS[self.loan_tier as usize] - self.loan_paid
    }

    pub fn house_name(&self) -> &'static str {
        HOUSE_NAMES[(self.loan_tier as usize).min(HOUSE_NAMES.len() - 1)]
    }

    /// Returns (paid, upgraded).
    pub fn pay_loan(&mut self, amount: i64) -> (i64, bool) {
        let remaining = self.loan_remaining();
        let pay = amount.min(remaining).min(self.bells).max(0);
        if pay == 0 {
            return (0, false);
        }
        self.bells -= pay;
        self.loan_paid += pay;
        if self.loan_paid >= LOANS[self.loan_tier as usize] {
            self.loan_tier += 1;
            self.loan_paid = 0;
            return (pay, true);
        }
        (pay, false)
    }

    pub fn house_size(&self) -> (i32, i32) {
        let lv = self.loan_tier.min(3);
        (7 + lv * 2, 6 + lv)
    }

    // ---- collections & museum -----------------------------------------------

    pub fn collection_mut(&mut self, kind: &str) -> &mut Vec<String> {
        match kind {
            "bugs" => &mut self.coll_bugs,
            "fossils" => &mut self.coll_fossils,
            _ => &mut self.coll_fish,
        }
    }

    pub fn register_catch(&mut self, kind: &str, id: &str) -> bool {
        let list = self.collection_mut(kind);
        if list.iter().any(|e| e == id) {
            return false;
        }
        list.push(id.to_string());
        true
    }

    pub fn museum_mut(&mut self, kind: &str) -> &mut Vec<String> {
        match kind {
            "bugs" => &mut self.museum_bugs,
            "fossils" => &mut self.museum_fossils,
            _ => &mut self.museum_fish,
        }
    }

    pub fn museum_has(&self, id: &str) -> bool {
        self.museum_fish.iter().chain(&self.museum_bugs).chain(&self.museum_fossils).any(|e| e == id)
    }

    pub fn museum_total(&self) -> usize {
        self.museum_fish.len() + self.museum_bugs.len() + self.museum_fossils.len()
    }

    // ---- json ----------------------------------------------------------------

    pub fn to_json(&self) -> String {
        let mut v = Value::obj();
        v.set("version", Value::Num(SAVE_VERSION as f64));
        v.set("seed", Value::Str(self.seed.clone()));
        v.set("name", Value::Str(self.name.clone()));
        v.set("village", Value::Str(self.village.clone()));
        v.set("species", Value::Str(self.species.clone()));
        v.set("bells", Value::Num(self.bells as f64));
        v.set("x", Value::Num(self.x as f64));
        v.set("y", Value::Num(self.y as f64));
        v.set("dir", Value::Str(self.dir.clone()));
        v.set("tool", Value::Str(self.tool.clone()));
        v.set("inventory", Value::Arr(self.inventory.iter().map(|s| {
            let mut o = Value::obj();
            o.set("id", Value::Str(s.id.clone()));
            o.set("qty", Value::Num(s.qty as f64));
            o
        }).collect()));
        v.set("loanTier", Value::Num(self.loan_tier as f64));
        v.set("loanPaid", Value::Num(self.loan_paid as f64));
        v.set("furniture", placed_to_json(&self.furniture));
        v.set("outdoor", placed_to_json(&self.outdoor));
        v.set("wallpaper", Value::Str(self.wallpaper.clone()));
        v.set("flooring", Value::Str(self.flooring.clone()));
        v.set("paths", pairs_to_json(&self.paths));
        v.set("friendships", Value::Obj(self.friendships.iter()
            .map(|(k, n)| (k.clone(), Value::Num(*n as f64))).collect()));
        v.set("collFish", Value::from_str_list(&self.coll_fish));
        v.set("collBugs", Value::from_str_list(&self.coll_bugs));
        v.set("collFossils", Value::from_str_list(&self.coll_fossils));
        v.set("museumFish", Value::from_str_list(&self.museum_fish));
        v.set("museumBugs", Value::from_str_list(&self.museum_bugs));
        v.set("museumFossils", Value::from_str_list(&self.museum_fossils));
        if let Some(q) = &self.quest {
            let mut o = Value::obj();
            o.set("npc", Value::Str(q.npc.clone()));
            o.set("item", Value::Str(q.item.clone()));
            o.set("reward", Value::Num(q.reward as f64));
            o.set("complete", Value::Bool(q.complete));
            v.set("quest", o);
        }
        v.set("fruitDown", Value::Obj(self.fruit_down.iter()
            .map(|(k, d)| (k.clone(), Value::Str(d.clone()))).collect()));
        v.set("chopped", Value::Arr(self.chopped.iter().map(|i| Value::Num(*i as f64)).collect()));
        v.set("stumps", pairs_to_json(&self.stumps));
        v.set("planted", Value::Arr(self.planted.iter().map(|p| {
            let mut o = Value::obj();
            o.set("kind", Value::Str(p.kind.clone()));
            o.set("x", Value::Num(p.x as f64));
            o.set("y", Value::Num(p.y as f64));
            o.set("day", Value::Str(p.day.clone()));
            o.set("shaken", Value::Str(p.shaken.clone()));
            o
        }).collect()));
        v.set("drops", placed_to_json(&self.drops));
        let mut d = Value::obj();
        d.set("key", Value::Str(self.daily.key.clone()));
        d.set("weather", Value::Str(self.daily.weather.clone()));
        d.set("stock", Value::from_str_list(&self.daily.stock));
        d.set("digSpots", Value::Arr(self.daily.dig_spots.iter().map(|(x, y, taken)| {
            Value::Arr(vec![Value::Num(*x as f64), Value::Num(*y as f64), Value::Bool(*taken)])
        }).collect()));
        d.set("weeds", pairs_to_json(&self.daily.weeds));
        d.set("shells", pairs_to_json(&self.daily.shells));
        d.set("rocksHit", Value::Arr(self.daily.rocks_hit.iter().map(|i| Value::Num(*i as f64)).collect()));
        d.set("talked", Value::from_str_list(&self.daily.talked));
        v.set("daily", d);
        let mut s = Value::obj();
        s.set("fish", Value::Num(self.stats.fish as f64));
        s.set("bugs", Value::Num(self.stats.bugs as f64));
        s.set("fossils", Value::Num(self.stats.fossils as f64));
        s.set("bellsEarned", Value::Num(self.stats.bells_earned as f64));
        s.set("donated", Value::Num(self.stats.donated as f64));
        v.set("stats", s);
        v.set("flags", Value::Obj(self.flags.iter()
            .map(|(k, val)| (k.clone(), Value::Str(val.clone()))).collect()));
        v.stringify()
    }

    pub fn from_json(text: &str) -> Option<SaveState> {
        let v = parse(text)?;
        let seed = v.get("seed")?.as_str()?.to_string();
        let name = v.str_or("name", "Villager");
        let mut st = SaveState::new_game(&seed, &name, &v.str_or("village", "Maple"), &v.str_or("species", "fox"));
        st.bells = v.num_or("bells", 500.0) as i64;
        st.x = v.num_or("x", 0.0) as f32;
        st.y = v.num_or("y", 0.0) as f32;
        st.dir = v.str_or("dir", "down");
        st.tool = v.str_or("tool", "");
        st.inventory = v.arr_of("inventory").iter().filter_map(|o| {
            Some(Slot {
                id: o.get("id")?.as_str()?.to_string(),
                qty: o.num_or("qty", 1.0) as i32,
            })
        }).collect();
        st.loan_tier = v.num_or("loanTier", 0.0) as i32;
        st.loan_paid = v.num_or("loanPaid", 0.0) as i64;
        st.furniture = placed_from_json(&v, "furniture");
        st.outdoor = placed_from_json(&v, "outdoor");
        st.wallpaper = v.str_or("wallpaper", "wall_cream");
        st.flooring = v.str_or("flooring", "floor_plank");
        st.paths = pairs_from_json(&v, "paths");
        if let Some(Value::Obj(m)) = v.get("friendships") {
            st.friendships = m.iter().filter_map(|(k, n)| Some((k.clone(), n.as_i64()?))).collect();
        }
        st.coll_fish = v.get("collFish").map(Value::to_str_list).unwrap_or_default();
        st.coll_bugs = v.get("collBugs").map(Value::to_str_list).unwrap_or_default();
        st.coll_fossils = v.get("collFossils").map(Value::to_str_list).unwrap_or_default();
        st.museum_fish = v.get("museumFish").map(Value::to_str_list).unwrap_or_default();
        st.museum_bugs = v.get("museumBugs").map(Value::to_str_list).unwrap_or_default();
        st.museum_fossils = v.get("museumFossils").map(Value::to_str_list).unwrap_or_default();
        st.quest = v.get("quest").and_then(|q| {
            Some(Quest {
                npc: q.get("npc")?.as_str()?.to_string(),
                item: q.get("item")?.as_str()?.to_string(),
                reward: q.num_or("reward", 0.0) as i64,
                complete: q.bool_or("complete", false),
            })
        });
        if let Some(Value::Obj(m)) = v.get("fruitDown") {
            st.fruit_down = m.iter()
                .filter_map(|(k, d)| Some((k.clone(), d.as_str()?.to_string())))
                .collect();
        }
        st.chopped = v.arr_of("chopped").iter().filter_map(Value::as_i64).collect();
        st.stumps = pairs_from_json(&v, "stumps");
        st.planted = v.arr_of("planted").iter().filter_map(|o| {
            Some(Plant {
                kind: o.get("kind")?.as_str()?.to_string(),
                x: o.num_or("x", 0.0) as i32,
                y: o.num_or("y", 0.0) as i32,
                day: o.str_or("day", ""),
                shaken: o.str_or("shaken", ""),
            })
        }).collect();
        st.drops = placed_from_json(&v, "drops");
        if let Some(d) = v.get("daily") {
            st.daily.key = d.str_or("key", "");
            st.daily.weather = d.str_or("weather", "clear");
            st.daily.stock = d.get("stock").map(Value::to_str_list).unwrap_or_default();
            st.daily.dig_spots = d.arr_of("digSpots").iter().filter_map(|a| {
                let a = a.as_arr()?;
                Some((a.first()?.as_i64()? as i32, a.get(1)?.as_i64()? as i32,
                      a.get(2).and_then(Value::as_bool).unwrap_or(false)))
            }).collect();
            st.daily.weeds = pairs_from_json(d, "weeds");
            st.daily.shells = pairs_from_json(d, "shells");
            st.daily.rocks_hit = d.arr_of("rocksHit").iter()
                .filter_map(|n| n.as_i64().map(|i| i as i32)).collect();
            st.daily.talked = d.get("talked").map(Value::to_str_list).unwrap_or_default();
        }
        if let Some(s) = v.get("stats") {
            st.stats.fish = s.num_or("fish", 0.0) as i64;
            st.stats.bugs = s.num_or("bugs", 0.0) as i64;
            st.stats.fossils = s.num_or("fossils", 0.0) as i64;
            st.stats.bells_earned = s.num_or("bellsEarned", 0.0) as i64;
            st.stats.donated = s.num_or("donated", 0.0) as i64;
        }
        if let Some(Value::Obj(m)) = v.get("flags") {
            st.flags = m.iter()
                .filter_map(|(k, val)| Some((k.clone(), val.as_str()?.to_string())))
                .collect();
        }
        Some(st)
    }
}

fn placed_to_json(list: &[Placed]) -> Value {
    Value::Arr(list.iter().map(|p| {
        let mut o = Value::obj();
        o.set("id", Value::Str(p.id.clone()));
        o.set("x", Value::Num(p.x as f64));
        o.set("y", Value::Num(p.y as f64));
        o
    }).collect())
}

fn placed_from_json(v: &Value, key: &str) -> Vec<Placed> {
    v.arr_of(key).iter().filter_map(|o| {
        Some(Placed {
            id: o.get("id")?.as_str()?.to_string(),
            x: o.num_or("x", 0.0) as i32,
            y: o.num_or("y", 0.0) as i32,
        })
    }).collect()
}

fn pairs_to_json(list: &[(i32, i32)]) -> Value {
    Value::Arr(list.iter().map(|(x, y)| {
        Value::Arr(vec![Value::Num(*x as f64), Value::Num(*y as f64)])
    }).collect())
}

fn pairs_from_json(v: &Value, key: &str) -> Vec<(i32, i32)> {
    v.arr_of(key).iter().filter_map(|a| {
        let a = a.as_arr()?;
        Some((a.first()?.as_i64()? as i32, a.get(1)?.as_i64()? as i32))
    }).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn inventory_stack_and_remove() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        assert_eq!(st.add_item("apple", 25), 0);
        assert_eq!(st.count_item("apple"), 25);
        assert_eq!(st.inventory.len(), 6); // 3 tools + 3 stacks
        assert!(st.remove_item("apple", 12));
        assert_eq!(st.count_item("apple"), 13);
        assert!(!st.remove_item("apple", 99));
        assert_eq!(st.count_item("apple"), 13, "failed remove leaves state intact");
    }

    #[test]
    fn pockets_overflow() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        st.inventory.clear();
        for _ in 0..POCKET_SLOTS {
            st.add_item("rod", 1);
        }
        assert!(st.pockets_full("shovel"));
        assert_eq!(st.add_item("shovel", 1), 1);
        assert!(!st.pockets_full("apple") || st.count_item("apple") == 0);
    }

    #[test]
    fn economy() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        st.add_item("apple", 3);
        let i = st.inventory.iter().position(|s| s.id == "apple").unwrap();
        assert_eq!(st.sell_slot(i, 3), 300);
        assert_eq!(st.bells, 800);
        st.bells = 100;
        assert!(!st.buy_item("lamp_paper"));
        st.bells = 5000;
        assert!(st.buy_item("lamp_paper"));
        assert_eq!(st.count_item("lamp_paper"), 1);
    }

    #[test]
    fn loans_upgrade_house() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        st.bells = 10_000;
        assert_eq!(st.pay_loan(1_000), (1_000, false));
        // remaining 4,800 < bells 9,000, so the overpay clamps and upgrades
        assert_eq!(st.pay_loan(99_999), (LOANS[0] - 1_000, true));
        assert_eq!(st.loan_tier, 1);
        assert_eq!(st.loan_paid, 0);
    }

    #[test]
    fn loans_cap_at_bells_and_remaining() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        st.bells = 50;
        assert_eq!(st.pay_loan(5_000), (50, false));
        assert_eq!(st.bells, 0);
        st.bells = 1_000_000;
        let (paid, upgraded) = st.pay_loan(i64::MAX);
        assert_eq!(paid, LOANS[0] - 50);
        assert!(upgraded);
        assert_eq!(st.loan_tier, 1);
        let (w0, _) = SaveState::new_game("x", "x", "x", "fox").house_size();
        let (w1, _) = st.house_size();
        assert!(w1 > w0);
    }

    #[test]
    fn collections_and_museum() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        assert!(st.register_catch("fish", "seabass"));
        assert!(!st.register_catch("fish", "seabass"));
        st.museum_mut("fish").push("seabass".into());
        assert!(st.museum_has("seabass"));
        assert_eq!(st.museum_total(), 1);
    }

    #[test]
    fn save_roundtrip() {
        let mut st = SaveState::new_game("seed-rt", "Rosa", "Brook", "rabbit");
        st.bells = 12_345;
        st.add_item("apple", 4);
        st.paths.push((10, 12));
        st.outdoor.push(Placed { id: "bench_park".into(), x: 5, y: 6 });
        st.planted.push(Plant {
            kind: "tree:apple".into(),
            x: 3,
            y: 4,
            day: "2026-06-01".into(),
            shaken: "".into(),
        });
        st.quest = Some(Quest { npc: "clover".into(), item: "apple".into(), reward: 500, complete: false });
        st.friendships.insert("howell".into(), 12);
        st.flags.insert("intro".into(), "done".into());
        st.daily.key = "2026-06-11".into();
        st.daily.weather = "rain".into();
        st.daily.dig_spots = vec![(7, 8, false), (9, 9, true)];
        let json = st.to_json();
        let back = SaveState::from_json(&json).unwrap();
        assert_eq!(back.bells, 12_345);
        assert_eq!(back.count_item("apple"), 4);
        assert_eq!(back.species, "rabbit");
        assert_eq!(back.paths, vec![(10, 12)]);
        assert_eq!(back.outdoor, st.outdoor);
        assert_eq!(back.planted, st.planted);
        assert_eq!(back.quest, st.quest);
        assert_eq!(back.friendships.get("howell"), Some(&12));
        assert_eq!(back.flags.get("intro").map(String::as_str), Some("done"));
        assert_eq!(back.daily.weather, "rain");
        assert_eq!(back.daily.dig_spots, st.daily.dig_spots);
    }

    #[test]
    fn from_json_tolerates_old_and_bad_saves() {
        assert!(SaveState::from_json("garbage").is_none());
        assert!(SaveState::from_json("{}").is_none(), "missing seed rejected");
        let minimal = SaveState::from_json("{\"seed\":\"abc\"}").unwrap();
        assert_eq!(minimal.name, "Villager");
        assert_eq!(minimal.bells, 500);
        assert_eq!(minimal.wallpaper, "wall_cream");
    }

    #[test]
    fn plant_growth() {
        let p = Plant {
            kind: "flower:#e74c3c".into(),
            x: 0,
            y: 0,
            day: "2026-06-10".into(),
            shaken: "".into(),
        };
        assert!(!p.grown("2026-06-11"));
        assert!(p.grown("2026-06-12"));
        assert_eq!(p.flower_color(), Some("#e74c3c"));
        let t = Plant { kind: "tree:apple".into(), x: 0, y: 0, day: "2026-06-10".into(), shaken: "".into() };
        assert!(!t.grown("2026-06-13"));
        assert!(t.grown("2026-06-14"));
        assert_eq!(t.fruit_id(), Some("apple"));
        let plain = Plant { kind: "tree:plain".into(), x: 0, y: 0, day: "".into(), shaken: "".into() };
        assert_eq!(plain.fruit_id(), None);
    }
}
