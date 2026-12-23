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
scene.add(new T.HemisphereLight(0xcfd2ff, 0x1a1236, 0.6));
const key = new T.DirectionalLight(0xfff1e0, 0.55); key.position.set(4, 7, 5); scene.add(key);
const rim = new T.DirectionalLight(0x5b5bff, 0.9); rim.position.set(-6, 3, -2); scene.add(rim);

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
const wood = M(0x8a5a38), woodDark = M(0x5c3a28), dark = M(0x1b1b28), metal = M(0xb9bccb, { metalness: 0.45, roughness: 0.4 });
const blue = M(0x3b3bff), lilac = M(0x8c8cf0), white = M(0xf0eee6), skin = M(0xe9b48c), hair = M(0x2a1a14), jeans = M(0x2b3566), green = M(0x37b26c), clay = M(0xc8653f);

/* комната */
cyl(world, 3.3, 3.45, 0.22, M(0x17173f), 0, -0.11, 0, 48);
cyl(world, 2.1, 2.1, 0.02, M(0x26266a), 0, 0.012, 0.4, 48);
box(world, 5, 3.3, 0.16, M(0x1d1d50), 0, 1.65, -1.55);
box(world, 0.16, 3.3, 2.4, M(0x191945), -2.5, 1.65, -0.43);
/* окно с луной */
box(world, 1.34, 1.14, 0.04, white, 1.35, 2.25, -1.46);
box(world, 1.22, 1.02, 0.05, new T.MeshBasicMaterial({ color: 0x07071f }), 1.35, 2.25, -1.45);
add(world, new T.CircleGeometry(0.17, 24), new T.MeshBasicMaterial({ color: 0xe6e6ff }), 1.65, 2.47, -1.42);
[[1.0, 2.55], [1.18, 2.05], [1.5, 1.98], [0.9, 2.2], [1.8, 2.1], [1.3, 2.6]].forEach(([x, y]) => add(world, new T.CircleGeometry(0.014, 6), new T.MeshBasicMaterial({ color: 0xffffff }), x, y, -1.42));
box(world, 0.03, 1.02, 0.02, white, 1.35, 2.25, -1.41);
/* постер </> и полка с книгами */
const poster = (() => { const c = document.createElement('canvas'); c.width = 256; c.height = 320; const x = c.getContext('2d'); x.fillStyle = '#3b3bff'; x.fillRect(0, 0, 256, 320); x.fillStyle = '#fff'; x.font = 'bold 96px Menlo, Consolas, monospace'; x.textAlign = 'center'; x.fillText('</>', 128, 175); x.font = 'bold 30px Menlo, Consolas, monospace'; x.fillText('AMIRAN', 128, 250); return new T.CanvasTexture(c); })();
add(world, new T.PlaneGeometry(0.72, 0.9), new T.MeshBasicMaterial({ map: poster }), -1.55, 2.3, -1.46);
box(world, 1.2, 0.06, 0.24, wood, -0.2, 2.55, -1.35);
[[0x3b3bff, 0.3], [0xf0eee6, 0.36], [0xc8653f, 0.26], [0x8c8cf0, 0.33], [0x37b26c, 0.29]].forEach(([c, h], i) => box(world, 0.09, h, 0.18, M(c), -0.66 + i * 0.11, 2.58 + h / 2, -1.35));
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
for (let r = 0; r < 4; r++) for (let k = 0; k < 13; k++) box(pc, 0.062, 0.01, 0.062, M(0x34344a), -0.468 + k * 0.078, 0.058, -0.105 + r * 0.082);
box(pc, 0.32, 0.006, 0.18, M(0x9a9db0), 0, 0.053, 0.35);
const lid = new T.Group(); lid.position.set(0, 0.05, -0.28); lid.rotation.x = -0.16; pc.add(lid);
const body = box(lid, 1.18, 0.78, 0.035, metal, 0, 0.39, 0);
box(lid, 1.14, 0.74, 0.008, dark, 0, 0.39, 0.02);

