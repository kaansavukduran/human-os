// Parts that change shape or pose while the figure runs. The build draws
// their rest pose with these functions, and the page inlines this file and
// redraws them per frame from the same code, so the two never drift apart.
export function makeParts(k, G, P, D) {
  const at = (p) => k.iso(p, P);
  const V = G.viewOf(P);
  const S = (paths, style) => k.solidSvg(paths, style);
  const K = D.key;
  const rect = (u0, u1, v0, v1) => [[u0, v0], [u1, v0], [u1, v1], [u0, v1]];
  const lerp = (a, b, t) => a + (b - a) * t;
  const ease = (t) => t * t * (3 - 2 * t);

  // The key's pose from three values: flight (0 on the bench, 1 in front of
  // the keyhole), insertion (0 at the keyhole mouth, 1 seated) and turn
  // (0 blade upright, 1 turned a quarter clockwise, as seen from the front).
  function keyPose(flight, insert, turn) {
    const e = ease(Math.min(1, Math.max(0, flight)));
    const lift = Math.sin(Math.PI * e) * K.arc;
    const tip = [
      lerp(K.bench[0], K.mouth[0], e),
      lerp(K.bench[1], K.mouth[1], e) - insert * K.travel,
      lerp(K.bench[2], K.mouth[2], e) + lift,
    ];
    const roll = (Math.PI / 2) * (1 - e) + (Math.PI / 2) * turn;
    return { tip, roll, inLock: e > 0.999 };
  }

  function keySvg(pose, teeth) {
    const { tip, roll, inLock } = pose;
    const A = [0, 1, 0];
    const U = [Math.sin(roll), 0, Math.cos(roll)];
    const W = [Math.cos(roll), 0, -Math.sin(roll)];
    const F = G.frameOf(tip, A, U, W);
    // Inside the plug only what is in front of its face shows.
    const cut = inLock ? Math.max(0, K.plugFace - tip[1]) : 0;
    const out = [];
    const bladeFrom = Math.min(cut, K.blade - 0.01);
    out.push(S(G.prismOf(F, rect(-K.bladeH, K.bladeH, -K.thick, K.thick), bladeFrom, K.blade, P), { tone: "mid" }));
    teeth.forEach((h, i) => {
      const s0 = K.toothAt + i * K.toothPitch;
      const s1 = s0 + K.toothW;
      if (s1 <= cut + 0.05 || h < 0.05) return;
      out.push(S(G.prismOf(F, rect(K.bladeH, K.bladeH + h, -K.thick, K.thick), Math.max(s0, cut), s1, P), { tone: "mid" }));
    });
    out.push(S(G.prismOf(F, rect(-K.shoulder[0], K.shoulder[1], -K.thick - 0.1, K.thick + 0.1), K.blade, K.blade + K.shoulderL, P), { tone: "mid" }));
    const centre = G.pointOf(F, K.bowAt, 0, 0);
    const FB = G.frameOf(centre, W, U, A);
    const face = G.dot3(W, V) >= 0 ? K.bowT / 2 : -K.bowT / 2;
    const holeRing = G.circleOf(FB, face, K.holeR, P, 28);
    out.push(
      S(G.disc(-K.bowT / 2, K.bowT / 2, K.bowR, FB, P, { steps: 48, bevel: 0.25 }), {
        tone: "mid",
        inner: `<path class="pr-hole" d="${holeRing}"/>` + k.lineSvg(holeRing, { tone: "lo" }) + k.lineSvg(G.circleOf(FB, face, K.bowR - 1.2, P, 48), { tone: "faint" }),
      }),
    );
    return out.join("");
  }

  // Ticks on the dial face, in the face's own flat coordinates (x right,
  // y down, units of the world), turned by the page with rotate().
  function dialTicks() {
    const R = D.dial.face;
    let minor = "";
    let major = "";
    for (let i = 0; i < D.dial.count; i++) {
      const a = (i / D.dial.count) * Math.PI * 2;
      const big = i % 5 === 0;
      const r0 = R - (big ? 2.4 : 1.3);
      const d = `M${(Math.sin(a) * r0).toFixed(2)} ${(-Math.cos(a) * r0).toFixed(2)}L${(Math.sin(a) * R).toFixed(2)} ${(-Math.cos(a) * R).toFixed(2)}`;
      if (big) major += d;
      else minor += d;
    }
    return k.lineSvg(minor, { tone: "lo" }) + k.lineSvg(major, { tone: "hi" });
  }

  return { keyPose, keySvg, dialTicks, at };
}
