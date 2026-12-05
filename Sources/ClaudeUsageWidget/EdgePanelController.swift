import AppKit
import SwiftUI

/// A borderless floating panel docked to the right edge of the primary display.
/// Collapsed it is a thin tab; hovering expands it into the usage card.
@MainActor
final class EdgePanelController {
    static let collapsedSize = NSSize(width: 12, height: 84)
    static let expandedSize = NSSize(width: 260, height: 176)
    private static let collapseDelay: TimeInterval = 0.35
    private static let animationDuration: TimeInterval = 0.18

    private let panel: NSPanel
    private let state = WidgetState()
    private var pendingCollapse: DispatchWorkItem?
    private var screenObserver: NSObjectProtocol?

    init(store: UsageStore) {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.collapsedSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false

        let hosting = NSHostingView(rootView: WidgetRootView(store: store, state: state))
        hosting.sizingOptions = [] // the controller owns the window size, not SwiftUI
        let container = HoverTrackingView(content: hosting)
        container.onHoverChange = { [weak self] inside in self?.hoverChanged(inside) }
        panel.contentView = container

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.dock(animated: false) }
        }
    }

    func show() {
        dock(animated: false)
        panel.orderFrontRegardless()
    }

    private func hoverChanged(_ inside: Bool) {
        pendingCollapse?.cancel()
        pendingCollapse = nil
        if inside {
            guard !state.expanded else { return }
            state.expanded = true
            dock(animated: true)
        } else {
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.state.expanded = false
                    self.dock(animated: true)
                }
            }
            pendingCollapse = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.collapseDelay, execute: work)
        }
    }

    /// Places the panel flush with the right edge of the primary display's usable area.
    private func dock(animated: Bool) {
        guard let screen = NSScreen.screens.first else { return }
        let size = state.expanded ? Self.expandedSize : Self.collapsedSize
        let area = screen.visibleFrame
        let frame = NSRect(
            x: area.maxX - size.width,
            y: (area.midY - size.height / 2).rounded(),
            width: size.width,
            height: size.height
        )
        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = Self.animationDuration
                panel.animator().setFrame(frame, display: true)
            }, completionHandler: { [weak self] in
                MainActor.assumeIsolated { self?.panel.invalidateShadow() }
            })
        } else {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
    }
}

/// Hosts the SwiftUI content and reports mouse enter/exit over the whole panel.
final class HoverTrackingView: NSView {
    var onHoverChange: ((Bool) -> Void)?

    init(content: NSView) {
        super.init(frame: .zero)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChange?(false) }
}
