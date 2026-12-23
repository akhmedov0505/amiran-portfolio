/* 3D-мир: планета, стол с ретро-компьютером, спутники. Нужен three.js r128 (UMD). */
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
scene.add(new T.HemisphereLight(0xcfd2ff, 0x150d2e, 0.55));
const key = new T.DirectionalLight(0xfff1e0, 0.85); key.position.set(5, 8, 6); scene.add(key);
const rim = new T.DirectionalLight(0x5b5bff, 1.9); rim.position.set(-6, 3, -5); scene.add(rim);

const world = new T.Group(); scene.add(world);

/* планета */
const R = 2;
const geo = new T.IcosahedronGeometry(R, 5);
const pos = geo.attributes.position;
const col = new Float32Array(pos.count * 3);
const v = new T.Vector3(), c = new T.Color();
const nz = (x, y, z) => Math.sin(x * 1.9 + Math.sin(z * 1.4) * 1.3) * 0.5 + Math.sin(y * 2.4 + x * 0.8) * 0.3 + Math.sin(z * 2.7 + y * 1.2 + 1.3) * 0.25;
const OCEAN = new T.Color(0x2525c8), OCEAN2 = new T.Color(0x4646ff), LAND = new T.Color(0x8c8cf0), PEAK = new T.Color(0xc6c6ff);
for (let i = 0; i < pos.count; i++) {
  v.fromBufferAttribute(pos, i).normalize();
  let n = nz(v.x * 1.6, v.y * 1.6, v.z * 1.6);
  if (v.y > 0.86) n = 0.3;
  const land = n > 0.12;
  v.multiplyScalar(R + (land ? 0.06 + (n - 0.12) * 0.22 : 0));
  pos.setXYZ(i, v.x, v.y, v.z);
  if (land) c.copy(LAND).lerp(PEAK, Math.min(1, (n - 0.12) * 2));
  else c.copy(OCEAN).lerp(OCEAN2, Math.max(0, Math.min(1, (n + 0.6) / 0.72)));
  col[i * 3] = c.r; col[i * 3 + 1] = c.g; col[i * 3 + 2] = c.b;
}
geo.setAttribute('color', new T.BufferAttribute(col, 3));
geo.computeVertexNormals();
const planet = new T.Mesh(geo, new T.MeshStandardMaterial({ vertexColors: true, flatShading: true, roughness: 0.9, metalness: 0 }));
world.add(planet);

const atm = new T.Mesh(new T.SphereGeometry(R * 1.2, 48, 48), new T.ShaderMaterial({
  vertexShader: 'varying vec3 vN;void main(){vN=normalize(normalMatrix*normal);gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
  fragmentShader: 'varying vec3 vN;void main(){float i=pow(0.7-dot(vN,vec3(0.,0.,1.)),3.);gl_FragColor=vec4(0.35,0.35,1.,1.)*i;}',
  side: T.BackSide, blending: T.AdditiveBlending, transparent: true, depthWrite: false
}));
world.add(atm);

const rings = new T.Group(); rings.rotation.set(Math.PI / 2.25, 0.3, 0); world.add(rings);
rings.add(new T.Mesh(new T.RingGeometry(2.95, 2.99, 160), new T.MeshBasicMaterial({ color: 0x9a9aff, side: T.DoubleSide, transparent: true, opacity: 0.5 })));
{
  const n = 110, p = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) { const a = i / n * Math.PI * 2; p[i * 3] = Math.cos(a) * 3.35; p[i * 3 + 1] = Math.sin(a) * 3.35; }
  const g = new T.BufferGeometry(); g.setAttribute('position', new T.BufferAttribute(p, 3));
  rings.add(new T.Points(g, new T.PointsMaterial({ color: 0xffffff, size: 0.04, transparent: true, opacity: 0.7 })));
}

