import SwiftUI
import AppKit
import LastikCore

@main
struct LastikApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        WindowGroup(L("Ластик", "Lastik")) {
            ContentView().environmentObject(Model.shared)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 980, height: 660)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L("Выбрать программу…", "Choose App…")) { Model.shared.choseWithPanel() }
                    .keyboardShortcut("o")
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Служебные переменные для проверки внешнего вида (через окружение, чтобы не мешать аргументам запуска):
        // LASTIK_SELECT=/путь/Имя.app  LASTIK_ORPHANS=1  LASTIK_SNAPSHOT=/путь/shot.png  LASTIK_DELAY=6
        let env = ProcessInfo.processInfo.environment
        Task { @MainActor in
            let model = Model.shared
            model.pendingSelect = env["LASTIK_SELECT"]
            model.start()
            if env["LASTIK_ORPHANS"] != nil {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                model.mode = .orphans; model.scanOrphans()
            }
            if env["LASTIK_AUTOSTART"] != nil {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                model.mode = .autostart
            }
            if let png = env["LASTIK_SNAPSHOT"] {
                let delay = Double(env["LASTIK_DELAY"] ?? "6") ?? 6
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { Self.snapshot(to: png) }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    // Перетащили программу на значок в Dock
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            if let u = urls.first { Model.shared.open(url: u) }
        }
    }

    @MainActor
    static func snapshot(to path: String) {
        guard let win = NSApp.windows.first(where: { $0.contentView != nil && $0.frame.width > 300 }) else {
            FileHandle.standardError.write(Data("no window: \(NSApp.windows.map { "\($0.frame) vis=\($0.isVisible)" })\n".utf8)); exit(2)
        }
        guard let frame = win.contentView?.superview ?? win.contentView,
              let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else {
            FileHandle.standardError.write(Data("no bitmap\n".utf8)); exit(3)
        }
        frame.cacheDisplay(in: frame.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
        exit(0)
    }
}
