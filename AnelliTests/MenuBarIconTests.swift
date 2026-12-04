@testable import Anelli
import AnelliCore
import AppKit
import Testing

@MainActor
struct MenuBarIconTests {
    func display(_ style: IconStyle, fill: Double, text: String? = nil, orange: Bool = false, second: Double? = nil) -> MeterDisplay {
        MeterDisplay(style: style, fill: fill, secondFill: second, percentText: text, isNearLimit: orange, isOrange: orange, name: nil)
    }

    func alpha(_ image: NSImage, x: Int, y: Int) throws -> CGFloat {
        let bitmap = try IconBitmap(image)
        return bitmap.alpha(x: x, y: y)
    }

    @Test func ringFillsClockwiseFromTwelve() throws {
        let empty = MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 0)))
        let quarter = MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 0.25)))
        let full = MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 1)))
        #expect(try alpha(empty, x: 8, y: 2) < 0.4)
        #expect(try alpha(full, x: 8, y: 2) > 0.9)
        #expect(try alpha(quarter, x: 13, y: 8) > 0.9)
        #expect(try alpha(quarter, x: 3, y: 8) < 0.4)
    }

    @Test func barsFillFromTheLeft() throws {
        let half = MenuBarIconRenderer.image(for: .meter(display(.bar, fill: 0.5)))
        #expect(try alpha(half, x: 4, y: 8) > 0.9)
        #expect(try alpha(half, x: 14, y: 8) < 0.4)
        let two = MenuBarIconRenderer.image(for: .meter(display(.twoBars, fill: 1, second: 0)))
        #expect(try alpha(two, x: 14, y: 5) > 0.9)
        #expect(try alpha(two, x: 14, y: 11) < 0.4)
    }

    @Test func pieFillsAWedge() throws {
        let half = MenuBarIconRenderer.image(for: .meter(display(.pie, fill: 0.5)))
        #expect(try alpha(half, x: 11, y: 8) > 0.9)
        #expect(try alpha(half, x: 5, y: 8) < 0.4)
    }

    @Test func iconIsATemplateUnlessOrange() {
        #expect(MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 0.6))).isTemplate)
        #expect(!MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 0.9, orange: true))).isTemplate)
        #expect(MenuBarIconRenderer.image(for: .notSetUp).isTemplate)
    }

    @Test func percentTextWidensTheIcon() {
        let plain = MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 0.6)))
        let withText = MenuBarIconRenderer.image(for: .meter(display(.ring, fill: 0.6, text: "61%")))
        let numberOnly = MenuBarIconRenderer.image(for: .meter(display(.numberOnly, fill: 0.6, text: "61%")))
        #expect(plain.size == NSSize(width: 16, height: 16))
        #expect(withText.size.width > 30)
        #expect(numberOnly.size.width < withText.size.width)
        #expect(numberOnly.size.width > 15)
    }

    @Test func notSetUpIsADashedRing() throws {
        let image = MenuBarIconRenderer.image(for: .notSetUp)
        let bitmap = try IconBitmap(image)
        let ring = (0 ..< 64).map { step -> CGFloat in
            let angle = Double(step) / 64 * 2 * .pi
            return bitmap.alpha(x: Int((8 + 5.5 * sin(angle)).rounded()), y: Int((8 - 5.5 * cos(angle)).rounded()))
        }
        #expect(ring.contains { $0 > 0.5 })
        #expect(ring.contains { $0 < 0.1 })
        #expect(bitmap.alpha(x: 8, y: 8) < 0.1)
    }
}

struct IconBitmap {
    private let bitmap: NSBitmapImageRep
    private let scale: CGFloat

    init(_ image: NSImage, scale: CGFloat = 2) throws {
        let width = Int(image.size.width * scale)
        let height = Int(image.size.height * scale)
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        bitmap = rep
        self.scale = scale
    }

    func alpha(x: Int, y: Int) -> CGFloat {
        let pixelX = Int(CGFloat(x) * scale + scale / 2)
        let pixelY = Int(CGFloat(y) * scale + scale / 2)
        return bitmap.colorAt(x: pixelX, y: pixelY)?.alphaComponent ?? 0
    }
}
