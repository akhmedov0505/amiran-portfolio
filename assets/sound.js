/* Звук: музыка (файл из data.js → SITE.music) и звуки интерфейса.
   Если mp3 нет — играет фоновый синт-луп «AmirOS Radio». Всё включается кнопками [data-snd]. */
(() => {
const M = (window.SITE || {}).music || {};
const root = document.documentElement;
let ctx, master, an, musicG, sfxG, noiseBuf, el, synth, on = false, mode = M.file ? null : 'synth', raf = 0;
const store = v => { try { if (v === undefined) return localStorage.getItem('arsos-sound'); localStorage.setItem('arsos-sound', v); } catch (e) { return null; } };

function init() {
  if (ctx) return true;
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC) return false;
  ctx = new AC();
  master = ctx.createGain(); master.gain.value = .9;
  an = ctx.createAnalyser(); an.fftSize = 256; an.smoothingTimeConstant = .7;
  master.connect(an); an.connect(ctx.destination);
  musicG = ctx.createGain(); musicG.gain.value = 0; musicG.connect(master);
  sfxG = ctx.createGain(); sfxG.gain.value = .45; sfxG.connect(master);
  noiseBuf = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
  const d = noiseBuf.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  return true;
}
const hz = m => 440 * Math.pow(2, (m - 69) / 12);
function tone(type, f0, f1, t, dur, vol, dest) {
  const o = ctx.createOscillator(), g = ctx.createGain();
  o.type = type; o.frequency.setValueAtTime(f0, t);
  if (f1 && f1 !== f0) o.frequency.exponentialRampToValueAtTime(f1, t + dur);
  g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + .008); g.gain.exponentialRampToValueAtTime(.0001, t + dur);
  o.connect(g); g.connect(dest || sfxG); o.start(t); o.stop(t + dur + .05);
}
function noise(t, dur, vol, type, f0, f1, dest, q) {
  const s = ctx.createBufferSource(), f = ctx.createBiquadFilter(), g = ctx.createGain();
  s.buffer = noiseBuf; f.type = type; f.Q.value = q || 1; f.frequency.setValueAtTime(f0, t);
  if (f1) f.frequency.exponentialRampToValueAtTime(f1, t + dur);
  g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(vol, t + dur * .3); g.gain.exponentialRampToValueAtTime(.0001, t + dur);
  s.connect(f); f.connect(g); g.connect(dest || sfxG); s.start(t); s.stop(t + dur + .05);
}

/* синт-луп: ля минор, 124 удара в минуту */
function makeSynth() {
  const out = ctx.createGain(); out.gain.value = .5; out.connect(musicG);
  const BPM = 124, step = 60 / BPM / 2;
  const dl = ctx.createDelay(1), fb = ctx.createGain(), wet = ctx.createGain();
  dl.delayTime.value = step * 3; fb.gain.value = .3; wet.gain.value = .35;
  dl.connect(fb); fb.connect(dl); dl.connect(wet); wet.connect(out);
  const lp = ctx.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 1400; lp.connect(out);
  const pl = ctx.createGain(); pl.connect(out); pl.connect(dl);
  const prog = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]], arp = [0, 1, 2, 1, 2, 0, 1, 2];
  const pad = (f, t0, dur) => [-7, 7].forEach(c => {
    const o = ctx.createOscillator(), g = ctx.createGain();
    o.type = 'sawtooth'; o.frequency.value = f; o.detune.value = c;
    g.gain.setValueAtTime(.0001, t0); g.gain.exponentialRampToValueAtTime(.03, t0 + .4); g.gain.setValueAtTime(.03, t0 + dur - .3); g.gain.exponentialRampToValueAtTime(.0001, t0 + dur);
    o.connect(g); g.connect(lp); o.start(t0); o.stop(t0 + dur + .05);
  });
  let n = 0, t = ctx.currentTime + .08;
  const sched = () => {
    while (t < ctx.currentTime + .3) {
      const s = n % 8, ch = prog[Math.floor(n / 8) % 4];
      if (s === 0) ch.forEach(m => pad(hz(m), t, step * 8));
      if (s % 2 === 0) tone('sine', 150, 42, t, .28, .5, out);
      else noise(t, .06, .06, 'highpass', 7000, 0, out);
      if (s === 2 || s === 6) noise(t, .16, .1, 'bandpass', 1800, 900, out, .8);
      if (s === 0 || s === 3 || s === 6) tone('sine', hz(ch[0] - 24), 0, t, step * 1.6, .28, out);
      tone('triangle', hz(ch[arp[s]] + 12), 0, t, .22, .1, pl);
      n++; t += step;
    }
  };
  const timer = setInterval(sched, 60); sched();
  return { stop() { clearInterval(timer); out.gain.setTargetAtTime(0, ctx.currentTime, .15); setTimeout(() => out.disconnect(), 1200); } };
}

