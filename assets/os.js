/* AmirOS — портфолио в виде рабочего стола с окнами. Данные берутся из data.js */
(() => {
const S = window.SITE || {}, P = window.PROJECTS || [];
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = s => String(s ?? '').replace(/[&<>"']/g, ch => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch]));
const G = window.gsap, RM = matchMedia('(prefers-reduced-motion: reduce)').matches, MO = G && !RM;
const root = document.documentElement;
const snd = new Proxy({}, { get: (_, k) => (...a) => window.SND?.[k]?.(...a) });
const tg = 'https://t.me/' + (S.telegram || '');
const os = $('#os'), desk = $('#desk'), iconsEl = $('#icons'), tabs = $('#tabs'), widgets = $('#widgets');
const small = () => innerWidth < 760;
const ARROW = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6"/></svg>';

$$('[data-tg]').forEach(a => S.telegram ? a.href = tg : a.remove());
if (S.telegram) $$('[data-tg-name]').forEach(e => e.textContent = '@' + S.telegram);

/* ---------- иконки ---------- */
const IC = {
  folder: '<svg viewBox="0 0 64 64"><path d="M5 15a4 4 0 0 1 4-4h15l6 6h25a4 4 0 0 1 4 4v29a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z" fill="#fff"/><path d="M5 25h54v25a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4z" fill="#dcdcff"/><path d="M5 25h54" stroke="#0c0c0c" stroke-width="2"/></svg>',
  doc: '<svg viewBox="0 0 64 64"><path d="M14 5h26l12 12v42H14z" fill="#fff"/><path d="M40 5v12h12" fill="#dcdcff"/><path d="M21 28h22M21 36h22M21 44h14" stroke="#3b3bff" stroke-width="3" stroke-linecap="round"/></svg>',
  grid: '<svg viewBox="0 0 64 64"><rect x="8" y="8" width="21" height="21" rx="5" fill="#fff"/><rect x="35" y="8" width="21" height="21" rx="5" fill="#dcdcff"/><rect x="8" y="35" width="21" height="21" rx="5" fill="#dcdcff"/><rect x="35" y="35" width="21" height="21" rx="10.5" fill="#fff"/></svg>',
  form: '<svg viewBox="0 0 64 64"><rect x="10" y="6" width="44" height="52" rx="5" fill="#fff"/><rect x="17" y="16" width="8" height="8" rx="2" fill="#3b3bff"/><path d="M30 20h16" stroke="#0c0c0c" stroke-width="3" stroke-linecap="round"/><rect x="17" y="30" width="8" height="8" rx="2" fill="none" stroke="#3b3bff" stroke-width="2.5"/><path d="M30 34h16" stroke="#0c0c0c" stroke-width="3" stroke-linecap="round"/><rect x="17" y="44" width="29" height="6" rx="3" fill="#3b3bff"/></svg>',
  link: '<svg viewBox="0 0 64 64"><circle cx="24" cy="32" r="16" fill="#fff"/><circle cx="40" cy="32" r="16" fill="none" stroke="#fff" stroke-width="4"/><path d="M32 18.2a16 16 0 0 1 0 27.6a16 16 0 0 1 0-27.6z" fill="#0c0c0c"/></svg>',
  plane: '<svg viewBox="0 0 64 64"><circle cx="32" cy="32" r="27" fill="#fff"/><path d="M15 31 47 18l-6 29-10-8-5 7-1-10 16-14-19 12z" fill="#3b3bff"/></svg>',
  trash: '<svg viewBox="0 0 64 64"><path d="M14 18h36l-3 38H17z" fill="#fff"/><rect x="10" y="12" width="44" height="6" rx="3" fill="#dcdcff"/><path d="M26 26v22M32 26v22M38 26v22" stroke="#3b3bff" stroke-width="3" stroke-linecap="round"/></svg>',
  globe: '<svg viewBox="0 0 64 64"><circle cx="32" cy="32" r="22" fill="#fff"/><ellipse cx="32" cy="32" rx="34" ry="9" fill="none" stroke="#dcdcff" stroke-width="3" transform="rotate(-18 32 32)"/><circle cx="25" cy="26" r="6" fill="#3b3bff"/></svg>'
};

/* ---------- макеты проектов ---------- */
const bar = d => `<div class="bar"><i></i><i></i><i></i><span>${esc(d)}</span></div>`;
const ART = {
  learn: p => `<div class="mk">${bar(p.demo ? 'ДЕМОНСТРАЦИЯ' : (p.domain || p.title))}<div class="lrn"><aside>${['Введение', 'Основы', 'Практика', 'Проект', 'Итоги'].map((t, i) => `<span class="${i < 2 ? 'ok' : i == 2 ? 'now' : ''}">${t}</span>`).join('')}</aside><div class="lm"><div class="vid"><i></i></div><b>Урок 3. Практика</b><div class="prg"><i style="--p:58%"></i></div><div class="lc"><span></span><span></span><span></span></div></div></div></div>`,
  landing: p => `<div class="mk">${bar(p.demo ? 'ДЕМОНСТРАЦИЯ' : (p.domain || p.title))}<div class="lp"><b>${esc(p.title)}</b><h4>${esc(p.headline || p.short)}</h4><em>Оставить заявку</em><div class="lc"><span></span><span></span><span></span></div></div></div>`,
  bot: p => `<div class="phn"><div class="scr"><div class="tgh"><i></i><b>${esc(p.title)}</b></div><div class="chat"><div class="msg u">/start</div><div class="msg">Привет! Чем помочь?</div><div class="msg u">Оформить заказ</div><div class="msg">Готово, заявка принята</div></div></div></div>`,
  app: p => `<div class="phn"><div class="scr"><div class="apps"><b>${esc(p.title)}</b><div class="apc o">Сегодня<strong>3 задачи</strong></div><div class="apc">Прогресс<div class="prg"><i style="--p:70%"></i></div></div></div></div></div>`
};
const art = p => `<div class="art demo-art" style="--demo-accent:${esc(p.accent)}"><div class="mk">${bar(p.type)}<div class="demo-screen"><div class="demo-kicker">${esc(p.sector)}</div><strong>${esc(p.title)}</strong><div class="demo-features">${p.result.map((r,i) => `<span><i>0${i+1}</i>${esc(r)}</span>`).join("")}</div></div></div></div>`;

/* ---------- тексты ---------- */
const NEEDS = ['Лендинг', 'Сайт', 'Telegram-бот', 'Веб-приложение', 'Дизайн', 'Маркетинг и аналитика'];
const needFor = t => { const k = String(t || '').toLowerCase().slice(0, 3); return k ? NEEDS.find(n => n.toLowerCase().includes(k)) || '' : ''; };
const MOT = {
  sites: '<svg class="mot m-site" viewBox="0 0 400 300" aria-hidden="true"><rect class="frm" x="10" y="10" width="380" height="280" rx="14"/><rect class="blk" x="30" y="30" width="70" height="14" rx="7" style="--d:0s"/><rect class="blk s" x="260" y="30" width="110" height="14" rx="7" style="--d:.1s"/><rect class="blk" x="30" y="72" width="220" height="34" rx="6" style="--d:.25s"/><rect class="blk" x="30" y="114" width="160" height="34" rx="6" style="--d:.35s"/><rect class="blk" x="30" y="168" width="110" height="28" rx="14" style="--d:.5s"/><rect class="blk s" x="270" y="72" width="100" height="124" rx="8" style="--d:.6s"/><rect class="blk s" x="30" y="220" width="160" height="50" rx="6" style="--d:.75s"/><rect class="blk s" x="210" y="220" width="160" height="50" rx="6" style="--d:.85s"/></svg>',
  bots: '<svg class="mot m-bot" viewBox="0 0 400 300" aria-hidden="true"><g class="bub" style="--d:0s;--o:left"><rect x="20" y="20" width="200" height="50" rx="24"/></g><g class="bub me" style="--d:.7s;--o:right"><rect x="170" y="86" width="210" height="50" rx="24"/></g><g class="bub" style="--d:1.4s;--o:left"><rect x="20" y="152" width="250" height="50" rx="24"/></g><g class="bub me" style="--d:2.1s;--o:right"><rect x="230" y="218" width="150" height="50" rx="24"/></g></svg>',
  apps: '<svg class="mot m-app" viewBox="0 0 400 300" aria-hidden="true"><rect class="pf f2" x="145" y="30" width="110" height="240" rx="22" style="--d:0s;--r:-18deg"/><rect class="pf" x="145" y="30" width="110" height="240" rx="22" style="--d:.2s;--r:18deg"/><rect class="pf f" x="145" y="30" width="110" height="240" rx="22" style="--d:.4s;--r:-5deg"/></svg>',
  growth: '<svg class="mot m-an" viewBox="0 0 400 300" aria-hidden="true"><line class="ax" x1="20" y1="275" x2="380" y2="275"/><rect class="br" x="36" y="205" width="40" height="70" rx="4" style="--d:0s"/><rect class="br" x="96" y="180" width="40" height="95" rx="4" style="--d:.1s"/><rect class="br" x="156" y="195" width="40" height="80" rx="4" style="--d:.2s"/><rect class="br" x="216" y="140" width="40" height="135" rx="4" style="--d:.3s"/><rect class="br" x="276" y="110" width="40" height="165" rx="4" style="--d:.4s"/><rect class="br" x="336" y="60" width="40" height="215" rx="4" style="--d:.5s"/><polyline class="ln" points="56,180 116,150 176,168 236,110 296,82 356,30"/></svg>'
};
const SERVICES = [
  ['apps', 'Игры', 'Браузерные игры и настольная игра по истории.', ['Браузер', 'Вдвоём']],
  ['bots', 'Приложения и помощники', 'Голосовые и ИИ-помощники, турниры и учёт.', ['Mac', 'iPhone', 'Веб']],
  ['sites', 'Школьные проекты', 'Проекты для учёбы и конкурсов.', ['Викторины', 'Презентации идей']]
];
const STEPS = [];
const types = [...new Set(P.map(p => p.type).filter(Boolean))];

const APPS = {
  welcome: { title: 'Привет.txt', icon: 'doc', w: 600, h: 560, html: () => `
    <div class="pad hello">
      <p class="k">AmirOS 1.0 · портфолио</p>
      <h2>Привет! Я Амиран Ахмедов<span class="wave" aria-hidden="true">✦</span></h2>
      <p>Делаю игры, приложения и школьные проекты вместе с ИИ-инструментами.</p>
      <p class="k2">Куда пойти</p>
      <div class="go3">
        <button type="button" data-open="projects"><span>${IC.folder}</span><b>Проекты</b><small>Мои работы и кейсы</small></button>
        <button type="button" data-open="services"><span>${IC.grid}</span><b>Что делаю</b><small>Мои направления</small></button>
        <button type="button" data-open="brief" class="acc"><span>${IC.form}</span><b>Контакты</b><small>Как связаться</small></button>
      </div>
      <p class="tip"><i>?</i>${small() ? 'Окна закрываются крестиком справа сверху. Вернуться к планете — кнопка с планетой внизу.' : 'Окна можно двигать за верхнюю полоску, сворачивать «—» и закрывать «×». Вернуться к планете — «В космос» внизу.'}</p>
    </div>` },
  projects: { title: 'Проекты', icon: 'folder', w: 760, h: 580, html: () => `
    <div class="pad">
      <div class="head"><div><h2>Проекты <sup>${P.length}</sup></h2><p class="mut">Нажми на карточку — откроется кейс: задача, решение и результат.</p></div></div>
      ${types.length > 1 ? `<div class="chips flt" role="group" aria-label="Фильтр"><button type="button" class="on" data-f="">Все</button>${types.map(t => `<button type="button" data-f="${esc(t)}">${esc(t)}</button>`).join('')}</div>` : ''}
      <div class="files">${P.map(p => `
        <div class="file" role="button" tabindex="0" data-open="p:${esc(p.id)}" data-type="${esc(p.type)}">
          <div class="tilt">${art(p)}<span class="badge">${esc(p.type)} · ${p.demo ? "Демо" : p.concept ? "Концепция" : esc(p.year)}</span></div>
          <b>${esc(p.title)}</b><span class="d">${esc(p.short)}</span><em>Открыть кейс ${ARROW}</em>
        </div>`).join('')}
        </div>
    </div>`, init: initProjects },
  about: { title: 'Обо мне.txt', icon: 'doc', w: 640, h: 600, html: () => `
    <div class="pad">
      <p class="k">Обо мне</p>
      <h2>Амиран Ахмедов</h2>
      <p class="lead">Делаю игры, приложения и школьные проекты вместе с ИИ-инструментами.</p>
      <div class="why">
        <div><i>01</i><b>Игры</b><span>Браузерные и настольные.</span></div>
        <div><i>02</i><b>Приложения</b><span>Помощники, турниры, учёт.</span></div>
        <div><i>03</i><b>Школа</b><span>Викторины и проекты по предметам.</span></div>
      </div>
      <div class="row"><button class="b acc" type="button" data-open="projects">Смотреть проекты ${ARROW}</button></div>
    </div>` },
  services: { title: 'Что делаю', icon: 'grid', w: 760, h: 600, html: () => `
    <div class="pad">
      <h2>Что я делаю</h2>
      <div class="svcs">${SERVICES.map(([k, h, t, tags, need]) => `<article>${MOT[k]}<div><h3>${h}</h3><p>${t}</p><div class="tags">${tags.map(x => `<span>${x}</span>`).join('')}</div></div></article>`).join('')}</div>
      
    </div>` },
  brief: { title: 'Контакты', icon: 'form', w: 520, h: 360, html: () => `
    <div class="pad"><h2>Контакты</h2>${S.telegram ? `<p class="mut">Напишите мне в Telegram.</p><div class="row"><a class="b acc" href="${esc(tg)}" target="_blank" rel="noopener">@${esc(S.telegram)}</a></div>` : '<p class="mut">Контакт скоро появится.</p>'}</div>` },
  tg: { title: 'Telegram', icon: 'plane' },
  trash: { title: 'Корзина', icon: 'trash', w: 460, h: 380, html: () => `
    <div class="pad"><h2>Корзина</h2><p class="mut">Тут лежит всё шаблонное. Возвращать не буду.</p>
    <ul class="trash">${['портфолио_как_у_всех.pdf', 'шаблон_лендинга_v12.zip', 'скучный_бот.py', 'кнопка_без_анимации.png'].map(f => `<li>${IC.doc}<span>${f}</span></li>`).join('')}</ul></div>` }
};
const DESK = ['projects', 'about', 'services', 'brief', ...(S.telegram ? ['tg'] : []), 'trash'];

function projectApp(id) {
  const p = P.find(x => x.id === id); if (!p) return null;
  return { title: p.title, icon: 'folder', w: 800, h: 640, html: () => `
    <div class="pad case">
      <span class="badge2">${esc(p.type)} · ${p.demo ? "Демо" : p.concept ? "Концепция" : esc(p.year)}</span>
      <h2>${esc(p.title)}</h2>
      <p class="lead">${esc(p.short)}</p>${p.demo ? `<p class="mut">Самостоятельный демонстрационный концепт, не официальный сайт компании.</p>` : ""}
      ${art(p)}
      <div class="psr">
        <div><i>01</i><b>Задача</b><p>${esc(p.problem)}</p></div>
        <div><i>02</i><b>Решение</b><p>${esc(p.solution)}</p></div>
        <div><i>03</i><b>${p.demo || p.concept ? "Что показывает пример" : "Результат"}</b><ul>${(p.result || []).map(r => `<li>${esc(r)}</li>`).join('')}</ul></div>
      </div>
      ${p.stack?.length ? `<div class="tags">${p.stack.map(s => `<span>${esc(s)}</span>`).join('')}</div>` : ''}
      ${p.link ? `<div class="row"><a class="b acc" href="${esc(p.link)}" target="_blank" rel="noopener">Открыть проект ${ARROW}</a></div>` : ''}
    </div>` };
}

/* ---------- рабочий стол ---------- */
iconsEl.innerHTML = DESK.map(id => { const a = APPS[id]; return `<button class="ico" data-open="${id}" type="button"><span>${IC[a.icon]}</span><b>${esc(a.title)}</b></button>`; }).join('');
widgets.innerHTML = `
  <section class="wg music" aria-label="Музыка">
    <div class="disc" aria-hidden="true"><i></i></div>
    <div class="mi"><small>Сейчас играет</small><b data-track>${esc((S.music || {}).title || 'AmirOS Radio')}</b><span data-artist></span></div>
    <button class="pp" type="button" data-snd aria-pressed="false" aria-label="Музыка: включить или выключить"><span class="eq" aria-hidden="true"><i></i><i></i><i></i><i></i></span></button>
    <div class="viz" aria-hidden="true">${'<i></i>'.repeat(28)}</div>
  </section>
  <section class="wg status">
    <p><i></i>Мои проекты</p>
    ${S.telegram ? `<a class="b acc" href="${esc(tg)}" target="_blank" rel="noopener">Написать @${esc(S.telegram)}</a>` : ''}
  </section>
  <section class="wg note">
    <b>С чего начать</b>
    <button type="button" data-open="projects"><i>1</i>Посмотри «Проекты»</button>
    <button type="button" data-open="services"><i>2</i>Загляни в «Что делаю»</button>
    <button type="button" data-open="brief"><i>3</i>Открой «Контакты»</button>
  </section>`;

let z = 20, count = 0;
const wins = {};
function open(id, from, opts = {}) {
  if (id === 'tg') { window.open(tg, '_blank', 'noopener'); return; }
  const app = id.startsWith('p:') ? projectApp(id.slice(2)) : APPS[id];
  if (!app) return;
  if (app.link) { location.href = app.link; return; }
  if (wins[id]) {
    const w = wins[id]; const was = w.el.hidden;
    w.el.hidden = false; w.tab.classList.remove('min'); focus(id); app.init?.(w.el, opts, true);
    if (MO) G.fromTo(w.el, { scale: was ? .85 : .97 }, { scale: 1, opacity: 1, duration: .4, ease: 'back.out(2)' });
    snd.open(); return;
  }
  const el = document.createElement('section');
  el.className = 'win'; el.dataset.app = id; el.setAttribute('role', 'dialog'); el.setAttribute('aria-label', app.title);
  el.innerHTML = `<header class="wt"><span class="wi">${IC[app.icon]}</span><b>${esc(app.title)}</b><div class="wb"><button class="mn" type="button" aria-label="Свернуть"></button><button class="mx" type="button" aria-label="Развернуть"></button><button class="cl" type="button" aria-label="Закрыть"></button></div></header><div class="wc">${app.html()}</div>`;
  const dw = desk.clientWidth, dh = desk.clientHeight;
  const L = small() ? 0 : iconsEl.offsetLeft + iconsEl.offsetWidth + 12, R = dw - (widgets.offsetParent ? 320 : 0);
  const w = Math.min(app.w, dw - 24), h = Math.min(app.h, dh - 24), k = count++ % 5;
  const x = Math.max(12, Math.min(dw - w - 12, L + Math.max(0, (R - L - w) / 2) + k * 28));
  const y = Math.max(12, Math.min(dh - h - 12, (dh - h) / 2 + k * 24 - 48));
  Object.assign(el.style, { width: w + 'px', height: h + 'px', left: x + 'px', top: y + 'px' });
  desk.append(el);
  const tab = document.createElement('button'); tab.type = 'button'; tab.className = 'tab'; tab.innerHTML = `${IC[app.icon]}<span>${esc(app.title)}</span>`;
  tabs.append(tab);
  wins[id] = { el, tab };
  bindWin(id, el, tab);
  app.init?.(el, opts, false);
  focus(id);
  snd.open();
  if (MO) {
    const r = from?.getBoundingClientRect(), d = desk.getBoundingClientRect();
    const ox = r ? r.left + r.width / 2 - d.left - x : w / 2, oy = r ? r.top + r.height / 2 - d.top - y : h / 2;
    G.fromTo(el, { scale: .2, opacity: 0, transformOrigin: `${ox}px ${oy}px` }, { scale: 1, opacity: 1, duration: .55, ease: 'expo.out' });
    G.from($$('.pad > *', el), { y: 16, opacity: 0, duration: .5, stagger: .035, delay: .12, ease: 'power3.out', clearProps: 'all' });
  }
}
function focus(id) {
  Object.entries(wins).forEach(([k, w]) => { w.el.classList.toggle('on', k === id); w.tab.classList.toggle('on', k === id); });
  wins[id].el.style.zIndex = ++z;
}
function close(id) {
  const w = wins[id]; if (!w) return;
  delete wins[id]; w.tab.remove(); snd.close();
  if (MO) G.to(w.el, { scale: .9, opacity: 0, duration: .2, ease: 'power2.in', onComplete: () => w.el.remove() }); else w.el.remove();
}
function minimize(id) {
  const w = wins[id]; w.tab.classList.add('min'); w.tab.classList.remove('on'); snd.pop();
  if (MO) {
    const r = w.tab.getBoundingClientRect(), d = desk.getBoundingClientRect();
    G.to(w.el, { scale: .1, opacity: 0, x: r.left + r.width / 2 - d.left - w.el.offsetLeft - w.el.offsetWidth / 2, y: r.top - d.top - w.el.offsetTop - w.el.offsetHeight / 2, duration: .35, ease: 'power3.in', onComplete: () => { w.el.hidden = true; G.set(w.el, { clearProps: 'transform,opacity' }); } });
  } else w.el.hidden = true;
}
function bindWin(id, el, tab) {
  el.addEventListener('pointerdown', () => focus(id));
  $('.cl', el).onclick = () => close(id);
  $('.mn', el).onclick = () => minimize(id);
  $('.mx', el).onclick = () => { el.classList.toggle('max'); snd.click(); };
  tab.onclick = () => { if (el.hidden) open(id); else if (el.classList.contains('on')) minimize(id); else { focus(id); snd.click(); } };
  const wt = $('.wt', el);
  wt.addEventListener('dblclick', () => el.classList.toggle('max'));
  wt.addEventListener('pointerdown', e => {
    if (e.target.closest('button') || el.classList.contains('max') || small()) return;
    const sx = e.clientX - el.offsetLeft, sy = e.clientY - el.offsetTop, dw = desk.clientWidth, dh = desk.clientHeight;
    wt.setPointerCapture(e.pointerId); el.classList.add('drag');
    const mv = ev => { el.style.left = Math.max(-el.offsetWidth + 120, Math.min(dw - 120, ev.clientX - sx)) + 'px'; el.style.top = Math.max(0, Math.min(dh - 50, ev.clientY - sy)) + 'px'; };
    const up = () => { el.classList.remove('drag'); wt.removeEventListener('pointermove', mv); wt.removeEventListener('pointerup', up); };
    wt.addEventListener('pointermove', mv); wt.addEventListener('pointerup', up);
  });
}
os.addEventListener('click', e => {
  const b = e.target.closest('[data-open]');
  if (b) { snd.click(); open(b.dataset.open, b, { need: b.dataset.need }); }
});
os.addEventListener('keydown', e => {
  if ((e.key === 'Enter' || e.key === ' ') && e.target.matches('[role=button][data-open]')) { e.preventDefault(); e.target.click(); }
});
addEventListener('keydown', e => {
  if (e.key !== 'Escape' || os.hidden) return;
  const top = Object.entries(wins).filter(([, w]) => !w.el.hidden).sort((a, b) => b[1].el.style.zIndex - a[1].el.style.zIndex)[0];
  if (top) close(top[0]);
});

function initProjects(el, _, again) {
  if (again) return;
  $$('.flt button', el).forEach(b => b.onclick = () => {
    $$('.flt button', el).forEach(x => x.classList.toggle('on', x === b)); snd.click();
    $$('.file:not(.slot)', el).forEach(c => { c.hidden = !!b.dataset.f && c.dataset.type !== b.dataset.f; });
  });
  if (RM) return;
  el.addEventListener('pointermove', e => {
    const c = e.target.closest('.file'); if (!c) return;
    const r = c.getBoundingClientRect();
    c.style.setProperty('--rx', (((e.clientY - r.top) / r.height) - .5) * -10 + 'deg');
    c.style.setProperty('--ry', (((e.clientX - r.left) / r.width) - .5) * 12 + 'deg');
  });
  el.addEventListener('pointerout', e => { const c = e.target.closest('.file'); if (c && !c.contains(e.relatedTarget)) { c.style.removeProperty('--rx'); c.style.removeProperty('--ry'); } });
}

function initBrief(el, opts, again) {
  if (opts?.need) { const i = $$('[name="need"]', el).find(x => x.value === opts.need); if (i && !i.checked) { i.checked = true; i.dispatchEvent(new Event('change', { bubbles: true })); } }
  if (again) return;
  const out = $('.msg-out', el), st = $('.st', el);
  const val = n => $$(`[name="${n}"]:checked`, el).map(i => i.value);
  const low = s => /^[А-ЯЁ][а-яё]/.test(s) ? s[0].toLowerCase() + s.slice(1) : s;
  const build = () => {
    const nm = $('#os-nm', el).value.trim(), need = val('need'), t = val('time')[0], d = $('#os-desc', el).value.trim();
    const l = ['Привет, Амиран!' + (nm ? ' Меня зовут ' + nm + '.' : '')];
    l.push('Нужно: ' + (need.length ? need.map(low).join(', ') : 'пока не решил(а)') + '.');
    if (t) l.push('Сроки: ' + low(t) + '.');
    l.push('Подскажите, пожалуйста, стоимость в сумах.');
    if (d) l.push('', 'Задача: ' + d);
    return l.join('\n');
  };
  const upd = () => out.textContent = build();
  el.addEventListener('input', upd);
  el.addEventListener('change', e => { upd(); if (e.isTrusted && e.target.matches('input[type=checkbox],input[type=radio]')) snd.click(); });
  const copy = async () => {
    try { await navigator.clipboard.writeText(build()); return true; }
    catch (_) { const r = document.createRange(); r.selectNodeContents(out); const s = getSelection(); s.removeAllRanges(); s.addRange(r); return false; }
  };
  $('[data-copy]', el).onclick = async () => { st.textContent = await copy() ? 'Скопировано. Откройте Telegram и вставьте текст.' : 'Текст выделен — скопируйте его вручную.'; };
  $('[data-send]', el).onclick = async () => {
    const ok = await copy();
    window.open(tg, '_blank', 'noopener');
    st.textContent = ok ? 'Текст скопирован — вставьте его в чат с @' + (S.telegram || '') + '.' : 'Текст выделен — скопируйте и вставьте его в чат.';
  };
  upd();
}

/* ---------- часы ---------- */
const clock = $('#clock');
const tick = () => { const d = new Date(); clock.textContent = d.getHours().toString().padStart(2, '0') + ':' + d.getMinutes().toString().padStart(2, '0'); };
tick(); setInterval(tick, 15000);

/* ---------- показать / выйти ---------- */
let booted = false;
window.OS = {
  show() {
    if (!os.hidden) return;
    os.hidden = false; root.classList.add('in-os');
    if (location.hash !== '#os') history.replaceState(null, '', '#os');
    const flash = $('#flash');
    if (!booted) {
      booted = true; snd.boot();
      const boot = $('.boot', os);
      if (MO) {
        G.set(flash, { opacity: 0 });
        G.fromTo($('.boot i', os), { scaleX: 0 }, { scaleX: 1, duration: 1.1, ease: 'power2.inOut' });
        G.to(boot, { opacity: 0, duration: .4, delay: 1.25, onComplete: () => { boot.hidden = true; } });
        G.from('.ico', { y: 24, opacity: 0, stagger: .05, duration: .6, ease: 'expo.out', delay: 1.35, clearProps: 'all' });
        G.from('.mbar', { yPercent: -100, duration: .6, ease: 'expo.out', delay: 1.3, clearProps: 'transform' });
        G.from('.taskbar', { yPercent: 100, duration: .6, ease: 'expo.out', delay: 1.3, clearProps: 'transform' });
        G.from('.wg', { x: 40, opacity: 0, stagger: .1, duration: .7, ease: 'expo.out', delay: 1.5, clearProps: 'all' });
        G.from('.wall-planet', { scale: .7, opacity: 0, duration: 1.6, ease: 'expo.out', delay: 1.2 });
        setTimeout(() => open('welcome'), 1700);
      } else { boot.hidden = true; if (flash) flash.style.opacity = 0; open('welcome'); }
    } else { snd.open(); if (MO) { G.set(flash, { opacity: 0 }); G.from(os, { opacity: 0, duration: .4 }); } }
    window.SND?.refresh();
    setTimeout(() => window.WORLD?.pause(true), 400);
  },
  exit() {
    if (MO) G.set('#flash', { opacity: 1 });
    os.hidden = true; root.classList.remove('in-os');
    history.replaceState(null, '', location.pathname + location.search);
    window.WORLD?.pause(false); window.WORLD?.exit();
  }
};
$('#space').addEventListener('click', () => { snd.whoosh(); window.OS.exit(); });
if (location.hash === '#os') { $('#flash').style.opacity = 1; window.OS.show(); }
})();
