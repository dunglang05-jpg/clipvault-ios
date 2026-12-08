import Foundation

/// Finds a folder that both the app and the keyboard can read and write.
///
/// Sideloading tools (AltStore, Sideloadly, ...) often rename the App Group when they
/// re-sign the app, so several candidate identifiers are tried, and each one is checked
/// by actually writing a probe file.
enum AppGroup {
    static let defaultIdentifier = "group.com.dunglang.clipvault"

    /// True when the folder in use is a shared App Group folder (keyboard can see the data).
    private(set) static var isShared = false
    private(set) static var identifierInUse: String?

    private static var cached: URL?

    static func dataDirectory() -> URL {
        if let cached { return cached }
        let fm = FileManager.default
        for id in candidateIdentifiers() {
            guard let base = fm.containerURL(forSecurityApplicationGroupIdentifier: id) else { continue }
            let dir = base.appendingPathComponent("ClipVault", isDirectory: true)
            if isWritable(dir) {
                isShared = true
                identifierInUse = id
                cached = dir
                return dir
            }
        }
        let fallback = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClipVault", isDirectory: true)
        _ = isWritable(fallback)
        isShared = false
        cached = fallback
        return fallback
    }

    static func candidateIdentifiers() -> [String] {
        var result: [String] = []
        func add(_ value: Any?) {
            if let s = value as? String, !s.isEmpty, !result.contains(s) { result.append(s) }
            if let arr = value as? [String] { arr.forEach { add($0) } }
        }
        var bundles: [Bundle] = [Bundle.main]
        // Inside the keyboard, the main app bundle sits two folders up (App.app/PlugIns/X.appex).
        let parent = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
        if parent.pathExtension == "app", let appBundle = Bundle(url: parent) {
            bundles.append(appBundle)
        }
        for b in bundles {
            add(b.object(forInfoDictionaryKey: "ALTAppGroups"))
            add(b.object(forInfoDictionaryKey: "CVAppGroup"))
        }
        add(defaultIdentifier)
        // Common re-signing pattern: group id with the team id appended / prefixed.
        if let bundleID = Bundle.main.bundleIdentifier {
            let appID = bundleID.hasSuffix(".keyboard") ? String(bundleID.dropLast(".keyboard".count)) : bundleID
            add("group." + appID)
        }
        return result
    }

    private static func isWritable(_ dir: URL) -> Bool {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let probe = dir.appendingPathComponent(".probe")
            try Data("ok".utf8).write(to: probe, options: .atomic)
            try? fm.removeItem(at: probe)
            return true
        } catch {
            return false
        }
    }
}
