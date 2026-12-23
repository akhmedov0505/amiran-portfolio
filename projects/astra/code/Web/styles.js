// Виды Мии: реалистичная, мимимишная и кубическая. И гардероб, общий для всех.
import * as THREE from 'three'
import { fit, fitTo, bare, sit } from './outfit.js'
import { GLSL, tint } from './outfit.js'
const ss = THREE.MathUtils.smoothstep, lerp = THREE.MathUtils.lerp, V3 = THREE.Vector3
const mats = o => [].concat(o.material ?? [])

export const SHAPES = {
  real: { foot: 1, leg: 1.05, torso: 1, wide: 1, arm: 1, thick: 1, head: .93, fall: 1, fallXZ: .97, eye: .86 },
  cute: { foot: .95, leg: .40, torso: .70, wide: .98, arm: .60, thick: 1.12, head: 1.72, fall: .95, fallXZ: 1.35, eye: 1.07 },
  cube: { foot: 1, leg: .54, torso: .86, wide: 1.25, arm: .80, thick: 1, head: 1, fall: 1, fallXZ: 1, eye: 1 },
}
// Меняет пропорции: вершины и кости сдвигаются одной и той же функцией, поэтому сетка не рвётся
export function reshape(vrm, o) {
  const root = vrm.scene; root.updateMatrixWorld(true)
  const at = n => vrm.humanoid.getRawBoneNode(n).getWorldPosition(new V3())
  const hip = at('hips').y, head = at('head'), arm = at('leftUpperArm'), ankle = at('leftFoot').y, sh = Math.abs(arm.x), eyeN = vrm.humanoid.getRawBoneNode('leftEye'), eyeY = eyeN ? eyeN.getWorldPosition(new V3()).y : head.y + .07
  const ym = y => Math.min(y, ankle) * o.foot + (y > ankle ? (Math.min(y, hip) - ankle) * o.leg : 0) + (y > hip ? (y - hip) * o.torso : 0)
  const bodyF = p => { const x = Math.abs(p.x), k = ss(x, sh * .8, sh + .05) * ss(p.y, arm.y - .20, arm.y - .09), q = ss(p.y, arm.y - .20, arm.y - .09); return new V3(Math.sign(p.x) * (x <= sh ? x * o.wide : sh * o.wide + (x - sh) * lerp(o.wide, o.arm, q)), lerp(ym(p.y), ym(arm.y) + (p.y - arm.y) * o.thick, k), p.z * o.thick) }
  const H = bodyF(head), headF = (p, face) => {
    let dy = p.y - head.y; if (face && p.z > head.z + .02) { const d = p.y - eyeY; dy -= (1 - o.eye) * d * Math.exp(-((d / .04) ** 2)) }
    const f = dy < 0 ? lerp(o.head, o.fallXZ, ss(-dy, 0, .35)) : o.head
    return new V3(H.x + (p.x - head.x) * f, H.y + (dy < 0 ? dy * o.fall : dy * o.head), H.z + (p.z - head.z) * f + (face ? 0 : .030 * ss(-dy, .04, .16) * THREE.MathUtils.clamp((p.z - head.z) / .05, 0, 1)))
  }
  const inHead = new Set(); vrm.humanoid.getRawBoneNode('head').traverse(b => inHead.add(b))
  const F = (p, w, face) => w <= 0 ? bodyF(p) : w >= 1 ? headF(p, face) : bodyF(p).lerp(headF(p, face), w)
  // 1. Сетки
  const done = new Set(), skel = new Set(), p = new V3(), d = new V3()
  root.traverse(m => {
    if (!m.isSkinnedMesh) return; skel.add(m.skeleton); const g = m.geometry, P = g.attributes.position; if (done.has(P)) return; done.add(P)
    const I = g.attributes.skinIndex, W = g.attributes.skinWeight, isH = m.skeleton.bones.map(b => inHead.has(b)), face = !mats(m).some(x => /HAIR/.test(x.name)), morph = g.morphAttributes.position ?? [], out = new Float32Array(P.count * 3), mo = morph.map(() => new Float32Array(P.count * 3))
    for (let i = 0; i < P.count; i++) {
      p.fromBufferAttribute(P, i); let w = 0, sum = 0; for (let j = 0; j < 4; j++) { const a = W.getComponent(i, j); sum += a; if (isH[I.getComponent(i, j)]) w += a } w = sum ? w / sum : 0; if (w > .999) w = 1
      const q = F(p, w, face); q.toArray(out, i * 3)
      morph.forEach((M, k) => { d.fromBufferAttribute(M, i); if (d.lengthSq() < 1e-14) return; if (g.morphTargetsRelative) d.add(p); const e = F(d, w, face); if (g.morphTargetsRelative) e.sub(q); e.toArray(mo[k], i * 3) })
    }
    g.setAttribute('position', new THREE.BufferAttribute(out, 3)); done.add(g.attributes.position); if (morph.length) g.morphAttributes.position = mo.map(a => new THREE.BufferAttribute(a, 3)); g.boundingSphere = g.boundingBox = null
  })
  // 2. Кости и прикреплённые к ним вещи: сверху вниз
  const old = new Map(); root.traverse(b => { if (b !== root) old.set(b, b.getWorldPosition(new V3())) })
  const bones = new Set(); skel.forEach(s => s.bones.forEach(b => bones.add(b))); vrm.humanoid.getRawBoneNode('hips').traverse(b => { if (!b.isMesh) bones.add(b) })
  root.traverse(b => {
    const pinned = b.isMesh && !b.isSkinnedMesh; if (!old.has(b) || !(bones.has(b) || pinned) || b.isSkinnedMesh) return
    if (pinned && !bones.has(b.parent)) return // детали внутри вещи едут вместе с ней
    const h = inHead.has(b), n = F(old.get(b), h ? 1 : 0, false); b.parent.updateWorldMatrix(true, false); b.position.copy(b.parent.worldToLocal(n)); if (pinned && h) b.scale.multiplyScalar(o.head); b.updateMatrix(); b.updateMatrixWorld(true)
  })
  root.updateMatrixWorld(true); skel.forEach(s => s.calculateInverses())
  const nh = vrm.humanoid.getNormalizedBoneNode('hips'); nh.parent.updateWorldMatrix(true, false); nh.position.copy(nh.parent.worldToLocal(at('hips')))
  const sb = vrm.springBoneManager; if (sb) { for (const c of sb.colliders ?? []) { const k = inHead.has(c.parent) ? o.head : o.thick; if (c.shape?.radius) c.shape.radius *= k; c.shape?.offset?.multiplyScalar(k); c.shape?.tail?.multiplyScalar(k) } sb.setInitState() }
}

