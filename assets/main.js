{
const S = window.SITE || {}, P = window.PROJECTS || [];
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const RM = matchMedia('(prefers-reduced-motion: reduce)').matches;
const FINE = matchMedia('(hover: hover) and (pointer: fine)').matches;
const G = window.gsap, ST = window.ScrollTrigger;
const MO = !RM && !!G;            // анимации включены
const SC = MO && !!ST;            // анимации на прокрутке
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const root = document.documentElement;
root.classList.add('js');
if (SC) G.registerPlugin(ST);
const tgUrl = 'https://t.me/' + (S.telegram || '');
const ARROW = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M5 12h14M13 6l6 6-6 6"/></svg>';
let cur = null, pv = null, pvX, pvY;
const store = (k, v) => { try { if (v === undefined) return sessionStorage.getItem(k); sessionStorage.setItem(k, v); } catch (_) { return null; } };

/* ---------- данные из data.js ---------- */
$$('[data-tg]').forEach(a => a.href = tgUrl);
if (S.telegram) $$('[data-tg-name]').forEach(e => e.textContent = '@' + S.telegram);
if (S.name) $$('[data-name]').forEach(e => e.textContent = S.name);
if (S.partner) $$('[data-partner]').forEach(e => e.textContent = S.partner);
if (S.partnerText) $$('[data-partner-text]').forEach(e => e.textContent = S.partnerText);
$$('[data-year]').forEach(e => e.textContent = new Date().getFullYear());

/* ---------- текст, который перекатывается при наведении ---------- */
$$('[data-roll]').forEach(a => {
  const t = a.textContent.trim();
  a.innerHTML = `<span class="roll"><span data-t="${esc(t)}">${esc(t)}</span></span>`;
});

/* ---------- разбивка текста на слова и буквы ---------- */
function split(el, mode = 'ch') {
  const out = [];
  const walk = node => [...node.childNodes].forEach(c => {
    if (c.nodeType === 3) {
      const f = document.createDocumentFragment();
      c.textContent.split(/([ \n\t]+)/).forEach(w => {
        if (!w) return;
        if (/^[ \n\t]+$/.test(w)) { f.append(' '); return; }
        const ws = document.createElement('span'); ws.className = 'wd';
        if (mode === 'ch') [...w].forEach(ch => { const s = document.createElement('span'); s.className = 'ch'; s.textContent = ch; ws.append(s); out.push(s); });
        else { ws.textContent = w; out.push(ws); }
        f.append(ws);
      });
      c.replaceWith(f);
    } else if (c.nodeType === 1) walk(c);
  });
  walk(el);
  return out;
}

/* ---------- плавная прокрутка ---------- */
let lenis = null;
if (MO && window.Lenis) {
  lenis = new window.Lenis({ lerp: 0.1 });
  if (SC) lenis.on('scroll', ST.update);
  G.ticker.add(t => lenis.raf(t * 1000));
  G.ticker.lagSmoothing(0);
}

/* ---------- иллюстрации проектов ---------- */
const bar = d => `<div class="bar"><i></i><i></i><i></i><span>${esc(d)}</span></div>`;
const ART = {
  learn: p => `<div class="mk">${bar(p.demo ? 'ДЕМОНСТРАЦИЯ' : (p.domain || p.title))}<div class="lrn"><aside>${['Введение', 'Основы', 'Практика', 'Проект', 'Итоги'].map((t, i) => `<span class="${i < 2 ? 'ok' : i == 2 ? 'now' : ''}">${t}</span>`).join('')}</aside><div class="lm"><div class="vid"><i></i></div><b>Урок 3. Практика</b><div class="prg"><i style="--p:58%"></i></div><div class="lc"><span></span><span></span><span></span></div></div></div></div>`,
  landing: p => `<div class="mk">${bar(p.demo ? 'ДЕМОНСТРАЦИЯ' : (p.domain || p.title))}<div class="lp"><nav><b>${esc(p.title)}</b><span><span>О нас</span><span>Цены</span></span></nav><div class="lph"><h4>${esc(p.headline || p.short)}</h4><em>Оставить заявку</em></div><div class="row3"><span></span><span></span><span></span></div></div></div>`,
  bot: p => `<div class="ph"><div class="scr"><div class="tgh"><i></i><div><b>${esc(p.title)}</b>бот</div></div><div class="chat"><div class="msg u">/start</div><div class="msg">Привет! Чем помочь?</div><div class="msg u">Оформить заказ</div><div class="msg">Готово, заявка принята</div></div></div></div>`,
  app: p => `<div class="ph"><div class="scr"><div class="apps"><b>${esc(p.title)}</b><div class="apc o">Сегодня<strong>3 задачи</strong></div><div class="apr"><span></span><span></span></div><div class="apc">Прогресс<div class="prg"><i style="--p:70%"></i></div></div></div></div></div>`
};
const art = p => p.accent ? `<div class="art demo-art" style="--demo-accent:${esc(p.accent)}"><div class="mk">${bar(p.type)}<div class="demo-screen"><div class="demo-kicker">${esc(p.sector)}</div><strong>${esc(p.title)}</strong><div class="demo-features">${p.result.map((r,i) => `<span><i>0${i+1}</i>${esc(r)}</span>`).join("")}</div></div></div></div>` : `<div class="art">${(ART[p.art] || ART.landing)(p)}</div>`;
const row = p => `<a class="wr" href="case.html#${esc(p.id)}" data-cur="Смотреть" data-pv="${esc(p.id)}"><div class="wa">${art(p)}</div><h3>${esc(p.title)}</h3><p class="work-desc">${esc(p.short)}</p><div class="wm"><b>${esc(p.type)}${p.demo ? " · Демо" : p.concept ? " · Концепция" : ""}</b>${esc(p.sector || p.year)}</div><span class="work-more">Подробнее ${ARROW}</span></a>`;
const catalogRow = p => `<article class="wr catalog-card">
  <a class="wa" href="${esc(p.demo ? p.link : 'case.html#'+p.id)}" aria-label="${esc(p.demo ? 'Посмотреть демо: '+p.title : 'Подробнее: '+p.title)}">${art(p)}</a>
  <h3><a href="case.html#${esc(p.id)}">${esc(p.title)}</a></h3>
  <p class="work-desc">${esc(p.short)}</p><div class="wm"><b>${esc(p.type)} · ${p.demo ? 'Демо' : p.concept ? 'Концепция' : esc(p.year)}</b>${esc(p.sector || p.year)}</div>
  <div class="work-actions"><a href="case.html#${esc(p.id)}">Подробнее</a>${p.link ? `<a class="demo-button" href="${esc(p.link)}" target="_blank" rel="noopener">Открыть ${ARROW}</a>` : ''}</div>
</article>`;
const slot = `<a class="wr slot" href="contact.html" data-cur="Написать"><h3>Ваш проект</h3><div class="wm"><b>Следующий кейс</b>Расскажите о задаче</div></a>`;

const home = $('#home-works');
if (home) home.innerHTML = P.slice(0, 4).map(row).join('') + slot;

const list = $('#works');
if (list) {
  const fl = $('#filter'), sf = $('#sector-filter'), count = $('#catalog-count');
  let selectedType = 'Все', selectedSector = 'Все';
  const draw = () => {
    const visible = P.filter(p => (selectedType === 'Все' || p.type === selectedType) && (selectedSector === 'Все' || p.sector === selectedSector));
    list.innerHTML = visible.length ? visible.map(catalogRow).join('') : '<p class="catalog-empty">Нет проектов с этими фильтрами. Выберите другую сферу или тип.</p>';
    if (count) count.textContent = 'Показано: ' + visible.length + ' из ' + P.length;
    bindAll(list);
  };
  const mount = (el, key, values, choose) => {
    if (!el) return;
    el.innerHTML = ['Все', ...values].map(t => `<label class="opt"><input type="radio" name="${key}" ${t === 'Все' ? 'checked' : ''} value="${esc(t)}"><span>${esc(t)}</span></label>`).join('');
    el.addEventListener('change', e => { choose(e.target.value); draw(); });
  };
  mount(fl,'flt-type',[...new Set(P.map(p => p.type))],v => selectedType = v);
  mount(sf,'flt-sector',[...new Set(P.map(p => p.sector).filter(Boolean))],v => selectedSector = v);
  draw();
}

const cs = $('#case');
if (cs) {
  const render = () => {
    const id = location.hash.slice(1);
    const i = id ? P.findIndex(p => p.id == id) : 0;
    const p = P[i];
    if (!p) { cs.innerHTML = '<section class="band ph1"><p>Проект не найден.</p></section>'; return; }
    const nx = P.length > 1 ? P[(i + 1) % P.length] : null;
    document.title = p.title + ' — Амиран Ахмедов';
    cs.innerHTML = `
      <section class="band ph1" style="padding-bottom:0">
        <a class="back" href="works.html">← Все работы</a>
        <h1 data-split>${esc(p.title)}</h1>
        <p data-r>${esc(p.short)}</p>${p.demo ? `<p class="demo-note">Самостоятельный демонстрационный концепт: без подтверждения заказа или партнёрства с компанией. Доступен в режиме просмотра.</p>` : ""}
        <div class="meta" data-r><span class="tag">${esc(p.type)}</span><span class="tag">${p.demo ? "Демонстрационный концепт" : p.concept ? "Концепция" : esc(p.year)}</span>${p.link ? `<a class="btn mag" href="${esc(p.link)}" target="_blank" rel="noopener">${p.demo ? "Посмотреть демо" : "Открыть проект"} ${ARROW}</a>` : ''}</div>
      </section>
      <section class="band big" style="padding-block:clamp(40px,5vw,80px)"><div data-r>${art(p)}</div></section>
      <section class="band" style="padding-top:0">
        <div class="psr">
          <div data-r><h3>Задача</h3><p>${esc(p.problem)}</p></div>
          <div data-r><h3>Решение</h3><p>${esc(p.solution)}</p></div>
          <div data-r><h3>${p.demo || p.concept ? "Что показывает пример" : "Результат"}</h3><ul>${(p.result || []).map(r => `<li>${esc(r)}</li>`).join('')}</ul></div>
        </div>
        ${p.stack?.length ? `<div style="margin-top:clamp(48px,6vw,96px)" data-r><h3 class="lbl" style="margin-bottom:16px">Что делал</h3><div class="chips">${p.stack.map(s => `<span class="tag">${esc(s)}</span>`).join('')}</div></div>` : ''}
      </section>
      ${nx ? `<a class="next" href="case.html#${esc(nx.id)}" data-cur="Дальше"><small>Следующий проект</small><b>${esc(nx.title)}</b></a>`
           : `<a class="next" href="contact.html" data-cur="Написать"><small>Следующий кейс может быть вашим</small><b>Обсудить задачу</b></a>`}`;
    bindAll(cs);
    if (lenis) lenis.scrollTo(0, { immediate: true }); else scrollTo(0, 0);
    if (SC) ST.refresh();
  };
  addEventListener('hashchange', render);
  render();
}

/* ---------- появление элементов ---------- */
function reveal(scope = document) {
  $$('[data-split]', scope).forEach(h => {
    if (h.dataset.done) return; h.dataset.done = 1;
    const c = split(h);
    h.style.visibility = 'visible';
    if (SC) G.from(c, { yPercent: 115, rotate: 6, duration: 1.2, ease: 'expo.out', stagger: 0.022, scrollTrigger: { trigger: h, start: 'top 92%' } });
  });
  if (!SC) return;
  $$('[data-r]', scope).forEach(el => {
    if (el.dataset.done) return; el.dataset.done = 1;
    G.from(el, { y: 70, opacity: 0, duration: 1.3, ease: 'expo.out', scrollTrigger: { trigger: el, start: 'top 92%' } });
  });
  $$('[data-par]', scope).forEach(el => {
    if (el.dataset.done) return; el.dataset.done = 1;
    G.to(el, { yPercent: +el.dataset.par, ease: 'none', scrollTrigger: { trigger: el, start: 'top bottom', end: 'bottom top', scrub: true } });
  });
}

/* ---------- прелоадер и первый экран ---------- */
function heroIntro() {
  const nm = $('.name'); if (!nm) return;
  const lines = $$('.lnm', nm);
  const chs = lines.flatMap(l => split(l));
  nm.style.visibility = 'visible';
  if (!MO) return;
  G.from(chs, { yPercent: 120, rotate: 10, duration: 1.4, ease: 'expo.out', stagger: 0.04 });
  G.from('.htop>*, .hbot>*', { y: 40, opacity: 0, duration: 1.2, ease: 'expo.out', stagger: 0.08, delay: 0.5 });
  if (SC) {
    const t = { trigger: '.hero', start: 'top top', end: 'bottom top', scrub: true };
    G.to(lines[0], { xPercent: -14, ease: 'none', scrollTrigger: t });
    G.to(lines[1], { xPercent: 12, ease: 'none', scrollTrigger: { ...t } });
    G.to('.hbot', { y: -80, opacity: 0, ease: 'none', scrollTrigger: { ...t, end: '60% top' } });
  }
  if (FINE) {           // жирность букв тянется к курсору
    const hero = $('.hero');
    let raf = 0, px = 0, py = 0;
    const upd = () => {
      raf = 0;
      chs.forEach(c => {
        const r = c.getBoundingClientRect();
        const d = Math.hypot(px - (r.left + r.width / 2), py - (r.top + r.height / 2));
        c.style.fontWeight = Math.round(300 + 600 * Math.max(0, 1 - d / 420));
      });
    };
    hero.addEventListener('pointermove', e => { px = e.clientX; py = e.clientY; if (!raf) raf = requestAnimationFrame(upd); });
    hero.addEventListener('pointerleave', () => chs.forEach(c => c.style.fontWeight = ''));
  }
}
const pre = $('.pre');
if (pre) {
  if (!MO || store('seen') || root.classList.contains('enter')) { pre.remove(); heroIntro(); }
  else {
    lenis?.stop();
    const n = $('b', pre), o = { v: 0 };
    G.to(o, { v: 100, duration: 1.4, ease: 'power2.inOut', onUpdate: () => { n.textContent = Math.round(o.v); pre.style.setProperty('--p', o.v + '%'); } });
    G.to(pre, { yPercent: -100, duration: 1.1, ease: 'expo.inOut', delay: 1.55, onStart: () => setTimeout(heroIntro, 300), onComplete: () => { pre.remove(); lenis?.start(); } });
  }
  store('seen', 1);
} else heroIntro();

/* ---------- живое поле линий на первом экране ---------- */
const cv = $('#field');
if (cv) {
  const ctx = cv.getContext('2d');
  const css = getComputedStyle(root);
  const INK = '241,240,234', ACC = css.getPropertyValue('--acc').trim() || '#3b3bff';
  let W = 0, H = 0, pts = [], t = 0, cx = 0, cy = 0, mx = null, my = null, on = true;
  const size = () => {
    const dpr = Math.min(devicePixelRatio || 1, 2);
    W = cv.clientWidth; H = cv.clientHeight;
    cv.width = W * dpr; cv.height = H * dpr; ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const step = W < 600 ? 30 : 42; pts = [];
    for (let y = step / 2; y < H; y += step) for (let x = step / 2; x < W; x += step) pts.push([x, y]);
    cx = W / 2; cy = H / 2;
  };
  const draw = () => {
    ctx.clearRect(0, 0, W, H);
    const tx = mx ?? W * (0.5 + 0.32 * Math.sin(t * 0.5)), ty = my ?? H * (0.42 + 0.22 * Math.sin(t * 0.8));
    cx += (tx - cx) * 0.08; cy += (ty - cy) * 0.08;
    const R = Math.max(W, H) * 0.45;
    ctx.lineCap = 'round';
    for (const [x, y] of pts) {
      const dx = cx - x, dy = cy - y, d = Math.hypot(dx, dy);
      const k = Math.max(0, 1 - d / R);
      const a = Math.atan2(dy, dx) + Math.sin(t * 1.5 + (x + y) * 0.012) * 0.25 * (1 - k);
      const len = 4 + 20 * k * k;
      const ux = Math.cos(a) * len / 2, uy = Math.sin(a) * len / 2;
      ctx.strokeStyle = k > 0.62 ? ACC : `rgba(${INK},${(0.1 + 0.55 * k).toFixed(3)})`;
      ctx.lineWidth = k > 0.62 ? 2.2 : 1.4;
      ctx.beginPath(); ctx.moveTo(x - ux, y - uy); ctx.lineTo(x + ux, y + uy); ctx.stroke();
    }
  };
  const loop = () => { if (on) { t += 0.016; draw(); } requestAnimationFrame(loop); };
  size();
  const ro = new ResizeObserver(size); ro.observe(cv);
  if (RM) draw();
  else {
    const hero = cv.parentElement;
    if (FINE) {
      hero.addEventListener('pointermove', e => { const r = cv.getBoundingClientRect(); mx = e.clientX - r.left; my = e.clientY - r.top; });
      hero.addEventListener('pointerleave', () => { mx = my = null; });
    }
    const vis = new IntersectionObserver(es => { on = es[0].isIntersecting; });
    vis.observe(cv);
    loop();
  }
}

/* ---------- текст, проявляющийся по словам ---------- */
$$('[data-words]').forEach(p => {
  const w = split(p, 'w');
  if (SC) G.fromTo(w, { opacity: 0.14 }, { opacity: 1, stagger: 0.1, ease: 'none', scrollTrigger: { trigger: p, start: 'top 82%', end: 'bottom 50%', scrub: true } });
});

/* ---------- горизонтальная лента услуг ---------- */
const hs = $('.hs');
if (hs && SC) {
  G.matchMedia().add('(min-width: 861px)', () => {
    const tr = $('.hs-t', hs);
    const dist = () => tr.scrollWidth - innerWidth;
    const tw = G.to(tr, { x: () => -dist(), ease: 'none', scrollTrigger: { trigger: hs, pin: true, scrub: 0.8, end: () => '+=' + dist(), invalidateOnRefresh: true } });
    $$('.panel h3', hs).forEach(h => G.from(h, { xPercent: 40, ease: 'none', scrollTrigger: { trigger: h, containerAnimation: tw, start: 'left 100%', end: 'left 50%', scrub: true } }));
    $$('.mot', hs).forEach(m => G.from(m, { rotate: -14, scale: 0.7, ease: 'none', scrollTrigger: { trigger: m, containerAnimation: tw, start: 'left 100%', end: 'left 45%', scrub: true } }));
  });
}

/* ---------- бегущие строки ускоряются от прокрутки ---------- */
if (SC && $('.mq')) {
  const rows = $$('.mq>div').map(d => d.getAnimations ? d.getAnimations()[0] : null).filter(Boolean);
  const st = { v: 1, sk: 0 };
  const apply = () => { rows.forEach(a => a.playbackRate = st.v); G.set('.mq', { skewX: st.sk }); };
  ST.create({
    start: 0, end: 'max',
    onUpdate: s => {
      const v = s.getVelocity();
      G.to(st, { v: 1 + Math.min(Math.abs(v) / 300, 7), sk: G.utils.clamp(-12, 12, v / -220), duration: 0.25, overwrite: true, onUpdate: apply,
        onComplete: () => G.to(st, { v: 1, sk: 0, duration: 1.4, ease: 'power3.out', onUpdate: apply }) });
    }
  });
}

/* ---------- курсор, магниты, превью проектов ---------- */
if (FINE && MO) {
  cur = document.createElement('div'); cur.className = 'cur'; cur.innerHTML = '<em></em>'; cur.setAttribute('aria-hidden', 'true');
  pv = document.createElement('div'); pv.className = 'pv'; pv.setAttribute('aria-hidden', 'true');
  document.body.append(cur, pv);
  const cx = G.quickTo(cur, 'x', { duration: 0.35, ease: 'power3' }), cy = G.quickTo(cur, 'y', { duration: 0.35, ease: 'power3' });
  G.set(pv, { xPercent: -50, yPercent: -50, scale: 0.6 });
  pvX = G.quickTo(pv, 'x', { duration: 0.7, ease: 'power3' }); pvY = G.quickTo(pv, 'y', { duration: 0.7, ease: 'power3' });
  addEventListener('pointermove', e => { cx(e.clientX); cy(e.clientY); pvX(e.clientX); pvY(e.clientY); cur.classList.add('on'); }, { passive: true });
  document.addEventListener('pointerleave', () => cur.classList.remove('on'));
}
function bindAll(scope = document) {
  reveal(scope);
  bindLinks(scope);
  if (!cur) return;
  $$('a,button,label,summary,[data-cur]', scope).forEach(a => {
    if (a.dataset.cb) return; a.dataset.cb = 1;
    a.addEventListener('pointerenter', () => { const l = a.dataset.cur; cur.classList.add(l ? 'lb' : 'hv'); cur.firstChild.textContent = l || ''; });
    a.addEventListener('pointerleave', () => cur.classList.remove('lb', 'hv'));
  });
  $$('.mag', scope).forEach(b => {
    if (b.dataset.mb) return; b.dataset.mb = 1;
    const x = G.quickTo(b, 'x', { duration: 0.9, ease: 'elastic.out(1,0.4)' }), y = G.quickTo(b, 'y', { duration: 0.9, ease: 'elastic.out(1,0.4)' });
    b.addEventListener('pointermove', e => { const r = b.getBoundingClientRect(); x((e.clientX - r.left - r.width / 2) * 0.35); y((e.clientY - r.top - r.height / 2) * 0.35); });
    b.addEventListener('pointerleave', () => { x(0); y(0); });
  });
  $$('[data-pv]', scope).forEach(r => {
    if (r.dataset.pb) return; r.dataset.pb = 1;
    const p = P.find(q => q.id == r.dataset.pv);
    r.addEventListener('pointerenter', () => { pv.innerHTML = art(p); G.to(pv, { opacity: 1, scale: 1, rotate: -3, duration: 0.6, ease: 'expo.out' }); });
    r.addEventListener('pointerleave', () => G.to(pv, { opacity: 0, scale: 0.6, rotate: 0, duration: 0.4, ease: 'power3.out' }));
  });
}

/* ---------- переходы между страницами ---------- */
const trn = document.createElement('div'); trn.className = 'tr'; trn.innerHTML = '<i></i>'.repeat(5); document.body.append(trn);
function bindLinks(scope = document) {
  if (!MO) return;
  $$('a[href]', scope).forEach(a => {
    if (a.dataset.lb) return; a.dataset.lb = 1;
    a.addEventListener('click', e => {
      const href = a.getAttribute('href');
      if (e.metaKey || e.ctrlKey || e.shiftKey || a.target || !href || href.startsWith('#') || /^[a-z]+:/i.test(href)) return;
      const u = new URL(href, location.href);
      root.classList.remove('menu');
      if (u.pathname === location.pathname) return;
      e.preventDefault();
      store('w', 1);
      G.to($$('i', trn), { scaleY: 1, duration: 0.6, ease: 'expo.inOut', stagger: 0.05, onComplete: () => { location.href = u.href; } });
    });
  });
}
addEventListener('pageshow', e => { if (e.persisted && G) { G.set($$('i', trn), { scaleY: 0 }); root.classList.remove('menu', 'enter'); } });

bindAll();

/* ---------- шапка: прячется при прокрутке вниз ---------- */
const hd = $('.hd');
let lastY = 0;
const onScroll = () => {
  const y = scrollY;
  hd.classList.toggle('sc', y > 40);
  hd.classList.toggle('hide', y > 300 && y > lastY && !root.classList.contains('menu'));
  lastY = y;
};
addEventListener('scroll', onScroll, { passive: true });
onScroll();

$('.mbtn')?.addEventListener('click', e => {
  const open = root.classList.toggle('menu');
  e.currentTarget.setAttribute('aria-expanded', open);
  e.currentTarget.textContent = open ? 'Закрыть' : 'Меню';
  if (lenis) open ? lenis.stop() : lenis.start();
});

/* ---------- бриф на странице контактов ---------- */
const form = $('#brief');
if (form) {
  const out = $('#msg'), st = $('#st');
  const val = n => $$(`[name="${n}"]:checked`, form).map(i => i.value);
  const low = s => /^[А-ЯЁ][а-яё]/.test(s) ? s[0].toLowerCase() + s.slice(1) : s;
  const build = () => {
    const nm = $('#nm').value.trim(), need = val('need'), t = val('time')[0], d = $('#desc').value.trim();
    const lines = ['Привет, Амиран!' + (nm ? ' Меня зовут ' + nm + '.' : '')];
    lines.push('Нужно: ' + (need.length ? need.map(low).join(', ') : 'пока не решил(а)') + '.');
    if (t) lines.push('Сроки: ' + low(t) + '.');
    lines.push('Подскажите, пожалуйста, стоимость в сумах.');
    if (d) lines.push('', 'Задача: ' + d);
    return lines.join('\n');
  };
  const upd = () => { out.textContent = build(); };
  form.addEventListener('input', upd); form.addEventListener('change', upd);
  form.addEventListener('submit', e => e.preventDefault());
  $('#copy').addEventListener('click', async () => {
    try { await navigator.clipboard.writeText(build()); st.textContent = 'Скопировано. Откройте Telegram и вставьте текст.'; }
    catch (_) {
      const r = document.createRange(); r.selectNodeContents(out);
      const s = getSelection(); s.removeAllRanges(); s.addRange(r);
      st.textContent = 'Текст выделен — скопируйте его вручную.';
    }
  });
  upd();
}

if (SC && document.fonts) document.fonts.ready.then(() => ST.refresh());
}

;(()=>{const S=window.SITE||{};const on=!!S.telegram;document.querySelectorAll(on?'.tg-off':'.tg-on,[data-tg]').forEach(e=>e.remove());})();
