// Живые мелочи: хвостик, ушки, своя клавиатура и приставка
import * as THREE from 'three'
const V3 = THREE.Vector3, mat = (c, o = {}) => new THREE.MeshPhysicalMaterial({ color: c, roughness: .5, ...o })
const solid = o => { o.traverse(x => { if (x.isMesh) { x.castShadow = true; x.frustumCulled = false } }); return o }

/// Коробочка со скруглёнными краями
class RoundedBoxGeometry extends THREE.ExtrudeGeometry { constructor(w, h, d, n, r) {
  r = Math.min(r, w / 2.05, h / 2.05, d / 2.05); const x = w / 2 - r, y = h / 2 - r, e = Math.max(1e-4, Math.min(x, y) * .5), s = new THREE.Shape()
  s.moveTo(-x + e, -y); s.lineTo(x - e, -y); s.quadraticCurveTo(x, -y, x, -y + e); s.lineTo(x, y - e); s.quadraticCurveTo(x, y, x - e, y); s.lineTo(-x + e, y); s.quadraticCurveTo(-x, y, -x, y - e); s.lineTo(-x, -y + e); s.quadraticCurveTo(-x, -y, -x + e, -y)
  super(s, { depth: d - 2 * r, bevelSize: r, bevelThickness: r, bevelSegments: n, curveSegments: 4 }); this.translate(0, 0, -(d / 2 - r))
} }
export function tail(vrm, sq) {
  const hips = vrm.humanoid.getRawBoneNode('hips'), p = hips.getWorldPosition(new V3()), k = p.y / .9, g = new THREE.Group(), n = sq ? 13 : 30, R = sq ? .034 : .030 * Math.max(.7, k)
  const geo = sq ? new RoundedBoxGeometry(1.7, 1.7, 1.7, 1, .12) : new THREE.SphereGeometry(1, 18, 14), m = mat(0xf0d6b0, { sheen: 1, sheenRoughness: .4, roughness: .85 }), tip = mat(0xc9b0f2, { sheen: 1, roughness: .85 })
  const L = (sq ? .50 : .56 * Math.max(.75, k)) / n, parts = Array.from({ length: n }, (_, i) => { const o = new THREE.Mesh(geo, i > n * .78 ? tip : m), u = i / (n - 1); o.scale.setScalar(R * (sq ? .62 : .62 + .5 * Math.sin(Math.min(1, u * 1.25) * Math.PI * .75)) * (u > .93 && !sq ? .8 : 1)); g.add(o); return o })
  vrm.scene.add(solid(g)); g.updateMatrixWorld(true); hips.attach(g); g.visible = false; const q = new V3(), d = new V3()
  return { show: v => { g.visible = v }, step(t, joy, side) {
    if (!g.visible) return; q.set(0, p.y + .01, p.z - (sq ? .13 : .095)); const sp = 2.1 + joy * 5, amp = .55 + joy * .35
    for (let i = 0; i < n; i++) { const u = i / (n - 1), a = -.35 + u * 2.1, s = side * (1.5 - u * .9) + Math.sin(t * sp - u * 2.6) * amp * u; d.set(s, Math.sin(a), -Math.cos(a) * .75).normalize(); parts[i].position.copy(q); q.addScaledVector(d, L) }
  } }
}

export function keyboard(sq) {
  const g = new THREE.Group(), W = sq ? .62 : .54, D = sq ? .25 : .225, cols = 10, rows = 4, kw = (W - .03) / cols, kd = (D - .025) / rows
  const base = new THREE.Mesh(new RoundedBoxGeometry(W, .024, D, 4, .010), mat(0xf6f1ff, { roughness: .35, clearcoat: .6 })), glow = new THREE.Mesh(new RoundedBoxGeometry(W + .014, .008, D + .014, 3, .003), new THREE.MeshBasicMaterial({ color: 0x9d7bff })); glow.position.y = -.013
  const keys = new THREE.InstancedMesh(new RoundedBoxGeometry(kw * .84, .016, kd * .82, 3, .004), mat(0xffffff, { roughness: .4 }), cols * rows), M = new THREE.Matrix4(), c = new THREE.Color(), hit = new Float32Array(cols * rows), pastel = [0xffffff, 0xffffff, 0xe6dbff, 0xffffff, 0xffdcea, 0xffffff]
  const lay = i => { const x = (i % cols + .5) * kw - W / 2 + .015, z = ((i / cols | 0) + .5) * kd - D / 2 + .0125; keys.setMatrixAt(i, M.makeTranslation(x, .018 - hit[i] * .011, z)); keys.setColorAt(i, c.set(pastel[(i * 7) % 6]).lerp(new THREE.Color(0x9a6bff), hit[i])) }
  for (let i = 0; i < cols * rows; i++) lay(i); g.add(base, glow, keys); solid(g); g.rotation.x = .62
  return { g, press(left) { hit[(Math.random() * rows | 0) * cols + (left ? 5 : 0) + (Math.random() * 5 | 0)] = 1 }, step(dt) { for (let i = 0; i < hit.length; i++) if (hit[i] > 0) { hit[i] = Math.max(0, hit[i] - dt * 3.6); lay(i) } keys.instanceMatrix.needsUpdate = true; keys.instanceColor.needsUpdate = true } }
}

