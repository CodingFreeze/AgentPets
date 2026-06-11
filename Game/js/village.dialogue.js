"use strict";
/* AgentPets Village — villager personalities and dialogue tables. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));

  const LINES = {
    cheerful: {
      greet: ["Heyyy {player}!", "Oh oh oh, {player}! Perfect timing!", "{player}! Best part of my day!"],
      small: [
        "I ran around the whole village twice this morning. Twice!",
        "Don't you just love {season}? Everything smells like adventure!",
        "I tried to high-five a butterfly earlier. It did not go well.",
        "If you find anything shiny on the beach, that's basically treasure!",
        "One day I'm going to catch a fish THIS big. Today was not that day.",
      ],
      thanks: ["You're the best, {player}! Seriously!", "Eee! Thank you thank you!"],
      bye: ["See you around, superstar!", "Catch you later!"],
    },
    grumpy: {
      greet: ["Hmph. {player}.", "Oh. It's you. ...That's fine, I guess.", "What now, {player}?"],
      small: [
        "Some bug kept buzzing by my window all night. Catch it, will you?",
        "{season} again. It was better last year. Everything was.",
        "I'm not grumpy. This is just my face.",
        "The plaza is too crowded. Two people were there once.",
        "Don't tell anyone, but the sunset over the ocean here... it's acceptable.",
      ],
      thanks: ["...Thanks. Don't make it weird.", "Hm. You're alright, {player}."],
      bye: ["Yeah, yeah. Go on then.", "Don't trip on a weed."],
    },
    dreamy: {
      greet: ["Oh... hello, {player}...", "Mm? Ah, {player}. I was watching the clouds.", "The breeze said you'd come by..."],
      small: [
        "Sometimes I stand by the river and just... listen. It hums, you know.",
        "I dreamt the whole village floated into the sky. We waved at birds.",
        "In {season}, the light falls differently. Have you noticed?",
        "If you dig where the ground whispers, you find old, old things...",
        "The stars over the plaza at night... promise me you'll look sometime.",
      ],
      thanks: ["Oh... how kind. Truly.", "The day feels warmer now. Thank you."],
      bye: ["Drift gently, {player}...", "Until the wind crosses us again."],
    },
    cool: {
      greet: ["Yo, {player}.", "Hey. Was just thinking about stuff.", "{player}. Good timing or bad timing? You decide."],
      small: [
        "Caught anything rare lately? The river's been generous this {season}.",
        "I howl at the moon sometimes. It's a lifestyle, not a phase.",
        "Word of advice: shake every tree once. Trust me on this.",
        "The secret to bells? Patience. Also selling literally everything.",
        "Storms make the best fishing weather. Probably. Sounds right.",
      ],
      thanks: ["Solid. I owe you one.", "Knew I could count on you."],
      bye: ["Stay sharp.", "Later."],
    },
    quirky: {
      greet: ["BLORP. I mean — hi, {player}!", "{player}! I have seen things today.", "Greetings, fellow biped! Wait, are you a biped?"],
      small: [
        "Do fish know they're wet? I've been stuck on this all day.",
        "I licked a fossil once. For science. It tasted like history.",
        "The notice board winked at me. Nobody believes me.",
        "{season} is my favorite season, after the other ones.",
        "If you stand perfectly still, bugs think you're furniture. Fact.",
      ],
      thanks: ["My gratitude is shaped like a triangle today. Thanks!", "You absolute legend of a creature!"],
      bye: ["Off I wobble!", "Maintain your delightful shape, {player}!"],
    },
  };

  const QUEST = {
    offer: [
      "Say, {player}... could you bring me {item}? I'd pay {reward} bells, no questions asked.",
      "I've been dreaming about {item}. Bring me one and {reward} bells are yours!",
      "Quest time! Fetch me {item}, earn {reward} bells. Deal?",
    ],
    wait: [
      "Still hoping for that {item}...",
      "No rush on the {item}. (Some rush. A polite amount of rush.)",
    ],
    done: [
      "THE {item}! You actually found it! Here — {reward} bells, as promised!",
      "Oh wonderful, the {item}! Take these {reward} bells with my thanks!",
    ],
  };

  const BOARD = [
    "Welcome to {village}! Pull weeds, shake trees, befriend everyone.",
    "Shop hours: whenever Boaris is awake. So... always?",
    "Reminder from B-4NK: home loans accrue zero interest. We're nice like that.",
    "Lost: one perfectly round pebble. Reward: gratitude.",
    "Fishing tip: rare fish bite fast. Keep your paw on the button!",
    "The museum committee is still arguing about building a museum.",
  ];

  const SHOPKEEPER = {
    greet: ["Welcome, welcome! Boaris at your service. Buying? Selling? Both?!"],
    buy: ["A fine eye you have! Anything else?"],
    sell: ["Snrrf... I can move this, sure. Bells for you!"],
    broke: ["Hrm, your bell pouch is looking a little light, friend."],
    full: ["Your pockets are stuffed fuller than mine! Come back with space."],
  };

  const BANKER = {
    greet: [
      "BEEP. WELCOME TO B-4NK. YOUR HOME IS OUR COLLATERAL. THAT IS A JOKE. HA. HA.",
      "GREETINGS VALUED CUSTOMER. CURRENT MOOD: FISCALLY OPTIMISTIC.",
    ],
    paid: ["PAYMENT PROCESSED. BEEP. YOU ARE {remaining} BELLS FROM FREEDOM."],
    payoff: ["LOAN CLEARED. INITIATING CELEBRATION PROTOCOL. 🎉 YOUR HOME HAS BEEN EXPANDED."],
    allDone: ["ALL LOANS REPAID. STATUS: DEBT-FREE LEGEND. I HAVE NOTHING LEFT TO OFFER YOU BUT RESPECT."],
    broke: ["INSUFFICIENT FUNDS DETECTED. BEEP. THIS IS AWKWARD FOR BOTH OF US."],
  };

  function fill(line, vars) {
    return line.replace(/\{(\w+)\}/g, (m, k) => (vars && vars[k] !== undefined ? vars[k] : m));
  }

  const dialogue = { LINES, QUEST, BOARD, SHOPKEEPER, BANKER, fill };
  VG.dialogue = dialogue;
  if (typeof module !== "undefined" && module.exports) module.exports = dialogue;
})();
