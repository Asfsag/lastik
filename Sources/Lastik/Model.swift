import SwiftUI
import AppKit
import LastikCore

struct Banner: Equatable {
    var text: String
    var isError: Bool
}

enum Mode: CaseIterable {
    case apps, orphans, autostart
    var title: String {
        switch self {
        case .apps: L("Программы", "Apps")
        case .orphans: L("Остатки", "Leftovers")
        case .autostart: L("Автозапуск", "Autostart")
        }
    }
}

enum OrphanState { case idle, scanning, done }

@MainActor
final class Model: ObservableObject {
    static let shared = Model()

    @Published var mode: Mode = .apps
    @Published var apps: [InstalledApp] = []
    @Published var loadingApps = true
    @Published var search = ""
    @Published var sortBySize = false
    @Published var selectedID: String?

    @Published var leftovers: [Leftover] = []
    @Published var checked: Set<String> = []
    @Published var scanning = false

    @Published var orphans: [Leftover] = []
    @Published var orphansChecked: Set<String> = []
    @Published var orphanState: OrphanState = .idle

    @Published var autostart: [AutostartItem] = []
    @Published var autostartLoading = false
    @Published var autostartDenied = false
    @Published var showAppleServices = false

    @Published var banner: Banner?
    @Published var lacksFullDisk = false
    @Published var dropTargeted = false
    @Published var busy = false

    var knownIDs: Set<String> = []
    var pendingSelect: String?

    var selectedApp: InstalledApp? { apps.first { $0.id == selectedID } }

    var visibleApps: [InstalledApp] {
        let q = search.trimmingCharacters(in: .whitespaces)
        var list = q.isEmpty ? apps : apps.filter {
            $0.name.localizedCaseInsensitiveContains(q) || ($0.bundleID ?? "").localizedCaseInsensitiveContains(q)
        }
        if sortBySize { list.sort { $0.size > $1.size } }
        return list
    }

    // MARK: Запуск

    func start() {
        checkFullDisk()
        loadApps()
    }

    func checkFullDisk() {
        let p = NSHomeDirectory() + "/Library/Safari"
        do { _ = try FileManager.default.contentsOfDirectory(atPath: p); lacksFullDisk = false }
        catch { lacksFullDisk = true }
    }

