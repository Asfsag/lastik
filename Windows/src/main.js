const { app, BrowserWindow, ipcMain, dialog, shell, Menu } = require('electron');
const path = require('path'), fs = require('fs'), os = require('os');

// Любая ошибка при запуске показывается окном и пишется в журнал (%TEMP%\lastik-error.log).
const LOG = path.join(os.tmpdir(), 'lastik-error.log');
function fatal(e) {
  const text = String((e && e.stack) || e);
  try { fs.appendFileSync(LOG, new Date().toISOString() + ' ' + text + '\n'); } catch (x) {}
  try { dialog.showErrorBox('Lastik: error', text.slice(0, 1500) + '\n\nLog: ' + LOG); } catch (x) {}
}
process.on('uncaughtException', fatal);
process.on('unhandledRejection', fatal);

const DEMO = !!process.env.LASTIK_DEMO || process.platform !== 'win32';
const be = DEMO ? require('./demo') : require('./backend');
// Русский, если он есть среди языков системы (не только первым): так у русского пользователя с английским Windows всё равно будет русский.
// Переключатель RU/EN внизу окна запоминает выбор.
const langs = [process.env.LASTIK_LANG, app.getLocale()].concat(app.getPreferredSystemLanguages ? app.getPreferredSystemLanguages() : []).filter(Boolean);
const ru = process.env.LASTIK_LANG ? process.env.LASTIK_LANG.toLowerCase().startsWith('ru') : langs.some((l) => /^ru/i.test(l));

// Только один экземпляр
if (!app.requestSingleInstanceLock()) { app.quit(); }

let win = null, apps = [], uninst = null;
const byId = (id) => apps.find((a) => a.id === id);

function createWindow() {
  Menu.setApplicationMenu(null);
  win = new BrowserWindow({
    width: 1040, height: 700, minWidth: 820, minHeight: 540, backgroundColor: '#0E0F12', show: false,
    title: ru ? 'Ластик' : 'Lastik', icon: path.join(__dirname, 'icon.png'), autoHideMenuBar: true,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true },
  });
  win.loadFile(path.join(__dirname, 'index.html'));
  win.once('ready-to-show', () => win.show());
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  const snap = process.env.LASTIK_SNAPSHOT;
  if (snap) {
    const delay = (Number(process.env.LASTIK_DELAY) || 6) * 1000;
    win.webContents.on('did-finish-load', () => setTimeout(async () => {
      const img = await win.webContents.capturePage();
      fs.writeFileSync(snap, img.toPNG());
      app.exit(0);
    }, delay));
  }
}

ipcMain.handle('init', () => ({ ru, demo: DEMO, snapTab: process.env.LASTIK_TAB || '', snapApp: process.env.LASTIK_SELECT || '', admin: true }));
ipcMain.handle('apps', async () => { apps = await be.listApps(); return apps; });
ipcMain.handle('scan', async (e, id) => { const a = byId(id); return a ? be.scanApp(a) : []; });
ipcMain.handle('orphans', async () => { if (!apps.length) apps = await be.listApps(); return be.scanOrphans(apps, (f) => shell.readShortcutLink(f)); });
ipcMain.handle('autostart', () => be.listAutostart());
ipcMain.handle('setAutostart', (e, it, on) => be.setAutostart(it, on));
ipcMain.handle('remove', async (e, items) => be.removeItems(items, (p) => shell.trashItem(p)));
ipcMain.handle('icon', async (e, p) => {
  try { if (!p) return ''; const img = await app.getFileIcon(p, { size: 'normal' }); return img.isEmpty() ? '' : img.toDataURL(); } catch (x) { return ''; }
});

// Родной деинсталлятор: запускаем и ждём, пока запись о программе исчезнет из системы или он завершится.
ipcMain.handle('uninstall', (e, id) => {
  const a = byId(id); if (!a) return { ok: false };
  if (uninst && uninst.child) { try { uninst.child.kill(); } catch (x) {} }
  const r = be.runUninstaller(a);
  uninst = { id, exited: false, code: null, child: r.child };
  r.done.then((c) => { if (uninst && uninst.id === id) { uninst.exited = true; uninst.code = c; } });
  return { ok: true, hasUninstaller: !!r.child };
});
ipcMain.handle('uninstallStatus', async (e, id) => {
  const a = byId(id); if (!a || !uninst || uninst.id !== id) return { gone: true, exited: true };
  const reg = await be.stillRegistered(a);
  return { gone: !reg, exited: uninst.exited, code: uninst.code };
});
ipcMain.handle('uninstallStop', () => { if (uninst && uninst.child) { try { uninst.child.kill(); } catch (x) {} } uninst = null; return true; });

ipcMain.on('reveal', (e, p) => { try { if (p) shell.showItemInFolder(p); } catch (x) {} });
ipcMain.on('openUrl', (e, u) => { if (/^https:\/\/index-on\.ru\/?$/.test(u)) shell.openExternal(u); });

app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());
