import CoreGraphics
import Foundation

/// Mouse-drag state for the widget panel, kept free of AppKit so it can be tested.
/// A drag starts once the pointer moves past `threshold` from the mouse-down point;
/// a plain click never becomes a drag.
public struct DragTracker: Sendable {
    public static let threshold: CGFloat = 3

    private var downLocation: CGPoint?
    /// Pointer position relative to the window origin; set while a drag is in progress.
    private var grabOffset: CGPoint?

    public init() {}

    public var isDragging: Bool { grabOffset != nil }

    /// Records a mouse-down. Returns true when a previous drag never received its
    /// mouse-up (Mission Control, hot corner, screen lock) and must be ended now.
    public mutating func mouseDown(at point: CGPoint) -> Bool {
        let stale = isDragging
        downLocation = point
        grabOffset = nil
        return stale
    }

    /// True when the pointer has moved far enough from the mouse-down to start a drag.
    public func shouldBegin(at point: CGPoint) -> Bool {
        guard let start = downLocation, !isDragging else { return false }
        return hypot(point.x - start.x, point.y - start.y) > Self.threshold
    }

    public mutating func begin(pointer: CGPoint, windowOrigin: CGPoint) {
        grabOffset = CGPoint(x: pointer.x - windowOrigin.x, y: pointer.y - windowOrigin.y)
    }

    /// Where the window origin should be for the current pointer, while dragging.
    public func windowOrigin(forPointer pointer: CGPoint) -> CGPoint? {
        grabOffset.map { CGPoint(x: pointer.x - $0.x, y: pointer.y - $0.y) }
    }

    /// Records a mouse-up. Returns true if it ended a drag.
    public mutating func mouseUp() -> Bool {
        let wasDragging = isDragging
        downLocation = nil
        grabOffset = nil
        return wasDragging
    }

    /// A drag is stale when the left button is no longer down but no mouse-up arrived.
    public func isStale(leftButtonDown: Bool) -> Bool {
        isDragging && !leftButtonDown
    }
}
