"use strict";
/* AgentPets Village — DOM overlay UI: HUD, dialogue box, panels. */
(function () {
  const VG = (window.VG = window.VG || {});
  const items = VG.items, npc = VG.npc, state_ = VG.state;

  let els = {};
  let dialogueState = null; // { lines, idx, typed, speaker, onDone }
  let panelName = null;

  function h(tag, cls, html) {
    const el = document.createElement(tag);
    if (cls) el.className = cls;
    if (html !== undefined) el.innerHTML = html;
    return el;
  }

  function init(root) {
    els.hud = h("div", "hud hidden");
    els.hud.innerHTML =
      '<div class="hud-chip" id="hud-bells">🔔 0</div>' +
      '<div class="hud-chip" id="hud-clock"></div>' +
      '<div class="hud-chip" id="hud-tool"></div>' +
      '<div class="hud-chip hud-quest hidden" id="hud-quest"></div>';
    els.hint = h("div", "hint hidden");
    els.dialogue = h("div", "dialogue hidden");
    els.dialogue.innerHTML =
      '<div class="dialogue-name" id="dlg-name"></div>' +
      '<div class="dialogue-text" id="dlg-text"></div>' +
      '<div class="dialogue-more" id="dlg-more">▼</div>';
    els.panel = h("div", "panel hidden");
    els.toasts = h("div", "toasts");
    els.title = h("div", "title-screen hidden");
    root.appendChild(els.hud);
    root.appendChild(els.hint);
    root.appendChild(els.dialogue);
    root.appendChild(els.panel);
    root.appendChild(els.toasts);
    root.appendChild(els.title);
  }

  // ---- HUD ---------------------------------------------------------------

  function updateHUD(info) {
    els.hud.classList.remove("hidden");
    document.getElementById("hud-bells").textContent = "🔔 " + info.bells.toLocaleString();
    document.getElementById("hud-clock").textContent = info.seasonIcon + " " + info.dateText + " · " + info.clockText;
    document.getElementById("hud-tool").textContent = info.toolText;
    const q = document.getElementById("hud-quest");
    if (info.questText) { q.textContent = info.questText; q.classList.remove("hidden"); }
    else q.classList.add("hidden");
  }

  function setHint(text) {
    if (text) { els.hint.textContent = text; els.hint.classList.remove("hidden"); }
    else els.hint.classList.add("hidden");
  }

  // ---- toasts --------------------------------------------------------------

  function toast(text, big) {
    const t = h("div", "toast" + (big ? " toast-big" : ""), text);
    els.toasts.appendChild(t);
    setTimeout(() => t.classList.add("toast-out"), big ? 3400 : 2200);
    setTimeout(() => t.remove(), big ? 3900 : 2700);
  }

  // ---- dialogue --------------------------------------------------------------

  function openDialogue(speaker, lines, onDone) {
    dialogueState = { lines, idx: 0, typed: 0, speaker, onDone, doneTyping: false };
    els.dialogue.classList.remove("hidden");
    document.getElementById("dlg-name").textContent = speaker;
    typeTick();
  }

  let typeTimer = null;
  function typeTick() {
    if (!dialogueState) return;
    clearTimeout(typeTimer);
    const line = dialogueState.lines[dialogueState.idx];
    dialogueState.typed = Math.min(dialogueState.typed + 1, line.length);
    document.getElementById("dlg-text").textContent = line.slice(0, dialogueState.typed);
    dialogueState.doneTyping = dialogueState.typed >= line.length;
    document.getElementById("dlg-more").style.visibility = dialogueState.doneTyping ? "visible" : "hidden";
    if (!dialogueState.doneTyping) {
      if (dialogueState.typed % 3 === 1 && VG.audio) VG.audio.play("talk");
      typeTimer = setTimeout(typeTick, 18);
    }
  }

  // Returns true while dialogue stays open.
  function advanceDialogue() {
    if (!dialogueState) return false;
    if (!dialogueState.doneTyping) { // fast-forward
      dialogueState.typed = dialogueState.lines[dialogueState.idx].length - 1;
      typeTick();
      return true;
    }
    dialogueState.idx++;
    if (dialogueState.idx >= dialogueState.lines.length) {
      const cb = dialogueState.onDone;
      closeDialogue();
      if (cb) cb();
      return false;
    }
    dialogueState.typed = 0;
    typeTick();
    return true;
  }

  function closeDialogue() {
    clearTimeout(typeTimer);
    dialogueState = null;
    els.dialogue.classList.add("hidden");
  }

  function dialogueOpen() { return !!dialogueState; }

  // ---- panels ----------------------------------------------------------------

  function openPanel(name, contentEl) {
    els.panel.innerHTML = "";
    els.panel.appendChild(contentEl);
    els.panel.classList.remove("hidden");
    panelName = name;
  }
  function closePanel() {
    els.panel.classList.add("hidden");
    els.panel.innerHTML = "";
    panelName = null;
  }
  function currentPanel() { return panelName; }

  function slotLabel(slot) {
    const it = items.get(slot.id);
    const icon = it && it.icon ? it.icon : "❔";
    return icon + (slot.qty > 1 ? '<span class="qty">' + slot.qty + "</span>" : "");
  }

  function renderPockets(gameState, onSlotClick, priceMode) {
    const grid = h("div", "inv-grid");
    for (let i = 0; i < state_.POCKET_SLOTS; i++) {
      const slot = gameState.inventory[i];
      const cell = h("div", "inv-slot" + (slot ? "" : " empty"));
      if (slot) {
        const it = items.get(slot.id);
        cell.innerHTML = slotLabel(slot);
        let tip = it ? it.name : slot.id;
        if (priceMode === "sell") tip += " — sells for " + items.sellPrice(slot.id) + " 🔔";
        cell.title = tip;
        if (onSlotClick) cell.addEventListener("click", () => onSlotClick(i, slot));
      }
      grid.appendChild(cell);
    }
    return grid;
  }

  // Inventory panel. actions: {label, visible(slot), run(index, slot)}
  function openInventory(gameState, actions, refresh) {
    const box = h("div", "panel-box");
    box.appendChild(h("div", "panel-title", "🎒 Pockets <span class='panel-sub'>" + gameState.player.bells.toLocaleString() + " 🔔</span>"));
    let selected = -1;
    const actionRow = h("div", "action-row");
    const grid = renderPockets(gameState, (i, slot) => {
      selected = i;
      actionRow.innerHTML = "";
      const it = items.get(slot.id);
      actionRow.appendChild(h("div", "action-label", (it ? it.name : slot.id)));
      for (const a of actions) {
        if (a.visible && !a.visible(slot)) continue;
        const btn = h("button", "btn", a.label);
        btn.addEventListener("click", () => { a.run(selected, slot); refresh(); });
        actionRow.appendChild(btn);
      }
    });
    box.appendChild(grid);
    box.appendChild(actionRow);
    box.appendChild(h("div", "panel-foot", "Click an item · <b>Esc / I</b> close"));
    openPanel("inventory", box);
  }

  function openShop(gameState, stock, onBuy, onSell, refresh) {
    const box = h("div", "panel-box panel-wide");
    box.appendChild(h("div", "panel-title", "🐗 Boaris's Shop <span class='panel-sub'>" + gameState.player.bells.toLocaleString() + " 🔔</span>"));
    const cols = h("div", "shop-cols");
    const buyCol = h("div", "shop-col");
    buyCol.appendChild(h("div", "shop-head", "For sale"));
    for (const id of stock) {
      const it = items.get(id);
      if (!it) continue;
      const price = items.buyPrice(id);
      const row = h("div", "shop-row");
      row.innerHTML = "<span>" + (it.icon || "📦") + " " + it.name + "</span><span class='price'>" + price + " 🔔</span>";
      row.addEventListener("click", () => { onBuy(id); refresh(); });
      buyCol.appendChild(row);
    }
    const sellCol = h("div", "shop-col");
    sellCol.appendChild(h("div", "shop-head", "Your pockets (click to sell)"));
    sellCol.appendChild(renderPockets(gameState, (i, slot) => { onSell(i, slot); refresh(); }, "sell"));
    cols.appendChild(buyCol);
    cols.appendChild(sellCol);
    box.appendChild(cols);
    box.appendChild(h("div", "panel-foot", "<b>Esc</b> close"));
    openPanel("shop", box);
  }

  function openBank(gameState, onPay, refresh) {
    const box = h("div", "panel-box");
    const remaining = state_.loanRemaining(gameState);
    box.appendChild(h("div", "panel-title", "🤖 B-4NK <span class='panel-sub'>" + gameState.player.bells.toLocaleString() + " 🔔</span>"));
    const body = h("div", "bank-body");
    if (remaining <= 0) {
      body.appendChild(h("p", "", "ALL LOANS REPAID. STATUS: DEBT-FREE LEGEND."));
      body.appendChild(h("p", "", "Your home: <b>" + state_.houseName(gameState) + "</b> 🏡"));
    } else {
      body.appendChild(h("p", "", "Current home: <b>" + state_.houseName(gameState) + "</b>"));
      body.appendChild(h("p", "", "Loan remaining: <b>" + remaining.toLocaleString() + " 🔔</b>"));
      body.appendChild(h("p", "small", "PAY IT OFF TO EXPAND YOUR HOME. BEEP."));
      const row = h("div", "action-row");
      for (const amt of [1000, 10000, remaining]) {
        if (amt > remaining && amt !== remaining) continue;
        const label = amt === remaining ? "Pay all (" + remaining.toLocaleString() + ")" : "Pay " + amt.toLocaleString();
        const btn = h("button", "btn", label);
        btn.addEventListener("click", () => { onPay(amt); refresh(); });
        row.appendChild(btn);
      }
      body.appendChild(row);
    }
    box.appendChild(body);
    box.appendChild(h("div", "panel-foot", "<b>Esc</b> close"));
    openPanel("bank", box);
  }

  function openJournal(gameState) {
    const box = h("div", "panel-box panel-wide");
    box.appendChild(h("div", "panel-title", "📔 Village Journal"));
    const tabs = h("div", "tabs");
    const body = h("div", "journal-body");
    const sections = {
      Fish: () => collectionList(items.FISH, gameState.collections.fish, "🐟"),
      Bugs: () => collectionList(items.BUGS, gameState.collections.bugs, "🦋"),
      Fossils: () => collectionList(items.FOSSILS, gameState.collections.fossils, "🦴"),
      Friends: () => friendList(gameState),
      Stats: () => statsList(gameState),
    };
    let active = "Fish";
    function renderTabs() {
      tabs.innerHTML = "";
      for (const name of Object.keys(sections)) {
        const tab = h("button", "tab" + (name === active ? " tab-active" : ""), name);
        tab.addEventListener("click", () => { active = name; renderTabs(); });
        tabs.appendChild(tab);
      }
      body.innerHTML = "";
      body.appendChild(sections[active]());
    }
    renderTabs();
    box.appendChild(tabs);
    box.appendChild(body);
    box.appendChild(h("div", "panel-foot", "<b>Esc / J</b> close"));
    openPanel("journal", box);
  }

  function collectionList(catalog, found, icon) {
    const wrap = h("div", "coll-grid");
    for (const entry of catalog) {
      const got = found.indexOf(entry.id) !== -1;
      const cell = h("div", "coll-cell" + (got ? " got" : ""));
      cell.innerHTML = got
        ? icon + " " + entry.name + " <span class='price'>" + entry.sell + " 🔔</span>"
        : "❔ ???";
      wrap.appendChild(cell);
    }
    const count = catalog.filter((e) => found.indexOf(e.id) !== -1).length;
    const box = h("div", "");
    box.appendChild(h("div", "coll-count", count + " / " + catalog.length + " discovered"));
    box.appendChild(wrap);
    return box;
  }

  function friendList(gameState) {
    const wrap = h("div", "friend-list");
    for (const v of npc.VILLAGERS) {
      const pts = gameState.friendships[v.id] || 0;
      const tier = npc.friendshipTier(pts);
      const row = h("div", "friend-row");
      row.innerHTML = "<span>" + v.name + " <span class='small'>(" + v.species + ")</span></span>" +
        "<span>" + "♥".repeat(Math.max(tier, 0)) + "<span class='small'> " + npc.TIER_NAMES[tier] + "</span></span>";
      wrap.appendChild(row);
    }
    return wrap;
  }

  function statsList(gameState) {
    const s = gameState.stats;
    const wrap = h("div", "friend-list");
    const rows = [
      ["🐟 Fish caught", s.fishCaught],
      ["🦋 Bugs caught", s.bugsCaught],
      ["🦴 Fossils dug", s.fossilsDug],
      ["🔔 Bells earned", s.bellsEarned.toLocaleString()],
      ["🏡 Home", state_.houseName(gameState)],
    ];
    for (const [k, v] of rows) {
      const row = h("div", "friend-row");
      row.innerHTML = "<span>" + k + "</span><span>" + v + "</span>";
      wrap.appendChild(row);
    }
    return wrap;
  }

  // Furniture placement picker (inside the house)
  function openPlacePicker(gameState, onPick) {
    const box = h("div", "panel-box");
    box.appendChild(h("div", "panel-title", "🪑 Place furniture"));
    const list = h("div", "shop-col");
    let any = false;
    gameState.inventory.forEach((slot, i) => {
      const it = items.get(slot.id);
      if (!it || it.kind !== "furniture") return;
      any = true;
      const row = h("div", "shop-row");
      row.innerHTML = "<span>" + it.icon + " " + it.name + "</span>";
      row.addEventListener("click", () => onPick(i, slot));
      list.appendChild(row);
    });
    if (!any) list.appendChild(h("div", "small", "No furniture in your pockets. Boaris sells some!"));
    box.appendChild(list);
    box.appendChild(h("div", "panel-foot", "<b>Esc</b> cancel"));
    openPanel("place", box);
  }

  // ---- title screen --------------------------------------------------------

  function showTitle(hasSave, onNew, onContinue) {
    els.title.classList.remove("hidden");
    els.title.innerHTML = "";
    const box = h("div", "title-box");
    box.appendChild(h("div", "title-logo", "🍃 AgentPets <b>Village</b>"));
    box.appendChild(h("div", "title-sub", "A tiny life in a pixel village — starring the AgentPets roster"));
    const form = h("div", "title-form");
    const nameIn = h("input", "title-input");
    nameIn.placeholder = "Your name";
    nameIn.maxLength = 12;
    const villageIn = h("input", "title-input");
    villageIn.placeholder = "Village name";
    villageIn.maxLength = 14;
    form.appendChild(nameIn);
    form.appendChild(villageIn);
    const newBtn = h("button", "btn btn-big", "🌱 New Village");
    newBtn.addEventListener("click", () => {
      onNew(nameIn.value.trim() || "Villager", villageIn.value.trim() || "Maple");
    });
    form.appendChild(newBtn);
    if (hasSave) {
      const contBtn = h("button", "btn btn-big btn-primary", "▶ Continue");
      contBtn.addEventListener("click", onContinue);
      form.insertBefore(contBtn, nameIn);
    }
    box.appendChild(form);
    box.appendChild(h("div", "title-help",
      "Move <b>WASD/arrows</b> · interact <b>Space</b> · run <b>Shift</b> · tool <b>Q</b><br>" +
      "pockets <b>I</b> · journal <b>J</b> · mute <b>M</b> · close <b>Esc</b>"));
    els.title.appendChild(box);
  }

  function hideTitle() { els.title.classList.add("hidden"); }

  VG.ui = {
    init, updateHUD, setHint, toast,
    openDialogue, advanceDialogue, closeDialogue, dialogueOpen,
    openInventory, openShop, openBank, openJournal, openPlacePicker,
    closePanel, currentPanel,
    showTitle, hideTitle,
  };
})();
