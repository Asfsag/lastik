import SwiftUI
import AppKit
import LastikCore

// MARK: - Окно

struct ContentView: View {
    @EnvironmentObject var model: Model

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if model.mode == .apps {
                    HStack(spacing: 0) {
                        AppsSidebar().frame(width: 290)
                        Divider()
                        AppDetailView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if model.mode == .orphans {
                    OrphansView()
                } else {
                    AutostartView()
                }
            }
            Divider()
            IndexonSignature()
        }
        .frame(minWidth: 900, minHeight: 600)
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $model.mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 360)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $model.dropTargeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in Model.shared.open(url: url) }
                }
            }
            return true
        }
        .overlay { if model.dropTargeted { DropOverlay() } }
    }
}

struct DropOverlay: View {
    var body: some View {
        ZStack {
            Color.accentColor.opacity(0.10)
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 8]))
                .padding(14)
            VStack(spacing: 10) {
                Image(systemName: "arrow.down.app").font(.system(size: 54, weight: .light))
                Text(L("Отпусти, чтобы найти программу и её следы", "Drop to find the app and its traces")).font(.title3.weight(.medium))
            }
            .foregroundStyle(Color.accentColor)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Список программ

struct AppsSidebar: View {
    @EnvironmentObject var model: Model

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(L("Поиск", "Search"), text: $model.search).textFieldStyle(.plain)
                    if !model.search.isEmpty {
                        Button { model.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.08)))

                Menu {
                    Picker(L("Сортировка", "Sort"), selection: $model.sortBySize) {
                        Text(L("По имени", "By name")).tag(false)
                        Text(L("По размеру", "By size")).tag(true)
                    }
                } label: { Image(systemName: "arrow.up.arrow.down") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 26)
                .help(L("Сортировка", "Sort"))
            }
            .padding(12)

            if model.loadingApps {
                Spacer(); ProgressView(L("Смотрю, что установлено…", "Looking at what is installed…")); Spacer()
            } else {
                List(selection: Binding(get: { model.selectedID }, set: { model.select($0) })) {
                    ForEach(model.visibleApps) { app in
                        AppRow(app: app).id("\(app.id)|\(app.size)").tag(app.id)
                    }
                }
                .listStyle(.sidebar)
            }

            Divider()
            HStack {
                Text(L("Программ: \(model.apps.count)", "Apps: \(model.apps.count)")).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L("Другая…", "Other…")) { model.choseWithPanel() }.controlSize(.small)
                    .help(L("Выбрать программу не из списка, например с внешнего диска", "Choose an app that is not in the list, for example from an external drive"))
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .background(.regularMaterial)
    }
}

struct AppRow: View {
    let app: InstalledApp
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                .resizable().frame(width: 30, height: 30)
            Text(app.name).lineLimit(1)
            Spacer(minLength: 4)
            Text(app.size > 0 ? formatSize(app.size) : "")
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Подробности о программе

struct AppDetailView: View {
    @EnvironmentObject var model: Model
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            BannerStack()
            if let app = model.selectedApp {
                AppHeader(app: app, total: model.leftovers.reduce(0) { $0 + $1.size }, scanning: model.scanning)
                Divider()
                if model.scanning {
                    VStack(spacing: 12) {
                        Spacer()
                        ProgressView()
                        Text(L("Ищу следы программы по всей системе…", "Searching the whole system for traces of the app…")).foregroundStyle(.secondary)
                        Spacer()
                    }
                } else {
                    LeftoverListView(groups: groups, checked: $model.checked)
                    Divider()
                    ActionBar(count: model.selectedItems.count, size: model.selectedSize, busy: model.busy,
                              title: L("Удалить в Корзину", "Move to Trash")) { confirm = true }
                        .confirmationDialog(confirmTitle, isPresented: $confirm, titleVisibility: .visible) {
                            Button(L("Переместить в Корзину", "Move to Trash"), role: .destructive) { model.removeSelected() }
                            Button(L("Отмена", "Cancel"), role: .cancel) {}
                        } message: { Text(confirmMessage(app)) }
                }
            } else {
                DropHint()
            }
        }
    }

    var groups: [LeftoverGroup] {
        LeftoverKind.allCases.compactMap { kind in
            let items = model.leftovers.filter { $0.kind == kind }
            return items.isEmpty ? nil : LeftoverGroup(id: kind.title, title: kind.title, symbol: kind.symbol, items: items)
        }
    }

    var confirmTitle: String { L("Переместить в Корзину: \(model.selectedItems.count) \(plural(model.selectedItems.count))?", "Move \(model.selectedItems.count) \(plural(model.selectedItems.count)) to the Trash?") }

    func confirmMessage(_ app: InstalledApp) -> String {
        var s = L("Общий размер: \(formatSize(model.selectedSize)). Пока Корзина не очищена, всё можно вернуть.", "Total size: \(formatSize(model.selectedSize)). You can restore everything until the Trash is emptied.")
        if model.selectedItems.contains(where: { $0.kind == .app }), model.isRunning(app) {
            s += L(" Программа сейчас запущена, я её закрою.", " The app is running and will be quit.")
        }
        if model.selectedItems.contains(where: \.needsAdmin) {
            s += L(" Для части файлов macOS попросит пароль.", " macOS will ask for a password for some files.")
        }
        return s
    }
}

