import Foundation
import Combine
import CryptoKit

/// Stores clipboard history as JSON in a folder that the app and the keyboard share.
/// Every change is a read-modify-write under NSFileCoordinator, so the app and the
/// keyboard can both write without losing each other's items.
final class ClipStore: ObservableObject {
    struct Settings: Codable, Equatable {
        var paused: Bool = false
        /// Unpinned items not copied for this many days are deleted. 0 = never.
        var autoDeleteDays: Int = ClipStore.defaultAutoDeleteDays

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            paused = try c.decodeIfPresent(Bool.self, forKey: .paused) ?? false
            autoDeleteDays = try c.decodeIfPresent(Int.self, forKey: .autoDeleteDays) ?? ClipStore.defaultAutoDeleteDays
        }
    }

    static let defaultAutoDeleteDays = 7
    static let autoDeleteChoices = [0, 1, 7, 30]

    @Published private(set) var items: [ClipItem] = []
    @Published private(set) var isPaused: Bool = false
    @Published private(set) var autoDeleteDays: Int = ClipStore.defaultAutoDeleteDays

    /// Current time; tests replace it.
    var now: () -> Date = { Date() }

    let directory: URL
    let maxItems: Int
    let maxTextLength = 200_000
    let maxImageBytes = 15 * 1024 * 1024

    var itemsURL: URL { directory.appendingPathComponent("items.json") }
    var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    var imagesDirectory: URL { directory.appendingPathComponent("images", isDirectory: true) }

    init(directory: URL, maxItems: Int = 5000) {
        self.directory = directory
        self.maxItems = maxItems
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        reload()
    }

    // MARK: - Reading

    func reload() {
        reloadSettings()
        let loaded = coordinatedRead()
        if Self.hasExpired(loaded, days: autoDeleteDays, now: now()) {
            mutate { _ in }   // writes the list without expired items
            return
        }
        let sorted = Self.sorted(loaded)
        if sorted != items { items = sorted }
    }

    func reloadSettings() {
        let s = readSettings()
        if s.paused != isPaused { isPaused = s.paused }
        if s.autoDeleteDays != autoDeleteDays { autoDeleteDays = s.autoDeleteDays }
    }

    /// Deletes unpinned items older than `autoDeleteDays` right away.
    func purgeExpired() {
        reloadSettings()
        mutate { _ in }
    }

    func setAutoDeleteDays(_ days: Int) {
        var s = readSettings()
        s.autoDeleteDays = max(0, days)
        writeSettings(s)
        autoDeleteDays = s.autoDeleteDays
        mutate { _ in }
    }

    static func hasExpired(_ list: [ClipItem], days: Int, now: Date) -> Bool {
        guard days > 0 else { return false }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        return list.contains { !$0.pinned && $0.lastCopiedAt < cutoff }
    }

    /// Removes unpinned items not copied within `days`. Returns what was removed.
    static func removeExpired(_ list: inout [ClipItem], days: Int, now: Date) -> [ClipItem] {
        guard days > 0 else { return [] }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        let removed = list.filter { !$0.pinned && $0.lastCopiedAt < cutoff }
        guard !removed.isEmpty else { return [] }
        list.removeAll { !$0.pinned && $0.lastCopiedAt < cutoff }
        return removed
    }

    /// UI tests only: writes items exactly as given (no expiry), then reloads.
    func replaceAllForTesting(_ list: [ClipItem]) {
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: itemsURL, options: .atomic) }
        reload()
    }

    func item(id: UUID) -> ClipItem? { items.first { $0.id == id } }

    func imageURL(for item: ClipItem) -> URL? {
        guard let f = item.imageFile else { return nil }
        return imagesDirectory.appendingPathComponent(f)
    }

    /// Case- and accent-insensitive search ("chao" finds "Xin chào", "dia chi" finds "Địa chỉ").
    func search(_ query: String) -> [ClipItem] {
        let q = Self.fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        let words = q.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return items.filter { item in
            let haystack = item.kind == .image ? "anh image" : Self.fold(item.text ?? "")
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    /// Lowercases and removes Vietnamese accents. "Đ/đ" is a separate letter in Unicode
    /// (not a letter + accent), so it is mapped to "d" by hand.
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
    }

    // MARK: - Writing

    @discardableResult
    func addText(_ raw: String, source: ClipSource, date: Date = Date()) -> ClipItem? {
        guard !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let text = raw.count > maxTextLength ? String(raw.prefix(maxTextLength)) : raw
        let kind: ClipKind = Self.isLink(text) ? .link : .text
        var result: ClipItem?
        mutate { list in
            if let i = list.firstIndex(where: { $0.matches(text: text) }) {
                list[i].lastCopiedAt = date
                list[i].copyCount += 1
                result = list[i]
            } else {
                let item = ClipItem(kind: kind, text: text, date: date, source: source)
                list.append(item)
                result = item
            }
        }
        return result
    }

    @discardableResult
    func addImage(_ data: Data, source: ClipSource, date: Date = Date()) -> ClipItem? {
        guard !data.isEmpty, data.count <= maxImageBytes else { return nil }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let ext = Self.isJPEG(data) ? "jpg" : "png"
        let fileName = String(digest.prefix(24)) + "." + ext
        let fileURL = imagesDirectory.appendingPathComponent(fileName)
        do {
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                try data.write(to: fileURL, options: .atomic)
            }
        } catch {
            return nil
        }
        var result: ClipItem?
        mutate { list in
            if let i = list.firstIndex(where: { $0.kind == .image && $0.imageFile == fileName }) {
                list[i].lastCopiedAt = date
                list[i].copyCount += 1
                result = list[i]
            } else {
                let item = ClipItem(kind: .image, imageFile: fileName, date: date, source: source)
                list.append(item)
                result = item
            }
        }
        return result
    }

    /// Moves an item to the top (used when the user copies it again from the app/keyboard).
    func touch(id: UUID, date: Date = Date()) {
        mutate { list in
            if let i = list.firstIndex(where: { $0.id == id }) {
                list[i].lastCopiedAt = date
                list[i].copyCount += 1
            }
        }
    }

    func setPinned(id: UUID, _ pinned: Bool) {
        mutate { list in
            if let i = list.firstIndex(where: { $0.id == id }) { list[i].pinned = pinned }
        }
    }

    func togglePin(id: UUID) {
        guard let current = item(id: id) ?? coordinatedRead().first(where: { $0.id == id }) else { return }
        setPinned(id: id, !current.pinned)
    }

    /// Changes an item's text. The old text is remembered so copying it again later does not
    /// add it back as a second item. If another item already has the new text, the two are merged.
    @discardableResult
    func updateText(id: UUID, to newText: String, date: Date? = nil) -> ClipItem? {
        guard !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var result: ClipItem?
        var removed: [ClipItem] = []
        mutate { list in
            guard let i = list.firstIndex(where: { $0.id == id }), list[i].kind != .image else { return }
            var item = list[i]
            if let old = item.text, old != newText {
                var al = item.aliases ?? []
                if !al.contains(old) { al.append(old) }
                al.removeAll { $0 == newText }
                item.aliases = al
            }
            item.text = newText
            item.kind = Self.isLink(newText) ? .link : .text
            if let d = date { item.lastCopiedAt = d }
            // Merge any other item that already holds the new text (or one of our aliases).
            let others = list.filter { $0.id != id && $0.kind != .image && ($0.text == newText || (item.aliases ?? []).contains($0.text ?? "")) }
            for o in others {
                item.pinned = item.pinned || o.pinned
                item.copyCount += o.copyCount
                for a in (o.aliases ?? []) + [o.text ?? ""] where !a.isEmpty && a != newText && !(item.aliases ?? []).contains(a) {
                    item.aliases = (item.aliases ?? []) + [a]
                }
            }
            removed = others
            list.removeAll { o in others.contains { $0.id == o.id } }
            if let j = list.firstIndex(where: { $0.id == id }) { list[j] = item }
            result = item
        }
        _ = removed
        return result
    }

    func delete(ids: [UUID]) {
        let set = Set(ids)
        var removed: [ClipItem] = []
        mutate { list in
            removed = list.filter { set.contains($0.id) }
            list.removeAll { set.contains($0.id) }
        }
        removeImageFiles(of: removed)
    }

    func delete(id: UUID) { delete(ids: [id]) }

    func deleteAll(keepPinned: Bool) {
        var removed: [ClipItem] = []
        mutate { list in
            removed = list.filter { !(keepPinned && $0.pinned) }
            list.removeAll { !(keepPinned && $0.pinned) }
        }
        removeImageFiles(of: removed)
    }

    func setPaused(_ paused: Bool) {
        var s = readSettings()
        s.paused = paused
        writeSettings(s)
        isPaused = paused
    }

    private func writeSettings(_ s: Settings) {
        if let data = try? JSONEncoder().encode(s) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    // MARK: - Helpers

    static func sorted(_ list: [ClipItem]) -> [ClipItem] {
        list.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned }
            if a.lastCopiedAt != b.lastCopiedAt { return a.lastCopiedAt > b.lastCopiedAt }
            return a.createdAt > b.createdAt
        }
    }

    static func isLink(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(where: { $0.isWhitespace }) else { return false }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return false }
        let range = NSRange(t.startIndex..., in: t)
        guard let match = detector.firstMatch(in: t, options: [], range: range) else { return false }
        return match.range.location == 0 && match.range.length == range.length
    }

    static func isJPEG(_ data: Data) -> Bool {
        data.count > 3 && data[data.startIndex] == 0xFF && data[data.startIndex + 1] == 0xD8
    }

    private func removeImageFiles(of removed: [ClipItem]) {
        let stillUsed = Set(items.compactMap { $0.imageFile })
        for item in removed {
            guard let f = item.imageFile, !stillUsed.contains(f) else { continue }
            try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(f))
        }
    }

    private func mutate(_ body: (inout [ClipItem]) -> Void) {
        var final: [ClipItem] = []
        var trimmed: [ClipItem] = []
        let maxItems = self.maxItems
        let days = self.autoDeleteDays
        let now = self.now()
        let coordinator = NSFileCoordinator()
        var error: NSError?
        coordinator.coordinate(writingItemAt: itemsURL, options: .forMerging, error: &error) { url in
            var list = Self.decode(from: url)
            body(&list)
            trimmed = Self.trim(&list, maxItems: maxItems) + Self.removeExpired(&list, days: days, now: now)
            Self.encode(list, to: url)
            final = list
        }
        if error != nil {
            // Coordination failed (should not happen); fall back to a direct write.
            var list = Self.decode(from: itemsURL)
            body(&list)
            trimmed = Self.trim(&list, maxItems: maxItems) + Self.removeExpired(&list, days: days, now: now)
            Self.encode(list, to: itemsURL)
            final = list
        }
        items = Self.sorted(final)
        if !trimmed.isEmpty { removeImageFiles(of: trimmed) }
    }

    /// Removes the oldest unpinned items above the limit. Returns what was removed.
    static func trim(_ list: inout [ClipItem], maxItems: Int) -> [ClipItem] {
        guard list.count > maxItems else { return [] }
        let overflow = list.count - maxItems
        let victims = list.filter { !$0.pinned }
            .sorted { $0.lastCopiedAt < $1.lastCopiedAt }
            .prefix(overflow)
        let ids = Set(victims.map(\.id))
        list.removeAll { ids.contains($0.id) }
        return Array(victims)
    }

    private func coordinatedRead() -> [ClipItem] {
        var result: [ClipItem] = []
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: itemsURL, options: [], error: &error) { url in
            result = Self.decode(from: url)
        }
        if error != nil { result = Self.decode(from: itemsURL) }
        return result
    }

    private func readSettings() -> Settings {
        guard let data = try? Data(contentsOf: settingsURL),
              let s = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return s
    }

    private static func decode(from url: URL) -> [ClipItem] {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return [] }
        return (try? JSONDecoder().decode([ClipItem].self, from: data)) ?? []
    }

    private static func encode(_ list: [ClipItem], to url: URL) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
