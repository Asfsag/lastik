// Чистая логика Ластика для Windows: без доступа к системе, поэтому проверяется тестами на любой ОС.
const P = require('path').win32;

const norm = (s) => String(s || '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, '');
const low = (s) => String(s || '').toLowerCase();

// "7-Zip 23.01 (x64)" -> "7-Zip"
function cleanName(name) {
  return String(name || '')
    .replace(/\((x64|x86|64-bit|32-bit|64 bit|32 bit)[^)]*\)/gi, '')
    .replace(/\b(x64|x86|64-bit|32-bit)\b/gi, '')
    .replace(/\bv?\d+(\.\d+){1,}\b/g, '')
    .replace(/\s+/g, ' ').trim();
}

// Слишком общие слова: по ним папки не сопоставляем.
const GENERIC = new Set(['microsoft', 'windows', 'common', 'commonfiles', 'files', 'system', 'program', 'programs', 'data', 'update',
  'updates', 'setup', 'install', 'installer', 'temp', 'cache', 'client', 'server', 'service', 'services', 'app', 'apps', 'tools', 'tool',
  'driver', 'drivers', 'runtime', 'redistributable', 'framework', 'google', 'mozilla', 'intel', 'nvidia', 'adobe', 'apple', 'oracle', 'java', 'python', 'office']);

// Имена, по которым ищем папки и ключи программы.
function candidates(app) {
  const set = new Map(); // norm -> исходное имя
  const add = (s, minLen = 4) => {
    const raw = String(s || '').trim();
    const n = norm(raw);
    if (n.length >= minLen && !GENERIC.has(n)) set.set(n, raw);
  };
  const name = cleanName(app.name);
  add(name); add(app.name);
  const pub = norm(app.publisher);
  if (pub && norm(name).startsWith(pub) && norm(name).length > pub.length + 3) {
    add(name.slice(String(app.publisher).trim().length).trim(), 6);
  }
  if (app.loc) add(P.basename(String(app.loc).replace(/[\\/]+$/, '')));
  const exe = exeOf(app);
  if (exe) add(P.basename(exe, P.extname(exe)));
  return set;
}

// Путь к главной программе из DisplayIcon / UninstallString.
function exeOf(app) {
  const icon = String(app.icon || '').trim().replace(/^"(.*?)"(,.*)?$/, '$1').replace(/,-?\d+$/, '');
  if (/\.exe$/i.test(icon) && !/unins|uninst|setup|msiexec/i.test(P.basename(icon))) return icon;
  return '';
}

// Папка установки: InstallLocation, иначе папка рядом с значком или с деинсталлятором (если лежит в Program Files).
function installDir(app, env) {
  const guess = [app.loc, P.dirname(exeOf(app) || ''), P.dirname(firstPath(app.qun || app.un) || '')];
  for (const g of guess) {
    const d = String(g || '').replace(/^"|"$/g, '').replace(/[\\/]+$/, '');
    if (d && d !== '.' && insideProgramFiles(d, env)) return d;
  }
  const d = String(app.loc || '').replace(/^"|"$/g, '').replace(/[\\/]+$/, '');
  return d && d !== '.' && isSafePath(d, env) ? d : '';
}

function firstPath(cmd) {
  const s = String(cmd || '').trim();
  const m = s.match(/^"([^"]+)"/) || s.match(/^([A-Za-z]:\\[^"]*?\.(?:exe|bat|cmd|msi))/i);
  return m ? m[1] : '';
}

function insideProgramFiles(d, env) {
  const x = low(d);
  return [env.programfiles, env.programfiles86, env.localprograms, env.localappdata, env.appdata, env.programdata]
    .filter(Boolean).some((r) => x.startsWith(low(r) + '\\') && x.length > low(r).length + 1);
}

// --- Безопасность: что вообще можно трогать ---

const PROTECTED_TOP = new Set(['microsoft', 'windows', 'windowsapps', 'common files', 'microsoft shared', 'packages', 'temp', 'programs',
  'internet explorer', 'windows nt', 'windows defender', 'windows mail', 'windows media player', 'windows photo viewer',
  'windows portable devices', 'windows security', 'modifiablewindowsapps', 'uninstall information', 'application data', 'desktop',
  'documents', 'start menu', 'microsoft onedrive', 'onedrive', 'connecteddevicesplatform', 'd3dscache', 'publishers', 'history', 'comms',
  'crashdumps', 'diagnostics', 'ssh', 'system32', 'syswow64', 'ms-windows-store', 'package cache', 'regid.1991-06.com.microsoft']);

function roots(env) {
  return [env.appdata, env.localappdata, env.localprograms, env.locallow, env.programdata, env.programfiles, env.programfiles86,
    env.startuser, env.startcommon, env.desktopuser, env.desktoppublic].filter(Boolean);
}

