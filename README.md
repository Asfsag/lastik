**English** | [Русский](README.ru.md)

# Lastik (Ластик)

Mac app (SwiftUI, macOS 14+) that removes programs **completely**. Dragging an app to the Trash leaves caches, preferences, containers, logs and background services behind. Lastik finds all of it and moves it to the Trash together with the app.

![Lastik: main window](docs/main-en.png)

## Features

- **Apps** - pick an app from the list (or drop a `.app` onto the window), review every trace that was found, untick what you want to keep, remove. Matches found only by name are marked orange.
- **Leftovers** - finds traces of apps that are already gone, including empty shells in `/Applications`. Nothing is selected by default.
- **Autostart** - shows login items and LaunchAgents/LaunchDaemons and lets you switch them on and off without deleting the app.
- Safe by design: everything goes to the **Trash** (no `rm`), so you can restore it. Files outside your home folder ask for an administrator password. System apps from `/System` are never listed.
- Works in English and Russian, depending on the system language.

![Lastik: traces of an app](docs/detail-en.png)

![Lastik: leftovers of removed apps](docs/leftovers-en.png)

![Lastik: autostart](docs/autostart-en.png)

## Windows version

The `Windows/` folder contains Lastik for Windows 10/11 (Electron). It runs the program's own uninstaller first (MSI is handled too), then finds what it left behind - folders in Program Files and AppData, shortcuts, registry keys, services and scheduled tasks - and moves it to the Recycle Bin. Registry entries, services and tasks are backed up to `%LOCALAPPDATA%\Lastik\Backups` before deletion. It also has the **Leftovers** and **Autostart** tabs, and the interface follows the system language (English or Russian). The app asks for administrator rights.

![Lastik for Windows: traces of an app](docs/win-detail-en.png)

![Lastik for Windows: leftovers](docs/win-orphans-en.png)

![Lastik for Windows: autostart](docs/win-auto-en.png)

Build (on a Mac or Windows machine with Node.js, electron-builder and the certificate paths adjusted in the script): `Windows/build-win.sh`. Logic tests: `node Windows/test.js`. For a preview with demo data: `LASTIK_DEMO=1 npx electron Windows/src`.

*Screenshots use demo data. The Windows version has not been tested on a wide range of real systems yet: please try it on a non-critical program first.*

## Install

Download the source and build it (needs Xcode command line tools):

```bash
./build-app.sh
```

It builds a universal (arm64 + x86_64) `Ластик.app` into `build/`. The script signs with a local certificate called "Indexon Code Signing"; replace the `codesign` identity in `build-app.sh` with your own (or `-` for ad-hoc signing).

For complete results give the app **Full Disk Access** in System Settings, Privacy & Security. To control login items it also asks for the Automation permission (System Events).

## Project layout

| Folder | What it is |
| --- | --- |
| `Sources/LastikCore` | engine without UI: search, removal to the Trash, autostart |
| `Sources/Lastik` | the SwiftUI window |
| `Sources/lastik-cli` | small console tool for checking the engine (`list`, `scan`, `orphans`, `remove`) |

Made at [Indexon](https://index-on.ru).

*Screenshots use demo data.*
