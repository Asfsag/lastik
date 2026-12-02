#!/bin/bash
# Сборка Ластика. Собираем на внутреннем диске (Имладрис через VeraCrypt медленный),
# готовое .app кладём в dist/ одним куском.
#   ./build-app.sh              - собрать
#   ./build-app.sh --install    - собрать и поставить в /Applications (если приложение закрыто)
set -e
VERSION="1.6"
SRC="$(cd "$(dirname "$0")" && pwd)"
T=/private/tmp/lastik-build
APP_NAME="Ластик"

rm -rf "$T"; mkdir -p "$T/src"
rsync -a --exclude .build --exclude build --exclude '*.iconset' "$SRC/" "$T/src/"
cd "$T/src"

# универсальная сборка: Apple silicon + Intel (Ластик ездит внутри Пип-боя на разные компьютеры)
for A in arm64 x86_64; do
  swift build -c release --triple "$A-apple-macosx14.0" 2>&1 | grep -E "error|Build complete" || true
done
BIN="$T/Lastik-universal"
lipo -create .build/arm64-apple-macosx/release/Lastik .build/x86_64-apple-macosx/release/Lastik -output "$BIN"
[ -f "$BIN" ] || { echo "Сборка не удалась"; exit 1; }

APP="$T/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lastik"
sed "s/VERSION_PLACEHOLDER/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/en.lproj Resources/ru.lproj "$APP/Contents/Resources/"
codesign --force --deep -s "Indexon Code Signing" "$APP" 2>&1 | tail -1

mkdir -p "$SRC/build"
rm -rf "$SRC/build/$APP_NAME.app"
ditto "$APP" "$SRC/build/$APP_NAME.app"
echo "Готово: $SRC/build/$APP_NAME.app"

if [ "$1" = "--install" ]; then
  if pgrep -x Lastik >/dev/null; then
    echo "ВНИМАНИЕ: Ластик сейчас открыт. Закрой его, и я поставлю новую версию."; exit 2
  fi
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$APP" "/Applications/$APP_NAME.app"
  echo "Установлено в /Applications/$APP_NAME.app"
fi
rm -rf "$T"
