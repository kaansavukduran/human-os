const D = __DATA__;
const TX = __TEXT__;
const P = D.P;
const PARTS = makeParts({ iso, pathOf, solidSvg, lineSvg, dotsSvg }, G, P, { key: D.key, dial: D.dial });

// Theme: dark by default, light when the system asks for it.
const lightQuery = matchMedia("(prefers-color-scheme: light)");
const applyTheme = () => { document.body.dataset.theme = lightQuery.matches ? "light" : "dark"; };
applyTheme();
if (lightQuery.addEventListener) lightQuery.addEventListener("change", applyTheme);

const stage = document.querySelector(".pr-stage");
const svg = stage.querySelector("svg");
const q = (sel) => svg.querySelector(sel);
const el = {
  ticks: q('[data-part="dial-ticks"]'),
  knob: q('[data-part="dial-knob"]'),
  bolts: q('[data-part="bolts"]'),
  drawer: q('[data-part="drawer"]'),
  key: q('[data-part="key"]'),
  plug: q('[data-part="plug"]'),
  stamp: q('[data-part="stamp"]'),
  crack: q('[data-part="crack"]'),
  whole: q('[data-part="wire-whole"]'),
  cut: q('[data-part="wire-cut"]'),
  cards: [...svg.querySelectorAll("[data-card] .pr-seal-glow")],
};
const readout = document.querySelector("[data-readout]");
const detail = document.querySelector("[data-detail]");
const status = document.querySelector("[data-status]");
const buttons = Object.fromEntries([...document.querySelectorAll("[data-act]")].map((b) => [b.dataset.act, b]));
const still = matchMedia("(prefers-reduced-motion: reduce)");

const smoothstep = (u) => u * u * (3 - 2 * u);
const easeOut = (u) => 1 - Math.pow(1 - u, 3);
let clock = 0;
function tween(x, dur, shape = smoothstep) { return { x, from: x, to: x, t0: 0, dur, shape }; }
function go(v, to, dur = v.dur) {
  v.from = v.x; v.to = to; v.t0 = clock; v.d = dur;
  if (still.matches) { v.x = to; v.from = to; }
  kick();
}
function advance(v) {
  if (v.x === v.to) return false;
  const u = Math.min(1, (clock - v.t0) / (v.d || v.dur));
  v.x = u >= 1 ? v.to : v.from + (v.to - v.from) * v.shape(u);
  return true;
}
const st = {
  dial: tween(0, 0.62),
  bolt: tween(0, 0.45, easeOut),
  drawer: tween(0, 0.9),
  flight: tween(0, 1.25),
  insert: tween(0, 0.6),
  turn: tween(0, 0.5),
  tamper: tween(0, 0.6),
  stamp: tween(0, 0.9),
  plug: tween(0, 1.3),
  teeth: D.teeth.map((h) => tween(h, 0.9)),
  resealAt: -10,
};
const all = () => [st.dial, st.bolt, st.drawer, st.flight, st.insert, st.turn, st.tamper, st.stamp, st.plug, ...st.teeth];

// Logical state: is the vault open, by which slot, is line 1 tampered with.
let open = false;
let tampered = false;
let seed = 7;
const nextTooth = () => { seed = (seed * 16807) % 2147483647; return 0.35 + ((seed % 1000) / 1000) * 1.15; };

// A small clock-driven timeline: actions schedule steps; a new action cancels the rest.
let events = [];
function at(delayMs, fn) {
  if (still.matches) { fn(); return; }
  events.push({ t: clock + delayMs / 1000, fn });
  kick();
}
function begin() { events = []; }

function say(name) {
  const r = TX.readout[name];
  const d = TX.detail[name];
  if (r !== undefined && readout.textContent !== r) readout.textContent = r;
  if (d !== undefined) { detail.textContent = d; status.textContent = d; }
}
function sayReadout(name) { const r = TX.readout[name]; if (r !== undefined) readout.textContent = r; }

