//! Dialogue tables: five villager personalities plus the shopkeeper,
//! banker, museum curator, and event lines. `{name}`-style placeholders
//! are substituted by `fill`.

pub struct PersonalityLines {
    pub greet: &'static [&'static str],
    pub small: &'static [&'static str],
    pub thanks: &'static [&'static str],
    pub bye: &'static [&'static str],
    pub schedule: &'static [&'static str],
}

pub fn lines(personality: &str) -> &'static PersonalityLines {
    match personality {
        "grumpy" => &GRUMPY,
        "dreamy" => &DREAMY,
        "cool" => &COOL,
        "quirky" => &QUIRKY,
        _ => &CHEERFUL,
    }
}

static CHEERFUL: PersonalityLines = PersonalityLines {
    greet: &["Heyyy {player}!", "Oh oh oh, {player}! Perfect timing!", "{player}! Best part of my day!"],
    small: &[
        "I ran around the whole village twice this morning. Twice!",
        "Don't you just love {season}? Everything smells like adventure!",
        "I tried to high-five a butterfly earlier. It did not go well.",
        "If you find anything shiny on the beach, that's basically treasure!",
        "One day I'm going to catch a fish THIS big. Today was not that day.",
        "Have you seen the museum? Iris never blinks. NEVER.",
    ],
    thanks: &["You're the best, {player}! Seriously!", "Eee! Thank you thank you!"],
    bye: &["See you around, superstar!", "Catch you later!"],
    schedule: &["I'm headed to the plaza — race you there!", "Off for my morning lap of the village!"],
};

static GRUMPY: PersonalityLines = PersonalityLines {
    greet: &["Hmph. {player}.", "Oh. It's you. ...That's fine, I guess.", "What now, {player}?"],
    small: &[
        "Some bug kept buzzing by my window all night. Catch it, will you?",
        "{season} again. It was better last year. Everything was.",
        "I'm not grumpy. This is just my face.",
        "The plaza is too crowded. Two people were there once.",
        "Don't tell anyone, but the sunset over the ocean here... it's acceptable.",
        "Someone laid a path outside my house. ...It's fine. It's good, even.",
    ],
    thanks: &["...Thanks. Don't make it weird.", "Hm. You're alright, {player}."],
    bye: &["Yeah, yeah. Go on then.", "Don't trip on a weed."],
    schedule: &["I'm going home. The village had its chance today.", "Errands. Don't follow me."],
};

static DREAMY: PersonalityLines = PersonalityLines {
    greet: &["Oh... hello, {player}...", "Mm? Ah, {player}. I was watching the clouds.", "The breeze said you'd come by..."],
    small: &[
        "Sometimes I stand by the river and just... listen. It hums, you know.",
        "I dreamt the whole village floated into the sky. We waved at birds.",
        "In {season}, the light falls differently. Have you noticed?",
        "If you dig where the ground whispers, you find old, old things...",
        "The stars over the plaza at night... promise me you'll look sometime.",
        "When it rains, the fish rise to meet it. They remember the sky.",
    ],
    thanks: &["Oh... how kind. Truly.", "The day feels warmer now. Thank you."],
    bye: &["Drift gently, {player}...", "Until the wind crosses us again."],
    schedule: &["The afternoon is calling me elsewhere...", "I follow the light. It's headed that way."],
};

static COOL: PersonalityLines = PersonalityLines {
    greet: &["Yo, {player}.", "Hey. Was just thinking about stuff.", "{player}. Good timing or bad timing? You decide."],
    small: &[
        "Caught anything rare lately? The river's been generous this {season}.",
        "I howl at the moon sometimes. It's a lifestyle, not a phase.",
        "Word of advice: shake every tree once. Trust me on this.",
        "The secret to bells? Patience. Also selling literally everything.",
        "Rain means fish. That's not folklore, that's data.",
        "Saturday night. The plaza. I might play something. No big deal.",
    ],
    thanks: &["Solid. I owe you one.", "Knew I could count on you."],
    bye: &["Stay sharp.", "Later."],
    schedule: &["Heading to the beach to think. It's a process.", "Plaza time. Got a reputation to maintain."],
};

