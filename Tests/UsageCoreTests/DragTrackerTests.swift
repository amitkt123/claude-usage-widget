import CoreGraphics
import Testing
@testable import UsageCore

@Test func plainClickIsNotADrag() {
    var t = DragTracker()
    #expect(t.mouseDown(at: CGPoint(x: 10, y: 10)) == false)
    #expect(!t.shouldBegin(at: CGPoint(x: 12, y: 11)))
    #expect(t.mouseUp() == false)
}

@Test func dragBeginsPastThresholdAndFollowsPointer() {
    var t = DragTracker()
    _ = t.mouseDown(at: CGPoint(x: 10, y: 10))
    #expect(t.shouldBegin(at: CGPoint(x: 14, y: 10)))
    t.begin(pointer: CGPoint(x: 14, y: 10), windowOrigin: CGPoint(x: 0, y: 0))
    #expect(t.isDragging)
    #expect(!t.shouldBegin(at: CGPoint(x: 20, y: 10)))
    #expect(t.windowOrigin(forPointer: CGPoint(x: 114, y: 60)) == CGPoint(x: 100, y: 50))
    #expect(t.mouseUp() == true)
    #expect(!t.isDragging)
}

@Test func mouseDownEndsADragThatNeverGotItsMouseUp() {
    var t = DragTracker()
    _ = t.mouseDown(at: .zero)
    t.begin(pointer: CGPoint(x: 5, y: 0), windowOrigin: .zero)
    #expect(t.mouseDown(at: CGPoint(x: 50, y: 50)) == true)
    #expect(!t.isDragging)
}

@Test func dragIsStaleOnlyWhenButtonIsUp() {
    var t = DragTracker()
    #expect(!t.isStale(leftButtonDown: false))
    _ = t.mouseDown(at: .zero)
    t.begin(pointer: CGPoint(x: 5, y: 0), windowOrigin: .zero)
    #expect(!t.isStale(leftButtonDown: true))
    #expect(t.isStale(leftButtonDown: false))
}
