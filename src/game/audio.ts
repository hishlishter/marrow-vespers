import { rand } from './core';

export type Mood = 'off' | 'title' | 'calm' | 'fight' | 'boss' | 'dawn';
export type Sfx =
  | 'sweep' | 'hit' | 'hurl' | 'wind' | 'slam' | 'toll' | 'crack' | 'hurt' | 'light' | 'snuff' | 'dash' | 'rite'
  | 'gate' | 'open' | 'relic' | 'heal' | 'tick' | 'pick' | 'roar' | 'rise' | 'shot' | 'leap' | 'clear' | 'death'
  | 'claim' | 'urn' | 'whip' | 'sing' | 'stone' | 'charge' | 'heart';

const D3 = 146.83;
const PHRYGIAN = [0, 1, 3, 5, 7, 8, 10, 12, 13];
/** Plainchant fragments as [scale degree, beats]. */
const CHANT: [number, number][][] = [
  [[0, 2], [0, 1], [1, 1], [2, 2], [1, 1], [0, 3]],
  [[2, 1], [3, 1], [4, 2], [3, 1], [2, 1], [1, 1], [0, 3]],
  [[4, 2], [5, 1], [4, 1], [3, 1], [2, 1], [3, 1], [1, 1], [0, 3]],
  [[0, 1], [2, 1], [3, 2], [2, 1], [1, 2], [0, 3]],
  [[4, 1], [4, 1], [5, 1], [6, 2], [5, 1], [4, 1], [3, 1], [4, 3]],
];

interface ToneOpt { type?: OscillatorType; g?: number; to?: number; at?: number; a?: number; wet?: number }
interface HissOpt { f?: number; to?: number; q?: number; type?: BiquadFilterType; g?: number; at?: number; a?: number; wet?: number }

/** Everything is synthesised: no audio files, one long stone reverb. */
export class Sound {
  muted = false;
  private ac: AudioContext | null = null;
  private out!: GainNode;
  private dry!: GainNode;
  private wet!: GainNode;
  private bus!: GainNode;
  private noise!: AudioBuffer;
  private drone: GainNode | null = null;
  private last: Partial<Record<Sfx, number>> = {};
  private mood: Mood = 'off';
  private timer = 0;
  private nextChant = 0;
  private nextBeat = 0;
  private nextBell = 0;
  private beat = 0;

  unlock() {
    if (this.ac) {
      if (this.ac.state === 'suspended') void this.ac.resume();
      return;
    }
    const Ctor = window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!Ctor) return;
    let ac: AudioContext;
    try {
      ac = new Ctor();
    } catch {
      return;
    }
    this.ac = ac;
    const comp = ac.createDynamicsCompressor();
    comp.threshold.value = -15;
    comp.ratio.value = 5;
    comp.connect(ac.destination);
    this.out = ac.createGain();
    this.out.gain.value = this.muted ? 0 : 0.85;
    this.out.connect(comp);
    this.dry = ac.createGain();
    this.dry.connect(this.out);

    const len = Math.floor(ac.sampleRate * 2.8);
    const ir = ac.createBuffer(2, len, ac.sampleRate);
    for (let ch = 0; ch < 2; ch++) {
      const d = ir.getChannelData(ch);
      let lp = 0;
      for (let i = 0; i < len; i++) {
        const t = i / len;
        lp += ((Math.random() * 2 - 1) - lp) * (0.5 - 0.38 * t);
        d[i] = lp * (1 - t) ** 2.6;
      }
    }
    const verb = ac.createConvolver();
    verb.buffer = ir;
    verb.connect(this.out);
    this.wet = ac.createGain();
    this.wet.gain.value = 0.9;
    this.wet.connect(verb);
    this.bus = ac.createGain();
    this.bus.gain.value = 0.5;
    this.bus.connect(this.out);
    this.bus.connect(this.wet);

    this.noise = ac.createBuffer(1, ac.sampleRate, ac.sampleRate);
    const nd = this.noise.getChannelData(0);
    for (let i = 0; i < nd.length; i++) nd[i] = Math.random() * 2 - 1;

