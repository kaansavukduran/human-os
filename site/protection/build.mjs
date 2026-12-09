// Fig 1 "Verin nasıl korunuyor?" / "How your data is protected".
// node site/protection/build.mjs  ->  site/protection/index.html (TR), en.html (EN)
// The kit in ./kit is vendored from the Anatomy skill (MIT, ./kit/LICENSE).
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import * as k from "./kit/iso-kit.mjs";
import * as G from "./kit/lathe.mjs";
import { makeParts } from "./parts.mjs";
import { STRINGS, TRUTH } from "./model.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const W = 600;
const H = 470;
const AZIMUTH = 57;

// World: x right along the front, y toward the viewer, z up; 1 unit ~ 1 px.
const PLATE = { x: -82, y: -58, w: 166, d: 128, r: 8 };
const PLATE_H = 10;
const FOOT_H = 5;
const PLINTH = { x: -46, y: -36, w: 92, d: 66, r: 3 };
const BODY = { x: -44, y: -34, w: 88, d: 62, r: 4 };
const FRONT = BODY.y + BODY.d; // 28: the front face
const BODY_Z = [6, 100];
const CAP = { x: -46.5, y: -36.5, w: 93, d: 67, r: 3 };
const OPEN = { x0: -36, x1: 36, z0: 12, z1: 46 };
const DRAWER_OUT = 30;
const CASE = { x: -38, y: FRONT, w: 76, d: 8, r: 1.4 };
const CASE_Z = [56, 94];
const CASE_FACE = CASE.y + CASE.d; // 36
const BOLT_X = [-22, 22];
const BOLT_Y = 32.75;
const BOLT_R = 1.8;
const BOLT_LIFT = 9.5;
const KEEPER_TOP = 45;
const DIAL_C = [-19, CASE_FACE, 75];
const KEYHOLE = [27, CASE_FACE, 85.5];
const PLUG_FACE = CASE_FACE + 1.8;
const SLOTS = { x: 1, y: CASE_FACE, w: 32, d: 1, r: 0.8, z0: 57.3, z1: 68.8 };
const SEAL_C = [17, SLOTS.y + SLOTS.d, 59];
const CARDS = 9;

const P = k.fitProjection(
  [...k.boxCorners(PLATE, -PLATE_H - FOOT_H, 0), ...k.boxCorners(CAP, 0, 104)],
  W,
  H,
  { pad: 26, azimuth: AZIMUTH },
);
const V = G.viewOf(P);
const at = (p) => k.iso(p, P);
const S = (paths, style) => k.solidSvg(paths, style);
const L = (d, style) => k.lineSvg(d, style);
const Dots = (points, style) => k.dotsSvg(points, style);
const path3 = (points, closed = false) => k.pathOf(points.map(at), closed);
const box = (x0, y0, z0, x1, y1, z1, style = {}, { steps = 3, bevel = 0, r = 0.5, inner = "" } = {}) =>
  S(k.slabOf({ x: x0, y: y0, w: x1 - x0, d: y1 - y0, r }, z0, z1 - z0, P, steps, bevel), { tone: "mid", ...style, inner });
