/* 3D-комната: стол, ноутбук с кодом и хозяин за столом. Нужен three.js r128 (UMD). */
(() => {
const $ = s => document.querySelector(s);
const RM = matchMedia('(prefers-reduced-motion: reduce)').matches;
const G = window.gsap, T = window.THREE;
const root = document.documentElement;
const cv = $('#scene');
const W = { pause() {}, exit() {}, enter() { window.OS?.show(); } };
window.WORLD = W;
$('#enter')?.addEventListener('click', () => W.enter());

const hasGL = (() => { try { const c = document.createElement('canvas'); return !!(c.getContext('webgl') || c.getContext('experimental-webgl')); } catch (e) { return false; } })();
if (!T || !cv || !hasGL) { root.classList.add('no3d'); return; }

const mobile = Math.min(innerWidth, innerHeight) < 600;
const renderer = new T.WebGLRenderer({ canvas: cv, antialias: true, alpha: true });
renderer.setPixelRatio(Math.min(devicePixelRatio || 1, mobile ? 1.5 : 2));
const scene = new T.Scene();
const camera = new T.PerspectiveCamera(38, 1, 0.1, 200);
const home = new T.Vector3(), look = new T.Vector3();
camera.position.set(0, 5, 30);

/* свет */
const hemi = new T.HemisphereLight(0xf5e6d9, 0x22201f, 0.6); scene.add(hemi);
const key = new T.DirectionalLight(0xfff1e0, 0.55); key.position.set(4, 7, 5); scene.add(key);
const rim = new T.DirectionalLight(0xf9691c, 0.9); rim.position.set(-6, 3, -2); scene.add(rim);

const world = new T.Group(); scene.add(world);
const M = (color, o = {}) => new T.MeshStandardMaterial({ color, roughness: 0.8, flatShading: true, ...o });
const add = (parent, geo, m, x, y, z) => { const b = new T.Mesh(geo, m); b.position.set(x, y, z); parent.add(b); return b; };
const box = (p, w, h, d, m, x, y, z) => add(p, new T.BoxGeometry(w, h, d), m, x, y, z);
const cyl = (p, r1, r2, h, m, x, y, z, n = 16) => add(p, new T.CylinderGeometry(r1, r2, h, n), m, x, y, z);
const ball = (p, r, m, x, y, z, n = 2) => add(p, new T.IcosahedronGeometry(r, n), m, x, y, z);
/* конечность: цилиндр от точки a до точки b */
const limb = (p, a, b, r, m) => {
  const A = new T.Vector3(...a), B = new T.Vector3(...b), d = B.clone().sub(A);
  const c = cyl(p, r * 0.85, r, d.length(), m, 0, 0, 0, 10);
  c.position.copy(A).addScaledVector(d, 0.5);
  c.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), d.normalize());
  ball(p, r, m, ...a, 1); ball(p, r * 0.85, m, ...b, 1);
  return c;
};
const wood = M(0x8a5a38), woodDark = M(0x5c3a28), dark = M(0x1f1e1d), metal = M(0xc6c1be, { metalness: 0.45, roughness: 0.4 });
const blue = M(0xf55a06), lilac = M(0xfa7b36), white = M(0xf0eee6), skin = M(0xe9b48c), hair = M(0x2a1a14), jeans = M(0x44403f), green = M(0x37b26c), clay = M(0xc8653f);

