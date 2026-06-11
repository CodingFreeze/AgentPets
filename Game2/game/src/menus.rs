//! Keyboard-driven menu screens (pockets, shop, bank, journal, museum
//! donation, placement picker, help). Menus only READ the save state and
//! report an event; the game applies mutations. This keeps borrows simple
//! and the flows unit-testable.

use crate::data::items::{self, Kind};
use crate::npc;
use crate::save::{SaveState, LOANS, POCKET_SLOTS};
use burrow::draw::{Color, DrawList, TextAlign};
use burrow::input::Button;
use burrow::ui::{self, ListNav};
use burrow::Ctx;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum ItemAction {
    Equip,
    Drop,
    Plant,
    Bury,
    PlaceIndoor,
    PlaceOutdoor,
    ApplyWall,
    ApplyFloor,
}

impl ItemAction {
    pub fn label(self) -> &'static str {
        match self {
            ItemAction::Equip => "Equip",
            ItemAction::Drop => "Drop",
            ItemAction::Plant => "Plant",
            ItemAction::Bury => "Bury",
            ItemAction::PlaceIndoor | ItemAction::PlaceOutdoor => "Place",
            ItemAction::ApplyWall => "Hang wallpaper",
            ItemAction::ApplyFloor => "Lay flooring",
        }
    }
}

pub enum Menu {
    Inventory { ix: usize, iy: usize },
    ItemActions { slot: usize, actions: Vec<ItemAction>, nav: ListNav },
    Shop { selling: bool, nav: ListNav },
    Bank { nav: ListNav },
    Journal { tab: usize, scroll: usize },
    Donate { nav: ListNav },
    Help,
}

pub enum MenuEvent {
    None,
    Close,
    InvPick(usize),
    Action(usize, ItemAction),
    Buy(String),
    Sell(usize),
    PayLoan(i64),
    Donate(DonateChoice),
}

#[derive(Clone, Debug)]
pub enum DonateChoice {
    Item(usize), // inventory slot
    AssessAll,
}

const INV_COLS: usize = 5;

/// What the donate menu lists, derived fresh each frame.
pub fn donate_options(st: &SaveState) -> Vec<DonateChoice> {
    let mut out = Vec::new();
    if st.inventory.iter().any(|s| s.id == "fossilraw") {
        out.push(DonateChoice::AssessAll);
    }
    for (i, slot) in st.inventory.iter().enumerate() {
        if let Some(item) = items::get(&slot.id) {
            if matches!(item.kind, Kind::Fish | Kind::Bug | Kind::Fossil) && !st.museum_has(&slot.id) {
                out.push(DonateChoice::Item(i));
            }
        }
    }
    out
}