/* экран с кодом */
const sc = document.createElement('canvas'); sc.width = 768; sc.height = 480;
const sx = sc.getContext('2d');
const stex = new T.CanvasTexture(sc);
stex.anisotropy = renderer.capabilities.getMaxAnisotropy();
const screen = add(lid, new T.PlaneGeometry(1.1, 0.69), new T.MeshBasicMaterial({ map: stex }), 0, 0.395, 0.027);
const glow = new T.PointLight(0x8a8aff, 1.1, 2.6); glow.position.set(0, 0.45, 0.45); pc.add(glow);
const K = '#c792ea', V = '#82aaff', S = '#c3e88d', P = '#d6deeb', C = '#697098';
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
  sx.fillStyle = hover ? '#171750' : '#0d0d2b'; sx.fillRect(0, 0, 768, 480);
  sx.fillStyle = '#1b1b45'; sx.fillRect(0, 0, 768, 44);
  ['#ff5f57', '#febc2e', '#28c840'].forEach((c, i) => { sx.fillStyle = c; sx.beginPath(); sx.arc(24 + i * 26, 22, 8, 0, 7); sx.fill(); });
  sx.font = '22px Menlo, Consolas, monospace'; sx.fillStyle = '#9a9ac8'; sx.fillText('portfolio.js', 120, 30);
  let left = RM ? TOTAL : Math.floor(t * 34) % (TOTAL + 140), cx = 62, cy = 84;
  sx.font = 'bold 26px Menlo, Consolas, monospace';
  for (let i = 0; i < CODE.length && left > 0; i++) {
    cx = 62; cy = 84 + i * 35;
    sx.fillStyle = '#4a4a78'; sx.fillText(String(i + 1).padStart(2, ' '), 10, cy);
    for (const [c, s] of CODE[i]) { const part = s.slice(0, left); left -= part.length; sx.fillStyle = c; sx.fillText(part, cx, cy); cx += sx.measureText(part).width; if (left <= 0) break; }
    left -= 1;
  }
  if (Math.floor(t * 2) % 2) { sx.fillStyle = '#fff'; sx.fillRect(cx + 3, cy - 22, 12, 27); }
  sx.fillStyle = '#3b3bff'; sx.fillRect(0, 432, 768, 48);
  sx.fillStyle = '#fff'; sx.textAlign = 'center'; sx.fillText('Нажми, чтобы войти', 384, 465); sx.textAlign = 'left';
  stex.needsUpdate = true;
};

/* стул */
const me = new T.Group(); me.position.x = -0.2; world.add(me);
const chair = M(0x2c2c5c);
box(me, 0.66, 0.09, 0.62, chair, 0, 0.56, 0.62);
box(me, 0.6, 0.62, 0.09, chair, 0, 0.99, 0.95);
limb(me, [0, 0.55, 0.9], [0, 0.75, 0.96], 0.04, dark);
cyl(me, 0.045, 0.045, 0.46, metal, 0, 0.3, 0.62);
for (let i = 0; i < 5; i++) { const a = i / 5 * Math.PI * 2; limb(me, [0, 0.1, 0.62], [Math.sin(a) * 0.34, 0.06, 0.62 + Math.cos(a) * 0.34], 0.035, dark); }

/* я за столом */
const torso = new T.Group(); me.add(torso);
const chest = cyl(torso, 0.2, 0.25, 0.6, blue, 0, 0.93, 0.62); chest.rotation.x = -0.1;
ball(torso, 0.2, blue, 0, 1.22, 0.59).scale.set(1.15, 0.7, 0.85);
box(torso, 0.26, 0.14, 0.1, M(0x2c2cd0), 0, 1.2, 0.77);
const headG = new T.Group(); headG.position.set(0, 1.47, 0.55); torso.add(headG);
cyl(torso, 0.07, 0.08, 0.1, skin, 0, 1.33, 0.56);
ball(headG, 0.2, skin, 0, 0, 0, 3);
ball(headG, 0.214, hair, 0, 0.035, 0.028, 2).scale.set(1, 0.97, 1);
ball(headG, 0.09, hair, 0.03, 0.2, -0.07, 1);
[-1, 1].forEach(s => { ball(headG, 0.045, skin, s * 0.2, -0.02, 0, 1); const cup = cyl(headG, 0.08, 0.08, 0.07, dark, s * 0.225, -0.01, 0); cup.rotation.z = Math.PI / 2; });
add(headG, new T.TorusGeometry(0.232, 0.022, 8, 24, Math.PI), dark, 0, -0.01, 0);
[-1, 1].forEach(s => ball(headG, 0.024, dark, s * 0.075, 0, -0.188, 1));
const hands = [-1, 1].map(s => {
  limb(torso, [s * 0.23, 1.18, 0.6], [s * 0.37, 0.98, 0.34], 0.075, blue);
  limb(torso, [s * 0.37, 0.98, 0.34], [0.25 + s * 0.2, 1.12, -0.16], 0.06, blue);
  return ball(torso, 0.058, skin, 0.25 + s * 0.2, 1.125, -0.23, 1);
});
[-1, 1].forEach(s => {
  limb(me, [s * 0.13, 0.66, 0.62], [s * 0.17, 0.66, 0.1], 0.09, jeans);
  limb(me, [s * 0.17, 0.66, 0.1], [s * 0.17, 0.12, 0.06], 0.07, jeans);
  box(me, 0.15, 0.09, 0.28, white, s * 0.17, 0.07, -0.01);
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
  [sprite(x => bubble(x, '#ffffff', '#3b3bff', '{ }'), 0.55), -1.9, 1.55, -0.2],
  [sprite(x => bubble(x, '#3b3bff', '#ffffff', '</>'), 0.5), 2.2, 1.6, -0.4]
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
  if (now - last > 60) { drawScreen(t); last = now; }
  if (!drag) { velY *= 0.9; rotY = Math.max(-0.45, Math.min(0.35, rotY + velY)); }
  world.rotation.y = rotY;
  if (!RM) {
    stars.rotation.y += 0.00015;
    hands.forEach((h, i) => { h.position.y = 1.125 + Math.max(0, Math.sin(t * 11 + i * Math.PI)) * 0.025; });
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
