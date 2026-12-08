import UIKit
import ImageIO

/// Loads small thumbnails without decoding the full image (keeps the keyboard under its memory limit).
enum Thumbnail {
    private static let cache = NSCache<NSURL, UIImage>()

    static func load(_ url: URL, maxPixel: CGFloat = 200) -> UIImage? {
        let key = url as NSURL
        if let hit = cache.object(forKey: key) { return hit }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let img = UIImage(cgImage: cg)
        cache.setObject(img, forKey: key)
        return img
    }
}

enum TimeText {
    static let formatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.unitsStyle = .short
        return f
    }()

    static func relative(_ date: Date, now: Date = Date()) -> String {
        if now.timeIntervalSince(date) < 60 { return "vừa xong" }
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
