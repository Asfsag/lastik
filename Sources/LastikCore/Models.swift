import Foundation

/// Установленная программа.
public struct InstalledApp: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let name: String
    public let bundleID: String?
    public let version: String?
    /// Другие имена программы (для поиска папок по имени)
    public let altNames: [String]
    public var size: Int64

    public init(url: URL, name: String, bundleID: String?, version: String?, altNames: [String], size: Int64 = 0) {
        self.url = url
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.altNames = altNames
        self.size = size
    }

    public static func == (a: InstalledApp, b: InstalledApp) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

/// Вид остатка (для группировки в списке).
public enum LeftoverKind: Int, CaseIterable, Sendable {
    case app, support, cache, prefs, container, state, logs, launch, other

    public var title: String {
        switch self {
        case .app: L("Программа", "App")
        case .support: L("Данные программы", "App data")
        case .cache: L("Кеш", "Caches")
        case .prefs: L("Настройки", "Preferences")
        case .container: L("Контейнеры", "Containers")
        case .state: L("Сохранённые окна", "Saved windows")
        case .logs: L("Логи и отчёты о сбоях", "Logs and crash reports")
        case .launch: L("Автозапуск и службы", "Login items and services")
        case .other: L("Прочее", "Other")
        }
    }

    public var symbol: String {
        switch self {
        case .app: "macwindow"
        case .support: "folder"
        case .cache: "tray.full"
        case .prefs: "slider.horizontal.3"
        case .container: "shippingbox"
        case .state: "rectangle.on.rectangle"
        case .logs: "doc.text"
        case .launch: "bolt.horizontal"
        case .other: "ellipsis.circle"
        }
    }
}

/// Насколько мы уверены, что файл относится к программе.
public enum Confidence: Sendable {
    case exact    // совпал идентификатор программы (bundle id) или службу запускает сама программа
    case byName   // совпало только имя папки
    case orphan   // принадлежит программе, которой уже нет
}

/// Найденный файл или папка.
public struct Leftover: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let kind: LeftoverKind
    public let confidence: Confidence
    public var size: Int64
    /// Нужен пароль администратора (файл лежит в системной папке)
    public let needsAdmin: Bool
    /// Заголовок группы в списке
    public let group: String

    public init(url: URL, kind: LeftoverKind, confidence: Confidence, size: Int64, needsAdmin: Bool, group: String) {
        self.url = url
        self.kind = kind
        self.confidence = confidence
        self.size = size
        self.needsAdmin = needsAdmin
        self.group = group
    }
}

/// Русский ли интерфейс (по языку системы). Иначе английский.
public let isRussian: Bool = (Locale.preferredLanguages.first ?? "en").hasPrefix("ru")

/// Текст на двух языках: по-русски или по-английски в зависимости от языка системы.
public func L(_ ru: String, _ en: String) -> String { isRussian ? ru : en }

/// Размер как в Finder (степени тысячи), по-русски: "153,2 МБ".
public func formatSize(_ bytes: Int64) -> String {
    if bytes <= 0 { return isRussian ? "0 КБ" : "0 KB" }
    let units = isRussian ? ["КБ", "МБ", "ГБ", "ТБ"] : ["KB", "MB", "GB", "TB"]
    var v = Double(bytes) / 1000
    var i = 0
    while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
    let text = v >= 100 || i == 0 ? String(format: "%.0f", v) : String(format: "%.1f", v)
    return (isRussian ? text.replacingOccurrences(of: ".", with: ",") : text) + " " + units[i]
}

/// Понятная подпись, к какой программе относится идентификатор вида com.adobe.crashreporter.
/// Это догадка по имени (поэтому в окне пишем "похоже на").
public func guessProgram(fromID id: String) -> String? {
    let comps = id.split(separator: ".").map(String.init)
    guard comps.count >= 2 else { return nil }
    let tlds: Set<String> = ["com", "org", "net", "io", "ru", "app", "dev", "co", "me", "de", "ch", "us", "fr", "uk"]
    var rest = comps
    if rest.count >= 3, tlds.contains(rest[0].lowercased()) || rest[0].count <= 3 { rest.removeFirst() }
    let vendors: [String: String] = [
        "adobe": "Adobe", "google": "Google", "microsoft": "Microsoft", "jetbrains": "JetBrains",
        "spotify": "Spotify", "openai": "OpenAI", "anthropic": "Anthropic", "docker": "Docker",
        "protonvpn": "Proton VPN", "proton": "Proton", "telegram": "Telegram", "mozilla": "Firefox",
        "valvesoftware": "Steam", "steam": "Steam", "zoom": "Zoom", "slack": "Slack", "tinyspeck": "Slack",
        "dropbox": "Dropbox", "figma": "Figma", "notion": "Notion", "obsproject": "OBS", "videolan": "VLC",
        "parallels": "Parallels", "vmware": "VMware", "blender": "Blender", "unity3d": "Unity",
        "unity": "Unity", "epicgames": "Epic Games", "yandex": "Yandex", "bitwarden": "Bitwarden",
        "1password": "1Password", "brother": "Brother", "wacom": "Wacom", "logi": "Logitech", "logitech": "Logitech",
    ]
    let vendorKey = rest[0].lowercased()
    func pretty(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        return t.prefix(1).uppercased() + t.dropFirst()
    }
    let vendor = vendors[vendorKey] ?? pretty(rest[0])
    if rest.count == 1 { return vendor }
    let product = rest.dropFirst().joined(separator: " ")
    if let pv = vendors[rest[1].lowercased()], rest.count == 2, pv != vendor { return pv }
    return "\(vendor) · \(pretty(product))"
}
