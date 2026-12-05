import CoreGraphics
import Foundation

public enum DockEdge: String, Codable, Sendable {
    case left, right
}

/// Where the widget is docked: which edge, how far up the usable area its centre sits
/// (0 = bottom, 1 = top), and on which display (nil = primary).
public struct DockPosition: Equatable, Codable, Sendable {
    public var edge: DockEdge
    public var centerYFraction: Double
    public var displayID: UInt32?

    public init(edge: DockEdge, centerYFraction: Double, displayID: UInt32?) {
        self.edge = edge
        self.centerYFraction = centerYFraction
        self.displayID = displayID
    }

    public static let `default` = DockPosition(edge: .right, centerYFraction: 0.5, displayID: nil)
}

/// Pure docking maths in screen coordinates (origin bottom-left, as in AppKit).
public enum EdgeLayout {
    /// The edge and relative height to dock at for a window released at `frame`.
    public static func snap(frame: CGRect, in visible: CGRect) -> (edge: DockEdge, centerYFraction: Double) {
        let edge: DockEdge = frame.midX >= visible.midX ? .right : .left
        let fraction = (frame.midY - visible.minY) / visible.height
        return (edge, min(max(Double(fraction), 0), 1))
    }

    /// The frame of a window of `size` docked flush to `edge`, kept fully inside `visible`.
    public static func frame(size: CGSize, edge: DockEdge, centerYFraction: Double, in visible: CGRect) -> CGRect {
        let x = edge == .left ? visible.minX : visible.maxX - size.width
        let centred = visible.minY + CGFloat(centerYFraction) * visible.height - size.height / 2
        let y = min(max(centred, visible.minY), visible.maxY - size.height)
        return CGRect(x: x, y: y.rounded(), width: size.width, height: size.height)
    }

    /// Mouse-style containment (as AppKit's NSMouseInRect for unflipped views): includes
    /// the top row (`y == maxY`, where NSEvent.mouseLocation reports the top pixel row)
    /// and the left column, excludes the bottom row and right column.
    public static func contains(mouse p: CGPoint, in rect: CGRect) -> Bool {
        p.x >= rect.minX && p.x < rect.maxX && p.y > rect.minY && p.y <= rect.maxY
    }

    /// Index of the display the pointer is on; if it is on none, the nearest one.
    public static func displayIndex(forPointer p: CGPoint, among frames: [CGRect]) -> Int? {
        if let hit = frames.firstIndex(where: { contains(mouse: p, in: $0) }) { return hit }
        return frames.indices.min { distance(from: p, to: frames[$0]) < distance(from: p, to: frames[$1]) }
    }

    private static func distance(from p: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - p.x, 0, p.x - rect.maxX)
        let dy = max(rect.minY - p.y, 0, p.y - rect.maxY)
        return hypot(dx, dy)
    }
}