impl Menu {
    /// Handles input + draws; B closes any menu.
    pub fn update_and_draw(&mut self, st: &SaveState, ctx: &mut Ctx) -> MenuEvent {
        if ctx.input.take(Button::B) {
            return MenuEvent::Close;
        }
        let (vw, vh) = (ctx.width, ctx.height);
        match self {
            Menu::Inventory { ix, iy } => {
                if ctx.input.take(Button::Pockets) {
                    return MenuEvent::Close;
                }
                if ctx.input.take_left() {
                    *ix = (*ix + INV_COLS - 1) % INV_COLS;
                }
                if ctx.input.take_right() {
                    *ix = (*ix + 1) % INV_COLS;
                }
                let rows = POCKET_SLOTS / INV_COLS;
                if ctx.input.take_up() {
                    *iy = (*iy + rows - 1) % rows;
                }
                if ctx.input.take_down() {
                    *iy = (*iy + 1) % rows;
                }
                let sel = *iy * INV_COLS + *ix;
                draw_inventory(&mut ctx.draw, st, sel, vw, vh);
                if ctx.input.take_confirm() && sel < st.inventory.len() {
                    return MenuEvent::InvPick(sel);
                }
                MenuEvent::None
            }
            Menu::ItemActions { slot, actions, nav } => {
                draw_inventory(&mut ctx.draw, st, *slot, vw, vh);
                let picked = nav.navigate(&mut ctx.input, actions.len(), 6);
                draw_action_list(&mut ctx.draw, st, *slot, actions, nav.index, vw, vh);
                if picked {
                    return MenuEvent::Action(*slot, actions[nav.index]);
                }
                MenuEvent::None
            }
            Menu::Shop { selling, nav } => {
                if ctx.input.take_left() || ctx.input.take_right() {
                    *selling = !*selling;
                    nav.reset();
                }
                let len = if *selling { st.inventory.len() } else { st.daily.stock.len() };
                let picked = nav.navigate(&mut ctx.input, len, 9);
                draw_shop(&mut ctx.draw, st, *selling, nav, vw, vh);
                if picked && len > 0 {
                    return if *selling {
                        MenuEvent::Sell(nav.index)
                    } else {
                        MenuEvent::Buy(st.daily.stock[nav.index].clone())
                    };
                }
                MenuEvent::None
            }
            Menu::Bank { nav } => {
                let options = bank_options(st);
                let picked = nav.navigate(&mut ctx.input, options.len(), 4);
                draw_bank(&mut ctx.draw, st, &options, nav.index, vw, vh);
                if picked && !options.is_empty() {
                    return MenuEvent::PayLoan(options[nav.index]);
                }
                MenuEvent::None
            }
            Menu::Journal { tab, scroll } => {
                if ctx.input.take(Button::Journal) {
                    return MenuEvent::Close;
                }
                if ctx.input.take_left() {
                    *tab = (*tab + 5) % 6;
                    *scroll = 0;
                }
                if ctx.input.take_right() {
                    *tab = (*tab + 1) % 6;
                    *scroll = 0;
                }
                if ctx.input.take_up() {
                    *scroll = scroll.saturating_sub(1);
                }
                if ctx.input.take_down() {
                    *scroll += 1;
                }
                ctx.input.take_confirm();
                draw_journal(&mut ctx.draw, st, *tab, scroll, vw, vh);
                MenuEvent::None
            }
            Menu::Donate { nav } => {
                let options = donate_options(st);
                let picked = nav.navigate(&mut ctx.input, options.len(), 9);
                draw_donate(&mut ctx.draw, st, &options, nav.index, vw, vh);
                if picked && !options.is_empty() {
                    return MenuEvent::Donate(options[nav.index].clone());
                }
                MenuEvent::None
            }
            Menu::Help => {
                if ctx.input.take_confirm() || ctx.input.take(Button::Help) {
                    return MenuEvent::Close;
                }
                draw_help(&mut ctx.draw, vw, vh);
                MenuEvent::None
            }
        }
    }
}

fn bank_options(st: &SaveState) -> Vec<i64> {
    let remaining = st.loan_remaining();
    let mut out = Vec::new();
    if remaining > 0 {
        for amt in [1_000, 10_000] {
            if amt < remaining {
                out.push(amt);
            }
        }
        out.push(remaining);
    }
    out
}

// ---- drawing -------------------------------------------------------------------

fn panel_origin(vw: f32, vh: f32, w: f32, h: f32) -> (f32, f32) {
    (((vw - w) / 2.0).floor(), ((vh - h) / 2.0).floor())
}

fn dim_screen(d: &mut DrawList, vw: f32, vh: f32) {
    d.rect(0.0, 0.0, vw, vh, Color::rgba(0.04, 0.06, 0.05, 0.45));
}

fn draw_inventory(d: &mut DrawList, st: &SaveState, sel: usize, vw: f32, vh: f32) {
    dim_screen(d, vw, vh);
    let w = 5.0 * 64.0 + 44.0;
    let h = 4.0 * 64.0 + 120.0;
    let (x, y) = panel_origin(vw, vh, w, h);
    ui::panel(d, x, y, w, h);
    d.text_bold("🎒 Pockets", x + 20.0, y + 26.0, 18.0, TextAlign::Left, ui::PANEL_TEXT);
    d.text_bold(
        &format!("{} 🔔", st.bells),
        x + w - 20.0,
        y + 26.0,
        15.0,
        TextAlign::Right,
        ui::PANEL_TEXT,
    );
    for i in 0..POCKET_SLOTS {
        let cx = x + 22.0 + (i % INV_COLS) as f32 * 64.0;
        let cy = y + 46.0 + (i / INV_COLS) as f32 * 64.0;
        let selected = i == sel;
        d.rect(cx, cy, 56.0, 56.0, Color::hex("#f7eeda"));
        d.rect_stroke(
            cx,
            cy,
            56.0,
            56.0,
            if selected { 3.0 } else { 2.0 },
            if selected { ui::ACCENT } else { Color::hex("#cbb693") },
        );
        if let Some(slot) = st.inventory.get(i) {
            let icon = items::get(&slot.id).map(|it| it.icon).unwrap_or("❔");
            d.text(icon, cx + 28.0, cy + 26.0, 24.0, TextAlign::Center, ui::PANEL_TEXT);
            if slot.qty > 1 {
                d.text_bold(
                    &slot.qty.to_string(),
                    cx + 48.0,
                    cy + 46.0,
                    12.0,
                    TextAlign::Right,
                    ui::PANEL_TEXT,
                );
            }
        }
    }
    let label = st
        .inventory
        .get(sel)
        .and_then(|s| items::get(&s.id))
        .map(|it| format!("{} — sells for {} 🔔", it.name, it.sell))
        .unwrap_or_else(|| "(empty)".to_string());
    d.text(&label, x + 20.0, y + h - 42.0, 14.0, TextAlign::Left, ui::PANEL_TEXT);
    d.text(
        "Arrows move · Space choose · Esc/I close",
        x + w / 2.0,
        y + h - 18.0,
        12.0,
        TextAlign::Center,
        Color::rgba(0.26, 0.20, 0.13, 0.65),
    );
}