// Кожа и волосы с настоящим светом: рассеивание под кожей, поры, пряди с бликом
export function realism(vrm, soft = 0) {
  const made = new Map()
  const make = m => {
    const hair = /HAIR/.test(m.name), x = new THREE.MeshPhysicalMaterial({ name: m.name, map: m.map, side: m.side, transparent: m.transparent, alphaTest: m.alphaTest, depthWrite: m.depthWrite, vertexColors: m.vertexColors, metalness: 0, envMapIntensity: hair ? .8 : .55,
      ...(hair ? { roughness: .42, anisotropy: .85, anisotropyRotation: Math.PI / 2, specularIntensity: .7, sheen: .25, sheenRoughness: .4, sheenColor: new THREE.Color(0xffe2c4) } : { roughness: .56, specularIntensity: .42, sheen: .35, sheenRoughness: .55, sheenColor: new THREE.Color(0xffb8a4) }) })
    x.onBeforeCompile = s => {
      s.vertexShader = 'varying vec3 vB;\n' + s.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvB = position;')
      s.fragmentShader = GLSL + s.fragmentShader
        .replace('#include <color_fragment>', '#include <color_fragment>\n' + (hair ? 'float str=noi(vec3(vB.x*520.,vB.y*9.,vB.z*520.))*.6+noi(vec3(vB.x*1300.,vB.y*16.,vB.z*1300.)+7.)*.4; diffuseColor.rgb=pow(diffuseColor.rgb,vec3(1.18))*(.62+.50*str);' : 'diffuseColor.rgb=pow(diffuseColor.rgb,vec3(1.22,1.30,1.34))*(.90+.03*noi(vB*260.)); diffuseColor.rgb=mix(diffuseColor.rgb,diffuseColor.rgb*vec3(1.03,.93,.90),.35*noi(vB*26.));'))
        .replace('#include <normal_fragment_maps>', '#include <normal_fragment_maps>\n' + (hair ? 'normal=bend(-vViewPosition,normal,.0006*str,faceDirection);' : `normal=bend(-vViewPosition,normal,.00016*noi(vB*900.),faceDirection);`))
        .replace('#include <opaque_fragment>', (hair ? 'float rk=pow(1.-clamp(dot(normal,normalize(vViewPosition)),0.,1.),3.); outgoingLight+=diffuseColor.rgb*rk*.5;' : `float nl=dot(normal,normalize(vec3(1.3,1.6,3.))); outgoingLight+=diffuseColor.rgb*(exp(-pow((nl-.12)/.34,2.))*vec3(.20,.045,.025)+vec3(.02,.012,.010)*${soft ? '3.' : '1.'}); float rk=pow(1.-clamp(dot(normal,normalize(vViewPosition)),0.,1.),4.); outgoingLight+=vec3(.16,.07,.05)*rk;`) + '\n#include <opaque_fragment>')
    }
    x.customProgramCacheKey = () => (hair ? 'realhair' : 'realskin') + soft; return x
  }
  vrm.scene.traverse(o => {
    if (!o.isMesh) return; const a = mats(o); if (!a.some(m => m.isMToonMaterial && /SKIN|HAIR/.test(m.name))) return
    const b = a.map(m => { if (!m.isMToonMaterial || !/SKIN|HAIR/.test(m.name)) return m; if (m.isOutline) { m.visible = false; return m } if (!made.has(m)) made.set(m, make(m)); return made.get(m) }); o.material = Array.isArray(o.material) ? b : b[0]
  })
}

