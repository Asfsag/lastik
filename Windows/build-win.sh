#!/bin/zsh
# Сборка Ластика для Windows (Mac -> Windows .exe): ./build-win.sh
# Работает во временной папке на внутреннем диске, готовые файлы копируются на Имладрис одним куском.
set -e
cd "$(dirname "$0")"
HERE="$PWD"; T=$(mktemp -d /private/tmp/lastik-win.XXXXXX); trap 'rm -rf "$T"' EXIT
BUILDER="$HOME/.toolchain/electron-build/node_modules"
APP=$T/app; mkdir -p $APP
cp src/*.js src/*.html src/*.css src/icon.png src/installer.nsh "src/Как пользоваться.txt" $APP/
node test.js   # проверка ядра перед сборкой
cat > $APP/package.json <<'J'
{
  "name": "lastik-win", "version": "1.0.0", "main": "main.js", "description": "Ластик", "author": "Индексон",
  "build": {
    "appId": "ru.indexon.lastik.win", "productName": "Ластик", "artifactName": "Lastik-Setup.exe",
    "files": ["main.js", "preload.js", "backend.js", "demo.js", "logic.js", "renderer.js", "index.html", "style.css", "icon.png"],
    "extraFiles": [{ "from": "Как пользоваться.txt", "to": "." }],
    "win": { "target": "nsis", "icon": "icon.png", "requestedExecutionLevel": "requireAdministrator" },
    "nsis": { "include": "installer.nsh", "oneClick": false, "perMachine": false, "allowToChangeInstallationDirectory": true,
      "multiLanguageInstaller": true, "installerLanguages": ["en_US", "ru_RU"],
      "createDesktopShortcut": true, "createStartMenuShortcut": true, "shortcutName": "Ластик",
      "uninstallDisplayName": "Ластик", "runAfterFinish": true, "deleteAppDataOnUninstall": false }
  }
}
J
cd $APP
# Подпись нашим сертификатом "Indexon Code Signing" (pfx во временной папке)
CERT="$HOME/Имладрис/00 Служебное/Сертификат подписи Индексон"
openssl pkcs12 -export -inkey "$CERT/k.pem" -in "$CERT/c.pem" -out $T/indexon.pfx -passout pass:indexon 2>/dev/null
export WIN_CSC_LINK=$T/indexon.pfx WIN_CSC_KEY_PASSWORD=indexon
$BUILDER/.bin/electron-builder --win nsis --x64 --projectDir $APP -c.electronVersion=44.6.0 -c.compression=store 2>&1 | tail -6
cp $APP/dist/Lastik-Setup.exe "$HERE/Ластик-Установщик.exe"
# Версия без установки: zip готовой папки (внутри Ластик.exe). Python ставит флаг UTF-8 на русские имена.
python3 - "$APP/dist/win-unpacked" "$HERE/Ластик-Windows.zip" <<'PY'
import os, sys, zipfile
src, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    for root, _, files in os.walk(src):
        for f in files:
            p = os.path.join(root, f)
            z.write(p, os.path.join("Ластик", os.path.relpath(p, src)))
PY
echo "готово: $HERE/Ластик-Установщик.exe и Ластик-Windows.zip"