func plural(_ n: Int) -> String {
    if !isRussian { return n == 1 ? "item" : "items" }
    let m10 = n % 10, m100 = n % 100
    if m10 == 1 && m100 != 11 { return "объект" }
    if (2...4).contains(m10) && !(12...14).contains(m100) { return "объекта" }
    return "объектов"
}

struct AppHeader: View {
    let app: InstalledApp
    let total: Int64
    let scanning: Bool

    var body: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name).font(.title2.weight(.semibold))
                Text([app.version.map { L("Версия \($0)", "Version \($0)") }, app.bundleID].compactMap { $0 }.joined(separator: "  ·  "))
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                Text((app.url.path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            if !scanning {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(formatSize(total)).font(.title2.weight(.semibold)).monospacedDigit()
                    Text(L("найдено всего", "found in total")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
    }
}

struct DropHint: View {
    @EnvironmentObject var model: Model
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [9, 7]))
                    .frame(width: 360, height: 220)
                VStack(spacing: 10) {
                    Image(systemName: "arrow.down.app").font(.system(size: 52, weight: .light)).foregroundStyle(.secondary)
                    Text(L("Перетащи сюда программу", "Drop an app here")).font(.title3.weight(.medium))
                    Text(L("или выбери её в списке слева", "or choose it in the list on the left")).foregroundStyle(.secondary)
                }
            }
            Button(L("Выбрать программу…", "Choose App…")) { model.choseWithPanel() }
            Spacer()
            Text(L("Найду её кеш, настройки, данные, логи и службы автозапуска. Удаляю только в Корзину.", "I will find its caches, preferences, data, logs and login services. Everything goes to the Trash only."))
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .padding(.bottom, 24).padding(.horizontal, 40)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Общие части

struct BannerStack: View {
    @EnvironmentObject var model: Model

    var body: some View {
        VStack(spacing: 0) {
            if let b = model.banner {
                HStack(spacing: 8) {
                    Image(systemName: b.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    Text(b.text).lineLimit(3)
                    Spacer()
                    if !b.isError {
                        Button(L("Открыть Корзину", "Open Trash")) { NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/.Trash")) }
                            .controlSize(.small)
                    }
                    Button { model.banner = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background((b.isError ? Color.orange : Color.green).opacity(0.16))
            }
            if model.lacksFullDisk {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield")
                    Text(L("Чтобы находить ВСЕ следы, дай Ластику доступ: Настройки, Конфиденциальность, Полный доступ к диску.", "To find ALL traces, give Lastik access: Settings, Privacy & Security, Full Disk Access."))
                        .font(.callout)
                    Spacer()
                    Button(L("Открыть настройки", "Open Settings")) {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                    }.controlSize(.small)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.12))
            }
        }
    }
}

struct LeftoverGroup: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var items: [Leftover]
    var subtitle: String? = nil
}

struct LeftoverListView: View {
    let groups: [LeftoverGroup]
    @Binding var checked: Set<String>