/* комната */
cyl(world, 3.3, 3.45, 0.22, M(0x282625), 0, -0.11, 0, 48);
cyl(world, 2.1, 2.1, 0.02, M(0x43403e), 0, 0.012, 0.4, 48);
box(world, 5, 3.3, 0.16, M(0x33302f), 0, 1.65, -1.55);
box(world, 0.16, 3.3, 2.4, M(0x2c2a29), -2.5, 1.65, -0.43);
/* окно: погода и время суток меняются сами */
const wc = document.createElement('canvas'); wc.width = 512; wc.height = 424;
const wx = wc.getContext('2d'); const wtex = new T.CanvasTexture(wc);
box(world, 1.34, 1.14, 0.04, white, 1.35, 2.25, -1.46);
add(world, new T.PlaneGeometry(1.22, 1.02), new T.MeshBasicMaterial({ map: wtex }), 1.35, 2.25, -1.43);
box(world, 0.035, 1.02, 0.02, white, 1.35, 2.25, -1.415);
box(world, 1.22, 0.035, 0.02, white, 1.35, 2.25, -1.415);
box(world, 1.46, 0.07, 0.16, white, 1.35, 1.66, -1.4);
/* sky: верх, низ неба; sun/moon: видимость и высота; остальное: сила явления; light: свет в комнате */
const WEATHER = [
  { top: [70, 160, 235], bot: [190, 228, 255], sun: 1, sy: 95, moon: 0, stars: 0, cloud: .35, rain: 0, snow: 0, light: 1 },
  { top: [80, 60, 130], bot: [255, 140, 70], sun: 1, sy: 250, moon: 0, stars: .1, cloud: .5, rain: 0, snow: 0, light: .7 },
  { top: [6, 8, 28], bot: [28, 34, 70], sun: 0, sy: 420, moon: 1, stars: 1, cloud: .1, rain: 0, snow: 0, light: .35 },
  { top: [55, 66, 82], bot: [118, 132, 148], sun: 0, sy: 420, moon: 0, stars: 0, cloud: 1, rain: 1, snow: 0, light: .5 },
  { top: [140, 180, 225], bot: [255, 214, 170], sun: 1, sy: 200, moon: 0, stars: 0, cloud: .4, rain: 0, snow: 0, light: .8 },
  { top: [110, 130, 165], bot: [200, 212, 230], sun: 0, sy: 420, moon: 0, stars: 0, cloud: .8, rain: 0, snow: 1, light: .65 }
];
const STEP = 6, FADE = 1.5;
const rnd = i => { const v = Math.sin(i * 127.1) * 43758.5453; return v - Math.floor(v); };
const mix = (a, b, k) => Array.isArray(a) ? a.map((v, i) => v + (b[i] - v) * k) : a + (b - a) * k;
const rgb = (c, a = 1) => `rgba(${c[0] | 0},${c[1] | 0},${c[2] | 0},${a})`;
let daylight = 1;
const drawWindow = t => {
  t = Math.max(0, t);
  const n = Math.floor(t / STEP), left = STEP - (t % STEP), k = left < FADE ? 1 - left / FADE : 0;
  const A = WEATHER[n % WEATHER.length], B = WEATHER[(n + 1) % WEATHER.length], s = {};
  for (const key in A) s[key] = mix(A[key], B[key], k);
  daylight = s.light;
  const g = wx.createLinearGradient(0, 0, 0, 424); g.addColorStop(0, rgb(s.top)); g.addColorStop(1, rgb(s.bot));
  wx.fillStyle = g; wx.fillRect(0, 0, 512, 424);
  for (let i = 0; i < 70; i++) { wx.fillStyle = `rgba(255,255,255,${s.stars * (.5 + .5 * Math.sin(t * 2 + i))})`; wx.fillRect(rnd(i) * 512, rnd(i + 90) * 250, 3, 3); }
  const disc = (x, y, r, c, a) => { wx.fillStyle = `rgba(${c},${a})`; wx.beginPath(); wx.arc(x, y, r, 0, 7); wx.fill(); };
  if (s.sun > 0) { disc(370, s.sy, 74, '255,200,90', s.sun * .18); disc(370, s.sy, 55, '255,214,110', s.sun * .3); disc(370, s.sy, 38, '255,238,170', s.sun); }
  if (s.moon > 0) { disc(380, 92, 40, '232,236,255', s.moon); disc(368, 82, 9, '190,196,225', s.moon); disc(394, 104, 6, '190,196,225', s.moon); }
  const shade = 255 - s.rain * 120;
  for (let i = 0; i < 6; i++) {
    const x = ((rnd(i + 7) * 700 + t * (10 + i * 3)) % 700) - 90, y = 50 + rnd(i + 3) * 150, a = s.cloud * .85;
    wx.fillStyle = `rgba(${shade},${shade},${shade + 6},${a})`; wx.beginPath();
    [[0, 0, 28], [32, -14, 34], [68, 0, 30], [34, 8, 32]].forEach(([dx, dy, r]) => { wx.moveTo(x + dx + r, y + dy); wx.arc(x + dx, y + dy, r, 0, 7); });
    wx.fill();
  }
  for (let i = 0; i < 9; i++) {
    const bx = i * 60 - 10, bh = 60 + rnd(i + 40) * 90;
    wx.fillStyle = rgb(mix([14, 16, 30], [70, 84, 108], Math.max(0, s.light - .35))); wx.fillRect(bx, 424 - bh, 52, bh);
    for (let r = 0; r < 5; r++) for (let c = 0; c < 3; c++) if (rnd(i * 31 + r * 7 + c) > .55 && 424 - bh + 12 + r * 24 < 410) { wx.fillStyle = `rgba(255,214,120,${1.15 - s.light})`; wx.fillRect(bx + 8 + c * 14, 424 - bh + 12 + r * 24, 7, 11); }
  }
  if (s.snow > 0) { wx.fillStyle = `rgba(255,255,255,${s.snow})`; for (let i = 0; i < 110; i++) { const y = (rnd(i + 5) * 440 + t * (35 + rnd(i) * 30)) % 440; wx.beginPath(); wx.arc((rnd(i + 11) * 512 + Math.sin(t + i) * 14), y, 2 + rnd(i + 2) * 3, 0, 7); wx.fill(); } }
  if (s.rain > 0) { wx.strokeStyle = `rgba(200,220,255,${s.rain * .7})`; wx.lineWidth = 2; wx.beginPath(); for (let i = 0; i < 140; i++) { const y = (rnd(i + 21) * 450 + t * 520) % 450, x = rnd(i + 63) * 540; wx.moveTo(x, y); wx.lineTo(x - 6, y + 20); } wx.stroke(); }
  wtex.needsUpdate = true;
};
/* постер </> и полка с книгами */
const poster = (() => { const c = document.createElement('canvas'); c.width = 256; c.height = 320; const x = c.getContext('2d'); x.fillStyle = '#f55a06'; x.fillRect(0, 0, 256, 320); x.fillStyle = '#fff'; x.font = 'bold 96px Menlo, Consolas, monospace'; x.textAlign = 'center'; x.fillText('</>', 128, 175); x.font = 'bold 30px Menlo, Consolas, monospace'; x.fillText('AMIRAN', 128, 250); return new T.CanvasTexture(c); })();
add(world, new T.PlaneGeometry(0.72, 0.9), new T.MeshBasicMaterial({ map: poster }), -1.55, 2.3, -1.46);
box(world, 1.2, 0.06, 0.24, wood, -0.2, 2.55, -1.35);
[[0xf55a06, 0.3], [0xf0eee6, 0.36], [0xc8653f, 0.26], [0xfa7b36, 0.33], [0x37b26c, 0.29]].forEach(([c, h], i) => box(world, 0.09, h, 0.18, M(c), -0.66 + i * 0.11, 2.58 + h / 2, -1.35));
ball(world, 0.12, lilac, 0.22, 2.7, -1.35, 1);

