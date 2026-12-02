// Ластик для Windows: доступ к системе (реестр, папки, службы). Логика сопоставления - в logic.js.
const { execFile, spawn } = require('child_process');
const fs = require('fs'), os = require('os'), path = require('path');
const L = require('./logic');

function env() {
  const e = process.env, home = e.USERPROFILE || os.homedir();
  const appdata = e.APPDATA || path.join(home, 'AppData', 'Roaming');
  const local = e.LOCALAPPDATA || path.join(home, 'AppData', 'Local');
  const pd = e.ProgramData || 'C:\\ProgramData';
  return {
    appdata, localappdata: local, localprograms: path.join(local, 'Programs'), locallow: path.join(home, 'AppData', 'LocalLow'),
    programdata: pd, programfiles: e.ProgramFiles || 'C:\\Program Files', programfiles86: e['ProgramFiles(x86)'] || 'C:\\Program Files (x86)',
    windir: e.windir || e.SystemRoot || 'C:\\Windows', userprofile: home,
    startuser: path.join(appdata, 'Microsoft', 'Windows', 'Start Menu', 'Programs'),
    startcommon: path.join(pd, 'Microsoft', 'Windows', 'Start Menu', 'Programs'),
    desktopuser: path.join(home, 'Desktop'), desktoppublic: path.join(e.PUBLIC || 'C:\\Users\\Public', 'Desktop'),
  };
}