// Размеры головы, чтобы вещи сидели по ней
export function anchors(vrm) {
  const head = vrm.humanoid.getRawBoneNode('head').getWorldPosition(new V3()), eye = vrm.humanoid.getRawBoneNode('leftEye')?.getWorldPosition(new V3()) ?? new V3(.03, head.y + .07, .05)
  { let n = 0, x = 0, y = 0; const v = new V3(); vrm.scene.traverse(o => { if (!o.isSkinnedMesh || !mats(o).some(m => /EyeIris/i.test(m.name))) return; const P = o.geometry.attributes.position, seen = new Set(o.geometry.index?.array ?? []); for (const i of seen) { v.fromBufferAttribute(P, i); if (v.x > .005) { n++; x += v.x; y += v.y } } }); if (n) { eye.x = x / n; eye.y = y / n } }
  const a = { head, eye, top: 0, hw: 0, z0: 9, z1: -9, face: -9, cheek: new V3(0, 0, -9) }, p = new V3()
  vrm.scene.traverse(o => { if (!o.isSkinnedMesh) return; const n = mats(o).map(m => m.name).join(), hair = /HAIR/.test(n), face = /Face_00_SKIN/.test(n); if (!hair && !face) return
    const P = o.geometry.attributes.position; for (let i = 0; i < P.count; i++) { p.fromBufferAttribute(P, i)
      if (hair && p.y > eye.y + .02) { a.top = Math.max(a.top, p.y); a.hw = Math.max(a.hw, Math.abs(p.x)); a.z0 = Math.min(a.z0, p.z); a.z1 = Math.max(a.z1, p.z) }
      if (face) { if (Math.abs(p.y - eye.y) < .012) a.face = Math.max(a.face, p.z); if (Math.hypot(p.x - eye.x * 1.22, p.y - eye.y + eye.x * .82) < .008 && p.z > a.cheek.z) a.cheek.copy(p) } } })
  // Мерки туловища для шарфа, рюкзака и крыльев
  const N = vrm.humanoid.getRawBoneNode('neck').getWorldPosition(new V3()), C = vrm.humanoid.getRawBoneNode('upperChest').getWorldPosition(new V3()), sh = Math.abs(vrm.humanoid.getRawBoneNode('leftUpperArm').getWorldPosition(new V3()).x); let zb = 9, zf = -9
  vrm.scene.traverse(o => { if (!o.isSkinnedMesh || mats(o).some(m => /HAIR|Face|EYE/i.test(m.name))) return; const P = o.geometry.attributes.position; for (const i of new Set(o.geometry.index?.array ?? [])) { p.fromBufferAttribute(P, i); if (Math.abs(p.y - C.y) < sh * .25 && Math.abs(p.x) < sh * .5) { zb = Math.min(zb, p.z); zf = Math.max(zf, p.z) } } })
  a.body = { neck: N, chest: C, sh, back: zb, front: zf, nr: sh * .62 }
  return a
}

