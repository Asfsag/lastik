const assert = require('assert');
const L = require('./src/logic');
const E = { appdata: 'C:\\Users\\U\\AppData\\Roaming', localappdata: 'C:\\Users\\U\\AppData\\Local', localprograms: 'C:\\Users\\U\\AppData\\Local\\Programs',
  locallow: 'C:\\Users\\U\\AppData\\LocalLow', programdata: 'C:\\ProgramData', programfiles: 'C:\\Program Files', programfiles86: 'C:\\Program Files (x86)',
  windir: 'C:\\Windows', userprofile: 'C:\\Users\\U', startuser: 'C:\\Users\\U\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs',
  startcommon: 'C:\\ProgramData\\Microsoft\\Windows\\Start Menu\\Programs', desktopuser: 'C:\\Users\\U\\Desktop', desktoppublic: 'C:\\Users\\Public\\Desktop' };
let n = 0; const ok = (c, m) => { assert.ok(c, m); n++; };

ok(L.cleanName('7-Zip 23.01 (x64)') === '7-Zip', 'cleanName 7zip');
ok(L.cleanName('Mozilla Firefox (x64 ru)') === 'Mozilla Firefox', 'cleanName ff');
ok(L.norm('Telegram Desktop') === 'telegramdesktop', 'norm');
const c = L.candidates({ name: 'Mozilla Firefox 134.0 (x64 ru)', publisher: 'Mozilla', loc: 'C:\\Program Files\\Mozilla Firefox', icon: '"C:\\Program Files\\Mozilla Firefox\\firefox.exe",0' });
ok(c.has('mozillafirefox') && c.has('firefox'), 'candidates firefox');
ok(!c.has('mozilla'), 'publisher not a candidate');
ok(!L.candidates({ name: 'App' }).has('app'), 'generic skipped');
ok(L.candidates({ name: 'Microsoft Edge', publisher: 'Microsoft Corporation' }).has('microsoftedge'), 'edge');
ok(L.candidates({ name: 'Adobe Acrobat', publisher: 'Adobe' }).has('acrobat'), 'publisher prefix stripped');

for (const p of ['C:\\Windows', 'C:\\Windows\\System32\\x', 'C:\\Users\\U', 'C:\\Users\\U\\Documents', 'C:\\Program Files', 'C:\\Program Files\\Common Files',
  'C:\\Program Files\\Windows Defender', 'C:\\ProgramData\\Microsoft', 'C:\\Users\\U\\AppData\\Roaming', 'C:\\Users\\U\\AppData\\Local\\Microsoft', 'C:\\Users\\U\\AppData\\Local\\Packages\\x',
  'C:\\', 'D:\\Games', 'C:\\Users\\U\\AppData\\Local\\Temp\\x', 'C:\\Program Files\\WindowsApps\\x', 'relative\\path', ''])
  ok(!L.isSafePath(p, E), 'must be unsafe: ' + p);
for (const p of ['C:\\Program Files\\7-Zip', 'C:\\Users\\U\\AppData\\Roaming\\Telegram Desktop', 'c:\\users\\u\\appdata\\local\\discord\\', 'C:\\ProgramData\\Valve',
  'C:\\Users\\Public\\Desktop\\Steam.lnk', 'C:\\Users\\U\\AppData\\Local\\Programs\\Notepad++', 'C:\\Users\\U\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs\\OBS Studio'])
  ok(L.isSafePath(p, E), 'must be safe: ' + p);

for (const k of ['HKLM\\SOFTWARE', 'HKCU\\SOFTWARE\\Microsoft', 'HKCU\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run', 'HKLM\\SOFTWARE\\Classes\\x', 'HKLM\\SYSTEM\\CurrentControlSet',
  'HKCU\\SOFTWARE\\Policies\\X', 'HKLM\\SOFTWARE\\Valve', 'HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall', 'HKCU\\Software', 'HKLM\\SOFTWARE\\WOW6432Node'])
  ok(!L.isSafeRegKey(k), 'reg must be unsafe: ' + k);
for (const k of ['HKCU\\SOFTWARE\\Valve\\Steam', 'HKLM\\SOFTWARE\\WOW6432Node\\Igor Pavlov\\7-Zip', 'HKEY_CURRENT_USER\\Software\\Discord\\x', 'HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\7-Zip',
  'HKLM\\SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\{ABC}', 'HKCU\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\App Paths\\firefox.exe'])
  ok(L.isSafeRegKey(k), 'reg must be safe: ' + k);

ok(L.uninstallCommand({ un: 'MsiExec.exe /I{12345678-1234-1234-1234-123456789ABC}' }) === 'MsiExec.exe /X{12345678-1234-1234-1234-123456789ABC}', 'msi I->X');
ok(L.uninstallCommand({ un: '"C:\\Program Files\\X\\unins000.exe"' }) === '"C:\\Program Files\\X\\unins000.exe"', 'inno as is');
ok(L.uninstallCommand({ un: '', msi: true, key: '{12345678-1234-1234-1234-123456789ABC}' }) === 'MsiExec.exe /X{12345678-1234-1234-1234-123456789ABC}', 'msi from key');

const rows = [
  { key: 'A', hive: 'HKLM', path: 'HKEY_LOCAL_MACHINE\\x\\A', name: '7-Zip 24.08 (x64)', version: '24.08', publisher: 'Igor Pavlov', loc: 'C:\\Program Files\\7-Zip\\', icon: 'C:\\Program Files\\7-Zip\\7zFM.exe', un: '"C:\\Program Files\\7-Zip\\Uninstall.exe"', size: 5700, date: '20260814' },
  { key: 'B', hive: 'HKLM', path: 'p', name: 'Security Update for X (KB5001234)', version: '1' },
  { key: 'C', hive: 'HKLM', path: 'p', name: 'Hidden', sys: 1 },
  { key: 'D', hive: 'HKLM', path: 'p', name: 'Child', parent: 'Office' },
  { key: 'E', hive: 'HKCU', path: 'p', name: 'Discord', un: 'C:\\Users\\U\\AppData\\Local\\Discord\\Update.exe --uninstall', icon: 'C:\\Users\\U\\AppData\\Local\\Discord\\app.ico' },
  { key: 'A2', hive: 'HKLM', path: 'p', name: '7-Zip 24.08 (x64)', version: '24.08' },
];
const apps = L.normalizeApps(rows, E);
ok(apps.length === 2, 'filtered list: ' + apps.length);
ok(apps[0].name.startsWith('7-Zip') && apps[0].size === 5700 * 1024 && apps[0].date === '2026-08-14', 'normalize fields');
ok(apps[0].loc === 'C:\\Program Files\\7-Zip', 'install dir ' + apps[0].loc);
ok(apps[1].loc === 'C:\\Users\\U\\AppData\\Local\\Discord', 'install dir from uninstall string: ' + apps[1].loc);
ok(L.formatSize(153200000, false) === '153 MB' && L.formatSize(1500000000, true) === '1,5 ГБ', 'format size');
ok(L.matchEntries(['Telegram Desktop', 'Other', 'Discord.lnk'], new Map([['telegramdesktop', 'x'], ['discord', 'y']])).length === 2, 'matchEntries');
console.log('all ' + n + ' checks passed');
