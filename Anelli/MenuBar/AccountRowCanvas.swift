import AnelliCore
import AppKit

@MainActor
final class AccountRowCanvas: NSView {
    private typealias Metrics = AccountRowView.Metrics

    var content: AccountRowContent {
        didSet {
            guard content != oldValue else { return }
            needsDisplay = true
        }
    }

    var isHighlighted = false {
        didSet { needsDisplay = true }
    }

    init(content: AccountRowContent) {
        self.content = content
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = RowPalette(highlighted: isHighlighted)
        let nameBaseline = drawFirstLine(palette: palette)
        if content.isActive {
            drawCheckmark(baseline: nameBaseline, color: palette.primary)
        }
        drawMeters(palette: palette)
    }

    private func drawFirstLine(palette: RowPalette) -> CGFloat {
        let nameFont = NSFont.menuFont(ofSize: 13)
        let smallFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let baseline = Metrics.top + ceil(nameFont.ascender)
        let status = NSAttributedString(string: content.status, attributes: [.font: smallFont, .foregroundColor: palette.secondary])
        let statusWidth = ceil(status.size().width)
        let statusX = bounds.width - Metrics.right - statusWidth
        status.draw(at: NSPoint(x: statusX, y: baseline - smallFont.ascender))

        let nameSpace = statusX - 8 - Metrics.textLeft
        let name = NSAttributedString(
            string: content.name,
            attributes: [.font: nameFont, .foregroundColor: palette.primary, .paragraphStyle: Self.truncating]
        )
        let nameWidth = min(ceil(name.size().width), nameSpace)
        name.draw(in: NSRect(x: Metrics.textLeft, y: Metrics.top, width: nameWidth, height: ceil(nameFont.ascender - nameFont.descender)))
        guard let plan = content.plan else { return baseline }
        let planX = Metrics.textLeft + nameWidth + 6
        guard planX < statusX - 8 else { return baseline }
        let planText = NSAttributedString(
            string: plan,
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: palette.secondary, .paragraphStyle: Self.truncating]
        )
        planText.draw(in: NSRect(x: planX, y: baseline - smallFont.ascender, width: statusX - 8 - planX, height: 14))
        return baseline
    }

    private func drawCheckmark(baseline: CGFloat, color: NSColor) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        guard let symbol = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let size = symbol.size
        let tinted = NSImage(size: size, flipped: false) { rect in
            symbol.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        let origin = NSPoint(x: Metrics.checkLeft + (Metrics.labelWidth - size.width) / 2, y: baseline - size.height + 1)
        tinted.draw(in: NSRect(origin: origin, size: size))
    }

    private func drawMeters(palette: RowPalette) {
        let columnWidth = (bounds.width - Metrics.textLeft - Metrics.right - Metrics.columnGap) / 2
        if let week = content.week {
            drawMeter(week, x: Metrics.textLeft, width: columnWidth, palette: palette)
        }
        if let session = content.session {
            drawMeter(session, x: Metrics.textLeft + columnWidth + Metrics.columnGap, width: columnWidth, palette: palette)
        }
    }

    private func drawMeter(_ meter: MeterColumn, x: CGFloat, width: CGFloat, palette: RowPalette) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        let lineHeight = ceil(font.ascender - font.descender)
        let label = NSAttributedString(string: meter.label, attributes: [.font: font, .foregroundColor: palette.secondary])
        label.draw(at: NSPoint(x: x, y: Metrics.meterTop))

        let percent = NSAttributedString(string: meter.percentText, attributes: [.font: font, .foregroundColor: palette.secondary])
        let percentWidth = ceil(percent.size().width)
        percent.draw(at: NSPoint(x: x + width - percentWidth, y: Metrics.meterTop))

        let trackX = x + Metrics.labelWidth + Metrics.partGap
        let trackWidth = width - Metrics.labelWidth - Metrics.percentWidth - 2 * Metrics.partGap
        let trackY = Metrics.meterTop + (lineHeight - Metrics.trackHeight) / 2
        let track = NSRect(x: trackX, y: trackY, width: trackWidth, height: Metrics.trackHeight)
        palette.track.setFill()
        NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
        guard meter.fill > 0 else { return }
        var filled = track
        filled.size.width = max(trackWidth * min(meter.fill, 1), Metrics.trackHeight)
        palette.fill(orange: meter.isOrange).setFill()
        NSBezierPath(roundedRect: filled, xRadius: 1.5, yRadius: 1.5).fill()
    }

    private static let truncating: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        return style
    }()
}

struct RowPalette {
    let primary: NSColor
    let secondary: NSColor
    let track: NSColor
    private let highlighted: Bool

    init(highlighted: Bool) {
        self.highlighted = highlighted
        if highlighted {
            primary = .selectedMenuItemTextColor
            secondary = .selectedMenuItemTextColor
            track = NSColor.white.withAlphaComponent(0.32)
        } else {
            primary = .labelColor
            secondary = .secondaryLabelColor
            track = Self.track
        }
    }

    func fill(orange: Bool) -> NSColor {
        if highlighted {
            return .selectedMenuItemTextColor
        }
        return orange ? .systemOrange : .secondaryLabelColor
    }

    private static let track = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.13)
            : NSColor.black.withAlphaComponent(0.1)
    }
}