// ---- actions -------------------------------------------------------------
function spinDial() {
  go(st.dial, st.dial.x + 288);
  at(700, () => go(st.dial, st.dial.x - 216));
  at(1400, () => go(st.dial, st.dial.x + 108));
  return 2050;
}
function refuse() {
  go(st.bolt, 0.14, 0.18);
  at(240, () => go(st.bolt, 0, 0.35));
  say("refused");
}
function grant(kind) {
  open = true;
  go(st.bolt, 1);
  at(420, () => go(st.drawer, 1));
  say(kind);
}
function useDial() {
  begin();
  if (open) { say("openPass"); return; }
  say("dialing");
  const t = spinDial();
  at(t, () => (tampered ? refuse() : grant("openPass")));
}
function keyHome() { return st.flight.to === 0 && st.flight.x === 0; }
function useKey() {
  begin();
  if (open) { say("openKey"); return; }
  say("keying");
  let t = 0;
  if (st.flight.to !== 1) { go(st.flight, 1); t = 1350; }
  at(t, () => go(st.insert, 1));
  at(t + 700, () => go(st.turn, tampered ? 0.22 : 1, tampered ? 0.3 : 0.5));
  at(t + 1250, () => {
    if (!tampered) { grant("openKey"); return; }
    refuse();
    at(350, () => go(st.turn, 0, 0.35));
    at(800, () => go(st.insert, 0));
    at(1500, () => go(st.flight, 0));
  });
}
// Close the drawer, throw the bolts, bring the key home. Returns the time it takes.
function closeUp() {
  let t = 0;
  if (st.drawer.to !== 0 || st.drawer.x !== 0) { go(st.drawer, 0); t = 950; }
  at(t, () => go(st.bolt, 0));
  t += 500;
  if (!keyHome()) {
    at(t, () => go(st.turn, 0));
    at(t + 550, () => go(st.insert, 0));
    at(t + 1200, () => go(st.flight, 0));
    t += 2500;
  }
  return t;
}
function lock() {
  begin();
  const wasOpen = open;
  open = false;
  sayReadout("locking");
  const t = closeUp();
  at(t, () => { say(wasOpen ? "lock" : "locked"); sayReadout(tampered ? "broken" : "locked"); });
}
function setTamper(on) {
  tampered = on;
  go(st.tamper, on ? 1 : 0);
  buttons.tamper.setAttribute("aria-pressed", String(on));
  buttons.tamper.textContent = on ? TX.buttons.untamper : TX.buttons.tamper;
  say(on ? "tamper" : "untamper");
  sayReadout(on ? "broken" : "locked");
}
function toggleTamper() {
  begin();
  if (tampered) { setTamper(false); return; }
  const wasOpen = open;
  open = false;
  const t = wasOpen || !keyHome() ? closeUp() : 0;
  at(t, () => setTamper(true));
}
function rotate() {
  begin();
  if (tampered) { refuse(); say("rotateRefused"); return; }
  say("dialing");
  const t = spinDial();
  at(t, () => {
    if (!open) { open = true; go(st.bolt, 1); at(420, () => go(st.drawer, 1)); }
    sayReadout("openPass");
  });
  at(t + 1400, () => {
    say("rotating");
    st.resealAt = clock;
    st.teeth.forEach((v) => go(v, nextTooth()));
    go(st.plug, st.plug.to + 360);
    go(st.stamp, st.stamp.to + 137);
  });
  at(t + 1400 + 2400, () => say("rotated"));
}
const ACT = { dial: useDial, key: useKey, tamper: toggleTamper, rotate, lock };

// ---- idle tour -------------------------------------------------------------
const TOUR = [
  [1400, "dial"], [5600, "lock"], [3200, "key"], [6400, "lock"], [5000, "tamper"],
  [2600, "dial"], [4200, "tamper"], [2600, "rotate"], [8200, "lock"], [5200, null],
];
let touring = !still.matches;
let tourIndex = 0;
let tourNext = TOUR[0][0] / 1000;
let quietSince = 0;
let hovering = false;
function act(name, byUser) {
  if (byUser) { touring = false; quietSince = Infinity; }
  ACT[name]();
}
function tourTick() {
  if (touring) {
    if (clock >= tourNext) {
      const name = TOUR[tourIndex][1];
      if (name) act(name, false);
      tourIndex = (tourIndex + 1) % TOUR.length;
      tourNext = clock + TOUR[tourIndex][0] / 1000;
    }
    return true;
  }
  if (still.matches) return false;
  if (quietSince === Infinity && events.length === 0) quietSince = clock;
  if (!hovering && events.length === 0 && clock - quietSince > 3.6) {
    touring = true;
    tourIndex = 0;
    if (tampered) setTamper(false);
    if (open || !keyHome()) lock();
    tourNext = clock + 2.6;
    return true;
  }
  return !hovering;
}

