(() => {
const $ = (s, r = document) => r.querySelector(s);
let RU = false;
const t = (ru, en) => (RU ? ru : en);
const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
function fmt(b) {
  if (!b || b <= 0) return t('0 КБ', '0 KB');
  const u = RU ? ['КБ', 'МБ', 'ГБ', 'ТБ'] : ['KB', 'MB', 'GB', 'TB'];
  let v = b / 1000, i = 0; while (v >= 1000 && i < 3) { v /= 1000; i++; }
  let s = v >= 100 || i === 0 ? v.toFixed(0) : v.toFixed(1); if (RU) s = s.replace('.', ','); return s + ' ' + u[i];
}
function plural(n) {
  if (!RU) return n === 1 ? 'item' : 'items';
  const a = n % 10, b = n % 100;
  return a === 1 && b !== 11 ? 'объект' : a >= 2 && a <= 4 && (b < 12 || b > 14) ? 'объекта' : 'объектов';
}
const GROUPS = () => ({
  install: t('Папка программы', 'Program folder'), data: t('Данные программы', 'Program data'), shortcuts: t('Ярлыки', 'Shortcuts'),
  registry: t('Реестр', 'Registry'), services: t('Службы и задачи', 'Services and tasks'),
  broken: t('Записи о программах, которых уже нет', 'Entries of programs that no longer exist'),
  folders: t('Папки без программы', 'Folders without a program'), appdata: t('Старые данные без программы', 'Old data without a program'),
});
const ORDER = ['install', 'data', 'shortcuts', 'registry', 'services', 'broken', 'folders', 'appdata'];
const ICONS = {
  dir: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',
  file: '<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5"/>',
  regkey: '<path d="M4 6h16M4 12h16M4 18h10"/>',
  service: '<circle cx="12" cy="12" r="3"/><path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1"/>',
  task: '<circle cx="12" cy="12" r="8"/><path d="M12 7v5l3 2"/>',
};
const svg = (k) => `<svg class="t" viewBox="0 0 24 24">${ICONS[k] || ICONS.file}</svg>`;
const hue = (s) => { let h = 0; for (const c of String(s)) h = (h * 31 + c.charCodeAt(0)) % 360; return h; };

const S = { tab: 'apps', apps: [], loading: true, q: '', sort: 'name', sel: null, items: null, scanning: false, stage: 'idle', banner: null,
  orphans: null, orphScan: false, orphChecked: new Set(), checked: new Set(), auto: null, autoLoad: false, modal: null, removing: false, poll: null, hint: false, demo: false };
const icons = new Map();

function iconHtml(a, cls = '') {
  const url = icons.get(a.id);
  if (url) return `<div class="ico ${cls}"><img src="${url}" alt=""></div>`;
  const h = hue(a.name);
  return `<div class="ico ${cls}" data-ic="${esc(a.id)}" style="background:hsl(${h} 45% 36%)">${esc((a.name[0] || '?').toUpperCase())}</div>`;
}
async function loadIcons() {
  for (const a of S.apps) {
    if (icons.has(a.id) || !a.icon) continue;
    const u = await api.icon(a.icon); if (u) { icons.set(a.id, u); document.querySelectorAll('[data-ic]').forEach((el) => { if (el.dataset.ic === a.id) el.outerHTML = iconHtml(a, el.classList.contains('lg') ? 'lg' : ''); }); }
  }
}

function render() {
  const el = $('#app');
  el.innerHTML = `
  <div class="top"><div class="tabs">
    <button class="tab ${S.tab === 'apps' ? 'on' : ''}" data-tab="apps">${t('Программы', 'Apps')}</button>
    <button class="tab ${S.tab === 'orphans' ? 'on' : ''}" data-tab="orphans">${t('Остатки', 'Leftovers')}</button>
    <button class="tab ${S.tab === 'auto' ? 'on' : ''}" data-tab="auto">${t('Автозапуск', 'Autostart')}</button></div></div>
  <div class="main">${S.tab === 'apps' ? appsView() : S.tab === 'orphans' ? orphView() : autoView()}</div>
  <div class="foot"><span class="badge" id="badge"><i></i>${t('Разработано в Индексоне', 'Made at Indexon')} · index-on.ru</span>
    <span class="lang"><button data-lang="ru" class="${RU ? 'on' : ''}">RU</button><button data-lang="en" class="${RU ? '' : 'on'}">EN</button></span></div>
  ${S.modal ? modalView() : ''}`;
  bind();
}

// ---------- Программы ----------
function filtered() {
  const q = S.q.trim().toLowerCase();
  let l = S.apps.filter((a) => !q || (a.name + ' ' + a.publisher).toLowerCase().includes(q));
  if (S.sort === 'size') l = l.slice().sort((a, b) => b.size - a.size);
  else if (S.sort === 'date') l = l.slice().sort((a, b) => (b.date || '').localeCompare(a.date || ''));
  return l;
}
function appsView() {
  const l = filtered();
  const side = `<div class="side"><div class="tools">
    <input class="search" id="q" placeholder="${t('Поиск', 'Search')}" value="${esc(S.q)}">
    <select class="sel" id="sort"><option value="name" ${S.sort === 'name' ? 'selected' : ''}>${t('По имени', 'By name')}</option>
      <option value="size" ${S.sort === 'size' ? 'selected' : ''}>${t('По размеру', 'By size')}</option><option value="date" ${S.sort === 'date' ? 'selected' : ''}>${t('По дате', 'By date')}</option></select></div>
    <div class="list">${S.loading ? `<div class="busy"><div class="spin"></div>${t('Смотрю, что установлено…', 'Looking at what is installed…')}</div>` :
      l.map((a) => `<div class="app ${S.sel === a.id ? 'on' : ''}" data-app="${esc(a.id)}">${iconHtml(a)}
        <div class="meta"><div class="nm">${esc(a.name)}</div><div class="sb">${esc([a.publisher, a.version].filter(Boolean).join(' · '))}</div></div>
        <div class="sz">${a.size ? fmt(a.size) : ''}</div></div>`).join('')}</div>
    <div class="count">${t('Программ', 'Apps')}: ${S.apps.length}</div></div>`;
  return side + `<div class="detail">${detailView()}</div>`;
}
function groupsHtml(items, checked, opts = {}) {
  const G = GROUPS();
  return ORDER.filter((g) => items.some((i) => i.group === g)).map((g) => {
    const list = items.filter((i) => i.group === g);
    const all = list.every((i) => checked.has(i.id));
    return `<div class="grp"><input class="chk" type="checkbox" data-grp="${g}" ${all ? 'checked' : ''}><span>${G[g]}</span><span class="c">${list.length}</span><span class="sp"></span><span class="dim">${fmt(list.reduce((s, i) => s + (i.size || 0), 0))}</span></div>` +
      list.map((i) => {
        const tag = i.conf === 'byName' && g !== 'appdata' ? `<span class="tag n">${t('по имени', 'by name')}</span>` : i.type === 'service' || i.type === 'task' ? `<span class="tag o">${i.type === 'service' ? t('служба', 'service') : t('задача', 'task')}</span>` :
          i.empty ? `<span class="tag o">${t('пустая', 'empty')}</span>` : '';
        const sub = i.type === 'regkey' ? '' : i.target ? t('ведёт на: ', 'points to: ') + i.target : i.old ? t('не менялась с ', 'untouched since ') + i.old + ' · ' + i.parent : i.parent;
        return `<div class="row">${'<input class="chk" type="checkbox" data-it="' + esc(i.id) + '" ' + (checked.has(i.id) ? 'checked' : '') + '>'}${svg(i.type)}
          <div class="meta" style="flex:1"><div class="nm" ${i.type === 'dir' || i.type === 'file' ? `data-rev="${esc(i.path)}" style="cursor:pointer"` : ''}>${esc(i.type === 'regkey' ? i.path : i.name)}${tag}</div>${sub ? `<div class="sb">${esc(sub)}</div>` : ''}</div>
          <div class="sz">${i.size ? fmt(i.size) : ''}</div></div>`;
      }).join('');
  }).join('');
}
function selectedItems(items, checked) { return (items || []).filter((i) => checked.has(i.id)); }
function detailView() {
  const a = S.apps.find((x) => x.id === S.sel);
  if (!a) return `<div class="empty"><div class="zone"><svg viewBox="0 0 24 24"><path d="M12 3v12m0 0l-4-4m4 4l4-4M5 19h14"/></svg>
    <h1>${t('Выберите программу в списке', 'Choose an app in the list')}</h1><div class="dim">${t('Ластик удалит её родным деинсталлятором, а затем найдёт и уберёт в Корзину всё, что она оставила: папки, ярлыки, записи в реестре, службы.', 'Lastik runs its own uninstaller, then finds everything the app left behind (folders, shortcuts, registry entries, services) and moves it to the Recycle Bin.')}</div></div></div>`;
  const items = S.items || [];
  const sel = selectedItems(items, S.checked);
  const total = items.reduce((s, i) => s + (i.size || 0), 0);
  const head = `<div class="hdr">${iconHtml(a, 'lg')}<div class="sp"><h2>${esc(a.name)}</h2><div class="dim">${esc([a.version && t('Версия ', 'Version ') + a.version, a.publisher].filter(Boolean).join('  ·  '))}</div><div class="sb">${esc(a.loc || '')}</div></div>
    <div><div class="big">${fmt(total || a.size)}</div><div class="dim" style="text-align:right;font-size:12px">${t('найдено всего', 'found in total')}</div></div></div>`;
  if (S.stage === 'uninstalling') return head + `<div class="busy"><div class="spin"></div><div><div style="color:var(--tx)">${t('Работает деинсталлятор программы', 'The app\'s own uninstaller is running')}</div>
    <div>${t('Пройдите его окно до конца. Когда программа исчезнет из системы, Ластик сам найдёт то, что она оставила.', 'Finish its window. When the app disappears from the system, Lastik will find what it left behind.')}</div>
    ${S.hint ? `<div style="color:var(--warn);margin-top:8px">${t('Деинсталлятор закрылся, но программа ещё числится установленной. Если вы закончили, нажмите кнопку ниже.', 'The uninstaller closed but the app is still registered. If you are done, press the button below.')}</div>` : ''}</div></div>
    <div class="bar"><span class="sp"></span><button class="btn ghost" id="cancelUn">${t('Отмена', 'Cancel')}</button><button class="btn" id="doneUn">${t('Готово, искать следы', 'Done, find the traces')}</button></div>`;
  const bn = S.banner ? `<div class="banner ${S.banner.err ? 'err' : S.banner.info ? 'info' : ''}">${esc(S.banner.text)}</div>` : '';
  const body = S.scanning ? `<div class="busy"><div class="spin"></div>${t('Ищу следы программы по всей системе…', 'Searching the whole system for traces of the app…')}</div>`
    : `<div class="res">${items.length ? groupsHtml(items, S.checked) : `<div class="busy">${t('Следов не найдено. Программа уже убрана начисто.', 'No traces found. The app is already completely gone.')}</div>`}</div>`;
  const after = S.stage === 'after';
  const bar = `<div class="bar"><span class="dim">${sel.length ? t('Выбрано: ', 'Selected: ') + sel.length + ' ' + plural(sel.length) + ', ' + fmt(sel.reduce((s, i) => s + (i.size || 0), 0)) : t('Ничего не выбрано', 'Nothing selected')}</span><span class="sp"></span>
    ${after ? '' : `<button class="btn ghost" id="traces" ${sel.length && !S.removing ? '' : 'disabled'}>${t('Только убрать следы', 'Remove traces only')}</button>`}
    <button class="btn ${after ? '' : 'red'}" id="${after ? 'traces' : 'uninst'}" ${(after ? sel.length : !a.noRemove) && !S.removing && !S.scanning ? '' : 'disabled'}>${after ? t('Убрать следы в Корзину', 'Move traces to Recycle Bin') : t('Удалить программу', 'Uninstall')}</button></div>`;
  return head + bn + body + bar;
}

// ---------- Остатки ----------
function orphView() {
  const intro = `<div class="intro"><h2>${t('Остатки от программ, которых уже нет', 'Leftovers of apps that are already gone')}</h2>
    <p>${t('После удаления часто остаются записи в реестре, пустые папки, битые ярлыки и старые данные. Ничего не отмечено заранее: просмотрите список. Файлы уходят в Корзину, записи реестра сохраняются в резервную копию.', 'Removed apps often leave registry entries, empty folders, broken shortcuts and old data. Nothing is selected in advance: review the list. Files go to the Recycle Bin, registry entries are saved to a backup first.')}</p></div>`;
  if (S.orphScan) return `<div class="detail">${intro}<div class="busy"><div class="spin"></div>${t('Сверяю систему со списком установленных программ…', 'Comparing the system with the list of installed apps…')}</div></div>`;
  if (!S.orphans) return `<div class="detail"><div class="empty"><div class="zone"><svg viewBox="0 0 24 24"><circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/></svg><h1>${t('Найти остатки', 'Find leftovers')}</h1>
    <div class="dim">${t('Проверка занимает около минуты и ничего не меняет.', 'The check takes about a minute and changes nothing.')}</div><button class="btn" id="scanOrph">${t('Найти остатки', 'Find leftovers')}</button></div></div></div>`;
  const sel = selectedItems(S.orphans, S.orphChecked);
  return `<div class="detail">${intro}${S.banner ? `<div class="banner ${S.banner.err ? 'err' : ''}">${esc(S.banner.text)}</div>` : ''}
    <div class="res">${S.orphans.length ? groupsHtml(S.orphans, S.orphChecked) : `<div class="busy">${t('Чисто, остатков не нашлось.', 'All clean, no leftovers found.')}</div>`}</div>
    <div class="bar"><span class="dim">${t('Найдено: ', 'Found: ')}${S.orphans.length} ${plural(S.orphans.length)} · ${sel.length ? t('выбрано ', 'selected ') + sel.length : t('ничего не выбрано', 'nothing selected')}</span><span class="sp"></span>
    <button class="btn ghost" id="scanOrph">${t('Искать заново', 'Search again')}</button><button class="btn" id="remOrph" ${sel.length && !S.removing ? '' : 'disabled'}>${t('Убрать выбранное', 'Remove selected')}</button></div></div>`;
}

// ---------- Автозапуск ----------
function autoView() {
  const intro = `<div class="intro"><h2>${t('Что запускается само', 'What starts by itself')}</h2>
    <p>${t('Выключатель убирает запуск, сама программа остаётся. Включить можно в любой момент. Изменения действуют со следующего входа в систему.', 'The switch turns off the launch; the app itself stays. You can turn it back on at any time. Changes take effect at the next sign-in.')}</p></div>`;
  if (S.autoLoad || !S.auto) return `<div class="detail">${intro}<div class="busy"><div class="spin"></div>${t('Смотрю автозапуск…', 'Checking autostart…')}</div></div>`;
  const sec = [['user', t('При входе: только вы', 'At sign-in: current user')], ['all', t('При входе: все пользователи', 'At sign-in: all users')], ['all32', t('При входе: все пользователи (32-бит)', 'At sign-in: all users (32-bit)')], ['folder', t('Папка автозагрузки', 'Startup folder')]];
  const out = sec.map(([k, title]) => {
    const l = S.auto.filter((x) => (k === 'folder' ? x.kind === 'folder' : x.kind === 'run' && x.src === k));
    if (!l.length) return '';
    return `<div class="grp"><span>${title}</span><span class="c">${l.length}</span></div>` + l.map((x) => `<div class="row ${x.enabled ? '' : 'dis'}"><div class="meta" style="flex:1"><div class="nm">${esc(x.name)}${x.missing ? `<span class="tag e">${t('файл не найден', 'file not found')}</span>` : ''}</div><div class="sb">${esc(x.cmd)}</div></div>
      <label class="sw"><input type="checkbox" data-au="${esc(x.id)}" ${x.enabled ? 'checked' : ''}><span></span></label></div>`).join('');
  }).join('');
  return `<div class="detail">${intro}${S.banner ? `<div class="banner err">${esc(S.banner.text)}</div>` : ''}<div class="res">${out || `<div class="busy">${t('Ничего не найдено', 'Nothing found')}</div>`}</div>
    <div class="bar"><span class="sp"></span><button class="btn ghost" id="refAuto">${t('Обновить список', 'Refresh list')}</button></div></div>`;
}

function modalView() {
  const m = S.modal;
  return `<div class="modal"><div class="card"><h3>${esc(m.title)}</h3>${m.body.map((p) => `<p>${esc(p)}</p>`).join('')}
    <div class="acts"><button class="btn ghost" id="mNo">${t('Отмена', 'Cancel')}</button><button class="btn ${m.red ? 'red' : ''}" id="mYes">${esc(m.yes)}</button></div></div></div>`;
}

// ---------- События ----------
function bind() {
  document.querySelectorAll('[data-tab]').forEach((b) => b.onclick = () => { S.tab = b.dataset.tab; S.banner = null; if (S.tab === 'auto' && !S.auto) loadAuto(); render(); });
  $('#badge').onclick = () => api.openUrl('https://index-on.ru');
  document.querySelectorAll('[data-lang]').forEach((b) => b.onclick = () => { RU = b.dataset.lang === 'ru'; try { localStorage.setItem('lastik-lang', b.dataset.lang); } catch (e) {} document.documentElement.lang = RU ? 'ru' : 'en'; document.title = RU ? 'Ластик' : 'Lastik'; render(); });
  const q = $('#q'); if (q) q.oninput = () => { S.q = q.value; const p = q.selectionStart; render(); const n = $('#q'); n.focus(); n.setSelectionRange(p, p); };
  const so = $('#sort'); if (so) so.onchange = () => { S.sort = so.value; render(); };
  document.querySelectorAll('[data-app]').forEach((r) => r.onclick = () => selectApp(r.dataset.app));
  document.querySelectorAll('[data-rev]').forEach((r) => r.onclick = () => api.reveal(r.dataset.rev));
  const chk = (set, items) => {
    document.querySelectorAll('[data-it]').forEach((c) => c.onchange = () => { c.checked ? set.add(c.dataset.it) : set.delete(c.dataset.it); rerenderKeep(); });
    document.querySelectorAll('[data-grp]').forEach((c) => c.onchange = () => { (items || []).filter((i) => i.group === c.dataset.grp).forEach((i) => c.checked ? set.add(i.id) : set.delete(i.id)); rerenderKeep(); });
  };
  if (S.tab === 'apps') chk(S.checked, S.items); if (S.tab === 'orphans') chk(S.orphChecked, S.orphans);
  const on = (id, f) => { const e = $('#' + id); if (e) e.onclick = f; };
  on('uninst', askUninstall); on('traces', () => askRemove(S.items, S.checked, false)); on('cancelUn', cancelUninstall); on('doneUn', () => finishUninstall());
  on('scanOrph', scanOrphans); on('remOrph', () => askRemove(S.orphans, S.orphChecked, true)); on('refAuto', loadAuto);
  on('mNo', () => { S.modal = null; render(); }); on('mYes', () => { const f = S.modal.go; S.modal = null; render(); f(); });
  document.querySelectorAll('[data-au]').forEach((c) => c.onchange = async () => {
    const x = S.auto.find((y) => y.id === c.dataset.au); const err = await api.setAutostart(x, c.checked);
    if (err) { S.banner = { text: err, err: true }; c.checked = !c.checked; } else { x.enabled = c.checked; S.banner = null; }
    rerenderKeep();
  });
  if (S.tab === 'apps') loadIcons();
}
function rerenderKeep() { const r = $('.res'); const y = r ? r.scrollTop : 0; const l = $('.list'); const ly = l ? l.scrollTop : 0; render(); const r2 = $('.res'); if (r2) r2.scrollTop = y; const l2 = $('.list'); if (l2) l2.scrollTop = ly; }

async function selectApp(id) {
  if (S.stage === 'uninstalling') return;
  S.sel = id; S.items = null; S.scanning = true; S.stage = 'idle'; S.banner = null; S.checked = new Set(); rerenderKeep();
  const items = await api.scan(id);
  if (S.sel !== id) return;
  S.items = items; S.checked = new Set(items.map((i) => i.id)); S.scanning = false; rerenderKeep();
}
function askUninstall() {
  const a = S.apps.find((x) => x.id === S.sel);
  S.modal = { title: t('Удалить «' + a.name + '»?', 'Uninstall "' + a.name + '"?'), yes: t('Удалить', 'Uninstall'), red: true,
    body: [t('Сначала запустится родной деинсталлятор программы. Потом Ластик найдёт всё, что осталось, и покажет список: вы проверите его и уберёте в Корзину.', 'The app\'s own uninstaller runs first. Then Lastik finds what is left and shows a list for you to review before moving it to the Recycle Bin.')],
    go: startUninstall };
  render();
}
async function startUninstall() {
  const a = S.apps.find((x) => x.id === S.sel);
  const r = await api.uninstall(a.id);
  if (!r.ok) return;
  if (!r.hasUninstaller) { S.banner = { text: t('У программы нет деинсталлятора. Убираю только следы.', 'This app has no uninstaller. Removing only the traces.'), info: true }; return finishUninstall(true); }
  S.stage = 'uninstalling'; S.hint = false; render();
  let late = 0;
  clearInterval(S.poll);
  S.poll = setInterval(async () => {
    const st = await api.uninstallStatus(a.id);
    if (st.gone) { clearInterval(S.poll); setTimeout(() => finishUninstall(), 1500); }
    else if (st.exited) { late++; if (late >= 4 && !S.hint) { S.hint = true; render(); } }
  }, 2000);
}
function cancelUninstall() { clearInterval(S.poll); api.uninstallStop(); S.stage = 'idle'; render(); }
async function finishUninstall(keepBanner) {
  clearInterval(S.poll); await api.uninstallStop();
  const id = S.sel; S.stage = 'after'; S.scanning = true; S.items = null; render();
  const [items, apps] = await Promise.all([api.scan(id), api.apps()]);
  S.apps = apps.slice(); const still = apps.some((x) => x.id === id);
  S.items = items; S.checked = new Set(items.map((i) => i.id)); S.scanning = false;
  if (!keepBanner) S.banner = { text: still ? t('Программа всё ещё числится установленной. Ниже найденные следы.', 'The app is still registered. Found traces are listed below.') : t('Деинсталлятор завершён. Ниже то, что осталось: проверьте и уберите в Корзину.', 'The uninstaller has finished. Here is what is left: review it and move it to the Recycle Bin.'), info: true };
  if (!still) icons.delete(id);
  render();
}
function askRemove(items, checked, orph) {
  const sel = selectedItems(items, checked); if (!sel.length) return;
  const reg = sel.some((i) => i.type === 'regkey' || i.type === 'service' || i.type === 'task');
  S.modal = { title: t('Убрать выбранное: ' + sel.length + ' ' + plural(sel.length) + '?', 'Remove ' + sel.length + ' ' + plural(sel.length) + '?'), yes: t('Убрать в Корзину', 'Move to Recycle Bin'), red: true,
    body: [t('Общий размер: ' + fmt(sel.reduce((s, i) => s + (i.size || 0), 0)) + '. Пока Корзина не очищена, файлы можно вернуть.', 'Total size: ' + fmt(sel.reduce((s, i) => s + (i.size || 0), 0)) + '. You can restore files until the Recycle Bin is emptied.')]
      .concat(reg ? [t('Записи реестра, службы и задачи в Корзину не попадают: перед удалением Ластик сохраняет их резервную копию.', 'Registry entries, services and tasks cannot go to the Recycle Bin: Lastik saves a backup of them before deleting.')] : []),
    go: () => doRemove(items, checked, orph) };
  render();
}
async function doRemove(items, checked, orph) {
  const sel = selectedItems(items, checked); S.removing = true; render();
  const r = await api.remove(sel);
  S.removing = false;
  const ids = new Set(r.removed.map((i) => i.id));
  const left = items.filter((i) => !ids.has(i.id));
  if (orph) S.orphans = left; else S.items = left;
  ids.forEach((i) => checked.delete(i));
  if (r.failed.length) S.banner = { err: true, text: t('Убрано ' + r.removed.length + ', не получилось ' + r.failed.length + ': ' + r.failed[0].item.name + ' - ' + r.failed[0].reason, 'Removed ' + r.removed.length + ', failed ' + r.failed.length + ': ' + r.failed[0].item.name + ' - ' + r.failed[0].reason) };
  else S.banner = { text: t('Готово: убрано ' + r.removed.length + ', освобождено ' + fmt(r.freed) + '. Файлы можно вернуть из Корзины.' + (r.backup ? ' Копия реестра: ' + r.backup : ''), 'Done: ' + r.removed.length + ' removed, ' + fmt(r.freed) + ' freed. Files can be restored from the Recycle Bin.' + (r.backup ? ' Registry backup: ' + r.backup : '')) };
  render();
}
async function scanOrphans() { S.orphScan = true; S.banner = null; S.orphChecked = new Set(); render(); S.orphans = await api.orphans(); S.orphScan = false; render(); }
async function loadAuto() { S.autoLoad = true; render(); S.auto = await api.autostart(); S.autoLoad = false; render(); }

(async () => {
  const init = await api.init(); RU = init.ru; try { const sv = localStorage.getItem('lastik-lang'); if (sv) RU = sv === 'ru'; } catch (e) {} S.demo = init.demo; document.documentElement.lang = RU ? 'ru' : 'en'; document.title = RU ? 'Ластик' : 'Lastik';
  render();
  S.apps = await api.apps(); S.loading = false; render();
  if (init.snapApp) { const a = S.apps.find((x) => x.name === init.snapApp); if (a) await selectApp(a.id); }
  if (init.snapTab === 'orphans') { S.tab = 'orphans'; scanOrphans(); } else if (init.snapTab === 'auto') { S.tab = 'auto'; loadAuto(); }
})();
})();
