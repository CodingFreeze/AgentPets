"use strict";
/* AgentPets Village — real-world clock mapped to in-game time, Animal
 * Crossing style: the village lives on your actual clock and calendar. */
(function () {
  const VG = (typeof window !== "undefined" ? (window.VG = window.VG || {}) : (globalThis.VG = globalThis.VG || {}));

  const SEASONS = ["winter", "spring", "summer", "autumn"];

  function seasonOf(month) { // month: 1-12, northern hemisphere
    if (month === 12 || month <= 2) return "winter";
    if (month <= 5) return "spring";
    if (month <= 8) return "summer";
    return "autumn";
  }

  function dayKey(d) {
    const m = String(d.getMonth() + 1).padStart(2, "0");
    const day = String(d.getDate()).padStart(2, "0");
    return d.getFullYear() + "-" + m + "-" + day;
  }

  function snapshot(date) {
    const d = date || new Date();
    const month = d.getMonth() + 1;
    const minuteOfDay = d.getHours() * 60 + d.getMinutes();
    return {
      year: d.getFullYear(),
      month,
      day: d.getDate(),
      hour: d.getHours(),
      minute: d.getMinutes(),
      minuteOfDay,
      dayKey: dayKey(d),
      season: seasonOf(month),
      weekday: d.getDay(),
    };
  }

  // Daylight phase for sky tinting. Returns { name, t } where t is 0..1
  // progress through the phase. Dawn 5:30-7:00, day 7:00-17:30,
  // dusk 17:30-19:30, night otherwise.
  function phase(minuteOfDay) {
    const m = ((minuteOfDay % 1440) + 1440) % 1440;
    const DAWN0 = 330, DAWN1 = 420, DUSK0 = 1050, DUSK1 = 1170;
    if (m >= DAWN0 && m < DAWN1) return { name: "dawn", t: (m - DAWN0) / (DAWN1 - DAWN0) };
    if (m >= DAWN1 && m < DUSK0) return { name: "day", t: (m - DAWN1) / (DUSK0 - DAWN1) };
    if (m >= DUSK0 && m < DUSK1) return { name: "dusk", t: (m - DUSK0) / (DUSK1 - DUSK0) };
    const span = 1440 - DUSK1 + DAWN0;
    const into = m >= DUSK1 ? m - DUSK1 : m + (1440 - DUSK1);
    return { name: "night", t: into / span };
  }

  function isNight(minuteOfDay) {
    const p = phase(minuteOfDay).name;
    return p === "night" || p === "dusk";
  }

  function clock12(hour, minute) {
    const h = hour % 12 === 0 ? 12 : hour % 12;
    return h + ":" + String(minute).padStart(2, "0") + (hour < 12 ? " AM" : " PM");
  }

  const time = { SEASONS, seasonOf, dayKey, snapshot, phase, isNight, clock12 };
  VG.time = time;
  if (typeof module !== "undefined" && module.exports) module.exports = time;
})();