/* стол */
box(world, 2.9, 0.09, 1.2, wood, 0, 1.0, -0.55);
[[-1.35, -1.05], [1.35, -1.05], [-1.35, -0.05], [1.35, -0.05]].forEach(([x, z]) => box(world, 0.09, 0.96, 0.09, woodDark, x, 0.48, z));
/* лампа */
cyl(world, 0.15, 0.17, 0.04, dark, -1.15, 1.07, -0.85);
limb(world, [-1.15, 1.08, -0.85], [-1.25, 1.55, -0.9], 0.022, metal);
limb(world, [-1.25, 1.55, -0.9], [-0.98, 1.78, -0.75], 0.022, metal);
const shade = add(world, new T.ConeGeometry(0.17, 0.22, 20, 1, true), M(0xffc857, { side: T.DoubleSide, emissive: 0x805a10 }), -0.93, 1.74, -0.72); shade.rotation.z = 0.35;
const lamp = new T.PointLight(0xffc877, 0.9, 3.2); lamp.position.set(-0.9, 1.6, -0.65); world.add(lamp);
/* кружка и цветок */
cyl(world, 0.085, 0.075, 0.18, blue, 0.95, 1.14, -0.35);
add(world, new T.TorusGeometry(0.05, 0.015, 8, 16), blue, 1.045, 1.14, -0.35);
cyl(world, 0.13, 0.1, 0.2, clay, 1.18, 1.15, -0.85, 8);
for (let i = 0; i < 7; i++) { const a = i * 0.9, l = add(world, new T.ConeGeometry(0.06, 0.4, 4), green, 1.18 + Math.sin(a) * 0.06, 1.42, -0.85 + Math.cos(a) * 0.06); l.rotation.set(Math.cos(a) * 0.45, a, -Math.sin(a) * 0.45); }

/* ноутбук */
const pc = new T.Group(); pc.position.set(0.05, 1.045, -0.5); world.add(pc);
const base = box(pc, 1.18, 0.05, 0.76, metal, 0, 0.025, 0.1);
box(pc, 1.04, 0.006, 0.38, dark, 0, 0.053, 0.02);
for (let r = 0; r < 4; r++) for (let k = 0; k < 13; k++) box(pc, 0.062, 0.01, 0.062, M(0x3b3836), -0.468 + k * 0.078, 0.058, -0.105 + r * 0.082);
box(pc, 0.32, 0.006, 0.18, M(0xaaa4a0), 0, 0.053, 0.35);
const lid = new T.Group(); lid.position.set(0, 0.05, -0.28); lid.rotation.x = -0.16; pc.add(lid);
const body = box(lid, 1.18, 0.78, 0.035, metal, 0, 0.39, 0);
box(lid, 1.14, 0.74, 0.008, dark, 0, 0.39, 0.02);

