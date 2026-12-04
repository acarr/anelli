import AnelliCore
import AppKit

@MainActor
final class AccountRowView: NSView {
    enum Metrics {
        static let width: CGFloat = 350
        static let meterLineStep: CGFloat = 17
        static let bottom: CGFloat = 2
        static let highlightInset: CGFloat = 5
        static let highlightRadius: CGFloat = ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
        ) ? 7 : 4
        static let checkLeft: CGFloat = 10.5
        static let textLeft: CGFloat = 29.5
        static let right: CGFloat = 15
        static let top: CGFloat = 5
        static let meterTop: CGFloat = 27
        static let labelWidth: CGFloat = 16
        static let partGap: CGFloat = 6
        static let paceGap: CGFloat = 12
        static let trackHeight: CGFloat = 4

        static var meterFont: NSFont {
            .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        }

        static var percentWidth: CGFloat {
            textWidth("100%")
        }

        static var paceWidth: CGFloat {
            Pace.allCases.map { textWidth($0.label) }.max() ?? 0
        }

        static func height(meterLines: Int) -> CGFloat {
            meterTop + CGFloat(max(meterLines, 1)) * meterLineStep + bottom
        }

        static func textWidth(_ text: String) -> CGFloat {
            ceil(NSAttributedString(string: text, attributes: [.font: meterFont]).size().width)
        }
    }

    static func labelWidth(for rows: [AccountRowContent]) -> CGFloat {
        let widest = rows.flatMap(\.meters).map { Metrics.textWidth($0.label) }.max()
        return max(Metrics.labelWidth, widest ?? 0)
    }

    var content: AccountRowContent {
        get { canvas.content }
        set { canvas.content = newValue }
    }

    var labelWidth: CGFloat {
        get { canvas.labelWidth }
        set { canvas.labelWidth = newValue }
    }

    private let highlight = NSVisualEffectView()
    private let canvas: AccountRowCanvas
    private let onChoose: @MainActor (Int) -> Void

    init(content: AccountRowContent, onChoose: @escaping @MainActor (Int) -> Void) {
        canvas = AccountRowCanvas(content: content)
        self.onChoose = onChoose
        super.init(frame: NSRect(x: 0, y: 0, width: Metrics.width, height: Metrics.height(meterLines: content.meterLines)))
        autoresizingMask = [.width]
        highlight.material = .selection
        highlight.state = .active
        highlight.isEmphasized = true
        highlight.blendingMode = .behindWindow
        highlight.maskImage = Self.roundedMask(radius: Metrics.highlightRadius)
        highlight.frame = bounds.insetBy(dx: Metrics.highlightInset, dy: 0)
        highlight.autoresizingMask = [.width, .height]
        highlight.isHidden = true
        canvas.frame = bounds
        canvas.autoresizingMask = [.width, .height]
        addSubview(highlight)
        addSubview(canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    var isHighlighted: Bool {
        !highlight.isHidden
    }

    func show(highlighted: Bool) {
        guard highlighted != isHighlighted else { return }
        highlight.isHidden = !highlighted
        canvas.isHighlighted = highlighted
    }

    override func mouseUp(with event: NSEvent) {
        choose()
    }

    private func choose() {
        enclosingMenuItem?.menu?.cancelTracking()
        onChoose(content.number)
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }

    // MARK: - Accessibility

    override func isAccessibilityElement() -> Bool {
        true
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        .radioButton
    }

    override func accessibilityLabel() -> String? {
        content.accessibilityLabel
    }

    override func accessibilityValue() -> Any? {
        NSNumber(value: content.isActive)
    }

    override func accessibilityPerformPress() -> Bool {
        choose()
        return true
    }
}
