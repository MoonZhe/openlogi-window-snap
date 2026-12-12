// snap.swift: macOS port of snap.cs. Moves the frontmost app's focused window to a zone
// of its screen's visible area.  Usage: snap <zone>
//
// Run it from OpenLogi with a RunShellCommand action, so it uses OpenLogi's
// Accessibility grant. Each run appends one line to ~/.config/openlogi/snap.log.

import AppKit
import ApplicationServices

// Edges in twelfths (x0, x1, y0, y1), y measured from the top, so neighbours meet exactly.
let zones: [String: (CGFloat, CGFloat, CGFloat, CGFloat)] = [
    "left": (0, 6, 0, 12), "right": (6, 12, 0, 12), "middle": (3, 9, 0, 12),
    "top": (0, 12, 0, 6), "bottom": (0, 12, 6, 12),
    "top-left": (0, 6, 0, 6), "top-right": (6, 12, 0, 6),
    "bottom-left": (0, 6, 6, 12), "bottom-right": (6, 12, 6, 12),
    "left-third": (0, 4, 0, 12), "middle-third": (4, 8, 0, 12), "right-third": (8, 12, 0, 12),
    "left-two-thirds": (0, 8, 0, 12), "right-two-thirds": (4, 12, 0, 12),
    "center": (1, 11, 1, 11), "maximize": (0, 12, 0, 12),
]

func log(_ message: String) {
    let path = NSString(string: "~/.config/openlogi/snap.log").expandingTildeInPath
    let line = "\(ISO8601DateFormatter().string(from: Date())) \(message)\n"
    if !FileManager.default.fileExists(atPath: path) {
        FileManager.default.createFile(atPath: path, contents: nil)
    }
    guard let file = FileHandle(forWritingAtPath: path) else { return }
    file.seekToEndOfFile()
    file.write(Data(line.utf8))
    try? file.close()
}

func fail(_ message: String, _ code: Int32) -> Never {
    log(message)
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

let name = CommandLine.arguments.count > 1 ? CommandLine.arguments[1].lowercased() : ""
guard let zone = zones[name] else { fail("unknown zone '\(name)'", 2) }
guard AXIsProcessTrusted() else { fail("zone=\(name) trusted=false (no Accessibility permission)", 3) }
guard let app = NSWorkspace.shared.frontmostApplication else { fail("zone=\(name) no frontmost app", 1) }
let id = app.bundleIdentifier ?? "pid \(app.processIdentifier)"

let axApp = AXUIElementCreateApplication(app.processIdentifier)
guard let focused = attribute(axApp, kAXFocusedWindowAttribute) ?? attribute(axApp, kAXMainWindowAttribute)
else { fail("zone=\(name) app=\(id) no window", 1) }
let window = focused as! AXUIElement
if attribute(window, "AXFullScreen") as? Bool == true { fail("zone=\(name) app=\(id) is full screen", 1) }

func frame() -> CGRect {
    var origin = CGPoint.zero, size = CGSize.zero
    if let v = attribute(window, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &origin) }
    if let v = attribute(window, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
    return CGRect(origin: origin, size: size)
}

// Without this, visibleFrame doesn't subtract the menu bar on a second screen.
_ = NSApplication.shared

// Accessibility uses a top-left origin on the primary screen; AppKit uses bottom-left.
guard let primary = NSScreen.screens.first else { fail("zone=\(name) no screen", 1) }
let areas = NSScreen.screens.map { screen -> CGRect in
    let v = screen.visibleFrame
    return CGRect(x: v.minX, y: primary.frame.height - v.maxY, width: v.width, height: v.height)
}
let current = frame()
func overlap(_ a: CGRect) -> CGFloat { let i = a.intersection(current); return i.isNull ? 0 : i.width * i.height }
let area = areas.max { overlap($0) < overlap($1) }!

let x0 = (area.minX + area.width * zone.0 / 12).rounded(), x1 = (area.minX + area.width * zone.1 / 12).rounded()
let y0 = (area.minY + area.height * zone.2 / 12).rounded(), y1 = (area.minY + area.height * zone.3 / 12).rounded()
var origin = CGPoint(x: x0, y: y0), size = CGSize(width: x1 - x0, height: y1 - y0)

// Chromium and Electron apps resize badly while this is on, so switch it off for the move.
let enhanced = "AXEnhancedUserInterface" as CFString
let wasEnhanced = attribute(axApp, enhanced as String) as? Bool == true
if wasEnhanced { AXUIElementSetAttributeValue(axApp, enhanced, kCFBooleanFalse) }

// Position, size, position: apps clamp a new size against where the window currently is.
let position = AXValueCreate(.cgPoint, &origin)!, dimensions = AXValueCreate(.cgSize, &size)!
AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, dimensions)
AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)

if wasEnhanced { AXUIElementSetAttributeValue(axApp, enhanced, kCFBooleanTrue) }

log("zone=\(name) app=\(id) wanted=\(CGRect(origin: origin, size: size)) got=\(frame())")