fn draw_action_list(
    d: &mut DrawList,
    st: &SaveState,
    slot: usize,
    actions: &[ItemAction],
    sel: usize,
    vw: f32,
    vh: f32,
) {
    let name = st
        .inventory
        .get(slot)
        .and_then(|s| items::get(&s.id))
        .map(|it| it.name)
        .unwrap_or("?");
    let w = 240.0;
    let h = actions.len() as f32 * 30.0 + 56.0;
    let (x, y) = (vw / 2.0 + 110.0, (vh - h) / 2.0);
    ui::panel(d, x, y, w, h);
    d.text_bold(name, x + w / 2.0, y + 22.0, 15.0, TextAlign::Center, ui::PANEL_TEXT);
    for (i, a) in actions.iter().enumerate() {
        let ry = y + 42.0 + i as f32 * 30.0;
        if i == sel {
            d.rect(x + 10.0, ry - 4.0, w - 20.0, 26.0, ui::ACCENT_DIM);
        }
        d.text(a.label(), x + 24.0, ry + 9.0, 14.0, TextAlign::Left, ui::PANEL_TEXT);
    }
}

fn draw_shop(d: &mut DrawList, st: &SaveState, selling: bool, nav: &ListNav, vw: f32, vh: f32) {
    dim_screen(d, vw, vh);
    let w = 520.0;
    let h = 460.0;
    let (x, y) = panel_origin(vw, vh, w, h);
    ui::panel(d, x, y, w, h);
    d.text_bold("🐗 Boaris's Shop", x + 20.0, y + 28.0, 18.0, TextAlign::Left, ui::PANEL_TEXT);
    d.text_bold(&format!("{} 🔔", st.bells), x + w - 20.0, y + 28.0, 15.0, TextAlign::Right, ui::PANEL_TEXT);
    // tabs
    for (i, label) in ["Buy", "Sell"].iter().enumerate() {
        let active = (i == 1) == selling;
        let tx = x + 20.0 + i as f32 * 90.0;
        d.rect(tx, y + 44.0, 80.0, 26.0, if active { ui::ACCENT } else { ui::ACCENT_DIM });
        d.text_bold(
            label,
            tx + 40.0,
            y + 57.0,
            14.0,
            TextAlign::Center,
            if active { Color::WHITE } else { ui::PANEL_TEXT },
        );
    }
    d.text("◀ ▶ switch", x + w - 20.0, y + 57.0, 12.0, TextAlign::Right, Color::rgba(0.26, 0.20, 0.13, 0.6));
    let list_y = y + 86.0;
    if selling {
        for (row, i) in (nav.scroll..(nav.scroll + 9).min(st.inventory.len())).enumerate() {
            let slot = &st.inventory[i];
            let item = items::get(&slot.id);
            let ry = list_y + row as f32 * 36.0;
            if i == nav.index {
                d.rect(x + 14.0, ry - 4.0, w - 28.0, 30.0, ui::ACCENT_DIM);
            }
            let name = item.map(|it| format!("{} {}", it.icon, it.name)).unwrap_or(slot.id.clone());
            let qty = if slot.qty > 1 { format!(" ×{}", slot.qty) } else { String::new() };
            d.text(&format!("{name}{qty}"), x + 24.0, ry + 10.0, 14.0, TextAlign::Left, ui::PANEL_TEXT);
            let sell = item.map(|it| it.sell).unwrap_or(0);
            d.text_bold(&format!("{sell} 🔔"), x + w - 24.0, ry + 10.0, 14.0, TextAlign::Right, Color::hex("#8a6d1d"));
        }
        if st.inventory.is_empty() {
            d.text("Nothing to sell!", x + w / 2.0, list_y + 40.0, 14.0, TextAlign::Center, ui::PANEL_TEXT);
        }
    } else {
        for (row, i) in (nav.scroll..(nav.scroll + 9).min(st.daily.stock.len())).enumerate() {
            let id = &st.daily.stock[i];
            let item = items::get(id);
            let ry = list_y + row as f32 * 36.0;
            if i == nav.index {
                d.rect(x + 14.0, ry - 4.0, w - 28.0, 30.0, ui::ACCENT_DIM);
            }
            let name = item.map(|it| format!("{} {}", it.icon, it.name)).unwrap_or(id.clone());
            d.text(&name, x + 24.0, ry + 10.0, 14.0, TextAlign::Left, ui::PANEL_TEXT);
            let price = item.map(|it| it.buy).unwrap_or(0);
            let affordable = st.bells >= price;
            d.text_bold(
                &format!("{price} 🔔"),
                x + w - 24.0,
                ry + 10.0,
                14.0,
                TextAlign::Right,
                if affordable { Color::hex("#8a6d1d") } else { Color::hex("#c0392b") },
            );
        }
    }
    d.text(
        "Space buy/sell · Esc leave",
        x + w / 2.0,
        y + h - 18.0,
        12.0,
        TextAlign::Center,
        Color::rgba(0.26, 0.20, 0.13, 0.65),
    );
}

