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
}