static QUIRKY: PersonalityLines = PersonalityLines {
    greet: &["BLORP. I mean — hi, {player}!", "{player}! I have seen things today.", "Greetings, fellow biped! Wait, are you a biped?"],
    small: &[
        "Do fish know they're wet? I've been stuck on this all day.",
        "I licked a fossil once. For science. It tasted like history.",
        "The notice board winked at me. Nobody believes me.",
        "{season} is my favorite season, after the other ones.",
        "If you stand perfectly still, bugs think you're furniture. Fact.",
        "I tried to donate myself to the museum. Iris said no. Rude.",
    ],
    thanks: &["My gratitude is shaped like a triangle today. Thanks!", "You absolute legend of a creature!"],
    bye: &["Off I wobble!", "Maintain your delightful shape, {player}!"],
    schedule: &["The shop calls to me. Or maybe that's hunger.", "I patrol now. The village relies on my wobble."],
};

pub static QUEST_OFFER: &[&str] = &[
    "Say, {player}... could you bring me {item}? I'd pay {reward} bells, no questions asked.",
    "I've been dreaming about {item}. Bring me one and {reward} bells are yours!",
    "Quest time! Fetch me {item}, earn {reward} bells. Deal?",
];

pub static QUEST_WAIT: &[&str] = &[
    "Still hoping for that {item}...",
    "No rush on the {item}. (Some rush. A polite amount of rush.)",
];

pub static QUEST_DONE: &[&str] = &[
    "THE {item}! You actually found it! Here — {reward} bells, as promised!",
    "Oh wonderful, the {item}! Take these {reward} bells with my thanks!",
];

pub static BOARD: &[&str] = &[
    "Welcome to {village}! Pull weeds, shake trees, befriend everyone.",
    "Shop hours: whenever Boaris is awake. So... always?",
    "Reminder from B-4NK: home loans accrue zero interest. We're nice like that.",
    "The museum is OPEN! Iris accepts fish, bugs and fossils. She sees you.",
    "Fishing tip: rare fish bite fast. Keep your paw on the button!",
    "Rainy days are great fishing days. Bring a leaf umbrella. Or don't, fur dries.",
    "Saturday evenings: Howell's Moonlight Howl at the plaza. Bring earplugs (lovingly).",
    "Path kits now in stock — pave your village your way!",
];

pub static SHOPKEEPER_GREET: &[&str] = &[
    "Welcome, welcome! Boaris at your service. Buying? Selling? Both?!",
    "Snrrf! Fresh stock today, friend. Have a look!",
];

pub static BANKER_GREET: &[&str] = &[
    "BEEP. WELCOME TO B-4NK. YOUR HOME IS OUR COLLATERAL. THAT IS A JOKE. HA. HA.",
    "GREETINGS VALUED CUSTOMER. CURRENT MOOD: FISCALLY OPTIMISTIC.",
];

pub static CURATOR_GREET: &[&str] = &[
    "Ah... {player}. Welcome to the museum. I have been watching the door. I am always watching the door.",
    "Every exhibit here is a small forever, {player}. What have you brought me today?",
];

pub static CURATOR_DONATE_THANKS: &[&str] = &[
    "Magnificent... it will be treasured. I will look at it every single day. I cannot help it.",
    "A new exhibit! The collection grows. The collection is never finished. Wonderful.",
];

pub static CURATOR_ASSESS: &[&str] = &[
    "Hold still, little rock... yes... YES. {player}, this is {item}!",
    "I see through stone, you know. This one is... {item}! A fine specimen.",
];

pub static CONCERT_LINES: &[&str] = &[
    "AwooOOOoo... ahem. You made it, {player}. One song, one moon, no requests.",
    "This one's called 'Bells at Midnight'. It has no words. Words would ruin it.",
];

pub static EVENT_TOURNEY: &[&str] = &[
    "FISHING TOURNEY TODAY! Snrrf! Bring me FIVE fish before midnight and a trophy is yours!",
    "Tourney rules: any fish counts. Even the embarrassing ones. GO!",
];

/// `{key}` substitution against (key, value) pairs.
pub fn fill(template: &str, vars: &[(&str, &str)]) -> String {
    let mut out = template.to_string();
    for (k, v) in vars {
        out = out.replace(&format!("{{{k}}}"), v);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fill_substitutes() {
        assert_eq!(fill("Hi {player}!", &[("player", "Mo")]), "Hi Mo!");
        assert_eq!(fill("keep {unknown}", &[("player", "x")]), "keep {unknown}");
    }

    #[test]
    fn all_personalities_complete() {
        for p in ["cheerful", "grumpy", "dreamy", "cool", "quirky"] {
            let l = lines(p);
            assert!(!l.greet.is_empty() && !l.small.is_empty());
            assert!(!l.thanks.is_empty() && !l.bye.is_empty() && !l.schedule.is_empty());
        }
    }
}
