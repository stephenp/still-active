import AppKit

/// A native popover under the menu bar icon, warning that a focus swap is about to happen.
/// Showing a popover doesn't activate our app, so it never takes focus away from the app
/// you're using. Click it to dismiss.
@MainActor
final class HeadsUpPopover {
    var onClick: (() -> Void)?

    private let titleLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private lazy var popover = makePopover()

    private static let maxWidth: CGFloat = 260
    private static let padding: CGFloat = 12

    var isVisible: Bool { popover.isShown }

    func show(title: String, body: String, below button: NSStatusBarButton) {
        titleLabel.stringValue = title
        bodyLabel.stringValue = body
        if let view = popover.contentViewController?.view {
            popover.contentSize = view.fittingSize
        }
        if !popover.isShown {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    func hide() {
        if popover.isShown { popover.close() }
    }

    private func makePopover() -> NSPopover {
        // Fixed-width digits so the countdown doesn't make the text shift.
        titleLabel.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .bold)
        bodyLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        bodyLabel.textColor = .secondaryLabelColor
        bodyLabel.preferredMaxLayoutWidth = Self.maxWidth

        let stack = NSStackView(views: [titleLabel, bodyLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: Self.padding, left: Self.padding, bottom: Self.padding, right: Self.padding)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = ClickableView()
        container.onClick = { [weak self] in self?.onClick?() }
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            bodyLabel.widthAnchor.constraint(equalToConstant: Self.maxWidth),
        ])

        let controller = NSViewController()
        controller.view = container

        let popover = NSPopover()
        popover.contentViewController = controller
        popover.behavior = .applicationDefined // we open and close it ourselves
        popover.animates = true
        return popover
    }
}

private final class ClickableView: NSView {
    var onClick: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
}
