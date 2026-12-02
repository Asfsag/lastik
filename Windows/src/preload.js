const { contextBridge, ipcRenderer } = require('electron');
const call = (n) => (...a) => ipcRenderer.invoke(n, ...a);
contextBridge.exposeInMainWorld('api', {
  init: call('init'), apps: call('apps'), scan: call('scan'), uninstall: call('uninstall'), uninstallStatus: call('uninstallStatus'), uninstallStop: call('uninstallStop'),
  remove: call('remove'), orphans: call('orphans'), autostart: call('autostart'), setAutostart: call('setAutostart'), icon: call('icon'),
  reveal: (p) => ipcRenderer.send('reveal', p), openUrl: (u) => ipcRenderer.send('openUrl', u), openBackup: (p) => ipcRenderer.send('reveal', p),
});
