import Foundation

enum ClipKind: String, Codable {
    case text
    case link
    case image
}

enum ClipSource: String, Codable {
    case app
    case keyboard
    case shortcut
    case manual
}

struct ClipItem: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var kind: ClipKind
    var text: String?
    var imageFile: String?
    var createdAt: Date
    var lastCopiedAt: Date
    var pinned: Bool
    var copyCount: Int
    var source: ClipSource
    /// Earlier texts of an edited item. If one of them is copied again, it counts as this item
    /// (no duplicate). Optional so history saved by older versions still loads.
    var aliases: [String]?

    init(
        id: UUID = UUID(),
        kind: ClipKind,
        text: String? = nil,
        imageFile: String? = nil,
        date: Date = Date(),
        pinned: Bool = false,
        source: ClipSource
    ) {
        self.id = id
        self.kind = kind
        self.text = text
        self.imageFile = imageFile
        self.createdAt = date
        self.lastCopiedAt = date
        self.pinned = pinned
        self.copyCount = 1
        self.source = source
        self.aliases = nil
    }

    func matches(text t: String) -> Bool {
        kind != .image && (text == t || (aliases ?? []).contains(t))
    }

    /// Short single-paragraph text used in lists.
    var preview: String {
        switch kind {
        case .image:
            return "Ảnh"
        case .text, .link:
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t.count > 500 { return String(t.prefix(500)) + "…" }
            return t
        }
    }
}