fn draw_bank(d: &mut DrawList, st: &SaveState, options: &[i64], sel: usize, vw: f32, vh: f32) {
    dim_screen(d, vw, vh);
    let w = 420.0;
    let h = 300.0;
    let (x, y) = panel_origin(vw, vh, w, h);
    ui::panel(d, x, y, w, h);
    d.text_bold("🤖 B-4NK", x + 20.0, y + 28.0, 18.0, TextAlign::Left, ui::PANEL_TEXT);
    d.text_bold(&format!("{} 🔔", st.bells), x + w - 20.0, y + 28.0, 15.0, TextAlign::Right, ui::PANEL_TEXT);
    d.text(&format!("Home: {}", st.house_name()), x + 20.0, y + 64.0, 15.0, TextAlign::Left, ui::PANEL_TEXT);
    let remaining = st.loan_remaining();
    if remaining <= 0 {
        d.text("ALL LOANS REPAID.", x + w / 2.0, y + 120.0, 16.0, TextAlign::Center, ui::PANEL_TEXT);
        d.text("STATUS: DEBT-FREE LEGEND. 🎉", x + w / 2.0, y + 150.0, 15.0, TextAlign::Center, ui::PANEL_TEXT);
    } else {
        d.text(
            &format!("Loan remaining: {} 🔔  (tier {}/{})", remaining, st.loan_tier + 1, LOANS.len()),
            x + 20.0,
            y + 90.0,
            14.0,
            TextAlign::Left,
            ui::PANEL_TEXT,
        );
        for (i, amt) in options.iter().enumerate() {
            let ry = y + 124.0 + i as f32 * 34.0;
            if i == sel {
                d.rect(x + 14.0, ry - 5.0, w - 28.0, 30.0, ui::ACCENT_DIM);
            }
            let label = if *amt == remaining {
                format!("Pay it all ({amt} 🔔)")
            } else {
                format!("Pay {amt} 🔔")
            };
            d.text(&label, x + 26.0, ry + 9.0, 14.0, TextAlign::Left, ui::PANEL_TEXT);
        }
    }
    d.text(
        "PAY IT OFF TO EXPAND YOUR HOME. BEEP.",
        x + w / 2.0,
        y + h - 18.0,
        11.0,
        TextAlign::Center,
        Color::rgba(0.26, 0.20, 0.13, 0.6),
    );
}

const JOURNAL_TABS: [&str; 6] = ["Fish", "Bugs", "Fossils", "Friends", "Museum", "Stats"];

