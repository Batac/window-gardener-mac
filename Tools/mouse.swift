import CoreGraphics
import Foundation

// 用法: mouse down|up|move x y
let a = CommandLine.arguments
guard a.count >= 4 else { exit(1) }
let p = CGPoint(x: Double(a[2]) ?? 0, y: Double(a[3]) ?? 0)
let type: CGEventType = a[1] == "down" ? .leftMouseDown : (a[1] == "up" ? .leftMouseUp : .mouseMoved)
if let e = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: p, mouseButton: .left) {
    e.post(tap: .cghidEventTap)
}