    func loadApps() {
        loadingApps = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let list = SystemScan.installedApps()
            await MainActor.run {
                guard let self else { return }
                self.apps = list
                self.knownIDs = Set(list.compactMap { $0.bundleID?.lowercased() })
                self.loadingApps = false
                if let p = self.pendingSelect {
                    self.pendingSelect = nil
                    self.open(url: URL(fileURLWithPath: p))
                }
            }
            var sizes: [String: Int64] = [:]
            for app in list { sizes[app.id] = SystemScan.size(of: app.url) }
            await MainActor.run {
                guard let self else { return }
                self.apps = self.apps.map { var a = $0; a.size = sizes[a.id] ?? a.size; return a }
            }
            let ids = SystemScan.knownBundleIDs(including: list)
            await MainActor.run { self?.knownIDs = ids }
        }
    }

    // MARK: Автозапуск

    func loadAutostart() {
        autostartLoading = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let r = Autostart.scan()
            await MainActor.run {
                guard let self else { return }
                self.autostart = r.items
                self.autostartDenied = r.loginItemsDenied
                self.autostartLoading = false
            }
        }
    }

    func setAutostart(_ item: AutostartItem, enabled: Bool) {
        guard !busy else { return }
        busy = true
        banner = nil
        Task.detached(priority: .userInitiated) { [weak self] in
            let err = Autostart.set(item, enabled: enabled)
            let r = Autostart.scan()
            await MainActor.run {
                guard let self else { return }
                self.autostart = r.items
                self.autostartDenied = r.loginItemsDenied
                self.busy = false
                if let err { self.banner = Banner(text: "\(item.name): \(err)", isError: true) }
            }
        }
    }

    func addLoginApp() {
        let panel = NSOpenPanel()
        panel.title = L("Выбери программу для автозапуска", "Choose an app to open at login")
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        busy = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let err = Autostart.addLoginItem(path: url.path)
            let r = Autostart.scan()
            await MainActor.run {
                guard let self else { return }
                self.autostart = r.items
                self.autostartDenied = r.loginItemsDenied
                self.busy = false
                if let err { self.banner = Banner(text: err, isError: true) }
            }
        }
    }

    // MARK: Выбор программы

    func select(_ id: String?) {
        selectedID = id
        leftovers = []
        checked = []
        banner = nil
        guard let app = selectedApp else { return }
        scanning = true
        let known = knownIDs
        Task.detached(priority: .userInitiated) { [weak self] in
            let found = SystemScan.leftovers(for: app, knownIDs: known)
            await MainActor.run {
                guard let self, self.selectedID == app.id else { return }
                self.leftovers = found
                self.checked = Set(found.map(\.id))
                self.scanning = false
            }
        }
    }

    /// Открыть .app, которую перетащили в окно, на значок или выбрали в диалоге.
    func open(url: URL) {
        let url = url.standardizedFileURL
        guard url.pathExtension.lowercased() == "app" else {
            banner = Banner(text: L("Это не программа (нужен файл .app)", "This is not an app (a .app file is needed)"), isError: true); return
        }
        if SystemScan.isSystemApp(url) {
            banner = Banner(text: L("Это системная программа macOS, её удалять нельзя", "This is a macOS system app and cannot be removed"), isError: true); return
        }
        if let existing = apps.first(where: { $0.url.standardizedFileURL.path == url.path }) {
            mode = .apps
            search = ""
            select(existing.id)
            return
        }
        guard var info = SystemScan.appInfo(at: url) else {
            banner = Banner(text: L("Не получилось прочитать программу", "Could not read the app"), isError: true); return
        }
        info.size = SystemScan.size(of: url)
        apps.append(info)
        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if let b = info.bundleID?.lowercased() { knownIDs.insert(b) }
        mode = .apps
        search = ""
        select(info.id)
    }

    func choseWithPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.message = L("Выбери программу, которую хочешь убрать", "Choose the app you want to remove")
        panel.prompt = L("Выбрать", "Choose")
        if panel.runModal() == .OK, let u = panel.url { open(url: u) }
    }

    // MARK: Удаление

    var selectedItems: [Leftover] { leftovers.filter { checked.contains($0.id) } }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.size } }

    func isRunning(_ app: InstalledApp) -> Bool {
        guard let id = app.bundleID else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
    }

    func quit(_ app: InstalledApp) async {
        guard let id = app.bundleID else { return }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: id)
        running.forEach { $0.terminate() }
        for _ in 0..<30 {
            if running.allSatisfy({ $0.isTerminated }) { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        running.forEach { $0.forceTerminate() }
    }

    func removeSelected() {
        let items = selectedItems
        guard !items.isEmpty, let app = selectedApp, !busy else { return }
        busy = true
        banner = nil
        Task {
            if items.contains(where: { $0.kind == .app }) { await quit(app) }
            let res = await Task.detached { Remover.remove(items) }.value
            apply(res, app: app)
            busy = false
        }
    }

    private func apply(_ res: RemovalResult, app: InstalledApp) {
        let gone = Set(res.removed.map(\.id))
        leftovers.removeAll { gone.contains($0.id) }
        checked.subtract(gone)
        if gone.contains(app.id) {
            apps.removeAll { $0.id == app.id }
            if let b = app.bundleID?.lowercased() { knownIDs.remove(b) }
            selectedID = nil
            leftovers = []
            checked = []
        }
        banner = resultBanner(res)
    }

    private func resultBanner(_ res: RemovalResult) -> Banner {
        if res.failed.isEmpty {
            return Banner(text: L("Готово: в Корзину перенесено \(res.removed.count), освобождено \(formatSize(res.freed)). Из Корзины можно вернуть.", "Done: \(res.removed.count) moved to the Trash, \(formatSize(res.freed)) freed. You can restore them from the Trash."), isError: false)
        }
        let first = res.failed[0]
        return Banner(text: L("Перенесено \(res.removed.count), не получилось \(res.failed.count): \(first.item.url.lastPathComponent) - \(first.reason)", "Moved \(res.removed.count), failed \(res.failed.count): \(first.item.url.lastPathComponent) - \(first.reason)"), isError: true)
    }

    // MARK: Остатки удалённых программ

    var orphanSelected: [Leftover] { orphans.filter { orphansChecked.contains($0.id) } }

    func scanOrphans() {
        orphanState = .scanning
        banner = nil
        orphans = []
        orphansChecked = []
        let apps = self.apps
        Task.detached(priority: .userInitiated) { [weak self] in
            let known = SystemScan.knownBundleIDs(including: apps)
            let found = SystemScan.orphans(knownIDs: known)
            await MainActor.run {
                guard let self else { return }
                self.knownIDs = known
                self.orphans = found
                self.orphanState = .done
            }
        }
    }

    func removeOrphans() {
        let items = orphanSelected
        guard !items.isEmpty, !busy else { return }
        busy = true
        banner = nil
        Task {
            let res = await Task.detached { Remover.remove(items) }.value
            let gone = Set(res.removed.map(\.id))
            orphans.removeAll { gone.contains($0.id) }
            orphansChecked.subtract(gone)
            banner = resultBanner(res)
            busy = false
        }
    }
}
