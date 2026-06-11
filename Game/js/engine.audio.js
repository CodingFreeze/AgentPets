"use strict";
/* AgentPets Village — tiny WebAudio synth for UI blips and jingles.
 * No audio assets; everything is generated. */
(function () {
  const VG = (window.VG = window.VG || {});

  let ctx = null;
  let muted = false;

  function ensure() {
    if (!ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return null;
      ctx = new AC();
    }
    if (ctx.state === "suspended") ctx.resume();
    return ctx;
  }

  function tone(freq, startIn, dur, type, vol) {
    const c = ensure();
    if (!c || muted) return;
    const t0 = c.currentTime + (startIn || 0);
    const osc = c.createOscillator();
    const gain = c.createGain();
    osc.type = type || "square";
    osc.frequency.setValueAtTime(freq, t0);
    gain.gain.setValueAtTime(0, t0);
    gain.gain.linearRampToValueAtTime(vol || 0.08, t0 + 0.01);
    gain.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
    osc.connect(gain).connect(c.destination);
    osc.start(t0);
    osc.stop(t0 + dur + 0.05);
  }

  const sfx = {
    talk:    () => tone(520, 0, 0.06, "square", 0.05),
    step:    () => {},
    pickup:  () => { tone(660, 0, 0.07, "triangle", 0.09); tone(990, 0.07, 0.09, "triangle", 0.09); },
    shake:   () => tone(220, 0, 0.1, "sawtooth", 0.05),
    splash:  () => { tone(300, 0, 0.12, "sine", 0.1); tone(180, 0.05, 0.18, "sine", 0.08); },
    bite:    () => tone(880, 0, 0.09, "square", 0.12),
    catch:   () => { tone(523, 0, 0.1, "triangle", 0.1); tone(659, 0.1, 0.1, "triangle", 0.1); tone(784, 0.2, 0.18, "triangle", 0.1); },
    miss:    () => { tone(330, 0, 0.12, "sawtooth", 0.07); tone(220, 0.12, 0.2, "sawtooth", 0.07); },
    dig:     () => tone(150, 0, 0.1, "sawtooth", 0.09),
    bells:   () => { tone(987, 0, 0.07, "triangle", 0.08); tone(1318, 0.07, 0.12, "triangle", 0.08); },
    buy:     () => { tone(740, 0, 0.08, "square", 0.07); tone(988, 0.08, 0.1, "square", 0.07); },
    error:   () => tone(196, 0, 0.18, "square", 0.08),
    door:    () => { tone(392, 0, 0.08, "triangle", 0.08); tone(294, 0.08, 0.1, "triangle", 0.08); },
    fanfare: () => {
      const notes = [523, 659, 784, 1047];
      notes.forEach((f, i) => tone(f, i * 0.11, 0.14, "triangle", 0.1));
      tone(1319, 0.46, 0.3, "triangle", 0.1);
    },
  };

  VG.audio = {
    play: (name) => { if (sfx[name]) sfx[name](); },
    toggleMute: () => { muted = !muted; return muted; },
    isMuted: () => muted,
    unlock: ensure,
  };
})();