fn draw_journal(d: &mut DrawList, st: &SaveState, tab: usize, scroll: &mut usize, vw: f32, vh: f32) {
    dim_screen(d, vw, vh);
    let w = 560.0;
    let h = 470.0;
    let (x, y) = panel_origin(vw, vh, w, h);
    ui::panel(d, x, y, w, h);
    d.text_bold("📔 Village Journal", x + 20.0, y + 26.0, 18.0, TextAlign::Left, ui::PANEL_TEXT);
    for (i, label) in JOURNAL_TABS.iter().enumerate() {
        let active = i == tab;
        let tx = x + 18.0 + i as f32 * 86.0;
        d.rect(tx, y + 44.0, 80.0, 24.0, if active { ui::ACCENT } else { ui::ACCENT_DIM });
        d.text_bold(
            label,
            tx + 40.0,
            y + 56.0,
            12.0,
            TextAlign::Center,
            if active { Color::WHITE } else { ui::PANEL_TEXT },
        );
    }
    let rows: Vec<(String, String)> = match tab {
        0 => coll_rows(&st.coll_fish, items::FISH.iter().map(|f| f.id)),
        1 => coll_rows(&st.coll_bugs, items::BUGS.iter().map(|b| b.id)),
        2 => coll_rows(&st.coll_fossils, items::FOSSILS.iter().copied()),
        3 => npc::VILLAGERS
            .iter()
            .map(|v| {
                let pts = *st.friendships.get(v.id).unwrap_or(&0);
                let tier = npc::friendship_tier(pts);
                (
                    format!("{} ({})", v.name, v.species),
                    format!("{} {}", "♥".repeat(tier), npc::TIER_NAMES[tier]),
                )
            })
            .collect(),
        4 => {
            let total = items::FISH.len() + items::BUGS.len() + items::FOSSILS.len();
            let mut rows = vec![(
                "Exhibits donated".to_string(),
                format!("{} / {}", st.museum_total(), total),
            )];
            rows.push(("Fish wing".into(), format!("{}", st.museum_fish.len())));
            rows.push(("Bug wing".into(), format!("{}", st.museum_bugs.len())));
            rows.push(("Fossil wing".into(), format!("{}", st.museum_fossils.len())));
            rows
        }
        _ => vec![
            ("🐟 Fish caught".into(), st.stats.fish.to_string()),
            ("🦋 Bugs caught".into(), st.stats.bugs.to_string()),
            ("🦴 Fossils dug".into(), st.stats.fossils.to_string()),
            ("🏛 Donations".into(), st.stats.donated.to_string()),
            ("🔔 Bells earned".into(), st.stats.bells_earned.to_string()),
            ("🏡 Home".into(), st.house_name().to_string()),
        ],
    };
    let visible = 10usize;
    *scroll = (*scroll).min(rows.len().saturating_sub(visible));
    for (row_i, (left, right)) in rows.iter().skip(*scroll).take(visible).enumerate() {
        let ry = y + 86.0 + row_i as f32 * 34.0;
        d.rect(x + 16.0, ry - 4.0, w - 32.0, 28.0, Color::hex("#f7eeda"));
        d.text(left, x + 28.0, ry + 9.0, 13.0, TextAlign::Left, ui::PANEL_TEXT);
        d.text_bold(right, x + w - 28.0, ry + 9.0, 13.0, TextAlign::Right, Color::hex("#8a6d1d"));
    }
    let below = rows.len().saturating_sub(*scroll + visible);
    if below > 0 {
        d.text(
            &format!("{below} more ▼"),
            x + w - 24.0,
            y + h - 18.0,
            11.0,
            TextAlign::Right,
            Color::rgba(0.26, 0.20, 0.13, 0.6),
        );
    }
    d.text(
        "◀ ▶ tabs · ▲ ▼ scroll · Esc/J close",
        x + w / 2.0,
        y + h - 18.0,
        12.0,
        TextAlign::Center,
        Color::rgba(0.26, 0.20, 0.13, 0.65),
    );
}

fn coll_rows<'a>(found: &[String], catalog: impl Iterator<Item = &'a str>) -> Vec<(String, String)> {
    catalog
        .map(|id| {
            let item = items::get(id);
            if found.iter().any(|f| f == id) {
                (
                    item.map(|it| format!("{} {}", it.icon, it.name)).unwrap_or(id.into()),
                    format!("{} 🔔", item.map(|it| it.sell).unwrap_or(0)),
                )
            } else {
                ("❔ ???".to_string(), String::new())
            }
        })
        .collect()
}

