import AppKit
import CoreVideo
import os

/// 跟着显示器刷新节拍跑的主循环。
/// 用 CVDisplayLink 而不是 NSTimer：定时器是自由跑的，相位和 vsync 对不上，
/// 有一半概率刚过 vsync 才更新窗口，白等一帧；display link 的回调就在 vsync 时刻，
/// 更新能在下一帧合成前提交。
final class DisplayTicker {
    private var link: CVDisplayLink?
    private var timer: Timer?
    private var pending = false
    private var lastTick = 0.0
    private var minInterval = 0.0             // 由实际刷新率决定，启动时算
    private let lock = NSLock()

    var onTick: (() -> Void)?

    private(set) var fps: Double = 0
    private var fpsCount = 0
    private var fpsSince = 0.0

    func start() {
        // 默认还是 NSTimer（手感更稳）；CVDisplayLink 留着做 A/B，WG_TICK=displaylink 打开
        guard ProcessInfo.processInfo.environment["WG_TICK"] == "displaylink" else {
            startTimerFallback()
            return
        }
        var newLink: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&newLink) == kCVReturnSuccess, let l = newLink else {
            startTimerFallback()
            return
        }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(l, { _, _, _, _, _, userData -> CVReturn in
            guard let userData else { return kCVReturnSuccess }
            Unmanaged<DisplayTicker>.fromOpaque(userData).takeUnretainedValue().callback()
            return kCVReturnSuccess
        }, ctx)
        CVDisplayLinkStart(l)
        link = l
        // 允许跑到显示器原生刷新率（75/120Hz 屏上比 60 更顺），只挡掉重复回调
        let hz = max(30.0, nominalRate())
        minInterval = 0.5 / hz
        NSLog(String(format: "ticker: CVDisplayLink started, %.0f Hz", hz))
    }

    private func startTimerFallback() {
        let t = Timer(timeInterval: 1.0 / 60.0, target: self, selector: #selector(fromTimer), userInfo: nil, repeats: true)
        t.tolerance = 0
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NSLog("ticker: NSTimer fallback")
    }

    @objc private func fromTimer() { fire() }

    deinit { stop() }

    /// 后台线程回调
    private func callback() {
        let now = CACurrentMediaTime()
        lock.lock()
        let tooSoon = now - lastTick < minInterval || pending
        if !tooSoon { pending = true }
        lock.unlock()
        guard !tooSoon else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.pending = false
            self.lastTick = CACurrentMediaTime()
            self.lock.unlock()
            self.fire()
        }
    }

    private func fire() {
        fpsCount += 1
        let t = CACurrentMediaTime()
        if fpsSince == 0 { fpsSince = t }
        if t - fpsSince >= 1.0 {
            fps = Double(fpsCount) / (t - fpsSince)
            fpsCount = 0
            fpsSince = t
        }
        onTick?()
    }

    func nominalRate() -> Double {
        guard let l = link else { return 0 }
        let period = CVDisplayLinkGetNominalOutputVideoRefreshPeriod(l)
        let t = CVDisplayLinkGetActualOutputVideoRefreshPeriod(l)
        return t > 0 ? 1.0 / t : (period.timeValue > 0 ? Double(period.timeScale) / Double(period.timeValue) : 0)
    }

    func stop() {
        if let l = link { CVDisplayLinkStop(l); link = nil }
        timer?.invalidate()
        timer = nil
    }
}