const byDepth = (points) => [...points].sort((a, b) => k.depthOf([a[0], a[1], 0], P) - k.depthOf([b[0], b[1], 0], P));
const alongY = (c) => G.frameOf(c, [0, 1, 0], [1, 0, 0], [0, 0, 1]);
const f3 = (v) => Math.round(v * 1000) / 1000;
// Maps a flat group (x right, y down, world units) onto the plane through o.
function planeMatrix(o, ex, ey) {
  const p0 = at(o);
  const px = at(G.add3(o, ex));
  const py = at(G.add3(o, ey));
  return `matrix(${f3(px[0] - p0[0])} ${f3(px[1] - p0[1])} ${f3(py[0] - p0[0])} ${f3(py[1] - p0[1])} ${f3(p0[0])} ${f3(p0[1])})`;
}
const frontPlane = (c, s) => planeMatrix([c[0], c[1] + s, c[2]], [1, 0, 0], [0, 0, -1]);
let solids = 0;
const count = (svg) => {
  solids += (svg.match(/class="iso-solid/g) || []).length;
  return svg;
};

const KEY = {
  bench: [64, 27, 1.3],
  mouth: [KEYHOLE[0], PLUG_FACE + 6, KEYHOLE[2]],
  arc: 10,
  blade: 15,
  bladeH: 1.3,
  thick: 0.4,
  toothAt: 2,
  toothPitch: 2.5,
  toothW: 1.5,
  shoulder: [2.1, 2.5],
  shoulderL: 1.4,
  bowAt: 15 + 1.4 + 4.4,
  bowR: 4.8,
  bowT: 1,
  holeR: 1.4,
  plugFace: PLUG_FACE,
};
KEY.travel = KEY.mouth[1] - (PLUG_FACE - KEY.blade + 0.15);
const TEETH = [1.1, 0.4, 1.4, 0.7, 1.2];
const DIAL = { face: 10.4, count: 50 };
const PARTS = makeParts(k, G, P, { key: KEY, dial: DIAL });

// ---- bench -------------------------------------------------------------
function bench() {
  const out = [`<path class="iso-halo" d="${k.haloOf(PLATE, -PLATE_H - FOOT_H, PLATE_H, P)}"/>`];
  for (const [x, y] of byDepth(k.corners(PLATE, 22))) {
    out.push(S(k.cylinder(x, y, 7, -PLATE_H - FOOT_H, 1.6, P, 28), { tone: "lo" }));
    out.push(S(k.cylinder(x, y, 5.4, -PLATE_H - FOOT_H + 1.6, FOOT_H - 1.6, P, 28), { tone: "mid" }));
  }
  out.push(S(k.slabOf(PLATE, -PLATE_H, PLATE_H, P, 8, 1.6), { tone: "mid", inner: L(k.sideSeam(PLATE, -4, P, 8), { tone: "faint" }) }));
  out.push(L(k.planOutline(k.insetPlan(PLATE, 5), 0, P), { tone: "lo" }));
  const screws = k.corners(PLATE, 10);
  out.push(L(screws.map(([x, y]) => k.ring(x, y, 2.2, 0, P, 16)).join(""), { tone: "lo" }));
  out.push(Dots(screws.map(([x, y]) => at([x, y, 0])), { size: 0.5 }));
  // ruler strip along the front edge
  const strip = { x: PLATE.x + 16, y: PLATE.y + PLATE.d - 13, w: PLATE.w - 32, d: 6, r: 1 };
  out.push(S(k.slabOf(strip, 0, 0.6, P, 3), { tone: "lo", crease: "none" }));
  const ticks = k.topTicks(strip.x + 4, strip.x + strip.w - 4, 4, 5, strip.y, 0.6, [1.8, 3.4], P);
  out.push(L(ticks.minor, { tone: "lo" }), L(ticks.major, { tone: "mid" }));
  out.push(Dots([at([strip.x + 2, strip.y + 3, 0.6]), at([strip.x + strip.w - 2, strip.y + 3, 0.6])], { size: 0.45 }));
  // label plate, front left
  const label = { x: -74, y: 38, w: 24, d: 12, r: 1.2 };
  out.push(S(k.slabOf(label, 0, 0.8, P, 3), { tone: "lo", crease: "none" }));
  out.push(L(k.planOutline(k.insetPlan(label, 1.4), 0.8, P, 3), { tone: "faint" }));
  out.push(L([15, 10, 13].map((w, i) => k.lineOnTop([label.x + 3.4, label.y + 3.2 + i * 2.8], [label.x + 3.4 + w, label.y + 3.2 + i * 2.8], 0.8, P)).join(""), { tone: "lo", free: true }));
  out.push(Dots([at([label.x + label.w - 2.4, label.y + 2.4, 0.8]), at([label.x + label.w - 2.4, label.y + label.d - 2.4, 0.8])], { size: 0.45 }));
  // felt pad the recovery key rests on
  const pad = { x: 55, y: 22, w: 18, d: 34, r: 2 };
  out.push(S(k.slabOf(pad, 0, 0.8, P, 4), { tone: "lo", crease: "none" }));
  out.push(L(k.planOutline(k.insetPlan(pad, 1.6), 0.8, P, 4), { tone: "faint" }));
  return count(out.join(""));
}

// ---- cabinet -----------------------------------------------------------
function cabinet() {
  const out = [];
  out.push(`<path class="iso-halo" d="${k.haloOf(PLINTH, 0, 4, P)}" style="opacity:.5"/>`);
  out.push(S(k.slabOf(PLINTH, 0, BODY_Z[0], P, 4, 0.6), { tone: "mid" }));
  out.push(L(k.planOutline(k.insetPlan(PLINTH, 0.9), BODY_Z[0], P, 4), { tone: "faint" }));
  const seams = L(k.sideSeam(BODY, 50, P, 6), { tone: "faint" });
  out.push(S(k.slabOf(BODY, BODY_Z[0], BODY_Z[1] - BODY_Z[0], P, 6, 1), { tone: "mid", inner: seams }));
  // carry handle on the right side
  for (const y of [-21, 7]) out.push(box(BODY.x + BODY.w, y, 77.5, BODY.x + BODY.w + 4, y + 3, 81, {}, { r: 0.5 }));
  out.push(box(BODY.x + BODY.w + 4, -24, 77, BODY.x + BODY.w + 6.6, 13, 81.5, {}, { r: 1.2 }));
  // side rivets along the seam
  out.push(Dots([-26, -10, 6, 20].map((y) => at([BODY.x + BODY.w, y, 47])), { size: 0.45, tone: "mid" }));
  // top cap with screws
  out.push(S(k.slabOf(CAP, BODY_Z[1], 4, P, 4, 0.8), { tone: "mid" }));
  const caps = k.corners(CAP, 6);
  out.push(L(caps.map(([x, y]) => k.ring(x, y, 1.8, BODY_Z[1] + 4, P, 16)).join(""), { tone: "lo" }));
  out.push(Dots(caps.map(([x, y]) => at([x, y, BODY_Z[1] + 4])), { size: 0.5 }));
  out.push(L(k.planOutline(k.insetPlan(CAP, 12), BODY_Z[1] + 4, P, 4), { tone: "faint" }));
  // front-face screws at the four corners of the body front
  const fs = [[-40.5, 9], [40.5, 9], [-40.5, 97], [40.5, 97]];
  out.push(L(fs.map(([x, z]) => G.circleOf(alongY([x, FRONT, z]), 0, 1.4, P, 16)).join(""), { tone: "lo" }));
  out.push(Dots(fs.map(([x, z]) => at([x, FRONT, z])), { size: 0.45 }));
  return count(out.join(""));
}

// The opening the drawer runs in, seen as a dark recess on the front face.
const openPoly = [[OPEN.x0, FRONT, OPEN.z0], [OPEN.x1, FRONT, OPEN.z0], [OPEN.x1, FRONT, OPEN.z1], [OPEN.x0, FRONT, OPEN.z1]];
function recess() {
  const deep = 10;
  const back = openPoly.map(([x, y, z]) => [x, y - deep, z]);
  const quads = [];
  for (let i = 0; i < 4; i++) {
    const j = (i + 1) % 4;
    const a = openPoly[i], b = openPoly[j];
    const mid = [(a[0] + b[0]) / 2, (a[2] + b[2]) / 2];
    const inward = G.unit3([-mid[0], 0, (OPEN.z0 + OPEN.z1) / 2 - mid[1]]);
    if (G.dot3(inward, V) <= 0) continue;
    quads.push(`<path class="iso-shade" data-shade="${Math.min(3, G.toneOf(inward, P))}" d="${path3([a, b, back[j], back[i]], true)}"/>`);
  }
  return `<clipPath id="pr-open"><path d="${path3(openPoly, true)}"/></clipPath><g clip-path="url(#pr-open)"><path class="pr-void" d="${path3(openPoly, true)}"/>${quads.join("")}</g>` + L(path3(openPoly, true), { tone: "lo" });
}

// ---- drawer (built closed; the page slides it along y) ------------------
function drawer() {
  const out = [];
  const D0 = FRONT - 50;
  out.push(box(-34, D0, 13, 34, FRONT, 14.2, { tone: "lo" }));
  out.push(box(-34, D0, 14.2, 34, D0 + 1.6, 38));
  out.push(box(-34, D0 + 1.6, 14.2, -32.4, FRONT, 38));
  // record cards, back to front, each with an index tab
  const cards = [];
  for (let i = 0; i < CARDS; i++) {
    const y = D0 + 5 + i * 4.8;
    const tx = -27 + ((i * 7) % 3) * 17;
    const card = box(-30, y, 14.2, 30, y + 0.9, 33.5, { tone: "hi", lit: true, crease: "lo" }, { r: 0.2, steps: 2 });
    const tab = box(tx, y, 33.5, tx + 11, y + 0.9, 36.5, { tone: "hi", lit: true, crease: "lo" }, { r: 0.3, steps: 2 });
    const tabEdge = k.slabOf({ x: tx, y, w: 11, d: 0.9, r: 0.3 }, 33.5, 3, P, 2).outline;
    cards.push(`<g data-card="${i}">${card}${tab}<path class="pr-seal-glow" d="${tabEdge}" opacity="0"/></g>`);
  }
  out.push(...cards);
  out.push(box(32.4, D0 + 1.6, 14.2, 34, FRONT, 38));
  // front panel with pull, label holder and the two keepers
  out.push(box(-35, FRONT, 13, 35, FRONT + 2.5, 45, {}, { r: 0.6, bevel: 0.5, inner: L(k.sideSeam({ x: -35, y: FRONT, w: 70, d: 2.5, r: 0.6 }, 15.5, P, 3), { tone: "faint" }) }));
  const F = FRONT + 2.5;
  for (const x of [-12, 12]) out.push(box(x - 1.1, F, 26.5, x + 1.1, F + 3, 29.5, {}, { r: 0.4 }));
  out.push(box(-14.5, F + 3, 26, 14.5, F + 5.2, 30, {}, { r: 1, bevel: 0.3 }));
  out.push(box(-8, F, 34.5, 8, F + 0.7, 41, { tone: "mid" }, { r: 0.4 }));
  out.push(box(-6.8, F + 0.7, 35.4, 6.8, F + 0.9, 40.1, { tone: "lo", crease: "none" }, { r: 0.2, steps: 2 }));
  out.push(L([10, 7].map((w, i) => k.segment([-5.6, F + 0.9, 38.6 - i * 1.8], [-5.6 + w, F + 0.9, 38.6 - i * 1.8], P)).join(""), { tone: "lo", free: true }));
  out.push(Dots([at([-7.4, F + 0.7, 37.75]), at([7.4, F + 0.7, 37.75])], { size: 0.4 }));
  for (const x of BOLT_X) {
    out.push(box(x - 3.5, F, 40, x + 3.5, F + 4.5, KEEPER_TOP, {}, { r: 0.8, bevel: 0.4 }));
    const ring = k.ring(x, BOLT_Y, BOLT_R + 0.5, KEEPER_TOP, P, 32);
    out.push(`<path class="pr-hole" d="${ring}"/>` + L(ring, { tone: "lo" }));
    out.push(Dots([at([x - 2.4, F + 2, 42.5]), at([x + 2.4, F + 2, 42.5])], { size: 0.4 }));
  }
  return count(out.join(""));
}
// Seen only through the opening, or in front of the face it slides out of.
function drawerClip() {
  const pts = [];
  for (const x of [OPEN.x0, OPEN.x1]) for (const y of [FRONT, FRONT + DRAWER_OUT + 20]) for (const z of [OPEN.z0, OPEN.z1]) pts.push(at([x, y, z]));
  const hull = G.hullOf(pts);
  return `<clipPath id="pr-drawer"><path d="${k.pathOf(hull, true)}"/></clipPath>`;
}

// ---- bolt work ---------------------------------------------------------
function rails() {
  const out = [];
  for (const x of BOLT_X) {
    out.push(box(x - 3, FRONT, OPEN.z1, x + 3, BOLT_Y - BOLT_R - 0.05, CASE_Z[0], {}, { r: 0.5 }));
    out.push(Dots([at([x - 2.3, BOLT_Y - BOLT_R - 0.05, 48.5]), at([x + 2.3, BOLT_Y - BOLT_R - 0.05, 48.5]), at([x - 2.3, BOLT_Y - BOLT_R - 0.05, 53.5]), at([x + 2.3, BOLT_Y - BOLT_R - 0.05, 53.5])], { size: 0.4 }));
  }
  return count(out.join(""));
}
function bolts() {
  const out = [];
  for (const x of BOLT_X) {
    const seam = L(k.sideArc(x, BOLT_Y, BOLT_R, KEEPER_TOP + 1.2, P, 20), { tone: "lo" });
    out.push(S(k.cylinder(x, BOLT_Y, BOLT_R, KEEPER_TOP, 22, P, 28, 0.3), { tone: "hi", crease: "lo", inner: seam }));
  }
  return count(out.join(""));
}

// ---- lock case and its front ------------------------------------------
function lockCase() {
  const plan = CASE;
  const seam = L(k.sideSeam(plan, CASE_Z[0] + 3, P, 3), { tone: "faint" });
  const out = [S(k.slabOf(plan, CASE_Z[0], CASE_Z[1] - CASE_Z[0], P, 3, 0.8), { tone: "mid", inner: seam })];
  const cs = [[-35, 61.5], [35, 61.5], [-35, 90.5], [35, 90.5]];
  out.push(L(cs.map(([x, z]) => G.circleOf(alongY([x, CASE_FACE, z]), 0, 1.3, P, 16)).join(""), { tone: "lo" }));
  out.push(Dots(cs.map(([x, z]) => at([x, CASE_FACE, z])), { size: 0.45 }));
  return count(out.join(""));
}

function dial() {
  const F = alongY(DIAL_C);
  const out = [];
  out.push(S(G.disc(0, 1.2, 13.4, F, P, { bevel: 0.3 }), { tone: "mid" }));
  out.push(Dots(G.dotsOf(F, 1.2, 12.2, 4, P, { phase: Math.PI / 4, all: true }), { size: 0.45 }));
  // index mark at twelve o'clock, rooted on the escutcheon rim
  out.push(L(path3([[DIAL_C[0], DIAL_C[1] + 1.2, DIAL_C[2] + 11], [DIAL_C[0], DIAL_C[1] + 1.2, DIAL_C[2] + 13.4]]), { tone: "hi" }));
  const ribs = G.ribsOf(F, 1.2, 5.2, DIAL.face, 72, P, { fade: [0.1, 0.55] });
  out.push(S(G.disc(1.2, 5.2, DIAL.face, F, P, { bevel: 0.3 }), { tone: "hi", inner: k.fadedSvg(ribs, { tone: "faint" }) }));
  out.push(`<g transform="${frontPlane(DIAL_C, 5.2)}"><g data-part="dial-ticks">${PARTS.dialTicks()}</g></g>`);
  out.push(S(G.disc(5.2, 8.6, 3.6, F, P, { bevel: 0.3 }), { tone: "hi", inner: L(G.arcOf(F, 6.9, 3.6, P), { tone: "faint" }) }));
  out.push(`<g transform="${frontPlane(DIAL_C, 8.6)}"><g data-part="dial-knob">${L("M0 0L0 -3.4", { tone: "hi" })}<circle class="pr-pin" r=".55"/></g></g>`);
  return count(out.join(""));
}

function slotPlate() {
  const out = [];
  const plan = { x: SLOTS.x, y: SLOTS.y, w: SLOTS.w, d: SLOTS.d, r: SLOTS.r };
  out.push(S(k.slabOf(plan, SLOTS.z0, SLOTS.z1 - SLOTS.z0, P, 3, 0.3), { tone: "hi", crease: "lo" }));
  const y = SLOTS.y + SLOTS.d;
  const face = (x, z) => [x, y, z];
  // two rows: one slot each (passphrase, recovery); the rule lines stand for engraved text
  out.push(L(G.circleOf(alongY(face(5, 65.8)), 0, 1.1, P, 18), { tone: "mid" }));
  out.push(L(path3([face(5, 62.3), face(5, 61.1)]) + G.circleOf(alongY(face(5, 63.2)), 0, 0.9, P, 14), { tone: "mid" }));
  out.push(L(path3([face(8, 65.8), face(24, 65.8)]) + path3([face(8, 62.8), face(20, 62.8)]), { tone: "lo", free: true }));
  // the line under the rows that the MAC is engraved on
  out.push(L(path3([face(SLOTS.x, 60.6), face(SLOTS.x + SLOTS.w, 60.6)]), { tone: "faint" }));
  const screws = [face(3.4, 59), face(30.6, 59)];
  out.push(L(screws.map((p) => G.circleOf(alongY(p), 0, 1, P, 14)).join(""), { tone: "lo" }));
  out.push(Dots(screws.map(at), { size: 0.5, tone: "hi" }));
  // seal wire: left screw -> seal, seal -> right screw (this half is cut when tampered)
  const sag = (a, b) => path3([a, [(a[0] + b[0]) / 2, a[1] + 0.4, (a[2] + b[2]) / 2 - 0.5], b]);
  out.push(L(sag(face(3.4, 59), [SEAL_C[0] - 2, SEAL_C[1] + 0.6, SEAL_C[2]]), { tone: "mid" }));
  out.push(`<g data-part="wire-whole">${L(sag([SEAL_C[0] + 2, SEAL_C[1] + 0.6, SEAL_C[2]], face(30.6, 59)), { tone: "mid" })}</g>`);
  const hang = [27.4, y + 0.5, 55.2];
  out.push(`<g data-part="wire-cut" opacity="0">${L(path3([face(30.6, 59), [29.6, y + 0.3, 56.8], hang]), { tone: "mid" })}${Dots([at(hang)], { size: 0.55, tone: "hi" })}</g>`);
  // lead seal
  const F = alongY(SEAL_C);
  out.push(S(G.disc(0, 1.6, 2.4, F, P, { bevel: 0.2 }), { tone: "hi", crease: "lo" }));
  out.push(`<g transform="${frontPlane(SEAL_C, 1.6)}"><g data-part="stamp"><path class="iso-line" data-tone="lo" d="M0 0L0 -1.5"/><circle class="pr-pin" r=".45"/></g>` +
    `<path class="iso-line" data-tone="lo" d="M-.9 -1.5A1.75 1.75 0 1 0 .9 -1.5"/>` +
    `<g data-part="crack" opacity="0"><path class="iso-line" data-tone="hi" d="M-2.2 -0.9L-0.5 -0.2L0.3 0.6L2.25 0.8"/></g></g>`);
  return count(out.join(""));
}

function keyhole() {
  const F = alongY(KEYHOLE);
  const out = [];
  out.push(S(G.disc(0, 1.2, 6.2, F, P, { bevel: 0.3 }), { tone: "mid" }));
  out.push(Dots([at([KEYHOLE[0], CASE_FACE + 1.2, KEYHOLE[2] + 5]), at([KEYHOLE[0], CASE_FACE + 1.2, KEYHOLE[2] - 5])], { size: 0.45 }));
  out.push(S(G.disc(1.2, 1.8, 3.6, F, P), { tone: "hi", crease: "lo" }));
  out.push(
    `<g transform="${frontPlane(KEYHOLE, 1.8)}"><g data-part="plug">` +
      `<path class="pr-hole" d="M-0.55 -2.6H0.55V2.1H-0.55Z"/><path class="iso-line" data-tone="lo" d="M-0.55 -2.6H0.55V2.1H-0.55Z"/>` +
      `<circle class="pr-pin" cx="0" cy="2.9" r=".35"/></g></g>`,
  );
  return count(out.join(""));
}

// ---- assemble ----------------------------------------------------------
const keyRest = PARTS.keySvg(PARTS.keyPose(0, 0, 0), TEETH);
solids += (keyRest.match(/class="iso-solid/g) || []).length;
const body = [
  bench(),
  cabinet(),
  recess(),
  drawerClip(),
  `<g clip-path="url(#pr-drawer)"><g data-part="drawer">${drawer()}</g></g>`,
  rails(),
  `<g data-part="bolts">${bolts()}</g>`,
  lockCase(),
  `<g data-hit="dial">${dial()}</g>`,
  slotPlate(),
  `<g data-hit="key">${keyhole()}</g>`,
  `<g data-part="key" data-hit="key" class="pr-key">${keyRest}</g>`,
];

const DATA = {
  P,
  key: KEY,
  dial: DIAL,
  teeth: TEETH,
  boltLift: BOLT_LIFT,
  drawerOut: DRAWER_OUT,
  cards: CARDS,
};

const stripExports = (text) => text.replace(/^import .*$/gm, "").replace(/^export /gm, "");
const kitScript = stripExports(readFileSync(join(HERE, "kit", "iso-kit.mjs"), "utf8"));
const latheScript = `const G = (() => {${stripExports(readFileSync(join(HERE, "kit", "lathe.mjs"), "utf8"))}\nreturn { viewOf, frameOf, pointOf, prismOf, disc, circleOf, dot3, hullOf };})();\n`;
const partsScript = stripExports(readFileSync(join(HERE, "parts.mjs"), "utf8"));
const liveSource = readFileSync(join(HERE, "live.js"), "utf8");
const CSS = readFileSync(join(HERE, "protection.css"), "utf8");
// The page inlines the vendored kit, so its MIT notice travels with it.
const kitNotice = `/* The isometric kit below (iso-kit.mjs, lathe.mjs) is from the Anatomy skill.\n${readFileSync(join(HERE, "kit", "LICENSE"), "utf8").replaceAll("*/", "* /").trim()}\n*/\n`;

for (const lang of ["tr", "en"]) {
  const T = STRINGS[lang];
  const svg = k.figureSvg({ width: W, height: H, label: T.label, body });
  const btn = (act, text, extra = "") => `<button type="button" class="pr-btn" data-act="${act}"${extra}>${text}</button>`;
  const controls =
    `<div class="pr-controls" role="group" aria-label="${lang === "tr" ? "Kasa denetimleri" : "Safe controls"}">` +
    btn("dial", T.buttons.dial, ' aria-keyshortcuts="1 D"') +
    btn("key", T.buttons.key, ' aria-keyshortcuts="2 K"') +
    btn("tamper", T.buttons.tamper, ' aria-pressed="false" aria-keyshortcuts="T"') +
    btn("rotate", T.buttons.rotate, ' aria-keyshortcuts="R"') +
    btn("lock", T.buttons.lock, ' aria-keyshortcuts="L Escape"') +
    `</div><p class="pr-detail" data-detail>${T.detail.locked}</p><p class="pr-sr" role="status" aria-live="polite" data-status></p>`;
  const plate = k.plateHtml({
    fig: "Fig 1",
    title: T.figTitle,
    hint: T.hint,
    readout: T.readout.locked,
    keys: T.keys,
    caption: T.caption,
    body: `<div class="iso-stage pr-stage" tabindex="0" role="group" aria-label="${T.stage}">${svg}</div>${controls}`,
  });
  const header = `<header class="pr-head"><p class="pr-lang"><a href="${T.other.href}" hreflang="${T.other.lang}" lang="${T.other.lang}">${T.other.label}</a></p><h1>${T.title}</h1><p class="pr-lead">${T.lead}</p></header>`;
  const footer = `<footer class="pr-foot"><p>${T.footer}</p></footer>`;
  const live = liveSource.replace("__DATA__", JSON.stringify(DATA)).replace("__TEXT__", JSON.stringify({ readout: T.readout, detail: T.detail, buttons: T.buttons }));
  let page = k.pageHtml({ title: T.pageTitle, theme: "dark", body: `<style>${CSS}</style>${header}${plate}${footer}`, script: kitNotice + kitScript + latheScript + partsScript + live, width: 680 });
  page = page.replace('<html lang="en">', `<html lang="${T.lang}">`);
  page = page.replace("<head>", `<head><meta name="color-scheme" content="dark light"><meta name="description" content="${T.title}: ${lang === "tr" ? "Human OS şifreli kasasının etkileşimli şekli" : "an interactive figure of the Human OS encrypted vault"}.">`);
  const name = lang === "tr" ? "index.html" : "en.html";
  writeFileSync(join(HERE, name), page);
  console.log("wrote", name, `${(page.length / 1024).toFixed(0)} KB`);
}
console.log(`${solids} solids (key at rest included) · scale ${G.scaleOf ? G.scaleOf(P).toFixed(3) : ""} · ${TRUTH.slots.length} slots`);
