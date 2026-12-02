# Lastik (Ластик)

Mac app (SwiftUI, macOS 14+) for fully uninstalling programs. It finds the app and all its traces - caches, preferences, data, containers, saved windows, logs, launch services - and moves them to the Trash.

- **Apps** - pick an app (or drop it onto the window), review what was found, remove.
- **Leftovers** - finds traces of apps that are already gone.
- **Autostart** - turn login items and LaunchAgents on and off.

Everything goes to the Trash (no `rm`); files outside your home folder ask for an administrator password. The interface is in English or Russian, depending on the system language.

## Build

```bash
./build-app.sh
```

Builds a universal (arm64 + x86_64) `Ластик.app` into `build/`. The script signs with a local certificate called "Indexon Code Signing"; replace the `codesign` identity with your own (or `-` for ad-hoc).

For full results, give the app Full Disk Access in System Settings, Privacy & Security.

Made at [Indexon](https://index-on.ru).