// ---- drawing -------------------------------------------------------------
let keyShape = "";
const glowOf = (age) => (age < 0 ? 0 : smoothstep(Math.min(1, age / 0.1)) * Math.exp(-Math.max(0, age - 0.1) / 0.35));
function draw() {
  el.ticks.setAttribute("transform", `rotate(${st.dial.x.toFixed(2)})`);
  el.knob.setAttribute("transform", `rotate(${st.dial.x.toFixed(2)})`);
  const lift = st.bolt.x * D.boltLift;
  if (lift) el.bolts.setAttribute("transform", translateAlong(P, [0, 0, lift])); else el.bolts.removeAttribute("transform");
  const out = st.drawer.x * D.drawerOut;
  if (out) el.drawer.setAttribute("transform", translateAlong(P, [0, out, 0])); else el.drawer.removeAttribute("transform");
  el.plug.setAttribute("transform", `rotate(${(st.turn.x * 90 + st.plug.x).toFixed(2)})`);
  el.stamp.setAttribute("transform", `rotate(${st.stamp.x.toFixed(2)})`);
  el.crack.setAttribute("opacity", st.tamper.x.toFixed(3));
  el.cut.setAttribute("opacity", st.tamper.x.toFixed(3));
  el.whole.setAttribute("opacity", (1 - st.tamper.x).toFixed(3));
  const teeth = st.teeth.map((v) => v.x);
  const shape = [st.flight.x, st.insert.x, st.turn.x, ...teeth].map((v) => v.toFixed(4)).join(",");
  if (shape !== keyShape) {
    keyShape = shape;
    el.key.innerHTML = PARTS.keySvg(PARTS.keyPose(st.flight.x, st.insert.x, st.turn.x), teeth);
  }
  const age = clock - st.resealAt;
  el.cards.forEach((card, i) => card.setAttribute("opacity", (still.matches ? 0 : glowOf(age - (D.cards - 1 - i) * 0.16)).toFixed(3)));
}

// ---- loop ----------------------------------------------------------------
let frame = 0;
let last = 0;
let visible = false;
function tick(now) {
  const dt = last ? Math.min((now - last) / 1000, 1 / 30) : 1 / 60;
  last = now;
  clock += dt;
  while (events.length) {
    const due = events.filter((e) => e.t <= clock);
    if (!due.length) break;
    events = events.filter((e) => e.t > clock);
    due.sort((a, b) => a.t - b.t).forEach((e) => e.fn());
  }
  let moving = false;
  for (const v of all()) moving = advance(v) || moving;
  const glowing = clock - st.resealAt < 0.16 * D.cards + 2;
  const keepTour = tourTick();
  draw();
  const busy = moving || glowing || events.length > 0 || keepTour;
  frame = visible && busy ? requestAnimationFrame(tick) : 0;
}
function kick() { if (!frame && visible) { last = 0; frame = requestAnimationFrame(tick); } }
new IntersectionObserver((entries) => {
  visible = entries[entries.length - 1].isIntersecting;
  if (visible) kick();
}, { rootMargin: "120px 0px" }).observe(stage);

// ---- input ---------------------------------------------------------------
for (const [name, button] of Object.entries(buttons)) button.addEventListener("click", () => act(name, true));
stage.addEventListener("click", (event) => {
  const hit = event.target.closest("[data-hit]");
  if (hit) act(hit.dataset.hit, true);
});
stage.addEventListener("pointerenter", () => { hovering = true; });
stage.addEventListener("pointerleave", () => { hovering = false; kick(); });
const KEYS = { "1": "dial", d: "dial", "2": "key", k: "key", t: "tamper", r: "rotate", l: "lock", Escape: "lock" };
document.querySelector(".iso-figure").addEventListener("keydown", (event) => {
  if (event.altKey || event.ctrlKey || event.metaKey) return;
  const name = KEYS[event.key.length === 1 ? event.key.toLowerCase() : event.key];
  if (!name) return;
  if (event.target.closest("button") && (event.key === " " || event.key === "Enter")) return;
  event.preventDefault();
  act(name, true);
});
still.addEventListener && still.addEventListener("change", () => { if (still.matches) { touring = false; events.forEach((e) => e.fn()); events = []; for (const v of all()) v.x = v.to; draw(); } });
if (still.matches) touring = false;
say("locked");
status.textContent = "";
draw();
