import Foundation
import LastikCore

// Служебная консоль для проверки ядра. В приложение не входит.
//   lastik-cli list
//   lastik-cli scan /Applications/Имя.app
//   lastik-cli orphans
//   lastik-cli remove /путь/Имя.app   (переносит в Корзину ВСЁ найденное, включая саму программу)

let args = Array(CommandLine.arguments.dropFirst())

func printItems(_ items: [Leftover]) {
    for i in items {
        let tag = i.confidence == .byName ? " [by name]" : (i.needsAdmin ? " [password]" : "")
        print(String(format: "%10@  %@  %@%@", formatSize(i.size) as NSString, i.kind.title as NSString,
                     i.url.path as NSString, tag as NSString))
    }
    print("Total: \(items.count), \(formatSize(items.reduce(0) { $0 + $1.size }))")
}

switch args.first {
case "list":
    let apps = SystemScan.installedApps()
    for a in apps { print("\(a.name)\t\(a.bundleID ?? "-")\t\(a.version ?? "-")") }
    print("Apps: \(apps.count)")
case "scan":
    guard args.count > 1, let app = SystemScan.appInfo(at: URL(fileURLWithPath: args[1])) else { print(L("Не вижу такую программу", "App not found")); exit(1) }
    let apps = SystemScan.installedApps()
    printItems(SystemScan.leftovers(for: app, knownIDs: Set(apps.compactMap { $0.bundleID?.lowercased() })))
case "orphans":
    let apps = SystemScan.installedApps()
    let known = SystemScan.knownBundleIDs(including: apps)
    print("Known apps: \(known.count)")
    let items = SystemScan.orphans(knownIDs: known)
    var last = ""
    for i in items {
        if i.group != last { print("\n== \(i.group)"); last = i.group }
        print("  \(formatSize(i.size))  \(i.url.path)")
    }
    print("\nTotal: \(items.count), \(formatSize(items.reduce(0) { $0 + $1.size }))")
case "remove":
    guard args.count > 1, let app = SystemScan.appInfo(at: URL(fileURLWithPath: args[1])) else { print(L("Не вижу такую программу", "App not found")); exit(1) }
    let apps = SystemScan.installedApps()
    let items = SystemScan.leftovers(for: app, knownIDs: Set(apps.compactMap { $0.bundleID?.lowercased() }))
    printItems(items)
    let res = Remover.remove(items)
    print("Moved to Trash: \(res.removed.count), freed \(formatSize(res.freed))")
    for f in res.failed { print("FAILED: \(f.item.url.path) - \(f.reason)") }
default:
    print("Commands: list | scan <app> | orphans | remove <app>")
}