/* экран с кодом */
const sc = document.createElement('canvas'); sc.width = 768; sc.height = 480;
const sx = sc.getContext('2d');
const stex = new T.CanvasTexture(sc);
stex.anisotropy = renderer.capabilities.getMaxAnisotropy();
const screen = add(lid, new T.PlaneGeometry(1.1, 0.69), new T.MeshBasicMaterial({ map: stex }), 0, 0.395, 0.027);
const glow = new T.PointLight(0xfa8140, 1.1, 2.6); glow.position.set(0, 0.45, 0.45); pc.add(glow);
const K = '#fa7b36', V = '#fa7d3a', S = '#c3e88d', P = '#f3dfce', C = '#887f79';
const CODE = [
  [[C, '// портфолио Амирана']],
  [[K, 'const '], [V, 'author'], [P, ' = '], [S, "'Амиран Ахмедов'"], [P, ';']],
  [[K, 'const '], [V, 'projects'], [P, ' = [']],
  [[S, "  'Гонка в Кубоград'"], [P, ',']],
  [[S, "  'Подумай!'"], [P, ',']],
  [[S, "  'BracketHub'"], [P, ',']],
  [[P, '];']],
  [[K, 'function '], [V, 'open'], [P, '() {']],
  [[P, '  '], [V, 'AmirOS'], [P, '.show(projects);']],
  [[P, '}']]
];
const TOTAL = CODE.reduce((n, l) => n + l.reduce((m, s) => m + s[1].length, 0) + 1, 0);
let hover = false;
const drawScreen = t => {
  sx.fillStyle = hover ? '#302e2c' : '#1a1918'; sx.fillRect(0, 0, 768, 480);
  sx.fillStyle = '#2d2b29'; sx.fillRect(0, 0, 768, 44);
  ['#ff5f57', '#febc2e', '#28c840'].forEach((c, i) => { sx.fillStyle = c; sx.beginPath(); sx.arc(24 + i * 26, 22, 8, 0, 7); sx.fill(); });
  sx.font = '22px Menlo, Consolas, monospace'; sx.fillStyle = '#b6b0ac'; sx.fillText('portfolio.js', 120, 30);
  let left = RM ? TOTAL : Math.floor(t * 34) % (TOTAL + 140), cx = 62, cy = 84;
  sx.font = 'bold 26px Menlo, Consolas, monospace';
  for (let i = 0; i < CODE.length && left > 0; i++) {
    cx = 62; cy = 84 + i * 35;
    sx.fillStyle = '#67605b'; sx.fillText(String(i + 1).padStart(2, ' '), 10, cy);
    for (const [c, s] of CODE[i]) { const part = s.slice(0, left); left -= part.length; sx.fillStyle = c; sx.fillText(part, cx, cy); cx += sx.measureText(part).width; if (left <= 0) break; }
    left -= 1;
  }
  if (Math.floor(t * 2) % 2) { sx.fillStyle = '#fff'; sx.fillRect(cx + 3, cy - 22, 12, 27); }
  sx.fillStyle = '#f55a06'; sx.fillRect(0, 432, 768, 48);
  sx.fillStyle = '#fff'; sx.textAlign = 'center'; sx.fillText('Нажми, чтобы войти', 384, 465); sx.textAlign = 'left';
  stex.needsUpdate = true;
};

/* стул */
const me = new T.Group(); me.position.x = -0.2; world.add(me);
const chair = M(0x403c3b);
box(me, 0.66, 0.09, 0.62, chair, 0, 0.56, 0.62);
box(me, 0.54, 0.4, 0.07, chair, 0, 0.9, 0.95);
limb(me, [0, 0.55, 0.9], [0, 0.75, 0.96], 0.04, dark);
cyl(me, 0.045, 0.045, 0.46, metal, 0, 0.3, 0.62);
for (let i = 0; i < 5; i++) { const a = i / 5 * Math.PI * 2; limb(me, [0, 0.1, 0.62], [Math.sin(a) * 0.34, 0.06, 0.62 + Math.cos(a) * 0.34], 0.035, dark); }

