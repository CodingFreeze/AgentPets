"use strict";
/* AgentPets Village — sprite image loading (browser only). */
(function () {
  const VG = (window.VG = window.VG || {});

  // Which strip to use for standing vs walking, per species.
  // Falls back to the manifest default clip when a file is missing.
  const CLIP_PREFS = {
    idle: ["idle.png", "single.png", "fly.png", "walk.png"],
    walk: ["walk.png", "run.png", "hop.png", "fly.png", "idle.png"],
  };

  const images = {}; // species -> { file -> HTMLImageElement }

  function clipFor(species, want) {
    const data = VG.SPRITES[species];
    if (!data) return null;
    for (const file of CLIP_PREFS[want] || []) {
      if (data.clips[file]) return data.clips[file];
    }
    return data.clips[data.default] || null;
  }

  function load(onProgress, onDone) {
    const jobs = [];
    for (const species of Object.keys(VG.SPRITES)) {
      images[species] = {};
      const wanted = new Set();
      for (const want of Object.keys(CLIP_PREFS)) {
        const clip = clipFor(species, want);
        if (clip) wanted.add(clip.file);
      }
      for (const file of wanted) jobs.push([species, file]);
    }
    let loaded = 0;
    if (jobs.length === 0) { onDone(); return; }
    for (const [species, file] of jobs) {
      const img = new Image();
      img.onload = img.onerror = function () {
        loaded++;
        if (onProgress) onProgress(loaded, jobs.length);
        if (loaded === jobs.length) onDone();
      };
      img.src = "assets/pets/" + species + "/" + file;
      images[species][file] = img;
    }
  }

  function spriteFrame(species, want, timeMs) {
    const data = VG.SPRITES[species];
    const clip = clipFor(species, want);
    if (!data || !clip) return null;
    const img = images[species] && images[species][clip.file];
    if (!img || !img.complete || img.naturalWidth === 0) return null;
    const fi = Math.floor((timeMs / 1000) * clip.fps) % clip.frames;
    return { img, sx: fi * data.frame, sy: 0, size: data.frame };
  }

  VG.assets = { load, spriteFrame, clipFor, images };
})();