const phys = (hex, rough = .6, metal = 0, x = {}) => new THREE.MeshPhysicalMaterial({ color: hex, roughness: rough, metalness: metal, ...x })
// Все вещи делаются сразу и потом только включаются и выключаются
export function wardrobe(vrm, a) {
  const bone = vrm.humanoid.getRawBoneNode('head'), all = {}, cz = (a.z0 + a.z1) / 2, r = a.hw, mk = (g, m, x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0) => { const o = new THREE.Mesh(g, m); o.position.set(x, y, z); o.rotation.set(rx, ry, rz); o.castShadow = true; return o }
  const put = (n, ...parts) => putOn(bone, n, ...parts), putOn = (bone, n, ...parts) => { const g = new THREE.Group(); g.add(...parts); vrm.scene.add(g); g.updateMatrixWorld(true); bone.attach(g); g.visible = false; all[n] = g }
  const plush = { sheen: 1, sheenRoughness: .4, sheenColor: new THREE.Color(0xffffff) }
  const ear = () => { const s = new THREE.Shape(); s.moveTo(-.5, 0); s.quadraticCurveTo(-.42, .62, 0, 1); s.quadraticCurveTo(.42, .62, .5, 0); s.quadraticCurveTo(0, -.16, -.5, 0); return s }
  const earG = (k, d) => { const g = new THREE.ExtrudeGeometry(ear(), { depth: d, bevelSize: .07, bevelThickness: .09, bevelSegments: 6, curveSegments: 16 }); g.scale(r * k, r * k, r * k); return g }
  put('ears', ...[-1, 1].flatMap(s => [mk(earG(.72, .10), phys(0xf3dcc0, .8, 0, plush), s * r * .58, a.top - r * .20, cz + r * .05, -.08, s * .22, -s * .34), mk(earG(.44, .06), phys(0xff9fb8, .8, 0, plush), s * r * .59, a.top - r * .13, cz + r * .21, -.08, s * .22, -s * .34)]))
  const lens = a.eye.x * .98, gz = a.face + r * .10, ring = phys(0x2b2740, .3, .4), gl = phys(0xffffff, .05, 0, { transparent: true, opacity: .13, clearcoat: 1 })
  put('glasses', ...[-1, 1].flatMap(s => [mk(new THREE.TorusGeometry(lens * .80, lens * .075, 14, 48), ring, s * a.eye.x * 1.04, a.eye.y - r * .02, gz, 0, s * .12), mk(new THREE.CircleGeometry(lens * .8, 40), gl, s * a.eye.x * 1.04, a.eye.y - r * .02, gz, 0, s * .12), mk(new THREE.CylinderGeometry(lens * .05, lens * .05, r * 1.05, 8), ring, s * (a.eye.x * 1.04 + lens * .92), a.eye.y, gz - r * .55, Math.PI / 2, 0, 0)]), mk(new THREE.CylinderGeometry(lens * .06, lens * .06, lens * .5, 8), ring, 0, a.eye.y + lens * .05, gz + .001, 0, 0, Math.PI / 2))
  { const R = r * (a.sq ? 1.34 : .99), y = a.top - r * (a.sq ? .30 : .55), pts = [], hat = new THREE.CylinderGeometry(R * .12, R * .98, R * 1.55, 40, 16, true), P = hat.attributes.position; for (let i = 0; i < P.count; i++) { const k = (P.getY(i) / (R * 1.55) + .5); P.setX(i, P.getX(i) + R * .75 * k * k * k); P.setY(i, P.getY(i) - R * .42 * k * k * k) } hat.computeVertexNormals()
    const tz = Math.max(.8, (a.z1 - a.z0) / 2 / r), h = mk(hat, phys(0xd8283c, .85, 0, { ...plush, sheenColor: new THREE.Color(0xff9aa0), side: THREE.DoubleSide }), 0, y + R * .78, cz), b = mk(new THREE.TorusGeometry(R * .99, R * .17, 20, 60), phys(0xffffff, .95, 0, plush), 0, y + R * .03, cz, Math.PI / 2); h.scale.z = b.scale.y = tz * 1.02
    put('santa', h, b, mk(new THREE.SphereGeometry(R * .20, 24, 18), phys(0xffffff, .95, 0, plush), R * .80, y + R * 1.12, cz)) }
  { const R = r * .50, g = new THREE.CylinderGeometry(R * 1.1, R, R * .5, 60, 1, true), gold = phys(0xffc845, .22, .95, { side: THREE.DoubleSide }), y = a.top + R * .08, parts = [mk(g, gold, 0, y, cz), mk(new THREE.TorusGeometry(R, R * .07, 12, 60), gold, 0, y - R * .25, cz, Math.PI / 2)]
    for (let i = 0; i < 7; i++) { const w = i / 7 * Math.PI * 2 + Math.PI / 2, x = Math.cos(w) * R * 1.1, z = Math.sin(w) * R * 1.1; parts.push(mk(new THREE.ConeGeometry(R * .22, R * .55, 4), gold, x, y + R * .48, cz + z, 0, -w), mk(new THREE.SphereGeometry(R * .09, 14, 10), phys([0xff5c8a, 0x6fe0ff, 0xb98cff][i % 3], .1, .1, { clearcoat: 1 }), x, y + R * .78, cz + z)) } put('crown', ...parts) }
  { const dark = phys(0x3a3550, .45, .1), c = a.eye.y - r * .02, H = a.top - c + r * .10, band = new THREE.TorusGeometry(1, .075, 16, 60, Math.PI); band.scale(r * 1.08, H * (a.sq ? 1.22 : 1), r)
    put('phones', mk(band, dark, 0, c, cz), ...[-1, 1].flatMap(s => [mk(new THREE.CylinderGeometry(r * .34, r * .38, r * .24, 40), dark, s * r * 1.10, c, cz, 0, 0, Math.PI / 2), mk(new THREE.TorusGeometry(r * .27, r * .045, 12, 40), phys(0xb79dff, .3, 0, { emissive: 0x7a55ff, emissiveIntensity: .7 }), s * r * 1.23, c, cz, 0, Math.PI / 2)])) }
  { // Бант, вязаная шапка, нимб, тёмные очки
    const pink = phys(0xff6fa3, .55, 0, { ...plush, sheenColor: new THREE.Color(0xffc4da) }), bx = r * .62, by = a.top + r * (a.sq ? .12 : -.10), bz = cz + r * (a.sq ? .75 : .38)
    put('bow', ...[-1, 1].flatMap(s => { const w = mk(new THREE.SphereGeometry(r * .30, 28, 20), pink, bx + s * r * .30, by, bz, 0, 0, s * .30), l = mk(new THREE.CapsuleGeometry(r * .065, r * .26, 6, 14), pink, bx + s * r * .13, by - r * .28, bz + r * .02, 0, 0, s * .42); w.scale.set(1, .72, .42); return [w, l] }), mk(new THREE.SphereGeometry(r * .115, 20, 16), phys(0xffa9c8, .5, 0, plush), bx, by, bz + r * .05))
    const R = r * (a.sq ? 1.36 : 1.07), y = a.top - r * (a.sq ? .42 : .62), dz = Math.max(.8, (a.z1 - a.z0) / 2 / r) * 1.04, G = new THREE.SphereGeometry(R, 96, 40, 0, Math.PI * 2, 0, Math.PI / 2), P = G.attributes.position; for (let i = 0; i < P.count; i++) { const w = Math.atan2(P.getZ(i), P.getX(i)), k = 1 + .016 * Math.sin(w * 40); P.setXYZ(i, P.getX(i) * k, P.getY(i) * .92, P.getZ(i) * k * dz) } G.computeVertexNormals()
    const knit = phys(0x7c6be0, .95, 0, { ...plush, sheenColor: new THREE.Color(0xc9c0ff) }), brim = mk(new THREE.TorusGeometry(R * 1.0, R * .13, 18, 80), phys(0xf4efff, .95, 0, plush), 0, y + R * .05, cz, Math.PI / 2); brim.scale.y = dz; brim.scale.z = 1.5
    put('beanie', mk(G, knit, 0, y, cz), brim, mk(new THREE.IcosahedronGeometry(R * .24, 3), phys(0xffffff, 1, 0, plush), 0, y + R * 1.04, cz))
    put('halo', mk(new THREE.TorusGeometry(r * .62, r * .065, 18, 72), phys(0xffe08a, .2, .3, { emissive: 0xffc53d, emissiveIntensity: .9 }), 0, a.top + r * .38, cz, Math.PI / 2 - .16))
    const dk = phys(0x15131f, .08, .2, { clearcoat: 1 }), S = (s, k) => { const m = mk(new THREE.CylinderGeometry(lens * .88 * k, lens * .80 * k, lens * .12, 44), dk, s * a.eye.x * 1.04, a.eye.y - r * .02, gz + r * .02, Math.PI / 2, 0, 0); m.scale.z = .84; return m }
    put('shades', S(-1, 1), S(1, 1), mk(new THREE.BoxGeometry(a.eye.x * 1.2, lens * .16, lens * .12), dk, 0, a.eye.y + lens * .30, gz + r * .02), ...[-1, 1].map(s => mk(new THREE.CylinderGeometry(lens * .06, lens * .06, r * 1.05, 8), dk, s * (a.eye.x * 1.04 + lens * .86), a.eye.y + lens * .1, gz - r * .5, Math.PI / 2))) }
  if (a.body) { // Шарф, рюкзак, крылышки
    const b = a.body, chest = vrm.humanoid.getRawBoneNode('upperChest'), w = b.sh, d = b.front - b.back, mz = (b.front + b.back) / 2, red = phys(0xe0475b, .95, 0, { ...plush, sheenColor: new THREE.Color(0xffb0b8) }), white = phys(0xfff6ee, .95, 0, plush), ny = b.neck.y + w * .06
    const loop = (R, T, y, m, rx = 0) => { const o = mk(new THREE.TorusGeometry(R, T, 20, 60), m, 0, y, b.neck.z + w * .06, Math.PI / 2 + rx); return o }
    const end = Array.from({ length: 6 }, (_, i) => { const o = mk(new THREE.CapsuleGeometry(w * .17, w * .16, 6, 16), i % 2 ? white : red, w * .30 + i * w * .012, ny - w * (.26 + i * .20), b.front + w * (a.sq ? .10 : .13) - (i < 2 ? w * .04 * (2 - i) : 0), 0, 0, Math.PI / 2); o.scale.z = .38; return o })
    putOn(chest, 'scarf', loop(b.nr * 1.12, w * .24, ny - w * .10, red, .16), loop(b.nr, w * .20, ny + w * .14, white, .12), ...end)
    const bag = phys(0xffb347, .7, 0, { sheen: .5 }), flap = phys(0xff8f5a, .7, 0, { sheen: .5 }), soft = (x, y, z) => { const g = new THREE.SphereGeometry(1, 36, 28), P = g.attributes.position, q = v => Math.sign(v) * Math.abs(v) ** .45; for (let i = 0; i < P.count; i++) P.setXYZ(i, q(P.getX(i)) * x, q(P.getY(i)) * y, q(P.getZ(i)) * z); g.computeVertexNormals(); return g }, bz = b.back - w * .42, by = b.chest.y - w * .20
    const strap = s => { const c = new THREE.CatmullRomCurve3([[s * w * .56, by - w * .62, b.back], [s * w * .84, by - w * .40, mz], [s * w * .66, by + w * .05, b.front + w * .09], [s * w * .60, by + w * .62, b.front * .85], [s * w * .56, b.neck.y - w * .02, mz + w * .05], [s * w * .52, by + w * .62, b.back]].map(p => new V3(...p))), o = mk(new THREE.TubeGeometry(c, 40, w * .085, 10), flap); return o }
    putOn(chest, 'pack', mk(soft(w * .82, w * .95, w * .40), bag, 0, by, bz), mk(soft(w * .86, w * .36, w * .44), flap, 0, by + w * .66, bz), mk(soft(w * .55, w * .34, w * .14), flap, 0, by - w * .36, bz - w * .40), strap(-1), strap(1))
    const fe = phys(0xffffff, .6, 0, { ...plush, side: THREE.DoubleSide, emissive: 0xd8d0ff, emissiveIntensity: .22 }), wing = s => { const g = new THREE.Group(); for (let i = 0; i < 9; i++) { const u = i / 8, L = w * (a.sq ? 3.6 : 4.3) * (1 - u * .55), o = mk(new THREE.SphereGeometry(1, 20, 14), fe), an = .95 - u * 1.45; o.scale.set(L / 2, w * (.34 - u * .06), w * .07); o.position.set(Math.cos(an) * L / 2, Math.sin(an) * L / 2, -u * w * .05); o.rotation.z = an; g.add(o) } g.position.set(s * w * .22, b.chest.y + w * .15, b.back - w * .16); g.rotation.y = s > 0 ? .30 : Math.PI - .30; return g }
    const W = [wing(-1), wing(1)]; putOn(chest, 'wings', ...W); all.wings.userData.flap = W }
  // Румянец
  const c = document.createElement('canvas'); c.width = c.height = 64; const g = c.getContext('2d'), q = g.createRadialGradient(32, 32, 2, 32, 32, 32); q.addColorStop(0, 'rgba(255,96,120,.75)'); q.addColorStop(1, 'rgba(255,96,120,0)'); g.fillStyle = q; g.fillRect(0, 0, 64, 64)
  const blush = new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(c), transparent: true, depthWrite: false, opacity: 0, polygonOffset: true, polygonOffsetFactor: -4 })
  if (a.cheek.z > -8) { put('blush', ...[-1, 1].map(s => { const o = mk(new THREE.PlaneGeometry(r * .36, r * .24), blush, s * a.cheek.x, a.cheek.y, a.cheek.z + r * .025, 0, s * .42); o.castShadow = false; return o })); all.blush.visible = true }
  let beat = 0; return { ears: all.ears, sit: (v, k) => { sit.value += (v - sit.value) * k }, step: (dt, fast) => { if (!all.wings?.visible) return; beat += dt * (fast ? 11 : 2.4); all.wings.userData.flap.forEach((g, i) => { const k = Math.sin(beat) * (fast ? .45 : .16); g.rotation.y = i ? .30 + k : Math.PI - .30 - k }) }, show: l => { fitTo(l); for (const k in all) if (k !== 'blush') all[k].visible = l.includes(k) }, blush: v => { blush.opacity = v } }
}

