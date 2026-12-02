import Foundation

/// Откуда запускается элемент автозапуска.
public enum AutostartKind: Int, CaseIterable, Sendable {
    case loginItem      // "Объекты входа" (Настройки, Основные, Объекты входа)
    case userAgent      // ~/Library/LaunchAgents
    case globalAgent    // /Library/LaunchAgents
    case daemon         // /Library/LaunchDaemons (работают для всей системы, нужен пароль)

    public var title: String {
        switch self {
        case .loginItem: L("Запускаются при входе в систему", "Open at login")
        case .userAgent: L("Фоновые службы пользователя", "Background services (current user)")
        case .globalAgent: L("Фоновые службы для всех пользователей", "Background services (all users)")
        case .daemon: L("Системные службы (нужен пароль)", "System services (password required)")
        }
    }
}

public struct AutostartItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let kind: AutostartKind
    public let name: String
    public let detail: String
    public let appURL: URL?
    public let plistPath: String?
    public let label: String?
    public let loginPath: String?
    public var enabled: Bool
    public let missing: Bool
    public let isApple: Bool
}

public struct AutostartResult: Sendable {
    public var items: [AutostartItem] = []
    /// Не хватает разрешения "Автоматизация" для объектов входа
    public var loginItemsDenied = false
}

public enum Autostart {
    static let fm = FileManager.default
    static let disabledKey = "disabledLoginItems"   // [[имя, путь]] - выключенные объекты входа, чтобы их можно было вернуть

    // MARK: - Чтение

    public static func scan() -> AutostartResult {
        if Demo.on { return Demo.autostart() }
        var res = AutostartResult()
        let uid = getuid()
        let userDisabled = disabledMap("gui/\(uid)")
        let systemDisabled = disabledMap("system")

        // Объекты входа
        let (items, denied) = loginItems()
        res.loginItemsDenied = denied
        var seen = Set<String>()
        for li in items {
            let key = li.path.isEmpty ? li.name : li.path
            seen.insert(key)
            res.items.append(AutostartItem(
                id: "login:" + key, kind: .loginItem, name: li.name, detail: li.path.isEmpty ? L("программа не найдена", "app not found") : li.path,
                appURL: li.path.isEmpty ? nil : URL(fileURLWithPath: li.path), plistPath: nil, label: nil,
                loginPath: li.path, enabled: true, missing: li.path.isEmpty || !fm.fileExists(atPath: li.path), isApple: false))
        }
        for (name, path) in remembered() where !seen.contains(path.isEmpty ? name : path) {
            res.items.append(AutostartItem(
                id: "login:" + (path.isEmpty ? name : path), kind: .loginItem, name: name, detail: path,
                appURL: URL(fileURLWithPath: path), plistPath: nil, label: nil, loginPath: path,
                enabled: false, missing: !fm.fileExists(atPath: path), isApple: false))
        }

        // Фоновые службы
        let home = NSHomeDirectory()
        let dirs: [(String, AutostartKind)] = [
            (home + "/Library/LaunchAgents", .userAgent),
            ("/Library/LaunchAgents", .globalAgent),
            ("/Library/LaunchDaemons", .daemon),
        ]
        for (dir, kind) in dirs {
            for file in SystemScan.list(dir).sorted() where file.hasSuffix(".plist") {
                let path = dir + "/" + file
                guard let d = SystemScan.plistDict(path) else { continue }
                let label = (d["Label"] as? String) ?? String(file.dropLast(6))
                let target = SystemScan.launchTarget(d)
                var appURL: URL?
                var appName: String?
                if let t = target, t.hasPrefix("/") {
                    var appPath: String?
                    if let r = t.range(of: ".app/") { appPath = String(t[..<r.lowerBound]) + ".app" }
                    else if t.hasSuffix(".app") { appPath = t }
                    if let ap = appPath {
                        appURL = URL(fileURLWithPath: ap)
                        appName = appURL!.deletingPathExtension().lastPathComponent
                    }
                }
                let disabledMapForKind = kind == .daemon ? systemDisabled : userDisabled
                var enabled = !(disabledMapForKind[label] ?? false)
                if (d["Disabled"] as? Bool) == true, disabledMapForKind[label] == nil { enabled = false }
                let missing: Bool = {
                    guard let t = target, t.hasPrefix("/") else { return false }
                    return !fm.fileExists(atPath: t)
                }()
                res.items.append(AutostartItem(
                    id: path, kind: kind, name: appName ?? guessProgram(fromID: label) ?? label,
                    detail: label + (target.map { "  ·  " + $0 } ?? ""),
                    appURL: appURL, plistPath: path, label: label, loginPath: nil,
                    enabled: enabled, missing: missing, isApple: label.hasPrefix("com.apple.")))
            }
        }
        return res
    }

    /// "label" => disabled / enabled из launchctl print-disabled
    static func disabledMap(_ domain: String) -> [String: Bool] {
        let (_, out) = run("/bin/launchctl", ["print-disabled", domain])
        var map: [String: Bool] = [:]
        for line in out.split(separator: "\n") {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let val = parts[1].trimmingCharacters(in: .whitespaces).lowercased()
            map[key] = (val == "disabled" || val == "true")
        }
        return map
    }

