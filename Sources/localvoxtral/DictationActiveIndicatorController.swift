import AppKit
import SwiftUI

/// Manages a small floating NSPanel that shows a "Listening" indicator
/// near the active window when dictation is running. The indicator
/// follows the frontmost window's position and disappears when
/// dictation stops.
@MainActor
final class DictationActiveIndicatorController {
    private let panel: NSPanel
    private let hostingView: NSHostingView<DictationActiveIndicatorView>
    private let anchorResolver = OverlayAnchorResolver()

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 28),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )

        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .statusBar + 1  // Above the overlay buffer panel
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        hostingView = NSHostingView(rootView: DictationActiveIndicatorView())
        panel.contentView = hostingView
        panel.orderOut(nil)
    }

    /// Show the indicator near the frontmost window.
    func show() {
        let anchor = anchorResolver.resolveAnchor()
        let targetRect = anchor.targetRect

        // Size the panel to fit the SwiftUI content
        let fittingSize = hostingView.fittingSize
        let width = max(fittingSize.width, 100)
        let height = max(fittingSize.height, 24)

        // Position: bottom-right of the anchor window center, offset to avoid
        // overlapping with the overlay buffer panel (which centers on the window).
        let screen = NSScreen.screens.first { $0.frame.contains(targetRect.origin) }
            ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1200, height: 800)

        // Place below and slightly right of center
        let originX = min(targetRect.midX + 40, visibleFrame.maxX - width - 10)
        let originY = max(targetRect.midY - height - 60, visibleFrame.minY + 10)

        panel.setFrame(
            NSRect(x: originX, y: originY, width: width, height: height),
            display: true
        )
        panel.orderFrontRegardless()
    }

    /// Reposition the indicator (call when frontmost app changes during dictation).
    func reposition() {
        guard panel.isVisible else { return }
        show()
    }

    /// Hide the indicator.
    func hide() {
        panel.orderOut(nil)
    }

    var isVisible: Bool {
        panel.isVisible
    }
}