// Мия из кубиков. Каждая часть тела держится на своей кости, поэтому все движения работают
export function cubes(vrm) {
  bare()
  const u = .034, at = n => vrm.humanoid.getRawBoneNode(n).getWorldPosition(new V3())
  vrm.scene.traverse(o => { if (o.isMesh) o.visible = false }); const sb = vrm.springBoneManager; if (sb) for (const j of [...sb.joints]) sb.deleteJoint(j)
  const sq = new THREE.Shape(), e = u * .5 - u * .07; sq.moveTo(-e, -e); sq.lineTo(e, -e); sq.lineTo(e, e); sq.lineTo(-e, e); const geo = new THREE.ExtrudeGeometry(sq, { depth: e * 2, bevelSize: u * .06, bevelThickness: u * .06, bevelSegments: 2 }); geo.translate(0, 0, -e)
  const mat = phys(0xffffff, .62, 0, { envMapIntensity: .7, sheen: .2 }), dyed = [], c = new THREE.Color(), rnd = (i, j, k) => { const x = Math.sin(i * 12.99 + j * 78.23 + k * 37.72) * 43758.5; return x - Math.floor(x) }
  const add = (bone, x0, y0, z0, nx, ny, nz, f) => {
    const cell = (i, j, k) => i < 0 || j < 0 || k < 0 || i >= nx || j >= ny || k >= nz ? null : f(i, j, k), list = []
    for (let i = 0; i < nx; i++) for (let j = 0; j < ny; j++) for (let k = 0; k < nz; k++) { const v = cell(i, j, k); if (v == null) continue; if (cell(i - 1, j, k) != null && cell(i + 1, j, k) != null && cell(i, j - 1, k) != null && cell(i, j + 1, k) != null && cell(i, j, k - 1) != null && cell(i, j, k + 1) != null) continue; list.push([i, j, k, v]) }
    const m = new THREE.InstancedMesh(geo, mat, list.length), M = new THREE.Matrix4(); list.forEach(([i, j, k], n) => m.setMatrixAt(n, M.makeTranslation(x0 + (i + .5) * u, y0 + (j + .5) * u, z0 + (k + .5) * u)))
    const paint = () => { list.forEach(([i, j, k, v], n) => { if (typeof v === 'function') v = v(); c.copy(v === 'A' ? tint.a.value : v === 'B' ? tint.b.value : c.set(v)); if (v === 'A' || v === 'B') c.convertSRGBToLinear(); m.setColorAt(n, c.multiplyScalar(.90 + .2 * rnd(i, j, k))) }); m.instanceColor.needsUpdate = true }
    paint(); dyed.push(paint); m.castShadow = m.receiveShadow = true; m.frustumCulled = false; vrm.scene.add(m); m.updateMatrixWorld(true); vrm.humanoid.getRawBoneNode(bone).attach(m); return m
  }
  const skirts = [], skin = 0xffdcc6, hair = 0xf4dcb4, hair2 = 0xe2bd8e, tip = 0xc9b0f2, navy = 0x33334d, cream = 0xf7f2e8, head = at('head'), hip = at('hips'), spine = at('spine'), neck = at('neck')
  // Голова 13×12×12: внутри лицо, снаружи слой волос
  const x0 = -6.5 * u, y0 = head.y - .3 * u, z0 = -6 * u + .01, hc = (i, j, k) => (i * 3 + k * 2 + (j >> 1)) % 4 === 0 ? hair2 : hair
  add('head', x0, y0, z0, 13, 12, 12, (i, j, k) => {
    if (i > 0 && i < 12 && j < 11 && k > 0 && k < 11) return k === 10 && j === 2 && (i === 2 || i === 3 || i === 9 || i === 10) ? 0xffb3ae : skin
    if (j === 11) return i > 0 && i < 12 && k > 0 ? hc(i, j, k) : i % 12 && k === 0 ? hc(i, j, k) : null
    if (k === 0) return i > 0 && i < 12 ? hc(i, j, k) : null
    if (k === 11) return i > 0 && i < 12 && j >= [0, 4, 7, 8, 7, 8, 9, 8, 7, 8, 7, 4, 0][i] ? hc(i, j, k) : null
    return (i === 0 || i === 12) && k < 10 ? hc(i, j, k) : null
  })
  const dye = (j, n) => (i, jj, k) => jj < j ? tip : hc(i, jj + n, k)
  add('head', -5.5 * u, y0 - 8 * u, z0 - u * .5, 11, 9, 2, (i, j, k) => (i + j * 0) % 5 === 0 && j < 1 ? null : dye(3, 0)(i, j, k))
  for (const s of [-1, 1]) add('head', s * 5.5 * u - u, y0 - 6 * u, z0 + 8.6 * u, 2, 7, 1, (i, j, k) => dye(2, 1)(i, j, k))
  add('head', 4.2 * u, y0 + 7.4 * u, z0 + 12 * u, 2, 2, 1, () => 0xffc94d)
  // Лицо: глаза моргают, рот открывается от голоса
  const fz = z0 + 11 * u, bone = vrm.humanoid.getRawBoneNode('head'), box = (w, h, d, col, x, y, z, m = {}) => { const o = new THREE.Mesh(new THREE.BoxGeometry(w * u, h * u, d * u), phys(col, .35, 0, m)); o.position.set(x * u, y0 + y * u, fz + z * u); return o }
  const face = new THREE.Group(), eyes = []; vrm.scene.add(face)
  for (const s of [-1, 1]) {
    const g = new THREE.Group(); g.position.set(s * 2.9 * u, y0 + 4.4 * u, fz); const part = (w, h, d, col, x, y, z, m) => { const o = box(w, h, d, col, x, y, z, m); o.position.y -= y0; o.position.z -= fz; g.add(o); return o }
    part(2.3, 3.1, .2, 0xffffff, 0, 0, .02); const p = new THREE.Group(); g.add(p); for (const a of [[1.5, 2.8, .2, 0x1d7f8f, 0, -.1, .1], [1.5, 1.2, .2, 0x55d6cf, 0, -.85, .13], [.8, 1.2, .2, 0x123646, 0, .1, .15], [.55, .55, .2, 0xffffff, .4, .8, .2]]) { const o = part(...a, a[3] === 0xffffff ? { emissive: 0xffffff, emissiveIntensity: .5 } : {}); p.add(o) }
    part(2.6, .4, .3, 0x5b4034, 0, 1.6, .12); const br = box(1.8, .36, .2, 0xc79a6c, s * 2.9, 7.1, .05); br.rotation.z = -s * .13; face.add(g, br); eyes.push([g, p])
  }
  const mouth = box(1.7, .9, .2, 0xb8404f, 0, 1.5, .04); face.add(mouth); const smile = [-1, 1].map(s => { const o = box(.55, .5, .2, 0xb8404f, s * 1.05, 1.85, .04); face.add(o); return o }); face.updateMatrixWorld(true); bone.attach(face)
  // Туловище
  const ty = spine.y - u, tn = Math.round((neck.y - ty) / u), sx = 8
  add('upperChest', -sx / 2 * u, ty, -2.5 * u, sx, tn, 5, (i, j, k) => () => { const f = k === 4, mid = i === 3 || i === 4, F = fit.value
    if (F && j === tn - 1 && f && mid) return skin; if (F === 1) return j === 0 ? navy : f && j === tn - 4 && i > 1 && i < 6 ? cream : f && j === tn - 5 && mid ? cream : f && j < 4 && i > 0 && i < 7 ? 'B' : 'A'; if (F === 2) return j % 3 === 0 ? cream : j === tn - 3 && i % 2 ? 'B' : 'A'; if (F === 3) return j >= tn - 2 ? cream : j === 1 ? f && mid ? 0xffcf6e : 'B' : (i + j * 2) % 5 === 0 ? cream : 'A'; if (F === 4) return f && i === 4 && j % 2 ? cream : (i * 2 + j + k) % 5 === 0 ? cream : 'B'
    if (f && mid) return j === tn - 1 ? skin : cream; if (j === 0) return navy; if (j === 1) return cream; if (f && i === 6 && j === tn - 3) return 0xffcf6e; return j >= tn - 3 ? 'B' : 'A' })
  const hy = hip.y - 2 * u; add('hips', -sx / 2 * u, hy, -2.45 * u, sx, Math.max(2, Math.round((ty - hy) / u) + 1), 5, (i, j, k) => () => fit.value === 4 ? (i * 2 + j + k) % 5 === 0 ? cream : 'B' : fit.value === 3 ? 'A' : navy)
  add('neck', -1.5 * u, neck.y - u, -1.5 * u, 3, 3, 3, () => skin)
  for (const s of [-1, 1]) {
    const S = s > 0 ? 'left' : 'right', a = at(S + 'UpperArm'), b = at(S + 'LowerArm'), w = at(S + 'Hand'), T = 3
    const seg = (n, p, q, f, ex = 0) => { const L = Math.abs(q.x - p.x), c = Math.max(2, Math.round(L / u) + ex); add(n, s > 0 ? p.x : p.x - c * u, p.y - T / 2 * u, p.z - T / 2 * u, c, T, T, (i, j, k) => f(s > 0 ? i : c - 1 - i, c, j, k)) }
    seg(S + 'UpperArm', a, b, (i, n, j, k) => () => [ 'B', 'A', i % 3 === 0 ? cream : 'A', cream, (i + j * 2 + k) % 5 === 0 ? cream : 'B' ][fit.value], 1); seg(S + 'LowerArm', b, w, (i, n, j, k) => () => { const F = fit.value; if (i === n - 1) return F < 2 ? navy : 'A'; return F === 0 ? i === n - 2 ? cream : 'A' : F === 1 ? 'A' : F === 2 ? i % 3 === 0 ? cream : 'A' : F === 3 ? cream : (i + j * 2 + k) % 5 === 0 ? cream : 'B' }); seg(S + 'Hand', w, new V3(w.x + s * 3 * u, w.y, w.z), (i, n, j, k) => i === 2 && k === 0 ? null : skin)
    const l = at(S + 'UpperLeg'), kn = at(S + 'LowerLeg'), f = at(S + 'Foot'), lx = l.x - 2 * u + s * .1 * u, st = i => (s > 0 ? i === 3 : i === 0)
    const n1 = Math.round((l.y - kn.y) / u) + 1; add(S + 'UpperLeg', lx, l.y - n1 * u + u * .5, l.z - 2 * u, 4, n1, 4, (i, j, k) => () => fit.value === 3 ? cream : fit.value === 4 ? (i * 2 + j + k) % 5 === 0 ? cream : 'B' : st(i) && (k === 1 || k === 2) ? 'A' : navy)
    const n2 = Math.max(2, Math.round((kn.y - f.y) / u) + 1); add(S + 'LowerLeg', lx, kn.y - n2 * u + u * .5, kn.z - 2 * u, 4, n2, 4, (i, j, k) => () => fit.value === 3 ? cream : fit.value === 4 ? j === 0 ? 'A' : (i * 2 + j + k) % 5 === 0 ? cream : 'B' : st(i) && (k === 1 || k === 2) ? 'A' : j === 0 ? 0x46466a : navy)
    { const w = 6, h = 6, x0 = s > 0 ? 0 : -6 * u, m = add(S + 'UpperLeg', x0, l.y - (h - 1.4) * u, l.z - 3.4 * u, w, h, 7, (i, j, k) => i === (s > 0 ? w - 1 : 0) || k === 0 || k === 6 ? () => j === 0 ? cream : (i + k + j * 2) % 5 === 0 ? 'B' : 'A' : null); m.visible = false; skirts.push(m) }
    add(S + 'Foot', lx, .001, f.z - 2 * u, 4, Math.max(2, Math.round(f.y / u)), 6, (i, j, k) => j === 0 ? 0xe9e2ff : k === 3 && j === 1 ? navy : cream)
  }
  const tips = {}; for (const [S, d] of [['left', 1], ['right', -1]]) for (const k of [.5, 1]) { const o = new THREE.Object3D(), w = at(S + 'Hand'); o.position.set(w.x + d * 3 * u * k, w.y, w.z); vrm.scene.add(o); o.updateMatrixWorld(true); vrm.humanoid.getRawBoneNode(S + 'Hand').attach(o); tips[S + k] = o }
  const top = y0 + 12 * u
  return { hand: (s, o, k) => tips[s + k].getWorldPosition(o), height: top + .01, dye: () => dyed.forEach(f => f()), skirt: v => skirts.forEach(m => { m.visible = v }), anchors: { body: { neck, chest: at('upperChest'), sh: 4.2 * u, back: -2.6 * u, front: 2.6 * u, nr: 3.1 * u }, sq: true, head, eye: new V3(2.9 * u, y0 + 4.4 * u, fz), top, hw: 6.5 * u, z0, z1: z0 + 12 * u, face: fz + .2 * u, cheek: new V3(0, 0, -9) },
    face: (blink, open, x, y, joy) => { for (const [g, p] of eyes) { g.scale.y = Math.max(.12, 1 - Math.max(blink, joy * .25)); p.position.set(THREE.MathUtils.clamp(x, -1, 1) * .35 * u, -THREE.MathUtils.clamp(y, -1, 1) * .2 * u, 0) } mouth.scale.set(1 - open * .25 + joy * .4, .35 + open * 1.3 + joy * .25, 1) } }
}