// --- PowerShell: скрипт кладём во временный файл (с BOM, чтобы русские буквы читались), вывод - UTF-8 ---
function runPS(script) {
  return new Promise((resolve, reject) => {
    const f = path.join(os.tmpdir(), 'lastik-' + process.pid + '-' + Math.random().toString(36).slice(2) + '.ps1');
    const head = "[Console]::OutputEncoding=[System.Text.Encoding]::UTF8;$OutputEncoding=[System.Text.Encoding]::UTF8;$ProgressPreference='SilentlyContinue';$ErrorActionPreference='SilentlyContinue';\n";
    fs.writeFileSync(f, '\uFEFF' + head + script, 'utf8');
    execFile('powershell.exe', ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', f],
      { maxBuffer: 128 * 1024 * 1024, windowsHide: true, encoding: 'utf8', timeout: 120000 }, (err, out) => {
        try { fs.unlinkSync(f); } catch (e) {}
        if (err && !out) return reject(err);
        const t = String(out || '').replace(/^\uFEFF/, '').trim();
        if (!t) return resolve(null);
        try { resolve(JSON.parse(t)); } catch (e) { resolve(t); }
      });
  });
}
const arr = (x) => (x == null ? [] : Array.isArray(x) ? x : [x]);
const psq = (s) => "'" + String(s).replace(/'/g, "''") + "'";
function exec(file, args, opts) {
  return new Promise((resolve) => execFile(file, args, Object.assign({ windowsHide: true, encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 }, opts || {}),
    (err, stdout, stderr) => resolve({ code: err ? (typeof err.code === 'number' ? err.code : 1) : 0, out: String(stdout || ''), err: String(stderr || '') })));
}
const toReg = (p) => String(p).replace(/^HKEY_LOCAL_MACHINE/i, 'HKLM').replace(/^HKEY_CURRENT_USER/i, 'HKCU');

// --- Список программ ---
async function listApps() {
  const rows = await runPS(`
$keys=@('HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall','HKLM:\\SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall','HKCU:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall')
$out=foreach($k in $keys){ Get-ChildItem $k | ForEach-Object { $p=Get-ItemProperty $_.PSPath; if($p.DisplayName){ [pscustomobject]@{ key=$_.PSChildName; hive=$k.Substring(0,4); path=$_.Name; name=[string]$p.DisplayName; version=[string]$p.DisplayVersion; publisher=[string]$p.Publisher; loc=[string]$p.InstallLocation; icon=[string]$p.DisplayIcon; un=[string]$p.UninstallString; qun=[string]$p.QuietUninstallString; size=$p.EstimatedSize; date=[string]$p.InstallDate; sys=$p.SystemComponent; parent=[string]$p.ParentKeyName; msi=$p.WindowsInstaller; norm=$p.NoRemove } } } }
if($out){ ConvertTo-Json -InputObject @($out) -Compress -Depth 3 } else { '[]' }`);
  return L.normalizeApps(arr(rows), env());
}

// --- Службы и задачи ---
let sysCache = null;
async function systemItems() {
  if (sysCache && Date.now() - sysCache.t < 60000) return sysCache.v;
  const r = await runPS(`
$s=@(Get-CimInstance Win32_Service | ForEach-Object { [pscustomobject]@{ n=[string]$_.Name; d=[string]$_.DisplayName; p=[string]$_.PathName } })
$t=@(Get-ScheduledTask | ForEach-Object { $a=($_.Actions | ForEach-Object { [string]$_.Execute + ' ' + [string]$_.Arguments }) -join ' | '; [pscustomobject]@{ n=[string]$_.TaskName; f=[string]$_.TaskPath; a=$a } })
ConvertTo-Json -InputObject ([pscustomobject]@{ s=$s; t=$t }) -Compress -Depth 4`);
  const v = { services: arr(r && r.s), tasks: arr(r && r.t) };
  sysCache = { t: Date.now(), v };
  return v;
}

async function regExists(keys) {
  if (!keys.length) return new Set();
  const r = await runPS(`$k=@(${keys.map(psq).join(',')}); $o=@($k | Where-Object { Test-Path -LiteralPath ('Registry::' + $_) }); ConvertTo-Json -InputObject $o -Compress`);
  return new Set(arr(r));
}

function readdir(dir) { try { return fs.readdirSync(dir, { withFileTypes: true }); } catch (e) { return []; } }
function isDir(p) { try { return fs.statSync(p).isDirectory(); } catch (e) { return false; } }
function exists(p) { try { fs.accessSync(p); return true; } catch (e) { return false; } }

async function dirSize(p, cap = 60000) {
  let total = 0, n = 0;
  const stack = [p];
  while (stack.length && n < cap) {
    const d = stack.pop();
    for (const e of readdir(d)) {
      n++;
      const f = path.join(d, e.name);
      if (e.isSymbolicLink()) continue;
      if (e.isDirectory()) stack.push(f);
      else { try { total += fs.statSync(f).size; } catch (x) {} }
    }
  }
  return total;
}
async function sizeOf(p) { try { return isDir(p) ? await dirSize(p) : fs.statSync(p).size; } catch (e) { return 0; } }

function item(type, p, group, conf, extra) {
  return Object.assign({ id: type + ':' + p, type, path: p, name: path.basename(p), parent: type === 'regkey' ? '' : path.dirname(p), group, conf, size: 0 }, extra || {});
}

// --- Следы одной программы ---
async function scanApp(app) {
  const E = env();
  const cands = L.candidates(app);
  const dir = L.installDir(app, E);
  const out = new Map();
  const add = (it) => { if (!out.has(it.id)) out.set(it.id, it); };

  if (dir && exists(dir) && L.isSafePath(dir, E)) add(item('dir', dir, 'install', 'exact'));

  const dataRoots = [[E.appdata, 'data'], [E.localappdata, 'data'], [E.localprograms, 'install'], [E.locallow, 'data'], [E.programdata, 'data'], [E.programfiles, 'install'], [E.programfiles86, 'install']];
  const pubNorm = L.norm(app.publisher);
  for (const [root, group] of dataRoots) {
    const dirs = readdir(root).filter((e) => e.isDirectory()).map((e) => e.name);
    for (const n of L.matchEntries(dirs, cands)) {
      const p = path.join(root, n);
      if (L.isSafePath(p, E)) add(item('dir', p, group, 'byName'));
    }
    if (pubNorm.length >= 3 && !L.GENERIC.has(pubNorm)) {
      for (const pubDir of dirs.filter((n) => L.norm(n) === pubNorm)) {
        const sub = readdir(path.join(root, pubDir)).filter((e) => e.isDirectory()).map((e) => e.name);
        for (const n of L.matchEntries(sub, cands)) {
          const p = path.join(root, pubDir, n);
          if (L.isSafePath(p, E)) add(item('dir', p, group, 'byName'));
        }
      }
    }
  }

  for (const root of [E.startuser, E.startcommon, E.desktopuser, E.desktoppublic]) {
    const names = readdir(root).map((e) => e.name);
    for (const n of L.matchEntries(names, cands)) {
      const p = path.join(root, n);
      if (L.isSafePath(p, E)) add(item(isDir(p) ? 'dir' : 'file', p, 'shortcuts', 'byName'));
    }
  }

  // Реестр
  const keys = [];
  if (app.regPath) keys.push(toReg(app.regPath));
  const names = [...cands.values()];
  const pubs = app.publisher ? [app.publisher] : [];
  for (const hive of ['HKCU', 'HKLM']) {
    for (const base of ['SOFTWARE', 'SOFTWARE\\WOW6432Node']) {
      for (const n of names) {
        keys.push(`${hive}\\${base}\\${n}`);
        for (const pub of pubs) keys.push(`${hive}\\${base}\\${pub}\\${n}`);
      }
    }
  }
  const exeName = L.exeOf(app) ? path.basename(L.exeOf(app)) : '';
  if (exeName) for (const hive of ['HKCU', 'HKLM']) keys.push(`${hive}\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\${exeName}`);
  const safeKeys = [...new Set(keys)].filter(L.isSafeRegKey);
  try {
    const have = await regExists(safeKeys);
    for (const k of safeKeys) if (have.has(k)) add(item('regkey', k, 'registry', k === toReg(app.regPath || '') ? 'exact' : 'byName', { name: k }));
  } catch (e) {}

  // Службы и задачи, которые запускают файлы из папки программы
  if (dir) {
    const d = dir.toLowerCase();
    try {
      const s = await systemItems();
      for (const x of s.services) if (x.p && x.p.toLowerCase().includes(d)) add(item('service', x.n, 'services', 'exact', { name: x.d || x.n, path: x.n, parent: '' }));
      for (const x of s.tasks) if (x.a && x.a.toLowerCase().includes(d)) add(item('task', (x.f || '\\') + x.n, 'services', 'exact', { name: x.n, parent: '' }));
    } catch (e) {}
  }

  const res = [...out.values()];
  for (const r of res) if (r.type === 'dir' || r.type === 'file') r.size = await sizeOf(r.path);
  return res;
}

// --- Остатки: записи без программ, пустые папки, битые ярлыки ---
async function scanOrphans(apps, readLink) {
  const E = env();
  const res = [];
  const known = new Set();
  const pubs = new Set();
  for (const a of apps) {
    for (const c of L.candidates(a).keys()) known.add(c);
    if (a.loc) known.add(L.norm(path.basename(a.loc)));
    if (a.publisher) pubs.add(L.norm(a.publisher));
  }

  // 1. Записи об установке, у которых нет ни деинсталлятора, ни программы
  for (const a of apps) {
    if (a.msi || /msiexec/i.test(a.un)) continue;
    const un = L.firstPath(a.qun || a.un);
    if (!un) continue;
    if (!exists(un) && !(a.loc && exists(a.loc)) && !(a.icon && exists(a.icon))) {
      res.push(item('regkey', toReg(a.hive + '\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\' + a.key), 'broken', 'orphan', { name: a.name }));
    }
  }

  // 2. Папки программ без записи об установке: внутри есть деинсталлятор или они пустые
  const installDirs = new Set(apps.map((a) => (a.loc || '').toLowerCase()).filter(Boolean));
  for (const root of [E.programfiles, E.programfiles86, E.localprograms]) {
    for (const e of readdir(root)) {
      if (!e.isDirectory()) continue;
      const p = path.join(root, e.name);
      if (!L.isSafePath(p, E) || installDirs.has(p.toLowerCase())) continue;
      const n = L.norm(e.name);
      if (known.has(n) || pubs.has(n)) continue;
      const inner = readdir(p);
      const hasFile = inner.some((x) => x.isFile());
      const hasUninst = inner.some((x) => x.isFile() && /^(unins\d*|uninstall)\.exe$/i.test(x.name));
      if (hasUninst || (!hasFile && !hasAnyFile(p))) res.push(item('dir', p, 'folders', 'orphan', { empty: !hasFile }));
    }
  }

  // 3. Ярлыки, которые ведут в никуда
  if (readLink) {
    for (const root of [E.startuser, E.startcommon, E.desktopuser, E.desktoppublic]) {
      for (const f of walkLnk(root, 3)) {
        let tgt = '';
        try { tgt = (readLink(f) || {}).target || ''; } catch (e) {}
        if (tgt && /^[a-z]:\\/i.test(tgt) && !exists(tgt) && L.isSafePath(f, E)) res.push(item('file', f, 'shortcuts', 'orphan', { target: tgt }));
      }
    }
  }

  // 4. Старые папки в AppData без программы (ничего не отмечено)
  const yearAgo = Date.now() - 365 * 86400000;
  for (const root of [E.appdata, E.localappdata, E.locallow]) {
    for (const e of readdir(root)) {
      if (!e.isDirectory() || e.name.startsWith('.')) continue;
      const p = path.join(root, e.name);
      const n = L.norm(e.name);
      if (n.length < 4 || known.has(n) || pubs.has(n) || L.GENERIC.has(n) || !L.isSafePath(p, E)) continue;
      let st; try { st = fs.statSync(p); } catch (x) { continue; }
      if (st.mtimeMs > yearAgo) continue;
      res.push(item('dir', p, 'appdata', 'byName', { old: new Date(st.mtimeMs).toISOString().slice(0, 10) }));
    }
  }

  for (const r of res) if (r.type === 'dir' || r.type === 'file') r.size = await sizeOf(r.path);
  return res;
}
function hasAnyFile(p, depth = 3) {
  if (depth <= 0) return true;
  for (const e of readdir(p)) { if (!e.isDirectory()) return true; if (hasAnyFile(path.join(p, e.name), depth - 1)) return true; }
  return false;
}
function walkLnk(root, depth) {
  const out = [];
  for (const e of readdir(root)) {
    const f = path.join(root, e.name);
    if (e.isDirectory() && depth > 0) out.push(...walkLnk(f, depth - 1));
    else if (/\.lnk$/i.test(e.name)) out.push(f);
  }
  return out;
}

// --- Удаление следов: файлы в Корзину, реестр и задачи с копией для отката ---
function backupDir() {
  const d = path.join(env().localappdata, 'Lastik', 'Backups', new Date().toISOString().replace(/[:T]/g, '-').slice(0, 19));
  fs.mkdirSync(d, { recursive: true });
  return d;
}
async function removeItems(items, trash) {
  const E = env();
  const result = { removed: [], failed: [], freed: 0, backup: '' };
  let bdir = '';
  const bk = () => (bdir = bdir || backupDir());
  for (const it of items) {
    try {
      if (it.type === 'dir' || it.type === 'file') {
        if (!L.isSafePath(it.path, E)) throw new Error('protected');
        if (!exists(it.path)) { result.removed.push(it); continue; }
        await trash(it.path);
      } else if (it.type === 'regkey') {
        if (!L.isSafeRegKey(it.path)) throw new Error('protected');
        const safe = it.path.replace(/[^\w.-]+/g, '_').slice(-80);
        await exec('reg.exe', ['export', it.path, path.join(bk(), safe + '.reg'), '/y']);
        const r = await exec('reg.exe', ['delete', it.path, '/f']);
        if (r.code !== 0) throw new Error(r.err.trim() || 'reg delete');
      } else if (it.type === 'service') {
        const r = await exec('sc.exe', ['delete', it.path]);
        if (r.code !== 0) throw new Error((r.out || r.err).trim());
      } else if (it.type === 'task') {
        const x = await exec('schtasks.exe', ['/query', '/tn', it.path, '/xml']);
        if (x.out) fs.writeFileSync(path.join(bk(), 'task-' + it.name.replace(/[^\w.-]+/g, '_') + '.xml'), x.out, 'utf8');
        const r = await exec('schtasks.exe', ['/delete', '/tn', it.path, '/f']);
        if (r.code !== 0) throw new Error((r.out || r.err).trim());
      }
      result.removed.push(it);
      result.freed += it.size || 0;
    } catch (e) { result.failed.push({ item: it, reason: String(e.message || e) }); }
  }
  result.backup = bdir;
  return result;
}

// --- Родной деинсталлятор ---
function runUninstaller(app) {
  const cmd = L.uninstallCommand(app);
  if (!cmd) return { child: null, done: Promise.resolve(-1) };
  const child = spawn('cmd.exe', ['/d', '/s', '/c', '"' + cmd + '"'], { windowsVerbatimArguments: true, windowsHide: false, detached: false, stdio: 'ignore' });
  const done = new Promise((resolve) => { child.on('exit', (c) => resolve(c)); child.on('error', () => resolve(-1)); });
  return { child, done };
}
async function stillRegistered(app) {
  const r = await exec('reg.exe', ['query', toReg(app.regPath || (app.hive + '\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\' + app.key))]);
  return r.code === 0;
}

// --- Автозапуск ---
async function listAutostart() {
  const r = await runPS(`
$res=New-Object System.Collections.ArrayList
function Add-Run($hive,$path,$appr,$src){
  $k=Get-Item -LiteralPath "$hive\\$path"; if(-not $k){return}
  foreach($n in $k.GetValueNames()){ if(-not $n){continue}
    $cmd=[string]$k.GetValue($n); $en=$true
    $ak=Get-Item -LiteralPath "$hive\\$appr"; if($ak){ $b=$ak.GetValue($n); if($b -is [byte[]] -and $b.Length -gt 0 -and ($b[0] -band 1) -eq 1){$en=$false} }
    [void]$res.Add([pscustomobject]@{ id="run|$hive|$path|$n"; kind='run'; name=$n; cmd=$cmd; src=$src; hive=$hive; appr=$appr; enabled=$en }) } }
$ap='SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Explorer\\StartupApproved'
Add-Run 'HKCU:' 'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run' "$ap\\Run" 'user'
Add-Run 'HKLM:' 'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run' "$ap\\Run" 'all'
Add-Run 'HKLM:' 'SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Run' "$ap\\Run32" 'all32'
foreach($d in @(@('user',[Environment]::GetFolderPath('Startup'),'HKCU:'),@('all',[Environment]::GetFolderPath('CommonStartup'),'HKLM:'))){
  if(Test-Path -LiteralPath $d[1]){ Get-ChildItem -LiteralPath $d[1] -File -Force | Where-Object { $_.Name -ne 'desktop.ini' } | ForEach-Object {
    $en=$true; $ak=Get-Item -LiteralPath ($d[2] + "\\$ap\\StartupFolder"); if($ak){ $b=$ak.GetValue($_.Name); if($b -is [byte[]] -and $b.Length -gt 0 -and ($b[0] -band 1) -eq 1){$en=$false} }
    [void]$res.Add([pscustomobject]@{ id="folder|$($d[2])|$($d[0])|$($_.Name)"; kind='folder'; name=$_.BaseName; file=$_.Name; cmd=$_.FullName; src=$d[0]; hive=$d[2]; appr="$ap\\StartupFolder"; enabled=$en }) } } }
ConvertTo-Json -InputObject @($res) -Compress -Depth 3`);
  return arr(r).map((x) => {
    const target = L.firstPath(x.cmd) || String(x.cmd || '').split(' ')[0].replace(/"/g, '');
    return Object.assign({}, x, { missing: /^[a-z]:\\/i.test(target) && !exists(target), target });
  });
}
async function setAutostart(it, enabled) {
  const hive = it.hive.replace(':', '');
  const key = hive + '\\' + it.appr;
  const val = it.kind === 'folder' ? it.file : it.name;
  const hex = enabled ? '020000000000000000000000' : '030000000000000000000000';
  const r = await exec('reg.exe', ['add', key, '/v', val, '/t', 'REG_BINARY', '/d', hex, '/f']);
  return r.code === 0 ? null : (r.err || r.out).trim() || 'reg add';
}

module.exports = { env, listApps, scanApp, scanOrphans, removeItems, runUninstaller, stillRegistered, listAutostart, setAutostart, sizeOf };
