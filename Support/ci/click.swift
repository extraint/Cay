// Clicks a point on screen, or only moves there: click.swift <x> <y> [move]
import CoreGraphics
import Foundation

let point = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
let events: [CGEventType] = CommandLine.arguments.count > 3 ? [.mouseMoved] : [.mouseMoved, .leftMouseDown, .leftMouseUp]
for type in events {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(80_000)
}