// Сердечки, когда Мию гладят, и снег
export function magic(scene) {
  const draw = f => { const c = document.createElement('canvas'); c.width = c.height = 64; f(c.getContext('2d')); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; return t }
  const heart = draw(g => { g.fillStyle = '#ff5f8f'; g.beginPath(); g.moveTo(32, 56); g.bezierCurveTo(-6, 30, 8, 4, 32, 20); g.bezierCurveTo(56, 4, 70, 30, 32, 56); g.fill(); g.fillStyle = 'rgba(255,255,255,.6)'; g.beginPath(); g.ellipse(20, 22, 6, 4, -.6, 0, 7); g.fill() })
  const flake = draw(g => { const a = g.createRadialGradient(32, 32, 2, 32, 32, 30); a.addColorStop(0, 'rgba(255,255,255,1)'); a.addColorStop(.5, 'rgba(235,242,255,.8)'); a.addColorStop(1, 'rgba(220,232,255,0)'); g.fillStyle = a; g.fillRect(0, 0, 64, 64) })
  const mk = t => { const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: t, transparent: true, depthWrite: false })); s.visible = false; scene.add(s); return s }
  const hearts = Array.from({ length: 10 }, () => ({ s: mk(heart), t: 9 })), snow = Array.from({ length: 34 }, () => ({ s: mk(flake), p: Math.random(), x: Math.random() * 2 - 1, z: Math.random() * 1.2 - .5, k: .5 + Math.random() })); let on = false, clock = 0
  return { heart(h) { const p = hearts.find(q => q.t > 1); if (p) { p.t = 0; p.x = (Math.random() - .5) * h * .34; p.y = h * (.80 + Math.random() * .12); p.k = .8 + Math.random() * .5 } }, snow: v => { on = v },
    step(dt, h) { clock += dt; for (const p of hearts) { p.t += dt / 1.7; p.s.visible = p.t < 1; if (p.t < 1) { const z = h * .055 * p.k * Math.min(1, p.t * 6); p.s.position.set(p.x + Math.sin(p.t * 7 + p.k * 9) * h * .02, p.y + p.t * h * .20, .35); p.s.scale.set(z, z, 1); p.s.material.opacity = 1 - p.t ** 3 } }
      for (const p of snow) { p.s.visible = on; if (!on) continue; p.p = (p.p + dt * .11 * p.k) % 1; const z = h * .016 * (.6 + p.k * .6); p.s.position.set(p.x * h * .42 + Math.sin(clock * p.k + p.x * 9) * h * .03, h * (1.06 - p.p * 1.06), p.z); p.s.scale.set(z, z, 1); p.s.material.opacity = Math.min(1, p.p * 8, (1 - p.p) * 6) * .95 * (1 - Math.max(0, Math.abs(p.x) - .75) * 3) } } }
}