/* я за столом */
const smooth = (color, o = {}) => new T.MeshStandardMaterial({ color, roughness: 0.82, ...o });
const hoodie = smooth(0xf55a06), hoodieDark = smooth(0xf55a06, { roughness: 1 }), pants = smooth(0x44403f), flesh = smooth(0xe2a47e, { roughness: 0.6 });
hoodieDark.color.multiplyScalar(0.72);
const hairM = smooth(0x24150f, { roughness: 0.55 }), hairL = smooth(0x3a2417, { roughness: 0.5 }), lip = smooth(0xb86a5c), black = smooth(0x14141a, { roughness: 0.35, metalness: 0.3 }), leather = smooth(0x202028, { roughness: 0.55 }), steel = smooth(0xc4c6d0, { roughness: 0.3, metalness: 0.8 }), shoe = smooth(0xf2f0ea, { roughness: 0.5 }), sole = smooth(0xbdb9ae);
const ell = (p, r, m, x, y, z, sx_, sy_, sz_) => { const b = add(p, new T.SphereGeometry(r, 24, 18), m, x, y, z); b.scale.set(sx_, sy_, sz_); return b; };
/* плавная конечность: сужающийся отрезок с круглыми суставами */
const seg = (p, a, b, r1, r2, m) => {
  const A = new T.Vector3(...a), B = new T.Vector3(...b), d = B.clone().sub(A);
  const c = add(p, new T.CylinderGeometry(r2, r1, d.length(), 18, 1, true), m, 0, 0, 0);
  c.position.copy(A).addScaledVector(d, 0.5);
  c.quaternion.setFromUnitVectors(new T.Vector3(0, 1, 0), d.normalize());
  ell(p, r1, m, ...a, 1, 1, 1); ell(p, r2, m, ...b, 1, 1, 1);
  return c;
};
const torso = new T.Group(); me.add(torso);
/* толстовка: корпус, плечи, капюшон, низ */
const chest = add(torso, new T.LatheGeometry([[0.001, 0], [0.19, 0], [0.205, 0.05], [0.19, 0.18], [0.215, 0.36], [0.23, 0.47], [0.19, 0.57], [0.09, 0.63], [0.001, 0.64]].map(([x, y]) => new T.Vector2(x, y)), 28), hoodie, 0, 0.64, 0.66);
chest.scale.z = 0.72; chest.rotation.x = -0.12;
[-1, 1].forEach(s => ell(torso, 0.092, hoodie, s * 0.15, 1.165, 0.6, 1.15, 0.85, 0.95));
ell(torso, 0.13, hoodieDark, 0, 1.18, 0.73, 1.15, 0.85, 0.5);
const collar = add(torso, new T.TorusGeometry(0.095, 0.033, 12, 28), hoodie, 0, 1.265, 0.575); collar.rotation.x = Math.PI / 2 - 0.15;
const hem = add(torso, new T.TorusGeometry(0.19, 0.022, 10, 32), hoodieDark, 0, 0.67, 0.66); hem.rotation.x = Math.PI / 2; hem.scale.y = 0.72;
/* голова */
seg(torso, [0, 1.25, 0.575], [0, 1.36, 0.555], 0.062, 0.058, flesh);
const headG = new T.Group(); headG.position.set(0, 1.48, 0.545); torso.add(headG);
ell(headG, 0.168, flesh, 0, 0, 0, 0.96, 1.1, 1.02);
ell(headG, 0.11, flesh, 0, -0.085, -0.045, 1.05, 0.8, 1.05);
[-1, 1].forEach(s => {
  ell(headG, 0.038, flesh, s * 0.163, -0.025, 0.012, 0.45, 1.15, 0.8);
  ell(headG, 0.026, smooth(0xffffff), s * 0.058, 0.004, -0.158, 1.2, 0.75, 0.5);
  ell(headG, 0.013, black, s * 0.058, 0.004, -0.171, 1, 1, 0.6);
  seg(headG, [s * 0.028, 0.042, -0.168], [s * 0.092, 0.047, -0.153], 0.007, 0.005, hairM);
});
seg(headG, [0, 0.01, -0.17], [0, -0.035, -0.19], 0.012, 0.018, flesh);
seg(headG, [-0.03, -0.085, -0.158], [0.03, -0.085, -0.158], 0.007, 0.007, lip);
/* причёска: основа и много прядей */
const cap = add(headG, new T.SphereGeometry(0.178, 32, 24, 0, Math.PI * 2, 0, Math.PI * 0.6), hairM, 0, 0.012, 0.012);
cap.rotation.x = 0.42; cap.scale.set(1, 1.08, 1.04);
const strand = new T.ConeGeometry(0.02, 0.095, 6);
const up = new T.Vector3(0, 1, 0), tilt = new T.Quaternion().setFromAxisAngle(new T.Vector3(1, 0, 0), 0.42);
for (let i = 0; i < 420; i++) {
  const f = (i + 0.5) / 420, th = Math.acos(1 - f * 1.3), ph = i * 2.39996;
  const nrm = new T.Vector3(Math.sin(th) * Math.cos(ph), Math.cos(th), Math.sin(th) * Math.sin(ph)).applyQuaternion(tilt);
  const flow = new T.Vector3(0.25, -0.35, -1); flow.addScaledVector(nrm, -flow.dot(nrm)).normalize();
  const h = add(headG, strand, i % 5 ? hairM : hairL, nrm.x * 0.181, 0.012 + nrm.y * 0.193, 0.012 + nrm.z * 0.187);
  h.quaternion.setFromUnitVectors(up, flow.addScaledVector(nrm, 0.22 + rnd(i) * 0.2).normalize());
  h.scale.set(1, 0.7 + rnd(i + 5) * 0.6, 0.6);
}
for (let i = 0; i < 9; i++) { const x = -0.1 + i * 0.025; seg(headG, [x, 0.165, -0.09], [x + 0.035, 0.095 + rnd(i) * 0.025, -0.172], 0.017, 0.004, i % 3 ? hairM : hairL); }
/* наушники: дуга с мягкой накладкой, раздвижные дужки, чашки с амбушюрами */
const band = add(headG, new T.TorusGeometry(0.228, 0.016, 12, 48, Math.PI), black, 0, 0.012, 0.01);
const pad = add(headG, new T.TorusGeometry(0.217, 0.022, 12, 32, Math.PI * 0.5), leather, 0, 0.012, 0.01); pad.rotation.z = Math.PI * 0.25;
[-1, 1].forEach(s => {
  seg(headG, [s * 0.228, 0.015, 0.01], [s * 0.222, -0.045, 0.01], 0.011, 0.011, steel);
  const cush = add(headG, new T.TorusGeometry(0.052, 0.024, 14, 30), leather, s * 0.19, -0.035, 0.01); cush.rotation.y = Math.PI / 2; cush.scale.y = 1.2;
  const cup = add(headG, new T.CylinderGeometry(0.064, 0.074, 0.05, 30), black, s * 0.224, -0.035, 0.01); cup.rotation.z = s * Math.PI / 2; cup.scale.z = 1.18;
  const ring = add(headG, new T.TorusGeometry(0.045, 0.005, 8, 30), steel, s * 0.251, -0.035, 0.01); ring.rotation.y = Math.PI / 2; ring.scale.y = 1.18;
});
/* руки с пальцами */
const fingers = [];
[-1, 1].forEach(s => {
  const wx_ = 0.25 + s * 0.17;
  seg(torso, [s * 0.215, 1.18, 0.6], [s * 0.325, 0.99, 0.37], 0.066, 0.053, hoodie);
  seg(torso, [s * 0.325, 0.99, 0.37], [wx_, 1.152, -0.13], 0.053, 0.038, hoodie);
  seg(torso, [wx_ + s * 0.004, 1.147, -0.11], [wx_, 1.155, -0.15], 0.047, 0.045, hoodieDark);
  seg(torso, [wx_, 1.154, -0.15], [wx_, 1.153, -0.195], 0.029, 0.033, flesh);
  ell(torso, 0.042, flesh, wx_, 1.153, -0.22, 1.05, 0.48, 1.2);
  [-0.03, -0.01, 0.01, 0.03].forEach((dx, i) => {
    const len = [0.9, 1.05, 1, 0.82][s > 0 ? i : 3 - i];
    const f = new T.Group(); f.position.set(wx_ + dx, 1.155, -0.247); torso.add(f);
    seg(f, [0, 0, 0], [dx * 0.12, 0.004, -0.04 * len], 0.0105, 0.0095, flesh);
    seg(f, [dx * 0.12, 0.004, -0.04 * len], [dx * 0.2, -0.032, -0.064 * len], 0.0095, 0.008, flesh);
    fingers.push(f);
  });
  seg(torso, [wx_ - s * 0.028, 1.148, -0.2], [wx_ - s * 0.062, 1.135, -0.237], 0.016, 0.012, flesh);
  seg(torso, [wx_ - s * 0.062, 1.135, -0.237], [wx_ - s * 0.068, 1.12, -0.27], 0.012, 0.009, flesh);
});
/* ноги и кроссовки */
ell(me, 0.17, pants, 0, 0.66, 0.64, 1.1, 0.62, 0.85);
[-1, 1].forEach(s => {
  seg(me, [s * 0.11, 0.665, 0.6], [s * 0.16, 0.66, 0.12], 0.098, 0.072, pants);
  seg(me, [s * 0.16, 0.66, 0.12], [s * 0.165, 0.2, 0.075], 0.072, 0.052, pants);
  seg(me, [s * 0.165, 0.2, 0.075], [s * 0.165, 0.11, 0.07], 0.036, 0.036, white);
  const x = s * 0.165;
  ell(me, 0.08, sole, x, 0.04, -0.005, 0.95, 0.32, 1.85);
  ell(me, 0.076, shoe, x, 0.072, -0.005, 0.92, 0.6, 1.78);
  ell(me, 0.062, shoe, x, 0.105, 0.05, 1, 0.85, 1.05);
  const col_ = add(me, new T.TorusGeometry(0.042, 0.012, 8, 24), sole, x, 0.143, 0.065); col_.rotation.x = Math.PI / 2;
  for (let i = 0; i < 4; i++) seg(me, [x - 0.028, 0.121 - i * 0.006, 0.0 - i * 0.026], [x + 0.028, 0.121 - i * 0.006, -0.013 - i * 0.026], 0.0045, 0.0045, sole);
});

