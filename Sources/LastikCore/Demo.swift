import Foundation

/// Демо-данные для скриншотов и README: LASTIK_DEMO=1 подставляет вымышленные остатки и автозапуск,
/// чтобы не показывать данные реального компьютера. Ничего не удаляет и не меняет.
enum Demo {
    static var on: Bool { ProcessInfo.processInfo.environment["LASTIK_DEMO"] != nil }

    static func orphans() -> [Leftover] {
        let lib = NSHomeDirectory() + "/Library"
        func item(_ dir: String, _ name: String, _ kind: LeftoverKind, _ kb: Int64, group: String, admin: Bool = false) -> Leftover {
            Leftover(url: URL(fileURLWithPath: dir + "/" + name), kind: kind, confidence: .orphan,
                     size: kb * 1000, needsAdmin: admin, group: group)
        }
        var r: [Leftover] = []
        var g = "com.adobe.acc.installer"
        r += [item(lib + "/Application Support", "Adobe", .support, 38_400, group: g),
              item(lib + "/Caches", "com.adobe.acc.installer", .cache, 5_200, group: g),
              item(lib + "/Preferences", "com.adobe.acc.installer.plist", .prefs, 4, group: g)]
        g = "com.spotify.client"
        r += [item(lib + "/Application Support", "Spotify", .support, 612_000, group: g),
              item(lib + "/Caches", "com.spotify.client", .cache, 184_000, group: g),
              item(lib + "/Preferences", "com.spotify.client.plist", .prefs, 8, group: g),
              item(lib + "/Saved Application State", "com.spotify.client.savedState", .state, 120, group: g)]
        g = "us.zoom.xos"
        r += [item(lib + "/Application Support", "zoom.us", .support, 96_000, group: g),
              item(lib + "/Logs", "zoom.us", .logs, 2_300, group: g),
              item("/Library/LaunchDaemons", "us.zoom.ZoomDaemon.plist", .launch, 4, group: g, admin: true)]
        g = "com.dropbox.client"
        r += [item(lib + "/Preferences", "com.dropbox.client.plist", .prefs, 4, group: g),
              item(lib + "/Caches", "com.dropbox.client", .cache, 1_800, group: g)]
        g = "com.docker.docker"
        r += [item(lib + "/Containers", "com.docker.docker", .container, 2_048_000, group: g),
              item(lib + "/Group Containers", "group.com.docker", .container, 52_000, group: g)]
        g = "Microsoft Teams"
        r += [item("/Applications", "Microsoft Teams.app", .app, 0, group: g)]
        return r
    }

    static func autostart() -> AutostartResult {
        var res = AutostartResult()
        func login(_ name: String, _ path: String, on: Bool = true, missing: Bool = false) {
            res.items.append(AutostartItem(id: "login:" + path, kind: .loginItem, name: name,
                detail: missing ? L("программа не найдена", "app not found") : path,
                appURL: URL(fileURLWithPath: path), plistPath: nil, label: nil, loginPath: path,
                enabled: on, missing: missing, isApple: false))
        }
        func svc(_ kind: AutostartKind, _ name: String, _ label: String, _ target: String, app: String? = nil, on: Bool = true, missing: Bool = false) {
            let dir = kind == .userAgent ? NSHomeDirectory() + "/Library/LaunchAgents" : kind == .globalAgent ? "/Library/LaunchAgents" : "/Library/LaunchDaemons"
            res.items.append(AutostartItem(id: dir + "/" + label + ".plist", kind: kind, name: name,
                detail: label + "  ·  " + target, appURL: app.map { URL(fileURLWithPath: $0) },
                plistPath: dir + "/" + label + ".plist", label: label, loginPath: nil,
                enabled: on, missing: missing, isApple: false))
        }
        login("Telegram", "/Applications/Telegram.app")
        login("Steam", "/Applications/Steam.app", on: false)
        login("Dropbox", "/Applications/Dropbox.app", missing: true)
        svc(.userAgent, "Google · Keystone agent", "com.google.keystone.agent", "/Library/Google/GoogleSoftwareUpdate/GoogleSoftwareUpdate.bundle")
        svc(.userAgent, "Spotify", "com.spotify.webhelper", "/Applications/Spotify.app/Contents/MacOS/Spotify", on: false)
        svc(.userAgent, "Zoom", "us.zoom.updater", "/Applications/zoom.us.app/Contents/MacOS/zoom.us")
        svc(.globalAgent, "Adobe · Genuine Monitor", "com.adobe.GC.Invoker-1.0", "/Applications/Utilities/Adobe Creative Cloud/AdobeGCClient")
        svc(.globalAgent, "Microsoft · AutoUpdate", "com.microsoft.update.agent", "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app")
        svc(.daemon, "Docker", "com.docker.vmnetd", "/Library/PrivilegedHelperTools/com.docker.vmnetd")
        svc(.daemon, "Zoom", "us.zoom.ZoomDaemon", "/Library/PrivilegedHelperTools/us.zoom.ZoomDaemon", on: false)
        return res
    }
}
