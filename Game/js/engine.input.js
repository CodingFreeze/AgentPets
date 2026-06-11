"use strict";
/* AgentPets Village — keyboard input (browser only). */
(function () {
  const VG = (window.VG = window.VG || {});

  const down = {};
  let presses = []; // edge-triggered key queue, drained each frame

  const CAPTURE = new Set([
    "ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", " ", "Tab",
  ]);

  function onKeyDown(e) {
    if (e.repeat) { if (CAPTURE.has(e.key)) e.preventDefault(); return; }
    down[e.key.length === 1 ? e.key.toLowerCase() : e.key] = true;
    presses.push(e.key.length === 1 ? e.key.toLowerCase() : e.key);
    if (CAPTURE.has(e.key)) e.preventDefault();
    if (VG.input.onAny) VG.input.onAny();
  }
  function onKeyUp(e) {
    down[e.key.length === 1 ? e.key.toLowerCase() : e.key] = false;
  }

  function attach() {
    window.addEventListener("keydown", onKeyDown);
    window.addEventListener("keyup", onKeyUp);
    window.addEventListener("blur", function () {
      for (const k of Object.keys(down)) down[k] = false;
    });
  }

  function axis() {
    let dx = 0, dy = 0;
    if (down["ArrowLeft"] || down["a"]) dx -= 1;
    if (down["ArrowRight"] || down["d"]) dx += 1;
    if (down["ArrowUp"] || down["w"]) dy -= 1;
    if (down["ArrowDown"] || down["s"]) dy += 1;
    return { dx, dy, run: !!(down["Shift"]) };
  }

  function drain() {
    const p = presses;
    presses = [];
    return p;
  }

  VG.input = { attach, axis, drain, down, onAny: null };
})();