async function startMusic() {
  if (mode === 'synth') { synth = makeSynth(); return; }
  if (mode === 'file') { try { await el.play(); } catch (e) { toSynth(); } return; }
  try {
    el = new Audio(); el.loop = true; el.preload = 'auto'; el.src = M.file;
    ctx.createMediaElementSource(el).connect(musicG);
    await el.play();
    mode = 'file';
    if (!on) el.pause();
    emit();
  } catch (e) { el = null; toSynth(); }
}
function toSynth() { mode = 'synth'; if (on && !synth) synth = makeSynth(); emit(); }

function start() {
  if (!init()) return;
  ctx.resume();
  on = true; store('1'); root.classList.add('snd-on');
  musicG.gain.cancelScheduledValues(ctx.currentTime); musicG.gain.setTargetAtTime(1, ctx.currentTime, .3);
  startMusic(); emit(); loop();
}
function stop() {
  on = false; store('0'); root.classList.remove('snd-on');
  if (ctx) { musicG.gain.cancelScheduledValues(ctx.currentTime); musicG.gain.setTargetAtTime(0, ctx.currentTime, .12); }
  const s = synth; synth = null;
  setTimeout(() => { s?.stop(); if (!on) el?.pause(); }, 500);
  emit();
}

/* названия трека и состояние кнопок */
function emit() {
  const syn = mode === 'synth';
  document.querySelectorAll('[data-snd]').forEach(b => { b.setAttribute('aria-pressed', on); b.title = on ? 'Выключить звук' : 'Включить звук'; });
  document.querySelectorAll('[data-track]').forEach(e => e.textContent = syn ? 'AmirOS Radio' : (M.title || 'Музыка'));
  document.querySelectorAll('[data-artist]').forEach(e => e.textContent = syn ? 'фоновый синт-луп' : (M.artist || 'нажми ▶, чтобы включить'));
}
const buf = new Uint8Array(128);
function loop() {
  cancelAnimationFrame(raf);
  const bars = [...document.querySelectorAll('[data-snd] .eq i, .viz i')].map(b => { const s = [...b.parentNode.children]; const f = (s.indexOf(b) + .5) / s.length; return [b, Math.floor(Math.pow(f, 1.6) * 56), 1 + f * 2.2]; });
  const tick = () => {
    if (!on) { bars.forEach(([b]) => b.style.removeProperty('--h')); return; }
    an.getByteFrequencyData(buf);
    bars.forEach(([b, k, g]) => b.style.setProperty('--h', (.1 + Math.min(1, Math.pow(buf[k] / 255, 1.4) * g) * .9).toFixed(2)));
    raf = requestAnimationFrame(tick);
  };
  tick();
}

document.addEventListener('click', e => { if (e.target.closest('[data-snd]')) { e.preventDefault(); on ? stop() : start(); } });
/* если в прошлый раз звук был включён — включаем по первому касанию */
if (store() === '1') {
  const f = e => { removeEventListener('pointerdown', f, true); if (!on && !e.target.closest('[data-snd]')) start(); };
  addEventListener('pointerdown', f, true);
}
/* заранее проверяем, лежит ли mp3, чтобы сразу показать правильное название */
if (M.file && location.protocol !== 'file:') fetch(M.file, { method: 'HEAD', cache: 'no-store' }).then(r => { if (!r.ok && !mode) { mode = 'synth'; emit(); } }).catch(() => {});
document.addEventListener('DOMContentLoaded', emit);

const fx = f => (...a) => { if (on && ctx) f(ctx.currentTime, ...a); };
window.SND = {
  get on() { return on; }, get state() { return ctx ? ctx.state : "none"; }, get mode() { return mode; }, start, stop, toggle: () => on ? stop() : start(), refresh: () => { emit(); if (on) loop(); },
  click: fx(t => tone('sine', 1100, 700, t, .05, .1)),
  open: fx(t => { tone('triangle', 520, 0, t, .09, .12); tone('triangle', 780, 0, t + .07, .14, .12); }),
  close: fx(t => tone('triangle', 700, 380, t, .12, .1)),
  pop: fx(t => tone('sine', 600, 250, t, .1, .12)),
  boot: fx(t => { [60, 64, 67, 72, 76].forEach((m, i) => tone('sine', hz(m), 0, t + i * .09, 1.4, .1)); tone('triangle', hz(48), 0, t, 1.6, .08); }),
  whoosh: fx(t => noise(t, 1.3, .22, 'bandpass', 300, 3200, sfxG, 1.2))
};
})();
