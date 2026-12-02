import Foundation

/// Поиск программ и их следов в системе. Ничего не меняет, только читает.
public enum SystemScan {
    static let fm = FileManager.default

    // MARK: - Размер

    public static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isSymbolicLinkKey]
        guard let top = try? url.resourceValues(forKeys: keys) else { return 0 }
        if top.isSymbolicLink == true { return 0 }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            return Int64(top.totalFileAllocatedSize ?? top.fileAllocatedSize ?? 0)
        }
        var total: Int64 = 0
        guard let en = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true }) else { return 0 }
        for case let u as URL in en {
            if let v = try? u.resourceValues(forKeys: keys), v.isSymbolicLink != true {
                total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
            }
        }
        return total
    }

    // MARK: - Программы

    public static func isSystemApp(_ url: URL) -> Bool {
        url.resolvingSymlinksInPath().path.hasPrefix("/System/")
    }

    public static func appInfo(at url: URL) -> InstalledApp? {
        guard url.pathExtension.lowercased() == "app" else { return nil }
        let infoURL = url.appendingPathComponent("Contents/Info.plist")
        guard let dict = NSDictionary(contentsOf: infoURL) as? [String: Any] else { return nil }
        let fileName = url.deletingPathExtension().lastPathComponent
        var alts: [String] = []
        for k in ["CFBundleDisplayName", "CFBundleName", "CFBundleExecutable"] {
            if let s = dict[k] as? String, !s.isEmpty { alts.append(s) }
        }
        let version = (dict["CFBundleShortVersionString"] as? String) ?? (dict["CFBundleVersion"] as? String)
        return InstalledApp(url: url, name: fileName, bundleID: dict["CFBundleIdentifier"] as? String,
                            version: version, altNames: alts)
    }

    /// Все программы, которые можно удалить (системные из /System не показываем).
    public static func installedApps() -> [InstalledApp] {
        let roots = ["/Applications", NSHomeDirectory() + "/Applications"]
        var result: [InstalledApp] = []
        var seen = Set<String>()

        func scan(_ dir: URL, depth: Int) {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey],
                                                          options: [.skipsHiddenFiles]) else { return }
            for u in items {
                if u.pathExtension.lowercased() == "app" {
                    let real = u.resolvingSymlinksInPath().path
                    guard !isSystemApp(u), seen.insert(real).inserted, let info = appInfo(at: u) else { continue }
                    result.append(info)
                } else if depth < 2, (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    scan(u, depth: depth + 1)
                }
            }
        }
        for r in roots { scan(URL(fileURLWithPath: r), depth: 0) }
        // Служебная переменная для скриншотов: LASTIK_ONLY_APPS="Firefox,VLC" оставляет в списке только эти программы
        if let only = ProcessInfo.processInfo.environment["LASTIK_ONLY_APPS"], !only.isEmpty {
            let names = Set(only.split(separator: ",").map { String($0) })
            result = result.filter { names.contains($0.name) }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Идентификаторы всех программ в системе (для поиска сирот). Берём из Spotlight + свой список.
    public static func knownBundleIDs(including apps: [InstalledApp]) -> Set<String> {
        var ids = Set(apps.compactMap { $0.bundleID?.lowercased() })
        var paths: [String] = []

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        p.arguments = ["kMDItemContentType == 'com.apple.application-bundle'"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            paths += String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
        }
        for dir in ["/System/Applications", "/System/Applications/Utilities", "/System/Library/CoreServices"] {
            if let items = try? fm.contentsOfDirectory(atPath: dir) {
                paths += items.filter { $0.hasSuffix(".app") }.map { dir + "/" + $0 }
            }
        }
        for path in paths {
            if let d = NSDictionary(contentsOfFile: path + "/Contents/Info.plist"),
               let id = d["CFBundleIdentifier"] as? String {
                ids.insert(id.lowercased())
            }
        }
        return ids
    }

    // MARK: - Где искать

    struct Loc {
        let dir: String
        let kind: LeftoverKind
        var name = false      // искать ещё и по имени папки
        var bid = true        // искать по идентификатору
        var reports = false   // отчёты о сбоях: "Имя_дата.ips"
        var launch = false    // службы запуска: смотрим внутрь plist
    }

    static func confDir(_ name: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(name, &buf, buf.count) > 0 else { return nil }
        var s = String(cString: buf)
        while s.count > 1 && s.hasSuffix("/") { s.removeLast() }
        return s
    }

    static func locations() -> [Loc] {
        let lib = NSHomeDirectory() + "/Library"
        var l: [Loc] = [
            Loc(dir: lib + "/Application Support", kind: .support, name: true),
            Loc(dir: lib + "/Caches", kind: .cache, name: true),
            Loc(dir: lib + "/Preferences", kind: .prefs),
            Loc(dir: lib + "/Preferences/ByHost", kind: .prefs),
            Loc(dir: lib + "/Containers", kind: .container),
            Loc(dir: lib + "/Group Containers", kind: .container),
            Loc(dir: lib + "/Saved Application State", kind: .state),
            Loc(dir: lib + "/Logs", kind: .logs, name: true),
            Loc(dir: lib + "/Logs/DiagnosticReports", kind: .logs, bid: false, reports: true),
            Loc(dir: lib + "/HTTPStorages", kind: .other),
            Loc(dir: lib + "/WebKit", kind: .other, name: true),
            Loc(dir: lib + "/Cookies", kind: .other),
            Loc(dir: lib + "/Application Scripts", kind: .other),
            Loc(dir: lib + "/LaunchAgents", kind: .launch, launch: true),
            Loc(dir: "/Library/Application Support", kind: .support, name: true),
            Loc(dir: "/Library/Caches", kind: .cache, name: true),
            Loc(dir: "/Library/Preferences", kind: .prefs),
            Loc(dir: "/Library/LaunchAgents", kind: .launch, launch: true),
            Loc(dir: "/Library/LaunchDaemons", kind: .launch, launch: true),
            Loc(dir: "/Library/PrivilegedHelperTools", kind: .launch),
            Loc(dir: "/Library/Logs", kind: .logs, name: true),
            Loc(dir: "/Library/Logs/DiagnosticReports", kind: .logs, bid: false, reports: true),
        ]
        if let c = confDir(Int32(_CS_DARWIN_USER_CACHE_DIR)) { l.append(Loc(dir: c, kind: .cache)) }
        if let t = confDir(Int32(_CS_DARWIN_USER_TEMP_DIR)) { l.append(Loc(dir: t, kind: .cache)) }
        return l
    }

    static func list(_ dir: String) -> [String] {
        (try? fm.contentsOfDirectory(atPath: dir)) ?? []
    }

    // MARK: - Сопоставление

    /// Имена, по которым нельзя искать: общие папки производителей и слишком короткие.
    static let blockedNames: Set<String> = [
        "apple", "google", "adobe", "microsoft", "shared", "common", "cache", "caches", "data",
        "default", "logs", "temp", "tmp", "support", "preferences", "mozilla", "jetbrains",
    ]

    /// Идентификатор встречается в имени целиком: перед ним начало, точка, дефис или подчёркивание, после него конец или точка.
    static func containsBundleID(_ entry: String, _ id: String) -> Bool {
        guard !id.isEmpty else { return false }
        var range = entry.startIndex..<entry.endIndex
        while let r = entry.range(of: id, range: range) {
            let beforeOK = r.lowerBound == entry.startIndex || ".-_".contains(entry[entry.index(before: r.lowerBound)])
            let afterOK = r.upperBound == entry.endIndex || entry[r.upperBound] == "."
            if beforeOK && afterOK { return true }
            range = r.upperBound..<entry.endIndex
        }
        return false
    }

    /// Производитель из идентификатора: com.jetbrains.pycharm.ce -> jetbrains
    static func vendorName(_ bid: String?) -> String? {
        guard let parts = bid?.split(separator: ".").map(String.init), parts.count >= 3 else { return nil }
        let v = parts[1]
        return v.count >= 4 ? v : nil
    }

    static func plistDict(_ path: String) -> [String: Any]? {
        guard path.hasSuffix(".plist") else { return nil }
        return NSDictionary(contentsOfFile: path) as? [String: Any]
    }

    static func launchTarget(_ d: [String: Any]) -> String? {
        if let p = d["Program"] as? String { return p }
        if let a = d["ProgramArguments"] as? [String], let f = a.first { return f }
        return nil
    }

    static func plistPointsToApp(_ path: String, app: InstalledApp, bid: String?) -> Bool {
        guard let d = plistDict(path) else { return false }
        if let t = launchTarget(d), t.hasPrefix(app.url.path + "/") { return true }
        if let b = bid, let label = d["Label"] as? String, containsBundleID(label.lowercased(), b) { return true }
        return false
    }

    static func isCrashReport(_ e: String, names: Set<String>) -> Bool {
        let exts = [".ips", ".crash", ".hang", ".spin", ".diag", ".panic"]
        guard exts.contains(where: { e.hasSuffix($0) }) else { return false }
        return names.contains { e.hasPrefix($0 + "_") || e.hasPrefix($0 + "-") }
    }

    // MARK: - Остатки конкретной программы

    public static func leftovers(for app: InstalledApp, knownIDs: Set<String>) -> [Leftover] {
        var out: [String: Leftover] = [:]

        func add(_ path: String, _ kind: LeftoverKind, _ conf: Confidence) {
            guard out[path] == nil else { return }
            let u = URL(fileURLWithPath: path)
            out[path] = Leftover(url: u, kind: kind, confidence: conf, size: size(of: u),
                                 needsAdmin: !fm.isDeletableFile(atPath: path), group: kind.title)
        }

        add(app.url.path, .app, .exact)

        let bid = app.bundleID?.lowercased()
        // Идентификаторы соседних программ того же производителя (com.foo.bar и com.foo.bar.beta)
        let siblings: [String] = bid.map { b in knownIDs.filter { $0 != b && $0.hasPrefix(b + ".") } } ?? []
        let names = Set(([app.url.deletingPathExtension().lastPathComponent] + app.altNames)
            .map { $0.lowercased() }
            .filter { $0.count >= 4 && !blockedNames.contains($0) })

        // Папки производителя: Application Support/JetBrains/PyCharmCE2024.3, Caches/Google/Chrome
        let vendor = vendorName(bid)
        var stems = Set<String>()
        for n in names {
            let flat = n.replacingOccurrences(of: " ", with: "")
            stems.insert(flat)
            if let v = vendor, flat.hasPrefix(v), flat.count - v.count >= 4 { stems.insert(String(flat.dropFirst(v.count))) }
        }

        for loc in locations() {
            for entry in list(loc.dir) {
                let e = entry.lowercased()
                let path = loc.dir + "/" + entry
                var conf: Confidence?

                if loc.name, let v = vendor, e == v, !stems.isEmpty,
                   (try? fm.attributesOfItem(atPath: path))?[.type] as? FileAttributeType == .typeDirectory {
                    for child in list(path) {
                        let c = child.lowercased().replacingOccurrences(of: " ", with: "")
                        if stems.contains(where: { c == $0 || (c.hasPrefix($0) && $0.count >= 5) }) {
                            add(path + "/" + child, loc.kind, .byName)
                        }
                    }
                    continue
                }

                if loc.bid, let b = bid, containsBundleID(e, b), !siblings.contains(where: { containsBundleID(e, $0) }) {
                    conf = .exact
                } else if loc.launch, plistPointsToApp(path, app: app, bid: bid) {
                    conf = .exact
                } else if loc.name, names.contains(e) {
                    conf = .byName
                } else if loc.reports, isCrashReport(e, names: names) {
                    conf = .byName
                }
                if let c = conf { add(path, loc.kind, c) }
            }
        }

        return out.values.sorted {
            if $0.kind != $1.kind { return $0.kind.rawValue < $1.kind.rawValue }
            return $0.size > $1.size
        }
    }

    // MARK: - Остатки удалённых программ (сироты)

    static let skipPrefixes = ["com.apple.", "apple.", "org.cups.", "org.openldap."]

    /// Достаёт идентификатор из имени файла: "ABCDE12345.group.com.foo.bar.plist" -> "com.foo.bar".
    static func candidateID(from entry: String) -> String? {
        var s = entry
        let exts = [".plist", ".savedstate", ".binarycookies-journal", ".binarycookies", ".lockfile", ".sfl3", ".sfl2", ".sfl", ".db", ".log"]
        var changed = true
        while changed {
            changed = false
            for x in exts where s.lowercased().hasSuffix(x) {
                s = String(s.dropLast(x.count)); changed = true
            }
        }
        if let r = s.range(of: #"^[A-Z0-9]{10}\."#, options: .regularExpression) { s.removeSubrange(r) }
        s = s.lowercased()
        if s.hasPrefix("group.") { s.removeFirst(6) }
        if let r = s.range(of: #"\.[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"#, options: .regularExpression) {
            s.removeSubrange(r)
        }
        guard s.range(of: #"^[a-z0-9-]+(\.[a-z0-9_-]+){2,}$"#, options: .regularExpression) != nil else { return nil }
        return s
    }

    static func ownerKnown(_ cand: String, ids: Set<String>, prefixes: Set<String>) -> Bool {
        if ownerKnownExact(cand, ids: ids, prefixes: prefixes) { return true }
        // Общие компоненты производителя (com.adobe.crashreporter), пока стоит хоть одна его программа
        let comps = cand.split(separator: ".")
        if comps.count >= 3, prefixes.contains(comps[0] + "." + comps[1]) { return true }
        // app.zen-browser.zen-gpu-helper -> app.zen-browser.zen
        if let dot = cand.lastIndex(of: ".") {
            let last = cand[cand.index(after: dot)...]
            if let cut = last.firstIndex(where: { $0 == "-" || $0 == "_" }) {
                let trimmed = String(cand[..<dot]) + "." + String(last[..<cut])
                if trimmed.split(separator: ".").count >= 3, ownerKnownExact(trimmed, ids: ids, prefixes: prefixes) { return true }
            }
        }
        return false
    }

    static func ownerKnownExact(_ cand: String, ids: Set<String>, prefixes: Set<String>) -> Bool {
        var parts = cand.split(separator: ".").map(String.init)
        while parts.count >= 2 {
            if ids.contains(parts.joined(separator: ".")) { return true }
            parts.removeLast()
        }
        return prefixes.contains(cand)
    }

    public static func orphans(knownIDs: Set<String>) -> [Leftover] {
        if Demo.on { return Demo.orphans() }
        // Все начала идентификаторов: "com.foo.bar" даёт "com.foo.bar" и "com.foo"
        var prefixes = Set<String>()
        for id in knownIDs {
            var parts = id.split(separator: ".").map(String.init)
            while parts.count >= 2 { prefixes.insert(parts.joined(separator: ".")); parts.removeLast() }
        }

        let lib = NSHomeDirectory() + "/Library"
        var dirs: [(String, LeftoverKind)] = [
            (lib + "/Caches", .cache), (lib + "/Preferences", .prefs), (lib + "/Preferences/ByHost", .prefs),
            (lib + "/Containers", .container), (lib + "/Group Containers", .container),
            (lib + "/Saved Application State", .state), (lib + "/HTTPStorages", .other),
            (lib + "/WebKit", .other), (lib + "/Cookies", .other), (lib + "/Application Scripts", .other),
            (lib + "/Application Support", .support), (lib + "/LaunchAgents", .launch),
            ("/Library/Caches", .cache), ("/Library/Preferences", .prefs), ("/Library/LaunchAgents", .launch),
            ("/Library/LaunchDaemons", .launch), ("/Library/PrivilegedHelperTools", .launch),
            ("/Library/Application Support", .support),
        ]
        if let c = confDir(Int32(_CS_DARWIN_USER_CACHE_DIR)) { dirs.append((c, .cache)) }

        var result: [Leftover] = []
        for (dir, kind) in dirs {
            for entry in list(dir) {
                let path = dir + "/" + entry
                var groupID: String?

                if let cand = candidateID(from: entry) {
                    if skipPrefixes.contains(where: { cand.hasPrefix($0) }) { continue }
                    if !ownerKnown(cand, ids: knownIDs, prefixes: prefixes) { groupID = cand }
                }
                // Служба запуска, чья программа удалена
                if groupID == nil, kind == .launch, let d = plistDict(path), let t = launchTarget(d),
                   t.hasPrefix("/"), !fm.fileExists(atPath: t),
                   !["/usr/", "/bin/", "/sbin/", "/System/", "/Library/Apple/", "/private/"].contains(where: { t.hasPrefix($0) }) {
                    groupID = (d["Label"] as? String) ?? entry
                }
                guard let g = groupID else { continue }
                let u = URL(fileURLWithPath: path)
                result.append(Leftover(url: u, kind: kind, confidence: .orphan, size: size(of: u),
                                       needsAdmin: !fm.isDeletableFile(atPath: path), group: g))
            }
        }
        result.append(contentsOf: hollowShells())
        return result.sorted {
            if $0.group != $1.group { return $0.group < $1.group }
            return $0.kind.rawValue < $1.kind.rawValue
        }
    }

    // MARK: - Пустые оболочки программ

    /// .app без содержимого: нет Info.plist или нет исполняемого файла (остаётся после неполного удаления).
    static func isHollowApp(_ appPath: String) -> Bool {
        let c = appPath + "/Contents"
        // Программы с iPhone/iPad (Wrapper) устроены иначе: это не оболочка
        if fm.fileExists(atPath: appPath + "/Wrapper") || fm.fileExists(atPath: appPath + "/WrappedBundle") { return false }
        guard fm.fileExists(atPath: c) else { return true }
        if !fm.fileExists(atPath: c + "/Info.plist") { return true }
        var d: ObjCBool = false
        return !(fm.fileExists(atPath: c + "/MacOS", isDirectory: &d) && d.boolValue)
    }

    /// В папке нет ни одного обычного файла (кроме служебных .DS_Store и .localized).
    static func hasNoRealFiles(_ dir: String) -> Bool {
        guard let en = fm.enumerator(atPath: dir) else { return true }
        for case let rel as String in en {
            let name = (rel as NSString).lastPathComponent
            if name == ".DS_Store" || name == ".localized" { continue }
            var d: ObjCBool = false
            if fm.fileExists(atPath: dir + "/" + rel, isDirectory: &d), !d.boolValue { return false }
        }
        return true
    }

    /// Папки и .app в "Программах", от которых осталась одна пустая оболочка.
    static func hollowShells() -> [Leftover] {
        var out: [Leftover] = []
        let roots = ["/Applications", NSHomeDirectory() + "/Applications"]
        for root in roots {
            for entry in list(root) {
                if entry == "Utilities" || entry.hasPrefix(".") { continue }
                let path = root + "/" + entry
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { continue }
                var hollow = false
                if entry.hasSuffix(".app") {
                    hollow = isHollowApp(path)
                } else {
                    // Папка производителя: внутри только пустые оболочки .app либо вообще ничего нужного
                    var apps: [String] = []
                    for sub in list(path) where sub.hasSuffix(".app") { apps.append(path + "/" + sub) }
                    if apps.isEmpty { hollow = hasNoRealFiles(path) }
                    else {
                        hollow = apps.allSatisfy { isHollowApp($0) }
                        // Свои данные в соседних папках (Plug-ins и т.п.) не считаем программой
                    }
                }
                guard hollow else { continue }
                let u = URL(fileURLWithPath: path)
                out.append(Leftover(url: u, kind: .app, confidence: .orphan, size: size(of: u),
                                    needsAdmin: !fm.isDeletableFile(atPath: path), group: entry))
            }
        }
        return out
    }
}