    var body: some View {
        List {
            ForEach(groups) { g in
                Section {
                    ForEach(g.items) { item in
                        LeftoverRow(item: item, isOn: binding(item.id))
                    }
                } header: {
                    GroupHeader(group: g, checked: $checked)
                }
            }
        }
        .listStyle(.inset)
    }

    func binding(_ id: String) -> Binding<Bool> {
        Binding(get: { checked.contains(id) },
                set: { if $0 { checked.insert(id) } else { checked.remove(id) } })
    }
}

struct GroupHeader: View {
    let group: LeftoverGroup
    @Binding var checked: Set<String>

    var body: some View {
        let ids = group.items.map(\.id)
        let allOn = ids.allSatisfy { checked.contains($0) }
        HStack(spacing: 8) {
            Toggle("", isOn: Binding(get: { allOn },
                                     set: { on in if on { checked.formUnion(ids) } else { checked.subtract(ids) } }))
                .toggleStyle(.checkbox).labelsHidden()
            Image(systemName: group.symbol).foregroundStyle(.secondary)
            Text(group.title).font(.headline)
            if let sub = group.subtitle {
                Text(sub.hasPrefix(L("пустая", "empty")) ? sub : L("похоже на: \(sub)", "looks like: \(sub)")).font(.callout).foregroundStyle(Color(red: 0.098, green: 0.765, blue: 0.494))
            }
            Text("\(group.items.count)").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text(formatSize(group.items.reduce(0) { $0 + $1.size }))
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.vertical, 4)
    }
}

struct LeftoverRow: View {
    let item: Leftover
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $isOn).toggleStyle(.checkbox).labelsHidden()
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    if item.confidence == .byName { Badge(text: L("по имени", "by name"), color: .orange) }
                    if item.needsAdmin { Badge(text: L("нужен пароль", "password needed"), color: .gray) }
                }
                Text((item.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Text(formatSize(item.size)).font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button(L("Показать в Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
        }
    }
}

struct Badge: View {
    let text: String
    let color: Color
    var body: some View {
        Text(text).font(.caption2.weight(.medium))
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().fill(color.opacity(0.18)))
            .foregroundStyle(color == .gray ? Color.secondary : color)
    }
}

struct ActionBar: View {
    let count: Int
    let size: Int64
    let busy: Bool
    let title: String
    var extra: AnyView? = nil
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if busy {
                ProgressView().controlSize(.small)
                Text(L("Переношу в Корзину…", "Moving to the Trash…")).foregroundStyle(.secondary)
            } else {
                Text(count == 0 ? L("Ничего не выбрано", "Nothing selected") : L("Выбрано: \(count) \(plural(count)), \(formatSize(size))", "Selected: \(count) \(plural(count)), \(formatSize(size))"))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let extra { extra }
            Button(action: action) {
                Label(title, systemImage: "trash").padding(.horizontal, 6)
            }
            .buttonStyle(.borderedProminent).tint(.red).controlSize(.large)
            .disabled(count == 0 || busy)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
    }
}

// MARK: - Остатки удалённых программ

