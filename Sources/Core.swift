import AppKit
import CoreGraphics

// MARK: - 屏幕坐标（统一用"主屏左上角为原点、y 向下"的屏幕坐标系，和 CGWindowList 一致）

enum Screen {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// 屏幕坐标 → AppKit 窗口坐标
    static func appKitRect(_ r: CGRect) -> NSRect {
        NSRect(x: r.origin.x, y: primaryHeight - r.origin.y - r.height, width: r.width, height: r.height)
    }

    static func appKitPoint(_ p: CGPoint) -> NSPoint {
        NSPoint(x: p.x, y: primaryHeight - p.y)
    }

    static var menuBarHeight: CGFloat {
        guard let s = NSScreen.screens.first else { return 30 }
        return max(0, s.frame.maxY - s.visibleFrame.maxY)
    }

    /// 主屏工作区（屏幕坐标）
    static var workArea: CGRect {
        guard let s = NSScreen.screens.first else { return CGRect(x: 0, y: 0, width: 1440, height: 900) }
        let vf = s.visibleFrame
        return CGRect(x: vf.minX, y: primaryHeight - vf.maxY, width: vf.width, height: vf.height)
    }

    /// 某块矩形所在的显示器（屏幕坐标）；多屏时用来做边界裁剪
    static func rect(containing r: CGRect) -> CGRect {
        let c = CGPoint(x: r.midX, y: r.midY)
        for s in NSScreen.screens {
            let f = s.frame
            let cg = CGRect(x: f.minX, y: primaryHeight - f.maxY, width: f.width, height: f.height)
            if cg.contains(c) { return cg }
        }
        return screenRect
    }

    static var screenRect: CGRect {
        guard let s = NSScreen.screens.first else { return CGRect(x: 0, y: 0, width: 1440, height: 900) }
        return CGRect(x: s.frame.minX, y: primaryHeight - s.frame.maxY, width: s.frame.width, height: s.frame.height)
    }

    /// 屏幕坐标下的鼠标位置
    static var mouse: CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: primaryHeight - p.y)
    }

    static func clampToScreen(_ r: CGRect) -> CGRect {
        var r = r
        let s = screenRect
        if r.maxX > s.maxX { r.origin.x = s.maxX - r.width }
        if r.minX < s.minX { r.origin.x = s.minX }
        if r.maxY > s.maxY { r.origin.y = s.maxY - r.height }
        if r.minY < s.minY { r.origin.y = s.minY }
        return r
    }
}

// MARK: - 窗口信息

struct WinInfo {
    let id: CGWindowID
    let pid: pid_t
    let owner: String
    var bounds: CGRect          // 屏幕坐标
    let alpha: Double
    let layer: Int

    var area: CGFloat { bounds.width * bounds.height }
}

enum WindowList {
    private static let ownPid = ProcessInfo.processInfo.processIdentifier
    /// 我们自己进程的窗口 id，识别后排除
    static var ownWindowIDs: Set<CGWindowID> = []
    /// 沙盒模式：把自己开的一个"假窗口"当成窗台，方便离线测试
    static var sandboxID: CGWindowID = 0

    private static let skipOwners: Set<String> = [
        "Window Server", "Dock", "Control Center", "Notification Center", "Spotlight",
        "WindowManager", "TextInputMenuAgent", "SystemUIServer", "universalAccessAuthWarn",
    ]

    static func snapshot() -> [WinInfo] {
        let opts: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let arr = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as? [[String: Any]] else { return [] }
        var out: [WinInfo] = []
        out.reserveCapacity(arr.count)
        for d in arr {
            guard let id = d[kCGWindowNumber as String] as? CGWindowID,
                  let pidNum = d[kCGWindowOwnerPID as String] as? Int,
                  let layer = d[kCGWindowLayer as String] as? Int,
                  let b = d[kCGWindowBounds as String] as? [String: Any] else { continue }
            let owner = (d[kCGWindowOwnerName as String] as? String) ?? ""
            let alpha = (d[kCGWindowAlpha as String] as? Double) ?? 1.0
            let rect = CGRect(x: b["X"] as? CGFloat ?? 0, y: b["Y"] as? CGFloat ?? 0,
                              width: b["Width"] as? CGFloat ?? 0, height: b["Height"] as? CGFloat ?? 0)
            out.append(WinInfo(id: id, pid: pid_t(pidNum), owner: owner, bounds: rect, alpha: alpha, layer: layer))
        }
        return out
    }

    static func isValidTarget(_ w: WinInfo) -> Bool {
        if sandboxID != 0 && w.id == sandboxID { return true }
        if w.pid == ownPid { return false }
        if ownWindowIDs.contains(w.id) { return false }
        if w.layer != 0 { return false }
        if w.alpha < 0.05 { return false }
        if skipOwners.contains(w.owner) { return false }
        if w.bounds.width < 240 || w.bounds.height < 80 { return false }
        if w.bounds.width <= 0 || w.bounds.height <= 0 { return false }
        return true
    }

    /// 当前前台窗口 = 窗口列表里最靠前的那个（列表本身就是 z 序，前面没有我们自己的窗口）
    static func frontTarget() -> WinInfo? {
        let list = snapshot()
        if sandboxID != 0 {
            return list.first { $0.id == sandboxID }
        }
        return list.first(where: { isValidTarget($0) })
    }

    static func window(id: CGWindowID) -> WinInfo? {
        snapshot().first { $0.id == id }
    }

    /// 点下面压着的窗口（列表是从前到后）
    static func under(point p: CGPoint) -> WinInfo? {
        snapshot().first { isValidTarget($0) && $0.bounds.contains(p) }
    }

    /// 该点下方最近的窗口顶沿
    static func edgeBelow(_ p: CGPoint) -> WinInfo? {
        for w in snapshot() where isValidTarget(w) {
            let b = w.bounds
            if b.minY >= p.y && p.x >= b.minX - 40 && p.x <= b.maxX + 40 { return w }
        }
        return nil
    }

    /// 同一竖线附近的窗口（用于"走回家"）
    static func atColumn(_ x: CGFloat, topY: CGFloat) -> WinInfo? {
        let list = snapshot().filter { isValidTarget($0) }
        // 1. 横向包含 x 的
        if let w = list.first(where: { $0.bounds.minX - 20 <= x && x <= $0.bounds.maxX + 20 && $0.bounds.minY <= topY + 40 }) {
            return w
        }
        // 2. 最近的
        return list.min { a, b in
            let da = min(abs(a.bounds.minX - x), abs(a.bounds.maxX - x))
            let db = min(abs(b.bounds.minX - x), abs(b.bounds.maxX - x))
            return da < db
        }
    }

    /// 覆盖判定：猫的矩形是否被别人的窗口挡住（列表靠前的先比）
    static func isCovered(_ rect: CGRect, win: WinInfo, list: [WinInfo]) -> Bool {
        for w in list {
            if w.id == win.id { return false }         // 走到它自己了，前面的都不算
            if !isValidTarget(w) { continue }
            let inter = w.bounds.intersection(rect)
            if inter.isNull { continue }
            if inter.width * inter.height > rect.width * rect.height * 0.55 { return true }
        }
        return false
    }
}

// MARK: - 通用小工具

@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }

func nowSec() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0 }