    this.startDrone();
    this.timer = window.setInterval(() => this.compose(), 140);
  }

  setMuted(m: boolean) {
    this.muted = m;
    if (this.ac) this.out.gain.setTargetAtTime(m ? 0 : 0.85, this.ac.currentTime, 0.05);
  }

  setMood(m: Mood) {
    if (m === this.mood) return;
    this.mood = m;
    if (!this.ac) return;
    const t = this.ac.currentTime;
    this.beat = 0;
    this.nextBeat = t + 0.1;
    this.drone?.gain.setTargetAtTime({ off: 0, title: 0.16, calm: 0.13, fight: 0.17, boss: 0.22, dawn: 0.08 }[m], t, 0.8);
  }

  suspend(hidden: boolean) {
    if (!this.ac) return;
    if (hidden) void this.ac.suspend();
    else void this.ac.resume();
  }

  dispose() {
    window.clearInterval(this.timer);
    void this.ac?.close();
    this.ac = null;
  }

  private send(n: AudioNode, wet = 0) {
    n.connect(this.dry);
    if (wet && this.ac) {
      const s = this.ac.createGain();
      s.gain.value = wet;
      n.connect(s);
      s.connect(this.wet);
    }
  }

  private tone(f: number, dur: number, o: ToneOpt = {}) {
    const ac = this.ac!;
    const t = ac.currentTime + (o.at ?? 0);
    const os = ac.createOscillator();
    const g = ac.createGain();
    os.type = o.type ?? 'sine';
    os.frequency.setValueAtTime(f, t);
    if (o.to) os.frequency.exponentialRampToValueAtTime(Math.max(1, o.to), t + dur);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime(o.g ?? 0.2, t + (o.a ?? 0.004));
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    os.connect(g);
    this.send(g, o.wet);
    os.start(t);
    os.stop(t + dur + 0.03);
  }

  private hiss(dur: number, o: HissOpt = {}) {
    const ac = this.ac!;
    const t = ac.currentTime + (o.at ?? 0);
    const n = ac.createBufferSource();
    n.buffer = this.noise;
    n.loop = true;
    const f = ac.createBiquadFilter();
    f.type = o.type ?? 'bandpass';
    f.Q.value = o.q ?? 1;
    f.frequency.setValueAtTime(o.f ?? 1000, t);
    if (o.to) f.frequency.exponentialRampToValueAtTime(o.to, t + dur);
    const g = ac.createGain();
    g.gain.setValueAtTime(0.0001, t);
    g.gain.linearRampToValueAtTime((o.g ?? 0.2) * (o.type ? 1 : 2.1), t + (o.a ?? 0.003));
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
    n.connect(f);
    f.connect(g);
    this.send(g, o.wet);
    n.start(t, Math.random() * 0.9);
    n.stop(t + dur + 0.03);
  }

  private bell(f: number, g: number, dur: number, at = 0) {
    const parts: [number, number, number][] = [
      [0.5, 0.6, 1], [1, 1, 0.8], [1.19, 0.55, 0.62], [1.5, 0.3, 0.5], [2, 0.5, 0.42], [2.51, 0.22, 0.3], [3.01, 0.2, 0.22], [4.17, 0.12, 0.14],
    ];
    for (const [r, a, d] of parts) this.tone(f * r, dur * d, { g: g * a * 0.3, wet: 0.7, at, a: 0.002 });
    this.hiss(0.03, { f: f * 6, g: g * 0.25, at });
  }

  /** A few saw voices through vowel formants: close enough to monks in a stairwell. */
  private voice(f: number, dur: number, g: number, at: number, dest: AudioNode) {
    const ac = this.ac!;
    const t = ac.currentTime + at;
    const amp = ac.createGain();
    amp.gain.setValueAtTime(0.0001, t);
    amp.gain.linearRampToValueAtTime(g, t + Math.min(0.35, dur * 0.4));
    amp.gain.setValueAtTime(g, t + dur * 0.7);
    amp.gain.linearRampToValueAtTime(0.0001, t + dur + 0.25);
    for (const [ff, fq, fg] of [[430, 7, 1], [820, 8, 0.55], [2500, 9, 0.12]]) {
      const bp = ac.createBiquadFilter();
      bp.type = 'bandpass';
      bp.frequency.value = ff;
      bp.Q.value = fq;
      const bg = ac.createGain();
      bg.gain.value = fg * 2.2;
      bp.connect(bg);
      bg.connect(amp);
      for (const det of [-7, 6]) {
        const os = ac.createOscillator();
        os.type = 'sawtooth';
        os.frequency.value = f;
        os.detune.value = det + rand(-3, 3);
        os.connect(bp);
        os.start(t);
        os.stop(t + dur + 0.3);
      }
    }
    amp.connect(dest);
  }

  private startDrone() {
    const ac = this.ac!;
    const g = (this.drone = ac.createGain());
    g.gain.value = 0;
    const lp = ac.createBiquadFilter();
    lp.type = 'lowpass';
    lp.frequency.value = 170;
    lp.Q.value = 2;
    const lfo = ac.createOscillator();
    const lg = ac.createGain();
    lfo.frequency.value = 0.07;
    lg.gain.value = 60;
    lfo.connect(lg);
    lg.connect(lp.frequency);
    lfo.start();
    for (const [f, d] of [[36.71, -4], [36.71, 5], [55, 3], [73.42, -6]]) {
      const os = ac.createOscillator();
      os.type = 'sawtooth';
      os.frequency.value = f;
      os.detune.value = d;
      os.connect(lp);
      os.start();
    }
    lp.connect(g);
    g.connect(this.bus);
    const m = this.mood;
    this.mood = 'off';
    this.setMood(m);
  }

  /** Look-ahead scheduler for chant, drums and the distant bell. */
  private compose() {
    const ac = this.ac;
    if (!ac || ac.state !== 'running' || this.mood === 'off') return;
    const now = ac.currentTime;
    const m = this.mood;

    if (now > this.nextChant) {
      const beat = m === 'boss' ? 0.42 : m === 'fight' ? 0.55 : 0.78;
      const phrase = CHANT[Math.floor(Math.random() * CHANT.length)];
      const root = m === 'boss' ? D3 : D3 * 0.75;
      let at = 0.1;
      const gain = { title: 0.07, calm: 0.05, fight: 0.04, boss: 0.075, dawn: 0.08, off: 0 }[m];
      for (const [deg, len] of phrase) {
        const st = m === 'dawn' ? [0, 2, 4, 5, 7, 9, 11, 12, 14][deg] : PHRYGIAN[deg];
        const f = root * 2 ** (st / 12);
        this.voice(f, len * beat, gain, at, this.bus);
        this.voice(f * 0.6674, len * beat, gain * 0.7, at, this.bus);
        at += len * beat;
      }
      this.nextChant = now + at + (m === 'boss' ? 0.4 : m === 'fight' ? 5 : rand(3, 7));
    }

    if ((m === 'title' || m === 'calm' || m === 'dawn') && now > this.nextBell) {
      if (this.nextBell) this.bell(m === 'dawn' ? 196 : 98, 0.1, 5);
      this.nextBell = now + (m === 'dawn' ? 2.4 : rand(11, 19));
    }

    if (m === 'fight' || m === 'boss') {
      const step = 60 / (m === 'boss' ? 106 : 88) / 2;
      const pat = m === 'boss' ? [1, 0, 0.5, 1, 0, 0.7, 0.5, 0.4] : [1, 0, 0, 0.55, 0, 0.8, 0, 0];
      while (this.nextBeat < now + 0.35) {
        const at = Math.max(0, this.nextBeat - now);
        const v = pat[this.beat % 8];
        if (v) {
          this.tone(92, 0.32, { to: 38, g: 0.26 * v, at, wet: 0.25 });
          this.hiss(0.07, { f: 260, g: 0.09 * v, at });
        }
        if (m === 'boss' && this.beat % 2 === 0) {
          const arp = [0, 7, 12, 8, 0, 7, 13, 12][(this.beat >> 1) % 8];
          const f = 73.42 * 2 ** (arp / 12);
          this.tone(f, step * 2.1, { type: 'square', g: 0.035, at, wet: 0.4, a: 0.01 });
          this.tone(f * 2, step * 2.1, { type: 'triangle', g: 0.05, at, wet: 0.4, a: 0.01 });
        }
        this.beat++;
        this.nextBeat += step;
      }
    }
  }

  play(name: Sfx, v = 1) {
    const ac = this.ac;
    if (!ac || this.muted || ac.state !== 'running') return;
    const now = ac.currentTime;
    if (now - (this.last[name] ?? -1) < 0.035) return;
    this.last[name] = now;
    const p = rand(0.94, 1.06);
    switch (name) {
      case 'sweep':
        this.hiss(0.24, { f: 500 * p, to: 1900, q: 1.1, g: 0.26, a: 0.05 });
        for (let i = 0; i < 4; i++) this.tone(2300 * rand(0.8, 1.4), 0.06, { type: 'triangle', g: 0.05, at: i * 0.045 });
        break;
      case 'hurl':
        this.hiss(0.36, { f: 420, to: 2600, q: 1, g: 0.32, a: 0.06, wet: 0.2 });
        for (let i = 0; i < 7; i++) this.tone(2100 * rand(0.8, 1.5), 0.06, { type: 'triangle', g: 0.055, at: i * 0.035 });
        break;
      case 'hit':
        this.tone(310 * p, 0.12, { type: 'triangle', to: 120, g: 0.22 });
        this.tone(1240 * p, 0.16, { type: 'square', g: 0.03, wet: 0.3 });
        this.hiss(0.08, { f: 1500 * p, g: 0.24 });
        break;
      case 'wind':
        this.hiss(0.2, { f: 220, to: 500, q: 2, g: 0.1, a: 0.08 });
        break;
      case 'slam':
        this.tone(118 * p, 0.42, { to: 30, g: 0.55 * v, wet: 0.35 });
        this.tone(64, 0.3, { type: 'triangle', to: 28, g: 0.35 * v });
        this.hiss(0.22, { f: 700, to: 160, g: 0.26 * v, wet: 0.3 });
        break;
      case 'toll':
        this.bell(174 * (1 + 0.12 * v), 0.5 + 0.08 * v, 3.2);
        break;
      case 'crack':
        for (let i = 0; i < 4; i++) this.hiss(0.045, { f: rand(1400, 3600), q: 1.8, g: 0.3, at: i * rand(0.012, 0.03), wet: 0.12 });
        break;
      case 'urn':
        this.hiss(0.14, { f: 2600, q: 0.8, g: 0.3, wet: 0.15 });
        this.tone(640 * p, 0.1, { type: 'triangle', to: 300, g: 0.14 });
        break;
      case 'hurt':
        this.tone(180, 0.34, { type: 'sawtooth', to: 62, g: 0.28, wet: 0.3 });
        this.hiss(0.2, { f: 420, g: 0.34 });
        break;
      case 'light':
        this.hiss(0.32, { f: 900, to: 3200, q: 0.8, g: 0.1, a: 0.05, wet: 0.2 });
        this.tone(880 * p, 0.5, { g: 0.05, wet: 0.5 });
        this.tone(1320 * p, 0.45, { g: 0.03, wet: 0.5, at: 0.05 });
        break;
      case 'snuff':
        this.hiss(0.34, { f: 2400, to: 300, g: 0.13, wet: 0.2 });
        this.tone(220, 0.4, { to: 110, g: 0.07, wet: 0.4 });
        break;
      case 'dash':
        this.hiss(0.24, { f: 1200, to: 340, q: 0.9, g: 0.24, a: 0.02 });
        break;
      case 'rite':
        this.voice(D3, 0.9, 0.2, 0, this.bus);
        this.voice(D3 * 1.0595, 0.9, 0.16, 0, this.bus);
        this.voice(D3 * 1.498, 0.9, 0.16, 0, this.bus);
        this.tone(70, 0.8, { to: 26, g: 0.5, wet: 0.4 });
        this.hiss(0.7, { f: 300, to: 2400, g: 0.22, a: 0.1, wet: 0.4 });
        break;
      case 'gate':
        this.hiss(0.4, { f: 180, g: 0.5, a: 0.05, wet: 0.4 });
        this.tone(74, 0.3, { type: 'triangle', to: 40, g: 0.2 });
        for (let i = 0; i < 6; i++) this.hiss(0.05, { f: rand(900, 2000), q: 2, g: 0.3, at: 0.04 * i, wet: 0.2 });
        break;
      case 'stone':
      case 'open':
        this.hiss(0.6, { f: 130, to: 260, g: 0.3, a: 0.12, wet: 0.3 });
        break;
      case 'relic':
        [0, 3, 7, 12].forEach((s, i) => this.bell(294 * 2 ** (s / 12), 0.16, 2.6, i * 0.11));
        break;
      case 'heal':
        [0, 5, 9].forEach((s, i) => this.tone(440 * 2 ** (s / 12), 0.7, { g: 0.07, at: i * 0.07, wet: 0.5 }));
        break;
      case 'tick':
        this.hiss(0.04, { f: 1800, q: 2, g: 0.2 });
        this.tone(420, 0.06, { type: 'triangle', g: 0.06 });
        break;
      case 'pick':
        this.bell(220, 0.2, 1.6);
        break;
      case 'roar':
        this.tone(92, 1.3, { type: 'sawtooth', to: 40, g: 0.4, a: 0.1, wet: 0.6 });
        this.tone(97, 1.3, { type: 'sawtooth', to: 44, g: 0.3, a: 0.1, wet: 0.6 });
        this.hiss(1.1, { f: 500, to: 180, g: 0.36, a: 0.12, wet: 0.5 });
        break;
      case 'rise':
        this.hiss(0.4, { f: 240, to: 620, g: 0.13, a: 0.14, wet: 0.2 });
        break;
      case 'shot':
        this.hiss(0.12, { f: 2000, to: 700, g: 0.14 });
        this.tone(520 * p, 0.1, { type: 'triangle', to: 240, g: 0.05 });
        break;
      case 'whip':
        this.hiss(0.13, { f: 900, to: 4200, g: 0.26, a: 0.04 });
        this.hiss(0.03, { f: 3000, g: 0.3, at: 0.11 });
        break;
      case 'sing':
        for (const s of [0, 1, 6]) this.voice(D3 * 1.5 * 2 ** (s / 12), 0.7, 0.13, 0, this.bus);
        break;
      case 'leap':
        this.hiss(0.16, { f: 700, to: 1700, g: 0.14 });
        break;
      case 'charge':
        this.tone(58, 0.7, { type: 'sawtooth', to: 90, g: 0.24, a: 0.15 });
        break;
      case 'clear':
        this.bell(196, 0.42, 4.2);
        this.bell(294, 0.18, 3, 0.18);
        break;
      case 'claim':
        this.tone(55, 1.2, { type: 'sawtooth', to: 34, g: 0.4, wet: 0.5 });
        this.voice(D3 * 0.5, 1, 0.24, 0, this.bus);
        this.voice(D3 * 0.53, 1, 0.24, 0, this.bus);
        break;
      case 'heart':
        this.tone(62, 0.16, { to: 40, g: 0.34 });
        this.tone(56, 0.18, { to: 36, g: 0.26, at: 0.2 });
        break;
      case 'death':
        this.bell(98, 0.7, 6);
        this.tone(140, 1.4, { type: 'sawtooth', to: 30, g: 0.26, wet: 0.5 });
        break;
    }
  }
}