// Файл или папка: можно переносить в Корзину?
function isSafePath(p, env) {
  const x = low(String(p || '').replace(/[\\/]+$/, '').replace(/\//g, '\\'));
  if (!/^[a-z]:\\/.test(x)) return false;
  if (env.windir && (x === low(env.windir) || x.startsWith(low(env.windir) + '\\'))) return false;
  // самый глубокий подходящий корень (Local\\Programs глубже Local)
  let best = '';
  for (const r of roots(env)) {
    const rr = low(r).replace(/[\\/]+$/, '');
    if (x.startsWith(rr + '\\') && rr.length > best.length) best = rr;
  }
  if (best) {
    const rel = x.slice(best.length + 1).split('\\');
    if (!rel[0] || PROTECTED_TOP.has(rel[0])) return false;
    return true;
  }
  return false;
}

const DENY_REG_ROOT = new Set(['classes', 'policies', 'windows', 'clients', 'registeredapplications', 'odbc', 'javasoft', 'khronos', 'wow6432node']);

// Раздел реестра: можно удалять?
function isSafeRegKey(k) {
  const s = String(k || '').replace(/^HKEY_CURRENT_USER/i, 'HKCU').replace(/^HKEY_LOCAL_MACHINE/i, 'HKLM').replace(/\//g, '\\').replace(/\\+$/, '');
  const parts = s.split('\\');
  if (!/^(HKCU|HKLM)$/i.test(parts[0]) || !/^software$/i.test(parts[1] || '')) return false;
  let rest = parts.slice(2);
  if (/^wow6432node$/i.test(rest[0] || '')) rest = rest.slice(1);
  if (rest.length === 0) return false;
  // ключ деинсталляции и App Paths
  if (/^microsoft$/i.test(rest[0])) {
    if (rest.length >= 5 && /^windows$/i.test(rest[1]) && /^currentversion$/i.test(rest[2]) && /^uninstall$/i.test(rest[3])) return true;
    if (rest.length >= 5 && /^windows$/i.test(rest[1]) && /^currentversion$/i.test(rest[2]) && /^app paths$/i.test(rest[3])) return true;
    return false;
  }
  if (DENY_REG_ROOT.has(low(rest[0]))) return false;
  return rest.length >= 2; // корень производителя целиком не трогаем
}

// --- Деинсталлятор ---

// Команда запуска родного деинсталлятора. MSI: /I{...} превращаем в /X{...}.
function uninstallCommand(app) {
  const s = String(app.un || '').trim();
  if (/msiexec/i.test(s)) return s.replace(/\/I\s*(\{)/i, '/X$1');
  if (!s && app.msi && /^\{[0-9A-F-]{36}\}$/i.test(app.key || '')) return 'MsiExec.exe /X' + app.key;
  return s || String(app.qun || '').trim();
}

// --- Фильтр списка программ ---

function isListed(a) {
  if (!a.name) return false;
  if (Number(a.sys) === 1) return false;
  if (a.parent) return false;
  if (/^(KB\d{6,}|Security Update|Update for|Hotfix)/i.test(a.name)) return false;
  return true;
}

function normalizeApps(rows, env) {
  const list = [].concat(rows || []).filter((r) => r && r.name);
  const seen = new Set();
  const res = [];
  for (const r of list) {
    if (!isListed(r)) continue;
    const key = low(r.name) + '|' + low(r.version);
    if (seen.has(key)) continue;
    seen.add(key);
    const dir = installDir(r, env);
    const iconPath = exeOf(r) || (String(r.icon || '').replace(/^"|"$/g, '').replace(/,-?\d+$/, ''));
    res.push({
      id: r.hive + '\\' + r.key,
      key: r.key, hive: r.hive, regPath: r.path,
      name: String(r.name).trim(), version: r.version || '', publisher: r.publisher || '',
      loc: dir, icon: iconPath, un: r.un || '', qun: r.qun || '', msi: Number(r.msi) === 1,
      size: Number(r.size) > 0 ? Number(r.size) * 1024 : 0,
      date: /^\d{8}$/.test(String(r.date || '')) ? `${r.date.slice(0, 4)}-${r.date.slice(4, 6)}-${r.date.slice(6)}` : '',
      noRemove: Number(r.norm) === 1,
    });
  }
  return res.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: 'base' }));
}

// Совпадения имён записей папки с кандидатами.
function matchEntries(entries, cands) {
  return entries.filter((e) => cands.has(norm(e.replace(/\.lnk$/i, ''))));
}

function formatSize(bytes, ru) {
  if (!bytes || bytes <= 0) return ru ? '0 КБ' : '0 KB';
  const u = ru ? ['КБ', 'МБ', 'ГБ', 'ТБ'] : ['KB', 'MB', 'GB', 'TB'];
  let v = bytes / 1000, i = 0;
  while (v >= 1000 && i < u.length - 1) { v /= 1000; i++; }
  let t = v >= 100 || i === 0 ? v.toFixed(0) : v.toFixed(1);
  if (ru) t = t.replace('.', ',');
  return t + ' ' + u[i];
}

module.exports = { norm, cleanName, candidates, exeOf, installDir, firstPath, isSafePath, isSafeRegKey, uninstallCommand, isListed,
  normalizeApps, matchEntries, formatSize, GENERIC, PROTECTED_TOP };
