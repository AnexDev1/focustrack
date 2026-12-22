// The soundtrack: every note and effect is made here, so there is nothing to license.
async function makeSound(cues, length) {
  const R = 48000, c = new OfflineAudioContext(2, R * length, R), T = Math.PI * 2;
  const out = new GainNode(c, { gain: .85 }), limit = new DynamicsCompressorNode(c, { threshold: -10, ratio: 12, attack: .003, release: .18 });
  out.connect(limit).connect(c.destination);
  const noise = c.createBuffer(1, R * 3, R), nd = noise.getChannelData(0); let seed = 7;
  const rnd = () => ((seed = (seed * 16807) % 2147483647) / 2147483647) * 2 - 1;
  for (let i = 0; i < nd.length; i++) nd[i] = rnd();
  const ir = c.createBuffer(2, R * 2.6, R);
  for (let k = 0; k < 2; k++) { const d = ir.getChannelData(k); for (let i = 0; i < d.length; i++) d[i] = rnd() * (1 - i / d.length) ** 3.2; }
  const room = new ConvolverNode(c, { buffer: ir }); room.connect(new GainNode(c, { gain: .5 })).connect(out);
  const music = new GainNode(c), duck = new GainNode(c); music.connect(duck).connect(out);
  const hz = (n) => 440 * 2 ** ((n - 69) / 12);
  const env = (t, a, d, v) => { const g = new GainNode(c, { gain: 0 }); g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(v, t + a); g.gain.exponentialRampToValueAtTime(.0001, t + a + d); return g; };
  const osc = (type, f, t, d, to, detune = 0) => { const o = new OscillatorNode(c, { type, frequency: f, detune }); o.connect(to); o.start(t); o.stop(t + d); return o; };
  const hiss = (t, d, type, f, q, to) => { const s = new AudioBufferSourceNode(c, { buffer: noise, loop: true }), b = new BiquadFilterNode(c, { type, frequency: f, Q: q }); s.connect(b).connect(to); s.start(t, (t * 1.37) % 2); s.stop(t + d); return b; };

  const kick = (t, v = .9) => { const g = env(t, .002, .3, v); g.connect(out); const o = osc('sine', 150, t, .4, g); o.frequency.exponentialRampToValueAtTime(45, t + .11);
    duck.gain.setValueAtTime(.35, t); duck.gain.linearRampToValueAtTime(1, t + .3); };
  const clap = (t, v = .32) => { for (const d of [0, .012, .026]) { const g = env(t + d, .001, d ? .16 : .02, v); g.connect(out); g.connect(new GainNode(c, { gain: .25 })).connect(room); hiss(t + d, .25, 'bandpass', 1700, .9, g); } };
  const hat = (t, v = .1) => { const g = env(t, .001, .045, v); g.connect(out); hiss(t, .08, 'highpass', 8500, .7, g); };
  const pluck = (n, t, v = .13) => { const g = env(t, .004, .38, v), f = new BiquadFilterNode(c, { type: 'lowpass', frequency: 3600, Q: 2 }); f.frequency.setValueAtTime(3600, t); f.frequency.exponentialRampToValueAtTime(500, t + .3);
    f.connect(g); g.connect(music); g.connect(new GainNode(c, { gain: .7 })).connect(room); osc('sawtooth', hz(n), t, .5, f, 5); osc('square', hz(n), t, .5, f, -6); };
  const pad = (notes, t, d, v = .045, cut = 1500) => { for (const n of notes) for (const x of [-9, 8]) { const g = new GainNode(c, { gain: 0 }), f = new BiquadFilterNode(c, { type: 'lowpass', frequency: cut });
    g.gain.setValueAtTime(0, t); g.gain.linearRampToValueAtTime(v, t + .25); g.gain.setValueAtTime(v, t + d - .1); g.gain.linearRampToValueAtTime(0, t + d + .35); f.connect(g); g.connect(music); g.connect(new GainNode(c, { gain: .4 })).connect(room); osc('sawtooth', hz(n), t, d + .4, f, x); } };
  const bass = (n, t, d, v = .3) => { const g = env(t, .006, d, v), f = new BiquadFilterNode(c, { type: 'lowpass', frequency: 480 }); f.connect(g).connect(music); osc('sawtooth', hz(n), t, d, f); osc('sine', hz(n), t, d, g); };

  // 0 to 6: a clock, getting faster than you notice.
  for (let t = .5, step = .5; t < 5; t += step) { if (t > 2.2) step = Math.max(.085, step * .93); const g = env(t, .001, .05, .2 + t * .03); g.connect(out); g.connect(new GainNode(c, { gain: .5 })).connect(room); hiss(t, .06, 'bandpass', 2600 + (t * 10 % 2 > 1 ? 700 : 0), 9, g); }
  pad([45, 52, 57], 0, 5.4, .035, 500);
  { const g = new GainNode(c, { gain: 0 }); g.gain.setValueAtTime(0, 2); g.gain.exponentialRampToValueAtTime(.22, 4.95); g.gain.linearRampToValueAtTime(0, 5.02); g.connect(out); const f = hiss(2, 3.1, 'bandpass', 300, 1.4, g); f.frequency.setValueAtTime(300, 2); f.frequency.exponentialRampToValueAtTime(6000, 5);
    const o = osc('sawtooth', 110, 2, 3.05, new GainNode(c, { gain: .05 })); const h = new GainNode(c, { gain: 0 }); h.gain.linearRampToValueAtTime(.0, 2); h.gain.linearRampToValueAtTime(.07, 4.95); h.gain.linearRampToValueAtTime(0, 5.02); o.connect(h).connect(out); o.frequency.exponentialRampToValueAtTime(440, 5); }

  // 6 onwards: two seconds a bar.
  const chords = [[53, 57, 60, 64], [55, 59, 62, 64], [57, 60, 64, 67], [52, 55, 60, 64]], roots = [41, 43, 45, 36], run = [0, 2, 1, 3, 2, 1, 3, 2];
  for (let bar = 0; bar < 17; bar++) {
    const t = 6 + bar * 2, i = bar % 4, quiet = t >= 34 && t < 38, last = t >= 38;
    if (t >= 42) break;
    pad(chords[i], t, 2, quiet ? .05 : .042, quiet ? 900 : t < 9 ? 1100 : 2200);
    if (last && t >= 40) { bass(roots[0] - 0, t, 2, .3); kick(t); continue; }
    for (let k = 0; k < 4; k++) { const b = t + k * .5;
      if (!quiet && t >= 6) kick(b, t < 8 ? .8 : .95);
      if (!quiet && k % 2 && t >= 8) clap(b);
      if (!quiet && t >= 8) { hat(b + .25, .13); hat(b + .125, .05); hat(b + .375, .05); }
      if (!quiet) { bass(roots[i], b + .25, .22); if (k === 3) bass(roots[i] + 12, b + .375, .12, .2); } }
    if (t >= 8) for (let k = 0; k < 8; k++) pluck(chords[i][run[k]] + (k === 3 || k === 6 ? 24 : 12), t + k * .25, quiet ? .07 : .115);
  }
  pad([53, 57, 60, 65, 69], 42 - 2 + 2, .4, .03, 1800);

  const fx = {
    whoosh(t, v) { const g = new GainNode(c, { gain: 0 }); g.gain.setValueAtTime(0, Math.max(0, t - .3)); g.gain.linearRampToValueAtTime(.34 * v, t + .06); g.gain.exponentialRampToValueAtTime(.001, t + .7); g.connect(out); g.connect(room); const f = hiss(Math.max(0, t - .3), 1.1, 'bandpass', 400, .8, g); f.frequency.setValueAtTime(350, Math.max(0, t - .3)); f.frequency.exponentialRampToValueAtTime(4200, t + .1); f.frequency.exponentialRampToValueAtTime(600, t + .7); },
    pop(t, v) { const g = env(t, .003, .14, .3); g.connect(out); g.connect(room); osc('sine', 420 * v, t, .2, g).frequency.exponentialRampToValueAtTime(980 * v, t + .07); },
    tick(t, v) { const g = env(t, .001, .05, .16 * v); g.connect(out); osc('sine', 1300 + v * 500, t, .07, g); },
    hit(t, v) { const g = env(t, .002, .55, .7 * v); g.connect(out); g.connect(room); osc('sine', 110, t, .7, g).frequency.exponentialRampToValueAtTime(42, t + .2); const h = env(t, .001, .1, .25 * v); h.connect(out); h.connect(room); hiss(t, .14, 'lowpass', 1800, .7, h); },
    lock(t) { fx.hit(t, 1.2); for (const [d, f] of [[0, 2300], [.075, 3300]]) { const g = env(t + d, .001, .07, .4); g.connect(out); g.connect(room); hiss(t + d, .1, 'bandpass', f, 6, g); const h = env(t + d, .001, .12, .12); h.connect(out); osc('triangle', f * .7, t + d, .15, h); } },
    key(t) { const g = env(t, .001, .035, .3); g.connect(out); hiss(t, .05, 'bandpass', 2100, 3, g); },
    no(t) { for (const d of [0, .15]) { const g = env(t + d, .004, .13, .2); g.connect(out); osc('square', 165, t + d, .16, new BiquadFilterNode(c, { type: 'lowpass', frequency: 900 })).connect(g); osc('sawtooth', 117, t + d, .15, g); } },
  };
  for (const [t, k, v] of cues) fx[k](t, v);
  out.gain.setValueAtTime(.85, length - 1.2); out.gain.linearRampToValueAtTime(0, length - .05);
  return c.startRendering();
}
