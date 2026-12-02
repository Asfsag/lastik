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