/* стол с компьютером */
const M = (color, o = {}) => new T.MeshStandardMaterial({ color, roughness: 0.75, flatShading: true, ...o });
const box = (w, h, d, m, x, y, z) => { const b = new T.Mesh(new T.BoxGeometry(w, h, d), m); b.position.set(x, y, z); return b; };
const beige = M(0xebe6d8), dark = M(0x1b1b24), wood = M(0x7a5236), blue = M(0x3b3bff), green = M(0x37b26c), clay = M(0xc8653f);
const desk = new T.Group(); desk.position.set(0, 2.02, 0); desk.scale.setScalar(1.15); world.add(desk);
desk.add(box(1.7, 0.07, 0.85, wood, 0, 0.55, 0));
[[-0.78, -0.36], [0.78, -0.36], [-0.78, 0.36], [0.78, 0.36]].forEach(([x, z]) => desk.add(box(0.06, 0.6, 0.06, wood, x, 0.25, z)));
const pc = new T.Group(); desk.add(pc);
pc.add(box(0.56, 0.05, 0.5, beige, 0, 0.61, -0.08));
const body = box(0.98, 0.8, 0.78, beige, 0, 1.03, -0.08); pc.add(body);
pc.add(box(0.72, 0.56, 0.42, beige, 0, 0.98, -0.62));
pc.add(box(0.86, 0.66, 0.02, dark, 0, 1.05, 0.31));
pc.add(box(0.07, 0.03, 0.01, M(0x39d98a, { emissive: 0x39d98a, emissiveIntensity: 1 }), 0.36, 0.7, 0.32));
desk.add(box(0.82, 0.04, 0.27, beige, 0, 0.6, 0.53));
desk.add(box(0.74, 0.012, 0.2, M(0xc9c3b2), 0, 0.625, 0.53));
desk.add(box(0.1, 0.04, 0.16, beige, 0.6, 0.6, 0.5));
{
  const mug = new T.Mesh(new T.CylinderGeometry(0.06, 0.055, 0.12, 12), blue); mug.position.set(0.62, 0.65, 0.16); desk.add(mug);
  const pot = new T.Mesh(new T.CylinderGeometry(0.09, 0.07, 0.15, 8), clay); pot.position.set(-0.68, 0.66, 0.1); desk.add(pot);
  [[0, 0.2], [0.5, -0.4], [-0.6, 0.3], [1.2, 0.1]].forEach(([a, t]) => {
    const l = new T.Mesh(new T.ConeGeometry(0.05, 0.3, 4), green);
    l.position.set(-0.68 + Math.sin(a) * 0.04, 0.84, 0.1 + Math.cos(a) * 0.04); l.rotation.set(t, a, t * 0.6); desk.add(l);
  });
}

/* экран компьютера */
const sc = document.createElement('canvas'); sc.width = 512; sc.height = 384;
const sx = sc.getContext('2d');
const stex = new T.CanvasTexture(sc);
const screen = new T.Mesh(new T.PlaneGeometry(0.78, 0.58), new T.MeshBasicMaterial({ map: stex }));
screen.position.set(0, 1.05, 0.325); pc.add(screen);
const glow = new T.PointLight(0x8a8aff, 0.9, 3); glow.position.set(0, 1.05, 0.9); pc.add(glow);
const LINES = ['AmirOS 1.0', '', '> сайты ............ ok', '> приложения ....... ok', '> telegram-боты .... ok', '> аналитика ........ ok', '', 'Нажми, чтобы войти'];
let hover = false;
const drawScreen = t => {
  sx.fillStyle = hover ? '#14147a' : '#0b0b33'; sx.fillRect(0, 0, 512, 384);
  const g = sx.createRadialGradient(256, 192, 20, 256, 192, 320); g.addColorStop(0, 'rgba(90,90,255,.35)'); g.addColorStop(1, 'rgba(0,0,0,0)');
  sx.fillStyle = g; sx.fillRect(0, 0, 512, 384);
  const shown = Math.min(LINES.length, Math.floor(t * 3));
  sx.font = 'bold 30px Menlo, Consolas, monospace';
  for (let i = 0; i < shown; i++) {
    sx.fillStyle = i === 0 ? '#8f8fff' : i === LINES.length - 1 ? '#ffffff' : '#c9ccff';
    sx.fillText(LINES[i], 34, 58 + i * 40);
  }
  if (shown >= LINES.length && Math.floor(t * 2) % 2) { sx.fillStyle = '#fff'; sx.fillRect(34 + sx.measureText(LINES[LINES.length - 1]).width + 8, 58 + (LINES.length - 1) * 40 - 26, 16, 30); }
  sx.fillStyle = 'rgba(0,0,0,.22)'; for (let y = 0; y < 384; y += 4) sx.fillRect(0, y, 512, 2);
  stex.needsUpdate = true;
};