struct OrphansView: View {
    @EnvironmentObject var model: Model
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 0) {
            BannerStack()
            switch model.orphanState {
            case .idle: intro
            case .scanning:
                VStack(spacing: 12) {
                    Spacer(); ProgressView()
                    Text(L("Сверяю папки системы со списком установленных программ…", "Comparing system folders with the list of installed apps…")).foregroundStyle(.secondary)
                    Spacer()
                }
            case .done: results
            }
        }
    }

    var intro: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "sparkle.magnifyingglass").font(.system(size: 54, weight: .light)).foregroundStyle(.secondary)
            Text(L("Остатки от программ, которых уже нет", "Leftovers of apps that are already gone")).font(.title2.weight(.semibold))
            Text(L("Часто после удаления перетаскиванием остаются кеш, настройки и службы. Найду то, что принадлежит программам, которых нет на этом Маке. Ничего не удаляется без твоего подтверждения, и всё идёт в Корзину.", "Dragging an app to the Trash often leaves caches, preferences and services behind. I will find what belongs to apps that are not on this Mac. Nothing is removed without your confirmation, and everything goes to the Trash."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 520)
            Button(L("Найти остатки", "Find Leftovers")) { model.scanOrphans() }
                .buttonStyle(.borderedProminent).controlSize(.large)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    var groups: [LeftoverGroup] {
        var order: [String] = []
        var map: [String: [Leftover]] = [:]
        for o in model.orphans {
            if map[o.group] == nil { order.append(o.group) }
            map[o.group, default: []].append(o)
        }
        return order.map { LeftoverGroup(id: $0, title: $0, symbol: "questionmark.folder", items: map[$0] ?? [], subtitle: guessProgram(fromID: $0) ?? (map[$0]?.first?.kind == .app ? L("пустая оболочка программы, самой программы нет", "empty app shell, the app itself is gone") : nil)) }
    }

    @ViewBuilder var results: some View {
        if model.orphans.isEmpty {
            VStack(spacing: 12) {
                Spacer()
                Image(systemName: "checkmark.seal").font(.system(size: 54, weight: .light)).foregroundStyle(.green)
                Text(L("Чисто, остатков не нашлось", "All clean, no leftovers found")).font(.title3.weight(.medium))
                Button(L("Проверить ещё раз", "Check Again")) { model.scanOrphans() }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(L("Нашлось: \(groups.count) \(groupsWord(groups.count)), \(model.orphans.count) \(plural(model.orphans.count)), \(formatSize(model.orphans.reduce(0) { $0 + $1.size }))", "Found: \(groups.count) \(groupsWord(groups.count)), \(model.orphans.count) \(plural(model.orphans.count)), \(formatSize(model.orphans.reduce(0) { $0 + $1.size }))"))
                        .font(.headline)
                    Spacer()
                    Button(L("Отметить всё", "Select All")) { model.orphansChecked = Set(model.orphans.map(\.id)) }.controlSize(.small)
                    Button(L("Снять всё", "Deselect All")) { model.orphansChecked = [] }.controlSize(.small)
                    Button { model.scanOrphans() } label: { Image(systemName: "arrow.clockwise") }
                        .controlSize(.small).help(L("Искать заново", "Search again"))
                }
                Text(L("Сначала ничего не отмечено: просмотри список. Если программа лежит на внешнем диске, она могла попасть сюда по ошибке.", "Nothing is selected at first: review the list. If an app is on an external drive, it may appear here by mistake."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(20)
            Divider()
            LeftoverListView(groups: groups, checked: $model.orphansChecked)
            Divider()
            ActionBar(count: model.orphanSelected.count, size: model.orphanSelected.reduce(0) { $0 + $1.size },
                      busy: model.busy, title: L("Удалить в Корзину", "Move to Trash")) { confirm = true }
                .confirmationDialog(L("Переместить в Корзину: \(model.orphanSelected.count) \(plural(model.orphanSelected.count))?", "Move \(model.orphanSelected.count) \(plural(model.orphanSelected.count)) to the Trash?"),
                                    isPresented: $confirm, titleVisibility: .visible) {
                    Button(L("Переместить в Корзину", "Move to Trash"), role: .destructive) { model.removeOrphans() }
                    Button(L("Отмена", "Cancel"), role: .cancel) {}
                } message: { Text(L("Пока Корзина не очищена, всё можно вернуть.", "You can restore everything until the Trash is emptied.")) }
        }
    }

    func groupsWord(_ n: Int) -> String {
        if !isRussian { return n == 1 ? "app" : "apps" }
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "программа" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "программы" }
        return "программ"
    }
}


// MARK: - Подпись

struct IndexonSignature: View {
    private let green = Color(red: 0.098, green: 0.765, blue: 0.494) // #19C37D

    var body: some View {
        HStack(spacing: 5) {
            Text(L("Сделано в", "Made at")).foregroundStyle(.secondary)
            Link(destination: URL(string: "https://index-on.ru")!) {
                Text(L("Индексон", "Indexon")).fontWeight(.semibold).foregroundStyle(green)
            }
            .onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
            Text("·  index-on.ru").foregroundStyle(.tertiary)
        }
        .font(.caption)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}


// MARK: - Автозапуск

struct AutostartView: View {
    @EnvironmentObject var model: Model

    var visible: [AutostartItem] {
        model.autostart.filter { model.showAppleServices || !$0.isApple }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L("Что запускается само", "What starts by itself")).font(.title3.weight(.semibold))
                    Spacer()
                    Toggle(L("Показать службы Apple", "Show Apple services"), isOn: $model.showAppleServices).toggleStyle(.checkbox).controlSize(.small)
                    Button(L("Добавить программу…", "Add App…")) { model.addLoginApp() }.controlSize(.small)
                    Button { model.loadAutostart() } label: { Image(systemName: "arrow.clockwise") }
                        .controlSize(.small).help(L("Обновить список", "Refresh list"))
                }
                Text(L("Выключатель убирает запуск, сама программа остаётся. Включить можно в любой момент. Новые настройки действуют со следующего входа в систему.", "The switch turns off the launch; the app itself stays. You can turn it back on at any time. Changes take effect at the next login."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(20)

            if model.autostartDenied {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield").foregroundStyle(.orange)
                    Text(L("Чтобы видеть и менять программы, которые входят при старте, разреши Ластику Автоматизацию: Настройки, Конфиденциальность и безопасность, Автоматизация, System Events.", "To see and change apps that open at login, allow Lastik to use Automation: Settings, Privacy & Security, Automation, System Events."))
                        .font(.callout)
                    Spacer()
                    Button(L("Открыть настройки", "Open Settings")) {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                    }.controlSize(.small)
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
                .background(Color.orange.opacity(0.12))
            }
            if let b = model.banner { BannerRow(banner: b) }
            Divider()

            if model.autostartLoading && model.autostart.isEmpty {
                Spacer(); ProgressView(L("Смотрю автозапуск…", "Checking autostart…")); Spacer()
            } else if visible.isEmpty {
                Spacer(); Text(L("Ничего не найдено", "Nothing found")).foregroundStyle(.secondary); Spacer()
            } else {
                List {
                    ForEach(AutostartKind.allCases, id: \.self) { kind in
                        let rows = visible.filter { $0.kind == kind }
                        if !rows.isEmpty {
                            Section(header: Text(kind.title).font(.headline)) {
                                ForEach(rows) { item in AutostartRow(item: item) }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .task { model.loadAutostart() }
    }
}

struct BannerRow: View {
    let banner: Banner
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(banner.isError ? Color.orange : Color.green)
            Text(banner.text).font(.callout)
            Spacer()
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .background((banner.isError ? Color.orange : Color.green).opacity(0.12))
    }
}

struct AutostartRow: View {
    @EnvironmentObject var model: Model
    let item: AutostartItem

    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name).font(.body.weight(.medium)).lineLimit(1)
                    if item.missing {
                        Text(L("программы нет на диске", "app is not on disk")).font(.caption2).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.25)))
                    }
                }
                Text(item.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { item.enabled }, set: { model.setAutostart(item, enabled: $0) }))
                .toggleStyle(.switch).labelsHidden().disabled(model.busy)
        }
        .padding(.vertical, 3)
        .opacity(item.enabled ? 1 : 0.6)
    }

    @ViewBuilder var icon: some View {
        if let u = item.appURL, FileManager.default.fileExists(atPath: u.path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable()
        } else {
            Image(systemName: "gearshape.2").font(.title2).foregroundStyle(.secondary)
        }
    }
}
