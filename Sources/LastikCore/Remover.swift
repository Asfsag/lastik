import Foundation

public struct RemovalResult: Sendable {
    public var removed: [Leftover] = []
    public var failed: [(item: Leftover, reason: String)] = []
    public var freed: Int64 { removed.reduce(0) { $0 + $1.size } }
    public init() {}
}

/// Удаление только через Корзину: всё можно вернуть, пока Корзина не очищена.
public enum Remover {
    static let fm = FileManager.default

    public static func remove(_ items: [Leftover]) -> RemovalResult {
        var result = RemovalResult()
        var needAdmin: [Leftover] = []
        let uid = getuid()

        for item in items {
            // Остановить службу запуска, чтобы она не поднялась снова
            if item.kind == .launch, item.url.path.hasPrefix(NSHomeDirectory() + "/Library/LaunchAgents") {
                run("/bin/launchctl", ["bootout", "gui/\(uid)", item.url.path])
            }
            if item.needsAdmin { needAdmin.append(item); continue }
            do {
                try fm.trashItem(at: item.url, resultingItemURL: nil)
                result.removed.append(item)
            } catch {
                if isPermission(error) {
                    if item.url.path.hasPrefix(NSHomeDirectory() + "/") {
                        // Своя папка пользователя: пароль не поможет, нужен доступ к диску
                        result.failed.append((item, L("macOS закрыла доступ. Включи Ластику Полный доступ к диску в Настройках, Конфиденциальность", "macOS blocked access. Give Lastik Full Disk Access in Settings, Privacy & Security")))
                    } else {
                        needAdmin.append(item)
                    }
                } else { result.failed.append((item, error.localizedDescription)) }
            }
        }

        if !needAdmin.isEmpty {
            let trash = NSHomeDirectory() + "/.Trash"
            var cmds: [String] = []
            for item in needAdmin {
                let p = item.url.path
                let dest = trash + "/" + item.url.lastPathComponent + "-" + String(UUID().uuidString.prefix(6))
                if item.kind == .launch {
                    if p.hasPrefix("/Library/LaunchDaemons") {
                        cmds.append("/bin/launchctl bootout system \(q(p)) 2>/dev/null || true")
                    } else if p.hasPrefix("/Library/LaunchAgents") {
                        cmds.append("/bin/launchctl bootout gui/\(uid) \(q(p)) 2>/dev/null || true")
                    }
                }
                cmds.append("/bin/mv -f -- \(q(p)) \(q(dest)) && /usr/sbin/chown -R \(uid) \(q(dest))")
            }
            let shell = cmds.joined(separator: "; ")
            let esc = shell.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            run("/usr/bin/osascript", ["-e", "do shell script \"\(esc)\" with administrator privileges"])
            for item in needAdmin {
                if fm.fileExists(atPath: item.url.path) {
                    result.failed.append((item, L("Нужен пароль администратора (запрос отменён или не прошёл)", "Administrator password required (cancelled or failed)")))
                } else {
                    result.removed.append(item)
                }
            }
        }
        return result
    }

    static func isPermission(_ error: Error) -> Bool {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain && (e.code == 513 || e.code == 257) { return true }
        if e.domain == NSPOSIXErrorDomain && (e.code == Int(EPERM) || e.code == Int(EACCES)) { return true }
        if let u = e.userInfo[NSUnderlyingErrorKey] as? NSError, u.domain == NSPOSIXErrorDomain,
           u.code == Int(EPERM) || u.code == Int(EACCES) { return true }
        return false
    }

    /// Строка в одинарных кавычках для shell.
    static func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    @discardableResult
    static func run(_ exe: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
}