    // MARK: - Объекты входа (через System Events)

    static func loginItems() -> ([(name: String, path: String)], Bool) {
        let script = """
        tell application "System Events"
          set out to ""
          repeat with li in every login item
            set p to ""
            try
              set p to POSIX path of (path of li)
            end try
            if p is "" then
              try
                set p to (path of li) as text
              end try
            end if
            set out to out & (name of li) & "\\t" & p & linefeed
          end repeat
          return out
        end tell
        """
        let (code, out) = run("/usr/bin/osascript", ["-e", script])
        if code != 0 { return ([], out.contains("-1743") || out.contains("not allowed") || out.contains("Not authorized")) }
        var list: [(String, String)] = []
        for line in out.split(separator: "\n") {
            let f = line.components(separatedBy: "\t")
            guard let n = f.first, !n.isEmpty else { continue }
            var p = f.count > 1 ? f[1] : ""
            if p == "missing value" { p = "" }
            if p.hasSuffix("/") && p.count > 1 { p.removeLast() }
            list.append((n, p))
        }
        return (list, false)
    }

    static func remembered() -> [(String, String)] {
        (UserDefaults.standard.array(forKey: disabledKey) as? [[String]] ?? []).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }
    static func remember(_ name: String, _ path: String) {
        var l = UserDefaults.standard.array(forKey: disabledKey) as? [[String]] ?? []
        if !l.contains(where: { $0.count == 2 && $0[1] == path && $0[0] == name }) { l.append([name, path]) }
        UserDefaults.standard.set(l, forKey: disabledKey)
    }
    static func forget(_ name: String, _ path: String) {
        var l = UserDefaults.standard.array(forKey: disabledKey) as? [[String]] ?? []
        l.removeAll { $0.count == 2 && $0[1] == path && $0[0] == name }
        UserDefaults.standard.set(l, forKey: disabledKey)
    }

    // MARK: - Управление

    /// Включить или выключить элемент. Возвращает текст ошибки или nil.
    public static func set(_ item: AutostartItem, enabled: Bool) -> String? {
        let uid = getuid()
        switch item.kind {
        case .loginItem:
            let path = item.loginPath ?? ""
            if enabled {
                guard fm.fileExists(atPath: path) else { return L("Программы нет на месте: \(path)", "App not found at: \(path)") }
                let (c, o) = run("/usr/bin/osascript", ["-e",
                    "tell application \"System Events\" to make login item at end with properties {path:\"\(esc(path))\", hidden:false}"])
                if c != 0 { return deniedText(o) ?? L("Не получилось добавить в автозапуск", "Could not add to login items") }
                forget(item.name, path)
            } else {
                let (c, o) = run("/usr/bin/osascript", ["-e",
                    "tell application \"System Events\" to delete (every login item whose name is \"\(esc(item.name))\")"])
                if c != 0 { return deniedText(o) ?? L("Не получилось убрать из автозапуска", "Could not remove from login items") }
                remember(item.name, path)
            }
            return nil
        case .userAgent, .globalAgent:
            guard let label = item.label, let plist = item.plistPath else { return L("Нет данных о службе", "No data about this service") }
            if enabled {
                run("/bin/launchctl", ["enable", "gui/\(uid)/\(label)"])
            } else {
                run("/bin/launchctl", ["disable", "gui/\(uid)/\(label)"])
                run("/bin/launchctl", ["bootout", "gui/\(uid)/\(label)"])
                _ = plist
            }
            let now = !(disabledMap("gui/\(uid)")[label] ?? false)
            return now == enabled ? nil : L("macOS не приняла изменение", "macOS did not accept the change")
        case .daemon:
            guard let label = item.label else { return L("Нет данных о службе", "No data about this service") }
            let cmd = enabled
                ? "/bin/launchctl enable system/\(label)"
                : "/bin/launchctl disable system/\(label); /bin/launchctl bootout system/\(label) 2>/dev/null || true"
            let esc = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            let (c, _) = run("/usr/bin/osascript", ["-e", "do shell script \"\(esc)\" with administrator privileges"])
            if c != 0 { return L("Нужен пароль администратора (запрос отменён или не прошёл)", "Administrator password required (cancelled or failed)") }
            let now = !(disabledMap("system")[label] ?? false)
            return now == enabled ? nil : L("macOS не приняла изменение", "macOS did not accept the change")
        }
    }

    /// Добавить программу в объекты входа.
    public static func addLoginItem(path: String) -> String? {
        let (c, o) = run("/usr/bin/osascript", ["-e",
            "tell application \"System Events\" to make login item at end with properties {path:\"\(esc(path))\", hidden:false}"])
        if c != 0 { return deniedText(o) ?? L("Не получилось добавить в автозапуск", "Could not add to login items") }
        return nil
    }

    static func deniedText(_ out: String) -> String? {
        if out.contains("-1743") || out.contains("not allowed") || out.contains("Not authorized") {
            return L("Разреши Ластику управлять System Events: Настройки, Конфиденциальность и безопасность, Автоматизация", "Allow Lastik to control System Events: Settings, Privacy & Security, Automation")
        }
        return nil
    }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    @discardableResult
    static func run(_ exe: String, _ args: [String]) -> (Int32, String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        guard (try? p.run()) != nil else { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