/* значки */
const sprite = (draw, s) => {
  const c2 = document.createElement('canvas'); c2.width = c2.height = 256; draw(c2.getContext('2d'));
  const sp = new T.Sprite(new T.SpriteMaterial({ map: new T.CanvasTexture(c2), transparent: true, depthWrite: false })); sp.scale.setScalar(s); return sp;
};
const bubble = (ctx, bg, fg, txt) => {
  ctx.fillStyle = bg; ctx.beginPath(); ctx.moveTo(40, 40); ctx.arcTo(216, 40, 216, 180, 40); ctx.arcTo(216, 180, 40, 180, 40);
  ctx.lineTo(90, 180); ctx.lineTo(60, 222); ctx.lineTo(66, 180); ctx.arcTo(40, 180, 40, 40, 40); ctx.arcTo(40, 40, 216, 40, 40); ctx.fill();
  ctx.fillStyle = fg; ctx.font = 'bold 72px Menlo, Consolas, monospace'; ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText(txt, 128, 112);
};
const floats = [
  [sprite(x => bubble(x, '#ffffff', '#f55a06', '{ }'), 0.55), -1.9, 1.55, -0.2],
  [sprite(x => bubble(x, '#f55a06', '#ffffff', '</>'), 0.5), 2.2, 1.6, -0.4]
];
floats.forEach(([sp, x, y, z]) => { sp.position.set(x, y, z); world.add(sp); });

