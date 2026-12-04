import AppKit
import UniformTypeIdentifiers

struct Layout: Decodable {
    struct Frame: Decodable {
        let width: Double
        let height: Double
    }

    struct Point: Decodable {
        let x: Double
        let y: Double
    }

    let window: Frame
    let titleBar: Double
    let iconSize: Double
    let app: Point
    let applications: Point
}

enum Art {
    static let paperTop = srgb(0xFCFBF8)
    static let paperBottom = srgb(0xF0EDE6)
    static let accent = srgb(0xC8761F)
    static let captionColor = srgb(0x6E6E73)
    static let caption = "Drag to Applications to install"

    static let appTileHalf = 824.0 / 1024 / 2
    static let folderHalf = 0.47
    static let arrowLength = 104.0
    static let arrowLine = 4.0
    static let arrowHead = 13.0
    static let captionBaselineFromBottom = 58.0

    static func srgb(_ hex: Int, _ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255, alpha: alpha)
    }
}

func canvasSize(_ layout: Layout) -> CGSize {
    CGSize(width: layout.window.width, height: layout.window.height + layout.titleBar)
}

func draw(_ layout: Layout, in context: CGContext) {
    let width = layout.window.width
    let height = layout.window.height
    let space = CGColorSpace(name: CGColorSpace.sRGB)

    if let paper = CGGradient(colorsSpace: space, colors: [Art.paperTop, Art.paperBottom] as CFArray, locations: [0, 1]) {
        context.drawLinearGradient(paper, start: .zero, end: CGPoint(x: 0, y: height), options: [.drawsAfterEndLocation])
    }

    let gapStart = layout.app.x + layout.iconSize * Art.appTileHalf
    let gapEnd = layout.applications.x - layout.iconSize * Art.folderHalf
    let midX = (gapStart + gapEnd) / 2
    let y = (layout.app.y + layout.applications.y) / 2
    let start = CGPoint(x: midX - Art.arrowLength / 2, y: y)
    let tip = CGPoint(x: midX + Art.arrowLength / 2, y: y)
    context.saveGState()
    context.setLineWidth(Art.arrowLine)
    context.setLineCap(.round)
    context.move(to: start)
    context.addLine(to: CGPoint(x: tip.x - Art.arrowLine / 2, y: y))
    context.replacePathWithStrokedPath()
    context.clip()
    if let fade = CGGradient(colorsSpace: space, colors: [Art.srgb(0xC8761F, 0), Art.accent, Art.accent] as CFArray,
                             locations: [0, 0.75, 1]) {
        context.drawLinearGradient(fade, start: CGPoint(x: start.x - Art.arrowLine, y: y), end: tip, options: [])
    }
    context.restoreGState()

    context.saveGState()
    context.setStrokeColor(Art.accent)
    context.setLineWidth(Art.arrowLine)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.move(to: CGPoint(x: tip.x - Art.arrowHead, y: y - Art.arrowHead))
    context.addLine(to: tip)
    context.addLine(to: CGPoint(x: tip.x - Art.arrowHead, y: y + Art.arrowHead))
    context.strokePath()
    context.restoreGState()

    let caption = NSAttributedString(string: Art.caption, attributes: [
        .font: NSFont.systemFont(ofSize: 13),
        .foregroundColor: NSColor(cgColor: Art.captionColor) ?? .secondaryLabelColor,
    ])
    let line = CTLineCreateWithAttributedString(caption)
    let bounds = CTLineGetTypographicBounds(line, nil, nil, nil)
    context.saveGState()
    context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
    context.textPosition = CGPoint(x: ((width - bounds) / 2).rounded(), y: height - Art.captionBaselineFromBottom)
    CTLineDraw(line, context)
    context.restoreGState()
}

func render(_ layout: Layout, scale: Int, to url: URL) throws {
    let canvas = canvasSize(layout)
    let pixelsWide = Int(canvas.width) * scale
    let pixelsHigh = Int(canvas.height) * scale
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(data: nil, width: pixelsWide, height: pixelsHigh, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        throw Failure("could not make a \(pixelsWide)×\(pixelsHigh) bitmap")
    }
    context.scaleBy(x: Double(scale), y: Double(scale))
    context.translateBy(x: 0, y: canvas.height)
    context.scaleBy(x: 1, y: -1)
    draw(layout, in: context)

    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw Failure("could not write \(url.path)")
    }
    let dpi = 72 * scale
    CGImageDestinationAddImage(destination, image, [
        kCGImagePropertyDPIWidth: dpi,
        kCGImagePropertyDPIHeight: dpi,
    ] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw Failure("could not write \(url.path)") }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
do {
    let layout = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: folder.appendingPathComponent("layout.json")))
    for (scale, name) in [(1, "background.png"), (2, "background@2x.png")] {
        try render(layout, scale: scale, to: folder.appendingPathComponent(name))
        print("Wrote scripts/release/dmg/\(name)")
    }
} catch {
    FileHandle.standardError.write(Data("background.swift: \(error)\n".utf8))
    exit(1)
}
