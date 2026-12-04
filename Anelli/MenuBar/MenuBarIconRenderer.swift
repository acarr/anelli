import AnelliCore
import AppKit

enum MenuBarIconRenderer {
    static let height: CGFloat = 16
    static let trackAlpha: CGFloat = 0.25
    private static let textGap: CGFloat = 3
    private static let ringRadius: CGFloat = 5.5
    private static let ringWidth: CGFloat = 2.2

    static func image(for icon: MenuBarIcon) -> NSImage {
        switch icon {
        case .notSetUp:
            image(width: 16, color: .black, template: true) { _ in drawDashedRing() }
        case let .meter(display):
            image(for: display)
        }
    }

    static var percentFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
    }

    private static func image(for display: MeterDisplay) -> NSImage {
        let color: NSColor = display.isOrange ? .systemOrange : .black
        let text = display.percentText.map { NSAttributedString(string: $0, attributes: [.font: percentFont, .foregroundColor: color]) }
        let graphicWidth = graphicWidth(for: display.style)
        let textWidth = text.map { ceil($0.size().width) } ?? 0
        let gap = graphicWidth > 0 && textWidth > 0 ? textGap : 0
        let width = max(graphicWidth + gap + textWidth, 1)
        return image(width: width, color: color, template: !display.isOrange) { context in
            drawGraphic(display, color: color, context: context)
            if let text {
                let size = text.size()
                text.draw(at: NSPoint(x: graphicWidth + gap, y: (height - size.height) / 2))
            }
        }
    }

    private static func graphicWidth(for style: IconStyle) -> CGFloat {
        switch style {
        case .ring, .pie: 16
        case .bar, .twoBars: 18
        case .numberOnly: 0
        }
    }

    private static func image(
        width: CGFloat,
        color: NSColor,
        template: Bool,
        draw: @escaping (CGContext) -> Void
    ) -> NSImage {
        let image = NSImage(size: NSSize(width: width, height: height), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setStrokeColor(color.cgColor)
            context.setFillColor(color.cgColor)
            draw(context)
            return true
        }
        image.isTemplate = template
        return image
    }

    private static func drawGraphic(_ display: MeterDisplay, color: NSColor, context: CGContext) {
        switch display.style {
        case .ring: drawRing(fill: display.fill, color: color, context: context)
        case .bar: drawBar(fill: display.fill, color: color, frame: CGRect(x: 2, y: 5.5, width: 14, height: 5))
        case .twoBars:
            drawBar(fill: display.fill, color: color, frame: CGRect(x: 2, y: 3.5, width: 14, height: 3.2))
            drawBar(fill: display.secondFill ?? 0, color: color, frame: CGRect(x: 2, y: 9.3, width: 14, height: 3.2))
        case .pie: drawPie(fill: display.fill, color: color, context: context)
        case .numberOnly: break
        }
    }

    private static func drawRing(fill: Double, color: NSColor, context: CGContext) {
        let center = CGPoint(x: 8, y: 8)
        context.setLineWidth(ringWidth)
        context.setStrokeColor(color.withAlphaComponent(trackAlpha).cgColor)
        context.addArc(center: center, radius: ringRadius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.strokePath()
        guard fill > 0 else { return }
        context.setStrokeColor(color.cgColor)
        context.setLineCap(.round)
        let start = -CGFloat.pi / 2
        context.addArc(center: center, radius: ringRadius, startAngle: start, endAngle: start + .pi * 2 * min(fill, 1), clockwise: false)
        context.strokePath()
    }

    private static func drawBar(fill: Double, color: NSColor, frame: CGRect) {
        let radius = frame.height / 2
        color.withAlphaComponent(trackAlpha).setFill()
        NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
        guard fill > 0 else { return }
        color.setFill()
        var filled = frame
        filled.size.width = max(frame.width * min(fill, 1), frame.height)
        NSBezierPath(roundedRect: filled, xRadius: radius, yRadius: radius).fill()
    }

    private static func drawPie(fill: Double, color: NSColor, context: CGContext) {
        let center = CGPoint(x: 8, y: 8)
        context.setLineWidth(1.3)
        context.addArc(center: center, radius: 6.2, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        context.strokePath()
        guard fill > 0 else { return }
        context.setFillColor(color.cgColor)
        let start = -CGFloat.pi / 2
        context.move(to: center)
        context.addArc(center: center, radius: 5.4, startAngle: start, endAngle: start + .pi * 2 * min(fill, 1), clockwise: false)
        context.closePath()
        context.fillPath()
    }

    private static func drawDashedRing() {
        let path = NSBezierPath(ovalIn: CGRect(x: 2.5, y: 2.5, width: 11, height: 11))
        path.lineWidth = 1.5
        path.setLineDash([2.2, 2], count: 2, phase: 0)
        path.stroke()
    }
}