/* звёзды */
{
  const n = mobile ? 900 : 1800, p = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) { const r = 25 + Math.random() * 35, th = Math.random() * Math.PI * 2, ph = Math.acos(2 * Math.random() - 1); p[i * 3] = r * Math.sin(ph) * Math.cos(th); p[i * 3 + 1] = r * Math.cos(ph); p[i * 3 + 2] = r * Math.sin(ph) * Math.sin(th); }
  const g = new T.BufferGeometry(); g.setAttribute('position', new T.BufferAttribute(p, 3));
  var stars = new T.Points(g, new T.PointsMaterial({ color: 0xffffff, size: 0.13, transparent: true, opacity: 0.85, depthWrite: false }));
  scene.add(stars);
}

/* размеры и камера: вид из-за правого плеча */
const DIR = new T.Vector3(0.6, 0.36, 0.72).normalize(), side = new T.Vector3(0.768, 0, -0.64);
const resize = () => {
  const w = innerWidth, h = innerHeight, por = h > w * 1.1, wide = w / h > 1.25;
  renderer.setSize(w, h, false);
  camera.aspect = w / h; camera.fov = por ? 46 : 36; camera.updateProjectionMatrix();
  const dist = por ? Math.max(9, 5.4 / camera.aspect) : wide ? 7.5 : 9;
  look.set(0, por ? -0.55 : 1.15, -0.4);
  if (wide) look.addScaledVector(side, -1.45);
  home.copy(look).addScaledVector(DIR, dist);
};
resize();
addEventListener('resize', resize);

/* взаимодействие */
let mode = 'intro', running = true, mx = 0, my = 0, rotY = 0, velY = 0, drag = null, t0 = performance.now();
const ray = new T.Raycaster(), ptr = new T.Vector2(), hint = $('#hint');
const targets = [body, screen];
const hit = e => { ptr.set(e.clientX / innerWidth * 2 - 1, -(e.clientY / innerHeight) * 2 + 1); ray.setFromCamera(ptr, camera); return ray.intersectObjects(targets, false).length > 0; };
cv.addEventListener('pointermove', e => {
  mx = e.clientX / innerWidth * 2 - 1; my = e.clientY / innerHeight * 2 - 1;
  if (drag) { const dx = e.clientX - drag.x; drag.x = e.clientX; velY = dx * 0.003; rotY = Math.max(-0.45, Math.min(0.35, rotY + velY)); drag.moved += Math.abs(dx); }
  if (mode === 'orbit') { hover = hit(e); cv.style.cursor = hover ? 'pointer' : drag ? 'grabbing' : 'grab'; }
});
cv.addEventListener('pointerdown', e => { drag = { x: e.clientX, moved: 0 }; cv.setPointerCapture(e.pointerId); });
cv.addEventListener('pointerup', e => { const d = drag; drag = null; if (d && d.moved < 6 && mode === 'orbit' && hit(e)) W.enter(); });
cv.addEventListener('pointerleave', () => { hover = false; });

