import CoreGraphics
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 3, let pid = Int32(arguments[1]), let layer = Int(arguments[2]) else {
    FileHandle.standardError.write(Data("usage: window-id <pid> <layer>\n".utf8))
    exit(2)
}

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
let match = windows.first { window in
    let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    return window[kCGWindowOwnerPID as String] as? Int32 == pid
        && window[kCGWindowLayer as String] as? Int == layer
        && (bounds["Height"] ?? 0) > 40
}

guard let number = match?[kCGWindowNumber as String] as? Int else { exit(1) }
print(number)
