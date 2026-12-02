// Демо-данные: вымышленные программы и следы. Нужны для проверки на любой ОС и для скриншотов (LASTIK_DEMO=1).
const L = require('./logic');
const A = (name, publisher, version, mb, date, extra) => Object.assign({ id: 'HKLM\\' + name, key: name, hive: 'HKLM', regPath: 'HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\' + name,
  name, version, publisher, loc: 'C:\\Program Files\\' + name, icon: '', un: 'x', qun: '', msi: false, size: mb * 1e6, date, noRemove: false }, extra || {});
const apps = [
  A('7-Zip', 'Igor Pavlov', '24.08', 5.6, '2026-08-14'), A('Audacity', 'Audacity Team', '3.7.1', 96, '2026-09-02'),
  A('Blender', 'Blender Foundation', '4.3.2', 1200, '2026-10-11'), A('Discord', 'Discord Inc.', '1.0.9185', 410, '2026-11-20'),
  A('Git', 'The Git Development Community', '2.47.1', 330, '2026-07-05'), A('Mozilla Firefox', 'Mozilla', '134.0', 220, '2026-11-28'),
  A('Notepad++', 'Notepad++ Team', '8.7.5', 18, '2026-06-30'), A('OBS Studio', 'OBS Project', '31.0.1', 640, '2026-10-25'),
  A('Steam', 'Valve Corporation', '2.10.91', 3800, '2026-05-12'), A('Telegram Desktop', 'Telegram FZ-LLC', '5.9.0', 150, '2026-11-02'),
  A('VLC media player', 'VideoLAN', '3.0.21', 180, '2026-04-18'), A('WinRAR', 'win.rar GmbH', '7.01', 7.4, '2026-03-22'),
];
const it = (type, p, group, conf, mb, extra) => Object.assign({ id: type + ':' + p, type, path: p, name: p.split('\\').pop(), parent: p.split('\\').slice(0, -1).join('\\'), group, conf, size: mb * 1e6 }, extra || {});
function leftoversFor(app) {
  const n = app.name, pub = app.publisher;
  return [
    it('dir', `C:\\Program Files\\${n}`, 'install', 'exact', app.size / 1e6 * 0.9),
    it('dir', `C:\\Users\\User\\AppData\\Roaming\\${n}`, 'data', 'byName', 24),
    it('dir', `C:\\Users\\User\\AppData\\Local\\${n}`, 'data', 'byName', 61),
    it('dir', `C:\\ProgramData\\${n}`, 'data', 'byName', 3.2),
    it('file', `C:\\ProgramData\\Microsoft\\Windows\\Start Menu\\Programs\\${n}.lnk`, 'shortcuts', 'byName', 0.002),
    it('file', `C:\\Users\\Public\\Desktop\\${n}.lnk`, 'shortcuts', 'byName', 0.002),
    it('regkey', `HKCU\\SOFTWARE\\${pub}\\${n}`, 'registry', 'byName', 0, { name: `HKCU\\SOFTWARE\\${pub}\\${n}`, parent: '' }),
    it('regkey', app.regPath.replace('HKEY_LOCAL_MACHINE', 'HKLM'), 'registry', 'exact', 0, { name: app.regPath.replace('HKEY_LOCAL_MACHINE', 'HKLM'), parent: '' }),
    it('service', `${n.replace(/\W/g, '')}Updater`, 'services', 'exact', 0, { name: `${n} Update Service`, parent: '' }),
  ];
}
const orphans = [
  it('regkey', 'HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\OldToolbox', 'broken', 'orphan', 0, { name: 'Old Toolbox 2.1', parent: '' }),
  it('regkey', 'HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{8F2C-DEMO}', 'broken', 'orphan', 0, { name: 'PDF Creator Trial', parent: '' }),
  it('dir', 'C:\\Program Files\\Old Toolbox', 'folders', 'orphan', 48, { empty: false }),
  it('dir', 'C:\\Program Files (x86)\\Trial Suite', 'folders', 'orphan', 0, { empty: true }),
  it('file', 'C:\\Users\\Public\\Desktop\\Old Toolbox.lnk', 'shortcuts', 'orphan', 0.002, { target: 'C:\\Program Files\\Old Toolbox\\toolbox.exe' }),
  it('file', 'C:\\ProgramData\\Microsoft\\Windows\\Start Menu\\Programs\\PDF Creator.lnk', 'shortcuts', 'orphan', 0.002, { target: 'C:\\Program Files\\PDF Creator\\pdfc.exe' }),
  it('dir', 'C:\\Users\\User\\AppData\\Roaming\\OldMessenger', 'appdata', 'byName', 210, { old: '2025-03-12' }),
  it('dir', 'C:\\Users\\User\\AppData\\Local\\TrialSuite', 'appdata', 'byName', 88, { old: '2025-06-01' }),
];
const autostart = [
  { id: 'run|HKCU:|r|Discord', kind: 'run', name: 'Discord', cmd: '"C:\\Users\\User\\AppData\\Local\\Discord\\Update.exe" --processStart Discord.exe', src: 'user', hive: 'HKCU:', appr: 'x', enabled: true, missing: false },
  { id: 'run|HKCU:|r|Steam', kind: 'run', name: 'Steam', cmd: '"C:\\Program Files (x86)\\Steam\\steam.exe" -silent', src: 'user', hive: 'HKCU:', appr: 'x', enabled: false, missing: false },
  { id: 'run|HKCU:|r|Telegram', kind: 'run', name: 'Telegram Desktop', cmd: '"C:\\Users\\User\\AppData\\Roaming\\Telegram Desktop\\Telegram.exe" -autostart', src: 'user', hive: 'HKCU:', appr: 'x', enabled: true, missing: false },
  { id: 'run|HKCU:|r|OldMessenger', kind: 'run', name: 'Old Messenger', cmd: '"C:\\Program Files\\OldMessenger\\om.exe"', src: 'user', hive: 'HKCU:', appr: 'x', enabled: true, missing: true },
  { id: 'run|HKLM:|r|SecurityHealth', kind: 'run', name: 'SecurityHealth', cmd: '%windir%\\system32\\SecurityHealthSystray.exe', src: 'all', hive: 'HKLM:', appr: 'x', enabled: true, missing: false },
  { id: 'run|HKLM:|r|RtkAudUService', kind: 'run', name: 'Realtek HD Audio', cmd: '"C:\\Windows\\System32\\DriverStore\\FileRepository\\realtek\\RtkAudUService64.exe" -background', src: 'all', hive: 'HKLM:', appr: 'x', enabled: true, missing: false },
  { id: 'folder|HKCU:|user|OBS.lnk', kind: 'folder', name: 'OBS Studio', file: 'OBS.lnk', cmd: 'C:\\Users\\User\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\OBS.lnk', src: 'user', hive: 'HKCU:', appr: 'x', enabled: false, missing: false },
];
module.exports = {
  listApps: async () => apps,
  scanApp: async (a) => leftoversFor(a),
  scanOrphans: async () => orphans,
  removeItems: async (items) => ({ removed: items, failed: [], freed: items.reduce((s, i) => s + (i.size || 0), 0), backup: '' }),
  runUninstaller: () => ({ child: null, done: new Promise((r) => setTimeout(() => r(0), 1500)) }),
  stillRegistered: async () => false,
  listAutostart: async () => autostart,
  setAutostart: async () => null,
  sizeOf: async () => 0,
};