export function gamepad(sq) {
  const g = new THREE.Group(), k = sq ? 1.35 : 1.08, body = new THREE.Mesh(new RoundedBoxGeometry(.20 * k, .095 * k, .020 * k, 5, .009 * k), mat(0x2f2b46, { roughness: .35, clearcoat: .7 }))
  const c = document.createElement('canvas'); c.width = 128; c.height = 80; const x = c.getContext('2d'), tex = new THREE.CanvasTexture(c); tex.colorSpace = THREE.SRGBColorSpace
  const scr = new THREE.Mesh(new THREE.PlaneGeometry(.118 * k, .074 * k), new THREE.MeshBasicMaterial({ map: tex })); scr.position.z = .0106 * k
  const side = (s, col) => { const m = new THREE.Mesh(new RoundedBoxGeometry(.036 * k, .096 * k, .023 * k, 5, .010 * k), mat(col, { roughness: .4, clearcoat: .5 })); m.position.x = s * .083 * k; const b = new THREE.Mesh(new THREE.SphereGeometry(.008 * k, 14, 10), mat(0x2f2b46)); b.position.set(s * .083 * k, .018 * k, .013 * k); return [m, b] }
  g.add(body, scr, ...side(-1, 0xff7f9f), ...side(1, 0x6fc9ff)); solid(g); let at = 0, py = 40, v = 0
  // Экран смотрит на Мию, а мы видим светящийся логотип на обороте
  const logo = new THREE.Mesh(new THREE.CircleGeometry(.016 * k, 5), new THREE.MeshBasicMaterial({ color: 0xffd76a })); g.add(logo); logo.position.z = -.0108 * k; logo.rotation.y = Math.PI; g.rotation.x = -.35; g.rotation.y = Math.PI
  const light = new THREE.PointLight(0x9fd8ff, .05, .5); light.position.z = .06; g.add(light)
  return { g, step(dt, t) { light.intensity = .05 + .03 * Math.sin(t * 7); if (t < at) return; at = t + .1; v += 3; py += v; if (py > 58) { py = 58; if (Math.random() < .25) v = -14; else v = 0 } x.fillStyle = '#7fd0ff'; x.fillRect(0, 0, 128, 80); x.fillStyle = '#7ddc8a'; x.fillRect(0, 66, 128, 14); x.fillStyle = '#ff9fc0'; for (let i = 0; i < 3; i++) x.fillRect(((i * 52 - t * 60) % 156 + 156) % 156 - 14, 54, 10, 12); x.fillStyle = '#6b4bd8'; x.fillRect(24, py - 4, 11, 12); tex.needsUpdate = true } }
}

// Ушки: сами подёргиваются и поворачиваются на звук
export function ears(group) {
  if (!group) return () => {}
  const kids = group.children.map((o, i) => ({ o, s: i < 2 ? -1 : 1, x: o.rotation.x, z: o.rotation.z })), flick = { '-1': -9, 1: -9 }; let next = 2
  return (t, joy, listen, sleep) => {
    if (t > next) { const s = Math.random() < .5 ? -1 : 1; flick[s] = t; if (Math.random() < .45) flick[-s] = t + .12; next = t + (joy > .3 ? .5 : 1.6) + Math.random() * 3 }
    for (const k of kids) { const a = t - flick[k.s], f = a > 0 && a < .55 ? Math.sin(a * 23) * (1 - a / .55) * .34 : 0; k.o.rotation.z = k.z + k.s * (-f + (sleep ? -.45 : 0) + joy * Math.sin(t * 9) * .12 + Math.sin(t * .9 + k.s) * .04); k.o.rotation.x = k.x + (listen ? .16 : 0) + Math.abs(f) * .3 }
  }
}