/* спутники */
const orbit = (r, tx, tz, speed, obj, phase = 0) => { const o = new T.Group(); o.rotation.set(tx, 0, tz); o.add(obj); world.add(o); return { o, obj, r, speed, phase }; };
const plane = (() => {
  const g = new T.BufferGeometry();
  g.setAttribute('position', new T.Float32BufferAttribute([
    0.35, 0, 0, -0.25, 0, 0.22, -0.15, 0.02, 0,
    0.35, 0, 0, -0.15, 0.02, 0, -0.25, 0, -0.22,
    0.35, 0, 0, -0.15, 0.02, 0, -0.22, -0.1, 0], 3));
  g.computeVertexNormals();
  return new T.Mesh(g, new T.MeshStandardMaterial({ color: 0xffffff, side: T.DoubleSide, flatShading: true }));
})();
const sat = (() => {
  const s = new T.Group();
  s.scale.setScalar(0.7); s.add(box(0.18, 0.18, 0.26, M(0xd6d6e6, { metalness: 0.4 }), 0, 0, 0));
  s.add(box(0.46, 0.012, 0.18, M(0x3b3bff, { metalness: 0.3, roughness: 0.4 }), 0.33, 0, 0));
  s.add(box(0.46, 0.012, 0.18, M(0x3b3bff, { metalness: 0.3, roughness: 0.4 }), -0.33, 0, 0));
  return s;
})();
const moon = new T.Mesh(new T.IcosahedronGeometry(0.3, 1), M(0xc4c4ff));
const orbs = [orbit(3.6, 0.45, 0.2, 0.5, plane), orbit(4.3, -0.55, 0.35, 0.32, sat, 2), orbit(5.6, 0.2, -0.3, 0.12, moon, 4)];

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
  [sprite(x => bubble(x, '#ffffff', '#3b3bff', '</>'), 0.75), -2.9, 2.2, 0.6],
  [sprite(x => bubble(x, '#3b3bff', '#ffffff', '•••'), 0.7), 2.8, 2.6, -0.3],
  [sprite(x => { x.fillStyle = '#fff'; [50, 90, 130, 170].forEach((h, i) => { x.fillRect(48 + i * 44, 210 - h, 30, h); }); x.fillStyle = '#3b3bff'; x.fillRect(180, 40, 30, 170); }, 0.6), 2.4, -0.6, 1.2]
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

/* размеры и камера */
const resize = () => {
  const w = innerWidth, h = innerHeight, por = h > w * 1.1;
  renderer.setSize(w, h, false);
  camera.aspect = w / h; camera.fov = por ? 46 : 36; camera.updateProjectionMatrix();
  const shift = w / h > 1.25 ? -2.3 : 0;
  home.set(shift, por ? 1.6 : 2.6, por ? 19.5 : 12.5);
  look.set(shift, por ? -2.4 : 1.3, 0);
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
  if (drag) { const dx = e.clientX - drag.x; drag.x = e.clientX; velY = dx * 0.006; rotY += velY; drag.moved += Math.abs(dx); }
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
  const st = { r: rotY }; const goal = Math.round(rotY / (Math.PI * 2)) * Math.PI * 2; velY = 0;
  const lk = look.clone();
  const tl = G.timeline();
  tl.to(st, { r: goal, duration: 0.7, ease: 'power3.inOut', onUpdate: () => { rotY = st.r; } }, 0);
  tl.add(() => {
    screen.getWorldPosition(sp); screen.getWorldQuaternion(sq);
    const n = new T.Vector3(0, 0, 1).applyQuaternion(sq);
    const to = sp.clone().add(n.multiplyScalar(0.62));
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
  if (now - last > 90) { drawScreen(t); last = now; }
  if (!drag) { velY *= 0.94; rotY += velY; }
  world.rotation.y = rotY;
  if (!RM) {
    planet.rotation.y += 0.0012;
    rings.rotation.z += 0.0008;
    stars.rotation.y += 0.00015;
    orbs.forEach(o => {
      const a = t * o.speed + o.phase;
      o.obj.position.set(Math.cos(a) * o.r, 0, Math.sin(a) * o.r);
      o.obj.rotation.y = -(a + Math.PI / 2);
      if (o.obj === sat) o.obj.rotation.x = t * 0.6;
    });
    floats.forEach(([s, x, y, z], i) => { s.position.y = y + Math.sin(t * 1.2 + i * 2) * 0.12; });
    glow.intensity = (hover ? 1.6 : 0.9) + Math.sin(t * 9) * 0.05;
  }
  if (mode === 'orbit') {
    tmp.set(home.x + mx * 0.7, home.y - my * 0.35, home.z);
    camera.position.lerp(tmp, 0.05);
    camera.lookAt(look);
  }
  renderer.render(scene, camera);
  if (hint) {
    screen.getWorldPosition(sp); sp.y += 0.55; sp.project(camera);
    hint.style.transform = `translate(${(sp.x * 0.5 + 0.5) * innerWidth}px,${(-sp.y * 0.5 + 0.5) * innerHeight}px)`;
  }
};
requestAnimationFrame(loop);
root.classList.add('ready3d');
})();
