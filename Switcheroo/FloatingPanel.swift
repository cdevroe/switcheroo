import SwiftUI

final class FloatingPanel: NSPanel {
    init(app: AppDelegate) {
        super.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        animationBehavior = .utilityWindow
        isReleasedWhenClosed = false
        let host = NSHostingView(rootView: ProfilePickerView(app: app))
        host.sizingOptions = []
        // Clip the entire backing surface, including the glass effect's
        // rectangular overflow. AppKit draws the shadow outside this mask.
        host.wantsLayer = true
        host.layer?.cornerRadius = PickerAppearance.radius
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        contentView = host
        hasShadow = true
    }

    func present(expanded: Bool) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let width = min(visible.width - 20, expanded ? 900 : 446)
            let height = min(visible.height - 20, expanded ? 690 : 406)
            let anchor = isVisible ? CGPoint(x: frame.midX, y: frame.midY) : mouse
            let x = min(max(anchor.x - width / 2, visible.minX + 10), visible.maxX - width - 10)
            let y = min(max(anchor.y - height / 2, visible.minY + 10), visible.maxY - height - 10)
            setFrame(CGRect(x: x, y: y, width: width, height: height), display: true, animate: isVisible)
        }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        invalidateShadow()
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
