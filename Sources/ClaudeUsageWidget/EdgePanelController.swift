import AppKit
import SwiftUI
import UsageCore

/// A borderless floating panel docked to the left or right edge of a display.
/// Idle it shows the stacked usage pill; hovering expands it into the usage card.
/// Dragging moves it anywhere; on release it snaps to the nearest edge and the
/// position is remembered.
@MainActor
final class EdgePanelController {
    static let collapsedSize = NSSize(width: 56, height: 116)
    static let expandedSize = NSSize(width: 260, height: 176)
    private static let collapseDelay: TimeInterval = 0.35
    private static let animationDuration: TimeInterval = 0.18
    private static let positionKey = "dockPosition"

    private let panel: NSPanel
    private let state = WidgetState()
    private var position: DockPosition
    private var isDragging = false
    private var pendingCollapse: DispatchWorkItem?
    private var collapseGuard: Timer?
    private var screenObserver: NSObjectProtocol?

    init(store: UsageStore) {
        position = Self.loadPosition()
        state.edge = position.edge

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
        panel.isMovable = false // moved by InteractionView so it can snap on release

        let hosting = NSHostingView(rootView: WidgetRootView(store: store, state: state))
        hosting.sizingOptions = [] // the controller owns the window size, not SwiftUI
        let interaction = InteractionView(content: hosting)
        interaction.onHoverChange = { [weak self] inside in self?.hoverChanged(inside) }
        interaction.onDragBegan = { [weak self] in self?.beginDrag() }
        interaction.onDragEnded = { [weak self] in self?.endDrag() }
        panel.contentView = interaction

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.isDragging else { return }
                self.dock(animated: false)
            }
        }
    }

    func show() {
        dock(animated: false)
        panel.orderFrontRegardless()
    }

    // MARK: Hover

    private func hoverChanged(_ inside: Bool) {
        guard !isDragging else { return }
        if inside {
            expand()
        } else {
            cancelPendingCollapse()
            let work = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated { self?.collapse() }
            }
            pendingCollapse = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.collapseDelay, execute: work)
        }
    }

    private func expand() {
        cancelPendingCollapse()
        guard !state.expanded else { return }
        state.expanded = true
        dock(animated: true)
        startCollapseGuard()
    }

    private func collapse() {
        cancelPendingCollapse()
        stopCollapseGuard()
        guard state.expanded else { return }
        state.expanded = false
        dock(animated: true)
    }

    private func cancelPendingCollapse() {
        pendingCollapse?.cancel()
        pendingCollapse = nil
    }

    /// Collapses the card if the pointer left without a mouse-exit event
    /// (sleep, screen lock, Mission Control, another window taking the pointer).
    private func startCollapseGuard() {
        stopCollapseGuard()
        collapseGuard = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state.expanded, !self.isDragging else { return }
                if !EdgeLayout.contains(mouse: NSEvent.mouseLocation, in: self.panel.frame) { self.collapse() }
            }
        }
    }

    private func stopCollapseGuard() {
        collapseGuard?.invalidate()
        collapseGuard = nil
    }

    // MARK: Dragging

    private func beginDrag() {
        isDragging = true
        cancelPendingCollapse()
        stopCollapseGuard()
        guard state.expanded else { return }
        // Dragging the card: shrink back to the pill, centred under the pointer.
        state.expanded = false
        let mouse = NSEvent.mouseLocation
        let size = Self.collapsedSize
        apply(NSRect(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2,
                     width: size.width, height: size.height), animated: false)
    }

    private func endDrag() {
        isDragging = false
        let frame = panel.frame
        // The display under the pointer (the pill's centre can sit past a screen edge).
        let screens = NSScreen.screens
        guard let index = EdgeLayout.displayIndex(forPointer: NSEvent.mouseLocation, among: screens.map(\.frame))
        else { return }
        let screen = screens[index]
        let snap = EdgeLayout.snap(frame: frame, in: screen.visibleFrame)
        position = DockPosition(edge: snap.edge, centerYFraction: snap.centerYFraction, displayID: screen.displayID)
        state.edge = snap.edge
        savePosition()
        dock(animated: true)
    }

    // MARK: Placement

    /// Places the panel at the remembered edge and height of its display
    /// (the primary display if that one is not connected).
    private func dock(animated: Bool) {
        guard let screen = Self.screen(id: position.displayID) else { return }
        let size = state.expanded ? Self.expandedSize : Self.collapsedSize
        let frame = EdgeLayout.frame(
            size: size, edge: position.edge, centerYFraction: position.centerYFraction, in: screen.visibleFrame
        )
        apply(frame, animated: animated)
    }

    /// Sets the frame through the animator so it replaces any animation in flight.
    private func apply(_ frame: NSRect, animated: Bool) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = animated ? Self.animationDuration : 0
            panel.animator().setFrame(frame, display: true)
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.panel.invalidateShadow() }
        })
        if !animated {
            panel.setFrame(frame, display: true)
        }
    }

    private static func screen(id: UInt32?) -> NSScreen? {
        NSScreen.screens.first(where: { $0.displayID == id }) ?? NSScreen.screens.first
    }

    private static func loadPosition() -> DockPosition {
        guard let data = UserDefaults.standard.data(forKey: positionKey),
              let saved = try? JSONDecoder().decode(DockPosition.self, from: data)
        else { return .default }
        return saved
    }

    private func savePosition() {
        guard let data = try? JSONEncoder().encode(position) else { return }
        UserDefaults.standard.set(data, forKey: Self.positionKey)
    }
}

private extension NSScreen {
    var displayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// Hosts the SwiftUI content, reports hover over the whole panel, and moves the
/// panel when dragged (past a small threshold, so a plain click does nothing).
final class InteractionView: NSView {
    var onHoverChange: ((Bool) -> Void)?
    var onDragBegan: (() -> Void)?
    var onDragEnded: (() -> Void)?

    private var tracker = DragTracker()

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

    /// All mouse events come here; the SwiftUI content has no controls of its own.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) {
        endStaleDrag()
        onHoverChange?(true)
    }

    override func mouseExited(with event: NSEvent) {
        endStaleDrag()
        onHoverChange?(false)
    }

    override func mouseDown(with event: NSEvent) {
        if tracker.mouseDown(at: NSEvent.mouseLocation) { onDragEnded?() }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let mouse = NSEvent.mouseLocation
        if tracker.shouldBegin(at: mouse) {
            onDragBegan?() // may resize the window, so read its origin afterwards
            tracker.begin(pointer: mouse, windowOrigin: window.frame.origin)
        }
        guard let origin = tracker.windowOrigin(forPointer: mouse) else { return }
        window.setFrameOrigin(origin)
    }

    override func mouseUp(with event: NSEvent) {
        if tracker.mouseUp() { onDragEnded?() }
    }

    /// Ends a drag whose mouse-up never arrived (e.g. Mission Control or a hot corner
    /// fired mid-drag), so the widget snaps, saves its place and reacts to hover again.
    private func endStaleDrag() {
        guard tracker.isStale(leftButtonDown: NSEvent.pressedMouseButtons & 1 != 0) else { return }
        _ = tracker.mouseUp()
        onDragEnded?()
    }
}
