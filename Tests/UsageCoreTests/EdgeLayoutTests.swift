import CoreGraphics
import Foundation
import Testing
@testable import UsageCore

private let vis = CGRect(x: 0, y: 0, width: 1470, height: 923)
private let pill = CGSize(width: 76, height: 104)
private func dropped(midX: CGFloat, midY: CGFloat) -> CGRect {
    CGRect(x: midX - pill.width / 2, y: midY - pill.height / 2, width: pill.width, height: pill.height)
}

@Test func snapsRightOfCentre() {
    let s = EdgeLayout.snap(frame: dropped(midX: 900, midY: 461.5), in: vis)
    #expect(s.edge == .right)
    #expect(s.centerYFraction == 0.5)
}

@Test func snapsLeftOfCentre() {
    #expect(EdgeLayout.snap(frame: dropped(midX: 300, midY: 461.5), in: vis).edge == .left)
}

@Test func fractionClampsWhenDroppedOffScreen() {
    #expect(EdgeLayout.snap(frame: dropped(midX: 900, midY: 2000), in: vis).centerYFraction == 1)
    #expect(EdgeLayout.snap(frame: dropped(midX: 900, midY: -50), in: vis).centerYFraction == 0)
}

@Test func rightFrameIsFlush() {
    #expect(EdgeLayout.frame(size: pill, edge: .right, centerYFraction: 0.5, in: vis) == CGRect(x: 1394, y: 410, width: 76, height: 104))
}

@Test func leftFrameIsFlush() {
    #expect(EdgeLayout.frame(size: pill, edge: .left, centerYFraction: 0.5, in: vis) == CGRect(x: 0, y: 410, width: 76, height: 104))
}

@Test func frameClampsAtTopAndBottom() {
    #expect(EdgeLayout.frame(size: pill, edge: .right, centerYFraction: 1, in: vis).minY == 819)
    #expect(EdgeLayout.frame(size: pill, edge: .right, centerYFraction: 0, in: vis).minY == 0)
    let card = CGSize(width: 260, height: 176)
    #expect(EdgeLayout.frame(size: card, edge: .right, centerYFraction: 0.98, in: vis).minY == 747)
}

@Test func worksOnOffsetDisplay() {
    let other = CGRect(x: -1920, y: 200, width: 1920, height: 1050)
    #expect(EdgeLayout.snap(frame: dropped(midX: -100, midY: 700), in: other).edge == .right)
    #expect(EdgeLayout.frame(size: pill, edge: .right, centerYFraction: 0.5, in: other) == CGRect(x: -76, y: 673, width: 76, height: 104))
}

@Test func dockPositionRoundTripsThroughJSON() throws {
    let p = DockPosition(edge: .left, centerYFraction: 0.25, displayID: 3)
    let decoded = try JSONDecoder().decode(DockPosition.self, from: JSONEncoder().encode(p))
    #expect(decoded == p)
}

// Two displays side by side, top-aligned: A is the laptop, B an external display to its right.
private let displayA = CGRect(x: 0, y: 0, width: 1470, height: 956)
private let displayB = CGRect(x: 1470, y: -124, width: 1920, height: 1080)

@Test func pointerOnTopRowBelongsToThatDisplay() {
    // NSEvent.mouseLocation reports y == maxY on a display's top pixel row.
    #expect(EdgeLayout.displayIndex(forPointer: CGPoint(x: 2000, y: displayB.maxY), among: [displayA, displayB]) == 1)
    #expect(EdgeLayout.displayIndex(forPointer: CGPoint(x: 100, y: displayA.maxY), among: [displayA, displayB]) == 0)
}

@Test func pointerOnSharedVerticalBoundaryBelongsToRightDisplay() {
    #expect(EdgeLayout.displayIndex(forPointer: CGPoint(x: 1470, y: 500), among: [displayA, displayB]) == 1)
}

@Test func pointerOffEveryDisplayPicksNearest() {
    #expect(EdgeLayout.displayIndex(forPointer: CGPoint(x: 3000, y: 2000), among: [displayA, displayB]) == 1)
    #expect(EdgeLayout.displayIndex(forPointer: CGPoint(x: -40, y: 300), among: [displayA, displayB]) == 0)
    #expect(EdgeLayout.displayIndex(forPointer: .zero, among: []) == nil)
}

@Test func mouseContainmentIncludesTopRowExcludesBottomRow() {
    let card = CGRect(x: 1210, y: 400, width: 260, height: 176)
    #expect(EdgeLayout.contains(mouse: CGPoint(x: 1300, y: 576), in: card))
    #expect(!EdgeLayout.contains(mouse: CGPoint(x: 1300, y: 400), in: card))
    #expect(!EdgeLayout.contains(mouse: CGPoint(x: 1470, y: 500), in: card))
}
