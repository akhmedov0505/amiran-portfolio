// Наряд Мии: оболочки поверх тела модели. Они повторяют её скелет, поэтому двигаются вместе с ней.
import * as THREE from 'three'

// Цвета куртки можно менять на ходу
export const tint = { a: { value: new THREE.Color(.66, .57, .90) }, b: { value: new THREE.Color(.79, .73, .97) } }
export const DYES = { lilac: [[.66, .57, .90], [.79, .73, .97]], mint: [[.40, .72, .64], [.66, .90, .83]], pink: [[.93, .55, .68], [.99, .77, .84]], sky: [[.42, .62, .90], [.68, .82, .98]], red: [[.76, .20, .26], [.90, .38, .40]], black: [[.17, .17, .21], [.30, .30, .37]] }
// Наряд: 0 куртка, 1 худи, 2 свитер, 3 платье, 4 пижама
export const FITS = ['jacket', 'hoodie', 'sweater', 'dress', 'pajama'], fit = { value: 0 }, sit = { value: 0 }
const worn = { hood: [], strings: [], skirt: [] }
export const bare = () => { for (const k in worn) worn[k] = [] } // у кубической своя одежда из кубиков
export function fitTo(l) {
  fit.value = Math.max(0, FITS.findIndex(f => l.includes(f))); const v = fit.value
  worn.hood.forEach(o => { o.visible = v < 2 }); worn.strings.forEach(o => { o.visible = v < 2 }); worn.skirt.forEach(o => { o.visible = v === 3 || l.includes('skirt') })
}
export function dyeTo(n) { const d = DYES[n] ?? DYES.lilac; tint.a.value.setRGB(...d[0], THREE.LinearSRGBColorSpace); tint.b.value.setRGB(...d[1], THREE.LinearSRGBColorSpace) }
export const GLSL = `varying vec3 vB;
float hsh(vec3 p){p=fract(p*.3183099+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float noi(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);
 return mix(mix(mix(hsh(i),hsh(i+vec3(1,0,0)),f.x),mix(hsh(i+vec3(0,1,0)),hsh(i+vec3(1,1,0)),f.x),f.y),mix(mix(hsh(i+vec3(0,0,1)),hsh(i+vec3(1,0,1)),f.x),mix(hsh(i+vec3(0,1,1)),hsh(i+vec3(1,1,1)),f.x),f.y),f.z);}
float S(float a,float v){float w=fwidth(v)*.8+1e-5;return smoothstep(a-w,a+w,v);}
float band(float v,float a,float b){return S(a,v)*(1.-S(b,v));}
vec3 bend(vec3 p,vec3 n,float h,float f){vec3 sx=dFdx(p),sy=dFdy(p),r1=cross(sy,n),r2=cross(n,sx);float d=dot(sx,r1)*f;vec3 g=sign(d)*(dFdx(h)*r1+dFdy(h)*r2);return normalize(abs(d)*n-g);}
`
// paint задаёт цвет c, folds — высоту складок h в метрах, ao — затенение o
function cloth(name, paint, folds, opt = {}) {
  const m = new THREE.MeshPhysicalMaterial({ color: 0xffffff, roughness: opt.rough ?? .78, metalness: 0, sheen: opt.sheen ?? .5, sheenRoughness: .5, sheenColor: new THREE.Color(opt.sheenColor ?? 0xcfc4ff), side: THREE.DoubleSide, envMapIntensity: .75 })
  m.onBeforeCompile = s => {
    s.uniforms.uA = tint.a; s.uniforms.uB = tint.b; s.uniforms.uFit = fit; s.uniforms.uSit = sit
    s.vertexShader = 'attribute vec3 rest;\nuniform float uSit;\nvarying vec3 vB;\n' + s.vertexShader.replace('#include <begin_vertex>', '#include <begin_vertex>\nvB = rest;' + (opt.lap ?? ''))
    s.fragmentShader = 'uniform vec3 uA,uB; uniform int uFit;\n' + GLSL + s.fragmentShader
      .replace('#include <color_fragment>', '#include <color_fragment>\nvec3 c=vec3(1.); float ax=abs(vB.x), o=1.;\n' + paint + '\nc*=.97+.06*noi(vB*420.); diffuseColor.rgb=pow(c,vec3(2.2))*o;')
      .replace('#include <normal_fragment_maps>', '#include <normal_fragment_maps>\n{ float h=0.; ' + folds + '\n h*=2.1; normal=bend(-vViewPosition,normal,h,faceDirection); }')
      .replace('#include <opaque_fragment>', 'float rimF=pow(1.-clamp(dot(normal,normalize(vViewPosition)),0.,1.),3.5); outgoingLight+=diffuseColor.rgb*rimF*.55+vec3(.05,.045,.08)*rimF;\n#include <opaque_fragment>')
  }
  m.customProgramCacheKey = () => name; return m
}
function shell(src, keep, place, mat) {
  const g = src.geometry, P = g.attributes.position, N = g.attributes.normal, ix = g.index, out = new THREE.BufferGeometry(), pos = new Float32Array(P.count * 3), v = new THREE.Vector3(), n = new THREE.Vector3(), ok = new Uint8Array(P.count)
  for (let i = 0; i < P.count; i++) { v.fromBufferAttribute(P, i); n.fromBufferAttribute(N, i).normalize(); ok[i] = keep(v) ? 1 : 0; const k = place(v, n); if (typeof k === 'number') v.addScaledVector(n, k); v.toArray(pos, i * 3) }
  const list = []; for (let i = 0; i < ix.count; i += 3) { const a = ix.getX(i), b = ix.getX(i + 1), c = ix.getX(i + 2); if (ok[a] && ok[b] && ok[c]) list.push(a, b, c) }
  out.setAttribute('position', new THREE.BufferAttribute(pos, 3)); out.setAttribute('rest', new THREE.BufferAttribute(pos.slice(), 3)); for (const k of ['normal', 'skinIndex', 'skinWeight']) out.setAttribute(k, g.attributes[k]); out.setIndex(list)
  const x = new THREE.SkinnedMesh(out, mat); x.bind(src.skeleton, src.bindMatrix); x.frustumCulled = false; src.parent.add(x); return x
}
// Убирает спрятанные под одеждой части, чтобы они не торчали при движении
function trim(mesh, keep) {
  const g = mesh.geometry, P = g.attributes.position, ix = g.index, v = new THREE.Vector3(), list = []
  if (g.groups.length > 1) { const n = g.groups[0].count; if (g.groups.some(k => k.start !== 0 || k.count !== n)) return }
  const ok = i => keep(v.fromBufferAttribute(P, i)); for (let i = 0; i < ix.count; i += 3) { const a = ix.getX(i), b = ix.getX(i + 1), c = ix.getX(i + 2); if (ok(a) || ok(b) || ok(c)) list.push(a, b, c) }
  g.setIndex(list); g.groups.forEach(k => { k.start = 0; k.count = list.length })
}
export function recolor(root, test, lo, hi, gamma = .7) {
  const seen = new Map()
  root.traverse(o => (Array.isArray(o.material) ? o.material : o.material ? [o.material] : []).forEach(m => {
    if (!test.test(m.name)) return
    for (const k of ['map', 'shadeMultiplyTexture']) {
      const x = m[k]; if (!x?.image) continue
      if (!seen.has(x)) {
        const c = document.createElement('canvas'); c.width = x.image.width; c.height = x.image.height
        const g = c.getContext('2d'); g.drawImage(x.image, 0, 0); const d = g.getImageData(0, 0, c.width, c.height), p = d.data, lum = i => p[i] * .3 + p[i + 1] * .59 + p[i + 2] * .11
        const hist = new Uint32Array(256); let n = 0, acc = 0, mx = 255; for (let i = 0; i < p.length; i += 16) if (p[i + 3] > 128) { hist[lum(i) | 0]++; n++ }
        for (let i = 0; i < 256; i++) { acc += hist[i]; if (acc >= n * .97) { mx = Math.max(1, i); break } }
        for (let i = 0; i < p.length; i += 4) { const v = Math.min(1, lum(i) / mx) ** gamma; for (let j = 0; j < 3; j++) p[i + j] = lo[j] + (hi[j] - lo[j]) * v }
        g.putImageData(d, 0, 0); const y = new THREE.CanvasTexture(c); y.flipY = x.flipY; y.colorSpace = x.colorSpace; y.wrapS = x.wrapS; y.wrapT = x.wrapT; y.channel = x.channel; y.offset.copy(x.offset); y.repeat.copy(x.repeat); seen.set(x, y)
      }
      m[k] = seen.get(x)
    }
    m.color?.set(0xffffff); m.shadeColorFactor?.set(0xc9a596); m.needsUpdate = true
  }))
}
// Мягкие тени на коже и волосах вместо резкой границы, тонкие тёплые контуры вместо чёрных
export function soften(vrm) {
  vrm.scene.traverse(o => [].concat(o.material ?? []).forEach(m => {
    if (!m.isMToonMaterial) return; const hair = /HAIR/.test(m.name), skin = /SKIN/.test(m.name), cl = /CLOTH/.test(m.name)
    if (hair || skin || cl) { m.shadingToonyFactor = hair ? .45 : .5; m.shadingShiftFactor = hair ? -.05 : .02; m.outlineWidthFactor *= hair ? 0 : .4 }
    if (skin) { m.shadeColorFactor.set(0xe0978a); m.outlineColorFactor.set(0xa8645a); m.parametricRimColorFactor.set(0x5a2f2a) }
    if (hair) { m.outlineColorFactor.set(0x9a7564); m.parametricRimColorFactor.set(0x8a7ca8) }
    if (cl) { m.shadeColorFactor.set(0xb9b2cc); m.outlineColorFactor.set(0x8d88a0); m.parametricRimColorFactor.set(0x222228) }
    if (hair || skin || cl) { m.parametricRimFresnelPowerFactor = hair ? 3.2 : 4; m.parametricRimLiftFactor = 0; m.rimLightingMixFactor = .7 }
    m.needsUpdate = true
  }))
}
export function dress(vrm) {
  const find = r => { let f; vrm.scene.traverse(o => { if (o.isSkinnedMesh && [].concat(o.material).some(m => r.test(m.name))) f ??= o }); return f }
  const at = n => vrm.humanoid.getRawBoneNode(n).getWorldPosition(new THREE.Vector3())
  const body = find(/Body_00_SKIN/), tee = find(/Tops_01/), shoes = find(/Shoes_01/); if (!body || !tee) return
  // Свободные рукава футболки больше не болтаются под курткой
  const sb = vrm.springBoneManager; if (sb) for (const j of [...sb.joints]) if (/TopsUpperArm/.test(j.bone.name)) sb.deleteJoint(j)
  const wrist = Math.abs(at('leftHand').x), elbow = Math.abs(at('leftLowerArm').x), ankle = at('leftFoot').y, knee = at('leftLowerLeg').y, arm = at('leftUpperArm')
  const W = wrist.toFixed(3), A = ankle.toFixed(3), E = elbow.toFixed(3), K = knee.toFixed(3), ss = THREE.MathUtils.smoothstep
  const lilac = 'uA', light = 'uB', dark = 'vec3(.17,.17,.27)', navy = 'vec3(.23,.23,.35)', cream = 'vec3(.97,.95,.91)'
  // Куртка: туловище, у плеч плавно переходит в рукава
  shell(tee, v => Math.abs(v.x) < .245, (v, n) => {
    const x = Math.abs(v.x), k = ss(x, .135, .215) * ss(v.y, 1.15, 1.20); if (k <= 0) return .014 + (v.y < .98 ? .006 : 0)
    const y = v.y - arm.y + .004, z = v.z - arm.z, r = Math.hypot(y, z) || 1, q = THREE.MathUtils.lerp(r + .012, .0585, k); v.y += y / r * (q - r); v.z += z / r * (q - r)
  }, cloth('jacket', `
    float open=.030+.030*smoothstep(1.30,.90,vB.y); if(uFit==0&&vB.z>0.&&ax<open) discard; if(vB.y<(uFit==3?.905:.865)) discard; if(uFit!=0&&vB.y>1.318-.10*max(0.,.06-ax)*step(0.,vB.z)) discard;
    if(uFit==0){ float yoke=S(1.178,vB.y); c=mix(${lilac},${light},yoke); c=mix(c,${cream},band(vB.y,1.170,1.182)*(1.-S(.2,ax)));
    if(vB.z>0.){ float e=ax-open; c=mix(c,${cream},1.-S(.010,e)); c=mix(c,vec3(.55,.54,.62),band(e,.0030,.0058)*(.6+.4*sin(vB.y*900.)));
      float px=band(vB.x,.077,.113), py=band(vB.y,1.100,1.133); c=mix(c,vec3(1.,.82,.45),px*py); c=mix(c,vec3(.93,.62,.28),px*py*(1.-band(vB.x,.081,.109)*band(vB.y,1.104,1.129)));
      float pk=band(ax-.092-(vB.y-.985)*.35,-.0012,.0012)*band(vB.y,.955,1.015); o*=1.-.45*pk; } }
    else if(uFit==1){ c=uA; if(vB.z>0.){ float w=.092-.030*smoothstep(.985,1.035,vB.y), pk=(1.-S(w,ax))*band(vB.y,.935,1.040), pi=(1.-S(w-.004,ax))*band(vB.y,.939,1.036); c=mix(c,uA*.88,pk); o*=1.-.40*(pk-pi);
      vec2 q=vec2(vB.x,vB.y-1.135)*24.; q.y-=sqrt(abs(q.x))*.62; float ht=1.-S(1.,dot(q,q)); c=mix(c,vec3(1.,.97,.93),ht); } }
    else if(uFit==2){ float st=fract(vB.y*13.); c=mix(uA,vec3(.97,.95,.91),band(st,.0,.42)); float zz=abs(fract(vB.x*22.)-.5)*.030; c=mix(c,uB,band(vB.y,1.150+zz,1.172+zz)); }
    else if(uFit==3){ vec3 g=vec3(vB.x,vB.y,vB.z)*30.; vec2 f=fract(g.xy+vec2(floor(g.y)*.5,0.))-.5; c=mix(uA,vec3(1.,.98,.95),1.-S(.17,length(f))); c=mix(c,vec3(1.,.98,.95),S(1.262,vB.y)); c=mix(c,uB*.75,band(vB.y,.955,.990)); if(vB.z>0.) c=mix(c,vec3(1.,.85,.5),1.-S(.013,length(vec2(vB.x,vB.y-.972)))); }
    else { vec3 g=vB*20.; vec2 f=fract(g.xy+vec2(floor(g.y)*.5,0.))-.5; float a=atan(f.y,f.x), r=length(f); c=mix(uB,vec3(1.,.98,.90),1.-S(.17+.07*cos(a*5.-1.57),r)); if(vB.z>0.){ c=mix(c,uA*.8,band(ax,.0085,.0105)); c=mix(c,vec3(1.),1.-S(.0055,length(vec2(vB.x,fract(vB.y*16.)/16.-.03)))); } }
    float rib=(1.-S(.899,vB.y))*float(uFit<3); c=mix(c,${dark}*(1.+.35*sin(atan(vB.x,vB.z)*150.)*rib),rib); c=mix(c,${cream},band(vB.y,.903,.909)*float(uFit<2));
    o*=1.-.28*smoothstep(1.24,1.16,vB.y)*smoothstep(.10,.17,ax); o*=1.-.22*smoothstep(1.29,1.335,vB.y);`, `
    float low=smoothstep(1.12,.93,vB.y)*smoothstep(.885,.93,vB.y); vec3 q=vB+vec3(0.,.012*noi(vB*14.),0.);
    if(uFit==2) h+=.0016*sin(vB.x*520.)*sin(vB.y*300.+3.*abs(sin(vB.x*260.))); h+=.0050*noi(q*vec3(9.,26.,9.))*(.35+low)+.0030*noi(q*vec3(30.,12.,30.)+4.)+.0045*smoothstep(.11,.18,ax)*noi(vec3(ax*38.,vB.y*14.,vB.z*14.));`))
  // Рукава с мягкими складками у локтя и манжеты
  shell(body, v => Math.abs(v.x) > .165 && Math.abs(v.x) < wrist + .010 && v.y > 1.15, v => {
    const x = Math.abs(v.x); if (x > wrist - .034) return .010
    const k = (x - .165) / (wrist - .2); return .0235 + .006 * Math.sin(Math.PI * Math.min(1, k)) + .004 * Math.exp(-(((x - wrist + .055) / .025) ** 2)) + .0022 * Math.sin(x * 74 + v.z * 30) * ss(x, .22, .3)
  }, cloth('sleeve', `
    float cuff=S(${W}-.036,ax);
    if(uFit==1) c=uA; else if(uFit==2) c=mix(uA,vec3(.97,.95,.91),band(fract(ax*13.),.0,.42)); else if(uFit==3) c=vec3(1.,.98,.95); else if(uFit==4){ vec2 f=fract(vec2(ax,vB.y+vB.z)*20.)-.5; c=mix(uB,vec3(1.,.98,.90),1.-S(.17+.07*cos(atan(f.y,f.x)*5.-1.57),length(f))); }
    else c=mix(${light},${lilac},S(${E}-.035,ax)); if(uFit==0) c=mix(c,${cream},max(band(ax,${W}-.060,${W}-.052),band(ax,${W}-.076,${W}-.068)));
    c=mix(c,${dark}*(1.+.35*sin(atan(vB.y-${arm.y.toFixed(3)},vB.z)*40.)),cuff*float(uFit<2)); if(uFit>1) c=mix(c,uA,cuff); if(uFit==0) c=mix(c,${lilac}*.8,band(ax,${E}-.037,${E}-.034)); o*=1.-.25*smoothstep(${W}-.05,${W}-.036,ax)*(1.-cuff);`, `
    float el=exp(-pow((ax-${E})/.055,2.)), wr=exp(-pow((ax-${W}+.06)/.035,2.)); vec3 q=vec3(ax+.010*noi(vB*22.),vB.yz);
    h=(.0022+.0062*el+.0050*wr)*noi(vec3(q.x*58.,q.y*16.,q.z*16.))+.0024*noi(q*34.);`))
  // Штаны по фигуре
  const leg = `float side=band(vB.z+.012,-.012,.012)*S(.05,ax); c=${dark}; c=mix(c,${lilac},side); c=mix(c,${cream},side*(1.-band(vB.z+.012,-.0085,.0085))*.9);
    float cuff=1.-S(${A}+.062,vB.y); c=mix(c,${navy}*(1.+.35*sin(atan(vB.z+.03,ax-.08)*46.)),cuff); c=mix(c,${navy},S(.985,vB.y)); if(uFit==4){ vec2 f=fract(vec2(vB.x+vB.z,vB.y)*20.)-.5; c=mix(uB,vec3(1.,.98,.90),1.-S(.17+.07*cos(atan(f.y,f.x)*5.-1.57),length(f))); c=mix(c,uA,cuff); } else if(uFit==3) c=mix(vec3(.97,.95,.95),uB,cuff*.6);
    o*=1.-.38*smoothstep(.84,.90,vB.y); o*=1.-.30*smoothstep(.06,.0,ax)*smoothstep(.62,.78,vB.y); o*=1.-.25*smoothstep(${A}+.10,${A}+.064,vB.y)*(1.-cuff);`
  shell(body, v => v.y < 1.03 && v.y > ankle + .004 && Math.abs(v.x) < .25, v => {
    if (v.y < ankle + .06) return .011; const k = (v.y - ankle) / (.8 - ankle)
    return .0125 + .013 * Math.exp(-(((v.y - ankle - .1) / .07) ** 2)) + .007 * ss(1 - k, .15, .6) + .0015 * Math.sin(v.y * 62 + v.z * 24) * (1 - ss(v.y, .5, .6))
  }, cloth('pants', leg, `
    float kn=exp(-pow((vB.y-${K})/.07,2.)), an=exp(-pow((vB.y-${A}-.10)/.055,2.)), hp=smoothstep(.70,.82,vB.y)*smoothstep(.10,.0,ax); vec3 q=vec3(vB.x,vB.y+.014*noi(vB*16.),vB.z);
    h=(1.-.8*smoothstep(.70,.80,vB.y))*(.0020+.0055*kn+.0085*an+.0018*hp)*noi(vec3(q.x*18.,q.y*52.,q.z*18.))+.0030*noi(q*vec3(26.,9.,26.));`, { rough: .7, sheen: .12, sheenColor: 0x6f6fb0 }))
  { // Юбка: верх держится на поясе, низ едет за ногами, поэтому в ней можно сидеть
    const N = 128, R = 18, pos = [], si = [], sw = [], ix = [], B = body.skeleton.bones, id = n => B.indexOf(vrm.humanoid.getRawBoneNode(n)), h = id('hips'), l = id('leftUpperLeg'), rr = id('rightUpperLeg'), z0 = at('hips').z
    if (Math.min(h, l, rr) >= 0) {
      for (let j = 0; j <= R; j++) for (let i = 0; i <= N; i++) { const t = j / R, a = i / N * Math.PI * 2, f = 1 + .055 * t * Math.sin(a * 16), x = Math.sin(a) * (.140 + .115 * t ** .75) * f, z = Math.cos(a) * (.118 + .105 * t ** .75) * f, y = 1.000 - .315 * t, k = ss(t, .10, .8) * .92, q = ss(x, -.08, .08); pos.push(x, y, z + z0 + .004); si.push(h, l, rr, 0); sw.push(1 - k, k * q, k * (1 - q), 0); if (j < R && i < N) { const p = j * (N + 1) + i; ix.push(p, p + N + 1, p + 1, p + 1, p + N + 1, p + N + 2) } }
      const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('rest', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('skinIndex', new THREE.Uint16BufferAttribute(si, 4)); g.setAttribute('skinWeight', new THREE.Float32BufferAttribute(sw, 4)); g.setIndex(ix); g.computeVertexNormals()
      const m = new THREE.SkinnedMesh(g, cloth('skirt', `c=uA; if(uFit==3){ vec2 f=fract(vec2(atan(vB.x,vB.z)*7.,vB.y*30.)+vec2(floor(vB.y*30.)*.5,0.))-.5; c=mix(c,vec3(1.,.98,.95),1.-S(.17,length(f))); } else { float gx=fract(atan(vB.x,vB.z)*5.09), gy=fract(vB.y*16.); c=mix(c,uB,.55*band(gx,.1,.35)); c=mix(c,vec3(1.,.98,.95),.6*band(gy,.42,.52)); }
        c=mix(c,vec3(1.,.98,.95),1.-S(.700,vB.y)); c=mix(c,uB*.75,S(.978,vB.y)); o*=.80+.20*sin(atan(vB.x,vB.z)*16.);`, 'h=.003*noi(vB*vec3(30.,9.,30.));', { lap: `\n{ float k=uSit*smoothstep(.99,.86,rest.y), c=${z0.toFixed(4)}; transformed.z=mix(transformed.z,c+(transformed.z-c)*(transformed.z>c?.70:.45),k); transformed.x*=1.-.16*k; }` }))
      m.bind(body.skeleton, body.bindMatrix); m.frustumCulled = false; m.visible = false; body.parent.add(m); worn.skirt.push(m)
    } }
  if (shoes) shell(shoes, () => true, () => .004, cloth('shoes', `
    c=${cream}; float sole=1.-S(.024,vB.y); if(vB.z<-.03) c=mix(c,${lilac},S(.046,vB.y)); if(vB.z>.02) c=mix(c,${dark},band(vB.y,.050,.0545)); c=mix(c,vec3(.93,.90,1.),sole); c=mix(c,${lilac},band(vB.y,.009,.015)); o*=1.-.3*band(vB.y,.024,.032);`,
    'h=.0012*noi(vB*60.);', { rough: .48, sheen: .1 }))
  // Лишнее под одеждой
  trim(tee, v => Math.abs(v.x) < .11 && v.z > .01); trim(body, v => !(v.y < 1.0 && v.y > ankle + .03 && Math.abs(v.x) < .25) && !(Math.abs(v.x) > .2 && Math.abs(v.x) < wrist - .03))
  vrm.scene.traverse(o => { if (o.isMesh) [].concat(o.material).forEach(m => { if (/Bottoms_01|Shoes_01/.test(m.name)) m.visible = false }) })
  // Капюшон, шнурки, заколка-звезда
  const solid = (hex, rough = .75, metal = 0) => new THREE.MeshPhysicalMaterial({ color: hex, roughness: rough, metalness: metal, sheen: metal ? 0 : .5, sheenColor: new THREE.Color(0xcfc4ff) })
  const pin = (mesh, bone, x, y, z, rx = 0, ry = 0, rz = 0) => { mesh.position.set(x, y, z); mesh.rotation.set(rx, ry, rz); vrm.scene.add(mesh); mesh.updateMatrixWorld(true); vrm.humanoid.getRawBoneNode(bone).attach(mesh); return mesh }
  const neck = at('neck'), head = at('head')
  const hoodG = new THREE.TorusGeometry(.072, .026, 24, 64, Math.PI * 1.5); hoodG.rotateZ(Math.PI * .75 + Math.PI); hoodG.setAttribute('rest', hoodG.attributes.position.clone())
  const hood = new THREE.Mesh(hoodG, cloth('hood', `c=${light};`, 'h=.006*noi(vB*vec3(34.,34.,20.));')); hood.scale.set(1.12, 1, 1.15); worn.hood.push(hood); pin(hood, 'upperChest', 0, neck.y + .002, neck.z - .012, -Math.PI / 2 + .28)
  for (const s of [-1, 1]) {
    worn.strings.push(pin(new THREE.Mesh(new THREE.CapsuleGeometry(.0032, .085, 6, 12), solid(0xf2ece2)), 'upperChest', s * .043, neck.y - .10, .114, -.12, 0, s * .05),
    pin(new THREE.Mesh(new THREE.CylinderGeometry(.0042, .0042, .012, 12), solid(0xd9d9e6, .25, .9)), 'upperChest', s * .0452, neck.y - .149, .1195, -.12, 0, s * .05))
  }
  // Заколка садится на самую внешнюю прядь у виска
  const clip = new THREE.Vector3(.07, head.y + .125, .06), hv = new THREE.Vector3(); let far = -1
  vrm.scene.traverse(o => { if (!o.isSkinnedMesh || ![].concat(o.material).some(m => /^(N\d+_)*.*Hair_00_HAIR/.test(m.name))) return
    const P = o.geometry.attributes.position; for (let i = 0; i < P.count; i++) { hv.fromBufferAttribute(P, i); const k = hv.x * .72 + hv.z * .7; if (Math.abs(hv.y - head.y - .125) < .008 && hv.x > .05 && k > far) { far = k; clip.copy(hv) } } })
  const st = new THREE.Shape(); for (let i = 0; i < 10; i++) { const a = i * Math.PI / 5 + Math.PI / 2, r = i % 2 ? .0085 : .018; st[i ? 'lineTo' : 'moveTo'](Math.cos(a) * r, Math.sin(a) * r) }
  pin(new THREE.Mesh(new THREE.ExtrudeGeometry(st, { depth: .004, bevelSize: .0015, bevelThickness: .0015, bevelSegments: 3 }), solid(0xffc94d, .28, .55)), 'head', clip.x, clip.y, clip.z, -.2, .8, .2)
  // Глаза и сиреневые кончики волос
  recolor(vrm.scene, /EyeIris/i, [18, 74, 92], [140, 240, 222], .9)
  vrm.scene.traverse(o => { if (!o.isSkinnedMesh || ![].concat(o.material).some(m => /HAIR/.test(m.name))) return
    const P = o.geometry.attributes.position, col = new Float32Array(P.count * 3); for (let i = 0; i < P.count; i++) { const k = 1 - THREE.MathUtils.smoothstep(P.getY(i), 1.08, 1.40); col[i * 3] = 1 - .18 * k; col[i * 3 + 1] = 1 - .42 * k; col[i * 3 + 2] = 1 }
    o.geometry.setAttribute('color', new THREE.BufferAttribute(col, 3)); [].concat(o.material).forEach(m => { m.vertexColors = true; m.needsUpdate = true }) })
}
