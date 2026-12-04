import AppKit
import CoreGraphics

// 测试用"窗台"：一个普通窗口，摆在屏幕中间偏下，方便看猫站上沿 + 花园
let app = NSApplication.shared
app.setActivationPolicy(.regular)

let cgY: CGFloat = 320
let h: CGFloat = 600
let w: CGFloat = 1000
let x: CGFloat = 500
let primaryH = NSScreen.screens.first?.frame.height ?? 1440
let rect = NSRect(x: x, y: primaryH - cgY - h, width: w, height: h)

let win = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                   backing: .buffered, defer: false)
win.title = "测试窗台 GhostWindow"
win.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)

Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
    if let f = win.contentView?.window?.frame {
        let cgYNow = primaryH - f.maxY
        FileHandle.standardError.write("ghost frame=\(f) cgTop=\(cgYNow)\n".data(using: .utf8)!)
    }
}
app.run()