const sp = new T.Vector3(), sq = new T.Quaternion();
W.enter = () => {
  if (mode === 'zoom') return;
  if (!G || RM) { window.OS?.show(); return; }
  mode = 'zoom'; root.classList.add('zooming'); window.SND?.whoosh();
  const st = { r: rotY }; const goal = 0; velY = 0;
  const lk = look.clone();
  const tl = G.timeline();
  tl.to(st, { r: goal, duration: 0.7, ease: 'power3.inOut', onUpdate: () => { rotY = st.r; } }, 0);
  tl.add(() => {
    screen.getWorldPosition(sp); screen.getWorldQuaternion(sq);
    const n = new T.Vector3(0, 0, 1).applyQuaternion(sq);
    const to = sp.clone().add(n.multiplyScalar(0.8));
    G.to(lk, { x: sp.x, y: sp.y, z: sp.z, duration: 1.5, ease: 'expo.inOut' });
    G.to(camera.position, { x: to.x, y: to.y, z: to.z, duration: 1.5, ease: 'expo.inOut', onUpdate: () => camera.lookAt(lk) });
    G.to('#flash', { opacity: 1, duration: 0.35, delay: 1.25, onComplete: () => window.OS?.show() });
  }, 0.35);
};
W.exit = () => {
  running = true; mode = 'back'; root.classList.remove('zooming');
  const lk = look.clone();
  if (G && !RM) {
    G.to('#flash', { opacity: 0, duration: 0.6 });
    G.to(camera.position, { x: home.x, y: home.y, z: home.z, duration: 1.6, ease: 'expo.out', onUpdate: () => camera.lookAt(lk), onComplete: () => { mode = 'orbit'; } });
  } else { camera.position.copy(home); mode = 'orbit'; $('#flash').style.opacity = 0; }
};
W.pause = p => { running = !p; };

/* первый пролёт */
if (G && !RM) {
  G.from(world.scale, { x: 0.5, y: 0.5, z: 0.5, duration: 2.4, ease: 'expo.out' });
  G.to(camera.position, { x: () => home.x, y: () => home.y, z: () => home.z, duration: 2.6, ease: 'expo.out', onUpdate: () => camera.lookAt(look), onComplete: () => { mode = 'orbit'; } });
} else { camera.position.copy(home); mode = 'orbit'; }

/* цикл */
const tmp = new T.Vector3();
let last = 0;
const loop = now => {
  requestAnimationFrame(loop);
  if (!running || document.hidden) return;
  const t = (now - t0) / 1000;
  if (now - last > 60) { drawScreen(t); drawWindow(RM ? 0 : t); last = now; }
  hemi.intensity = 0.38 + daylight * 0.34; key.intensity = 0.25 + daylight * 0.5;
  if (!drag) { velY *= 0.9; rotY = Math.max(-0.45, Math.min(0.35, rotY + velY)); }
  world.rotation.y = rotY;
  if (!RM) {
    stars.rotation.y += 0.00015;
    fingers.forEach((f, i) => { f.rotation.x = -Math.max(0, Math.sin(t * 13 + i * 2.4)) * Math.max(0, Math.sin(t * 2.1 + i)) * 0.22; });
    torso.position.y = Math.sin(t * 1.6) * 0.006;
    headG.rotation.y = Math.sin(t * 0.5) * 0.12;
    floats.forEach(([s, x, y, z], i) => { s.position.y = y + Math.sin(t * 1.2 + i * 2) * 0.09; });
    glow.intensity = (hover ? 1.8 : 1.1) + Math.sin(t * 9) * 0.05;
  }
  /* при влёте в экран хозяин не заслоняет камеру */
  me.visible = !(mode === 'zoom' && camera.position.distanceTo(home) > 2.2);
  if (mode === 'orbit') {
    tmp.set(home.x + mx * 0.7, home.y - my * 0.35, home.z);
    camera.position.lerp(tmp, 0.05);
    camera.lookAt(look);
  }
  renderer.render(scene, camera);
  if (hint) {
    screen.getWorldPosition(sp); sp.y += 0.5; sp.project(camera);
    hint.style.transform = `translate(${(sp.x * 0.5 + 0.5) * innerWidth}px,${(-sp.y * 0.5 + 0.5) * innerHeight}px)`;
  }
};
requestAnimationFrame(loop);
root.classList.add('ready3d');
})();
