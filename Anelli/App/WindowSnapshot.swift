import AppKit

#if DEBUG
@MainActor
enum WindowSnapshot {
    static func write(_ window: NSWindow, to url: URL) throws {
        guard let frame = window.contentView?.superview else { throw CocoaError(.fileWriteUnknown) }
        frame.layoutSubtreeIfNeeded()
        guard let bitmap = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { throw CocoaError(.fileWriteUnknown) }
        frame.cacheDisplay(in: frame.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url)
    }
}
#endif