fn draw_donate(d: &mut DrawList, st: &SaveState, options: &[DonateChoice], sel: usize, vw: f32, vh: f32) {
    dim_screen(d, vw, vh);
    let w = 480.0;
    let h = 430.0;
    let (x, y) = panel_origin(vw, vh, w, h);
    ui::panel(d, x, y, w, h);
    d.text_bold("🏛 Donate to the Museum", x + 20.0, y + 28.0, 17.0, TextAlign::Left, ui::PANEL_TEXT);
    d.text(
        &format!("Iris keeps {} exhibits safe.", st.museum_total()),
        x + 20.0,
        y + 54.0,
        13.0,
        TextAlign::Left,
        ui::PANEL_TEXT,
    );
    if options.is_empty() {
        d.text(
            "Nothing donatable in your pockets.",
            x + w / 2.0,
            y + 140.0,
            14.0,
            TextAlign::Center,
            ui::PANEL_TEXT,
        );
        d.text(
            "(Iris only takes species she doesn't have yet.)",
            x + w / 2.0,
            y + 166.0,
            12.0,
            TextAlign::Center,
            Color::rgba(0.26, 0.20, 0.13, 0.65),
        );
    }
    for (i, opt) in options.iter().take(9).enumerate() {
        let ry = y + 84.0 + i as f32 * 34.0;
        if i == sel {
            d.rect(x + 14.0, ry - 5.0, w - 28.0, 30.0, ui::ACCENT_DIM);
        }
        let label = match opt {
            DonateChoice::AssessAll => format!(
                "🪨 Assess my fossils ({})",
                st.count_item("fossilraw")
            ),
            DonateChoice::Item(slot) => st
                .inventory
                .get(*slot)
                .and_then(|s| items::get(&s.id))
                .map(|it| format!("{} Donate {}", it.icon, it.name))
                .unwrap_or_default(),
        };
        d.text(&label, x + 26.0, ry + 9.0, 14.0, TextAlign::Left, ui::PANEL_TEXT);
    }
    d.text(
        "Space donate · Esc done",
        x + w / 2.0,
        y + h - 18.0,
        12.0,
        TextAlign::Center,
        Color::rgba(0.26, 0.20, 0.13, 0.65),
    );
}

fn draw_help(d: &mut DrawList, vw: f32, vh: f32) {
    dim_screen(d, vw, vh);
    let w = 470.0;
    let h = 360.0;
    let (x, y) = panel_origin(vw, vh, w, h);
    ui::panel(d, x, y, w, h);
    d.text_bold("How village life works", x + w / 2.0, y + 30.0, 17.0, TextAlign::Center, ui::PANEL_TEXT);
    let lines = [
        "Move: WASD / arrows · run: Shift",
        "Space / E: interact (hint shows at the bottom)",
        "Q: cycle tool · I: pockets · J: journal",
        "Esc: close / cancel · H: this help",
        "",
        "Fish bite fast when rare — and faster in rain.",
        "Dig ✕ spots, donate finds to Iris at the museum.",
        "Plant seeds & saplings, bury fruit to grow fruit trees.",
        "Lay paths with the Path Kit. Chop trees with the axe.",
        "Howell plays the plaza on Saturday nights. Be there.",
    ];
    for (i, line) in lines.iter().enumerate() {
        d.text(line, x + 28.0, y + 64.0 + i as f32 * 26.0, 13.0, TextAlign::Left, ui::PANEL_TEXT);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn donate_options_skip_already_donated() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        st.add_item("seabass", 1);
        st.add_item("fossilraw", 2);
        st.add_item("apple", 1); // not donatable
        let opts = donate_options(&st);
        assert_eq!(opts.len(), 2, "assess + seabass: {opts:?}");
        st.museum_fish.push("seabass".into());
        let opts = donate_options(&st);
        assert_eq!(opts.len(), 1, "seabass already donated");
    }

    #[test]
    fn bank_options_shrink_with_remaining() {
        let mut st = SaveState::new_game("s", "T", "V", "fox");
        let opts = bank_options(&st);
        assert_eq!(opts, vec![1_000, LOANS[0]]); // 10k >= remaining 5.8k
        st.loan_paid = LOANS[0] - 500;
        assert_eq!(bank_options(&st), vec![500]);
        st.loan_tier = LOANS.len() as i32;
        st.loan_paid = 0;
        assert!(bank_options(&st).is_empty());
    }
}
