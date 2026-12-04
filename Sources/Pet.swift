import AppKit
import CoreGraphics

// MARK: - 窗台花园数据

struct Plant {
    var species: Int = 0
    var stage: Int = 0
    var u: Double = 0.5            // 0..1 横向位置（相对花园条宽度）
    var water: Double = 1.0
    var grow: Double = 0
    var pop: Double = 0
    var wet: Double = 0
    var swayPhase: Double = 0
    var alive: Bool { true }
}

final class GardenState {
    var winID: CGWindowID
    var ownerKey: String = ""

    var width: Double = 0
    var species: Int = 0
    var plants: [Plant] = []
    var graceUntil: Double = 0
    var freshStart = false

    init(winID: CGWindowID) { self.winID = winID }
}

func stableHash(_ s: String) -> Int {
    var h: UInt64 = 1469598103934665603
    for b in s.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
    return Int(h % 1000)
}

// MARK: - 桌宠引擎

final class PetEngine {
    let art = ArtStore.shared
    let petPanel: SpritePanel
    let gardenPanel: SpritePanel
    var bflyPanels: [SpritePanel] = []

    // 停靠
    var target: WinInfo?
    var targetRect: CGRect = .zero
    var edgeY: Double = 0
    var edgeX0: Double = 0
    var edgeX1: Double = 0
    var insidePerch = false
    var nextTargetCheck: Double = 0
    var pinned = false
    var cachedList: [WinInfo] = []
    var cachedAt: Double = -1
    var targetHoldUntil: Double = 0
    var lastStayID: CGWindowID = 0
    var stayUntil: Double = 0

    // 位置
    var x: Double = 1200
    var dir = 1
    var forcedFootY: Double?
    var state = Act.idle
    var frame = 0
    var frameAcc = 0.0

    // 交叉淡化
    var xfPrev: Sprite?
    var xfT = 1.0
    var xfDur = 0.18

    // 拖拽 / 甩
    var dragging = false
    var rotMode = false
    var rotAng = 0.0
    var rotOmega = 0.0
    var rotCx = 0.0
    var rotCy = 0.0
    var rotR = 30.0
    var thrVX = 0.0, thrVY = 0.0
    var ptrVX = 0.0, ptrVY = 0.0
    var pvX = 0.0, pvY = 0.0
    var accX = 0.0, accY = 0.0
    var swirlW = 0.0
    var prevPtrDir = -1e9
    var swingT = 0.0
    var swingFrameA = 0, swingFrameB = 1, swingMix = 0.0
    var swingMirror = false
    var thrown = false
    var bounces = 0
    var thrHome: WinInfo?
    var thrPrevFootY = 0.0
    var dizzyUntil = 0.0
    var lastPtr = CGPoint.zero
    var ptrInit = false
    var ptrSpeed = 0.0
    var prevDown = false
    var prevRight = false
    var pressStarted = false

    // 下落
    var dropFalling = false
    var dropT = 0.0, dropDur = 0.4
    var dropCx0 = 0.0, dropCx1 = 0.0, dropFootY0 = 0.0, dropFootY1 = 0.0

    // 攀爬
    var climbUp = false
    var ledgeUp = false
    var climbT = 0.0, climbDur = 0.5, climbLeap = 0.0
    var climbFootY0 = 0.0, climbFootY1 = 0.0, climbGrabY = 0.0
    var climbLandX = 0.0, climbLedgeY = 0.0, climbX0 = 0.0
    var climbMirror = false, climbWantLeft = true
    var sideX: Double = 0
    var homeWin: WinInfo?
    var goHomeAt = 0.0
    var walkHome = false, walkTray = false
    var trayHomeX = 0.0
    var noWinTries = 0
    var walkLastX = 0.0, walkStillSince = 0.0, walkStuck = false
    var climbReplanAt = 0.0
    var climbStartX = 0.0

    // 互动
    var hovering = false
    var hoverStart = 0.0
    var petKind = 0
    var petUntil = 0.0
    var petHoldUntil = 0.0
    var lastPetAt = 0.0

    // 节拍
    var nextIdleAction = 0.0
    var restUntil = 0.0, sleepUntil = 0.0
    var busy = 0.0
    var lastTick = 0.0
    var paused = false
    var now: Double = 0

    // 花园
    var garden: GardenState?
    /// 花园条在屏幕上的实际位置（窗口上沿，或者没窗口时落在 Dock 上）
    var gardenRect: CGRect = .zero
    var gardenHost: CGWindowID = 0     // 草地挂在哪个窗口上（猫被丢走后也不变）
    var belowDock = false          // 被丢到 Dock 外面的桌面底部
    var belowSince = 0.0
    var wantRide = false
    var climbToDock = false        // 正在往 Dock 顶上爬
    var rideActive = false         // 正被蝴蝶驮着往上升
    var rideT = 0.0
    var rideFromY = 0.0
    var rideToY = 0.0
    var rideX = 0.0
    var gardens: [String: GardenState] = [:]
    var loadedGardens: [String: [PlantSave]] = [:]
    var gardenAlpha: Double = 0
    var gardenImage: CGImage?
    var gardenImgW: Double = 0
    var gardenImgH: Double = 0
    var lastGardenRender: Double = 0
    var job = 0            // 0 无 1 去浇水 2 浇水中 3 去松土 4 松土中
    var jobPlant = -1
    var jobSide = 1
    var waterKind = 0
    var lastWaterKind = -1
    var jobEnd = 0.0
    var particles: [Particle] = []

    // 蝴蝶
    var bflyAlive: [Bool] = [false, false]
    var bflyX = [0.0, 0.0], bflyY = [0.0, 0.0]
    var bflyVX = [0.0, 0.0], bflyVY = [0.0, 0.0]
    var bflyPhase = [0.0, 0.0]
    var bflyKind = [0, 0]
    var bflyNextSpawn = 0.0
    var bgKind = 0            // 0 没抓 1 挥爪 2 扑抱 3 立起 4 跳
    var bgLeft = false
    var bgTarget = 0.0, bgTargetY = 0.0
    var bgUntil = 0.0
    var bgDx = 0.0, bgLift = 0.0
    var catchUntil = 0.0
    var catchX = 0.0, catchY = 0.0

    weak var sandboxWinRef: NSWindow?
    var debugNoWindow = false
    // 眼神
    var gazeX = 0.0
    var gazeY = 0.0

    // 统计
    var caught = 0

    // 测试：脚本化拖动
    var fakePointer: CGPoint?
    var dragScriptStart = 0.0
    var dragScriptActive = false

    func pointer() -> CGPoint { fakePointer ?? Screen.mouse }

    init() {
        petPanel = SpritePanel(backing: ArtStore.shared.backing)
        gardenPanel = SpritePanel(backing: ArtStore.shared.backing)
        petPanel.panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 2)
        gardenPanel.panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        bflyPanels = [SpritePanel(backing: ArtStore.shared.backing), SpritePanel(backing: ArtStore.shared.backing)]
        for p in bflyPanels {
            p.panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
        }
        x = Screen.workArea.midX
        edgeY = Screen.workArea.maxY - 2
        gardenPanel.hide()
    }

    // MARK: - 生命周期

    func start() {
        now = nowSec()
        nextIdleAction = now + 3
        nextTargetCheck = 0
        adoptInitialTarget()
    }

    func adoptInitialTarget() {
        target = frontTargetCached()
        updateEdge()
        if target != nil {
            // 第一次进来：先站到窗台中间，播一段"爬上来"
            x = (edgeX0 + edgeX1) / 2
            enterState(Act.idle)
        } else {
            x = Screen.workArea.maxX - 120
            edgeY = Screen.workArea.maxY - 2
        }
    }

    // MARK: - 主循环

    /// 窗口列表缓存 30ms：既跟得上窗口拖动，又不用每帧都枚举
    func list() -> [WinInfo] {
        if cachedAt > 0, now - cachedAt < 0.001 { return cachedList }
        cachedAt = now
        cachedList = WindowList.snapshot()
        return cachedList
    }

    func findWin(_ id: CGWindowID) -> WinInfo? {
        list().first { $0.id == id }
    }

    func tick() {
        let t0 = nowSec()
        defer {
            let ms = (nowSec() - t0) * 1000
            tickMsSum += ms
            tickMsMax = max(tickMsMax, ms)
            tickCount += 1
        }
        let t = nowSec()
        cachedAt = -1          // 每帧重新枚举一次，猫才跟得上窗口
        var dt = t - lastTick
        lastTick = t
        now = t
        if lastTick == 0 || dt <= 0 || dt > 0.5 { dt = 1.0 / 60.0 }
        dt = clamp(dt, 0.001, 0.2)
        dtMin = min(dtMin, dt)
        dtMax = max(dtMax, dt)
        ticksSincePrint += 1

        if xfT < 1 { xfT = min(1, xfT + dt / xfDur) }

        guard !paused else {
            petPanel.hide()
            gardenPanel.hide()
            bflyPanels.forEach { $0.hide() }
            return
        }

        pollTarget(dt)
        followTarget()
        pollCursor(dt)
        handleDrag(dt)
        advanceFrames(dt)

        if !dragging && !dropFalling && !climbUp && !ledgeUp && !thrown && !rideActive {
            handleHover(dt)
            handleIdle(dt)
            handleWalk(dt)
            handleGoHome(dt)
            handleJob(dt)
            handleButterfly(dt)
        } else if thrown {
            handleThrown(dt)
        }

        if rideActive { handleRide(dt) }
        if climbUp { handleClimb(dt) }
        if ledgeUp { handleLedge(dt) }
        if dropFalling { handleDrop(dt) }

        updateGaze(dt)
        updateGarden(dt)
        updateParticles(dt)
        render()
        renderButterflies()
        if dragScriptActive {
            let k = now - dragScriptStart
            let a = k * 7.0
            fakePointer = CGPoint(x: rotCx + cos(a) * 55, y: rotCy + sin(a) * 55)
            if k > 1.3 {
                dragScriptActive = false
                dragging = false
                endDrag(at: fakePointer ?? Screen.mouse)
                fakePointer = nil
            }
        }
        debugTick(t)
        handleDebugCommands()
    }

    // MARK: - 目标窗口

    func pollTarget(_ dt: Double) {
        guard !pinned, now >= nextTargetCheck, now >= targetHoldUntil, !walkHome, !climbUp, !ledgeUp, !dragging, !thrown else { return }
        nextTargetCheck = now + 0.4

        // 目标窗口还活着吗
        if let t = target {
            if let fresh = findWin(t.id), fresh.bounds.width >= 200, fresh.bounds.height >= 60, WindowList.isValidTarget(fresh) {
                target = fresh
            } else {
                target = nil
                garden = nil
                if !dropFalling && !climbUp && !ledgeUp { startFallFromLedge() }
                if !dropFalling && !climbUp && !ledgeUp { edgeY = Screen.workArea.maxY - 2 }
            }
        }

        let front = frontTargetCached()
        if let f = front {
            if target == nil {
                if f.id != lastStayID || now > stayUntil {
                    target = f
                    cancelErrands()
                    updateEdge()
                    x = (edgeX0 + edgeX1) / 2
                    xfPrev = currentSprite().0
                    xfT = 0
                    enterState(Act.idle)
                } else {
                    updateEdge()
                }
            } else if target!.id != f.id {
                target = f
                cancelErrands()
                updateEdge()
                if !dropFalling && state != Act.drop {
                    x = (edgeX0 + edgeX1) / 2
                    xfPrev = currentSprite().0
                    xfT = 0
                    enterState(Act.idle)
                }
            } else {
                updateEdge()
            }
        } else if target == nil {
            updateEdge()
        }
    }

    /// 窗口被拖动/缩放时每帧跟着走
    func followTarget() {
        guard target != nil, !climbUp, !ledgeUp, !walkHome, !dragging, !dropFalling, !thrown else { return }
        updateEdge()
    }

    /// 计算停靠线
    func updateEdge() {
        let catH = catHeight()
        if let t = target, let fresh = findWin(t.id), fresh.bounds.width >= 120 {
            targetRect = fresh.bounds
            let wanted = Double(fresh.bounds.minY)
            let lowestTop = Double(Screen.menuBarHeight) + catH + 2      // 头顶不压菜单栏
            edgeY = max(wanted, lowestTop)
            insidePerch = edgeY > wanted + 0.5
            // macOS 的红绿灯在左上角，猫别踩上去
            let lights = min(90.0, fresh.bounds.width * 0.25)
            edgeX0 = fresh.bounds.minX + lights
            edgeX1 = fresh.bounds.maxX - 26
            if edgeX1 < edgeX0 + 40 {
                edgeX0 = fresh.bounds.minX + 10
                edgeX1 = fresh.bounds.maxX - 10
            }
            let s = Screen.rect(containing: fresh.bounds)
            edgeX0 = max(edgeX0, s.minX + 6)
            edgeX1 = min(edgeX1, s.maxX - 6)
            if edgeX1 < edgeX0 { edgeX1 = edgeX0 }
            x = clamp(x, edgeX0, edgeX1)
        } else {
            let wa = Screen.workArea
            let s = Screen.screenRect
            targetRect = wa
            insidePerch = false
            edgeY = belowDock ? Double(s.maxY) - 2 : Double(wa.maxY) - 2
            if let bar = dockBarRect() {
                edgeX0 = Double(bar.minX) + 46
                edgeX1 = Double(bar.maxX) - 46
            } else {
                edgeX0 = wa.minX + 60
                edgeX1 = wa.maxX - 60
            }
            if belowDock {                                  // 在 Dock 下面的桌面边沿：整屏都能走
                edgeX0 = Double(s.minX) + 40
                edgeX1 = Double(s.maxX) - 40
            }
            x = clamp(x, edgeX0, edgeX1)
        }
    }

    func frontTargetCached() -> WinInfo? {
        let l = list()
        if WindowList.sandboxID != 0 { return l.first { $0.id == WindowList.sandboxID } }
        return l.first { WindowList.isValidTarget($0) }
    }

    func underPoint(_ p: CGPoint) -> WinInfo? {
        list().first { WindowList.isValidTarget($0) && $0.bounds.contains(p) }
    }

    func edgeBelow(_ p: CGPoint) -> WinInfo? {
        for w in list() where WindowList.isValidTarget(w) {
            let b = w.bounds
            if b.minY >= p.y && p.x >= b.minX - 40 && p.x <= b.maxX + 40 { return w }
        }
        return nil
    }

    func atColumn(_ x: CGFloat, topY: Double) -> WinInfo? {
        let valid = list().filter { WindowList.isValidTarget($0) }
        if let w = valid.first(where: { $0.bounds.minX - 20 <= x && x <= $0.bounds.maxX + 20 && $0.bounds.minY <= topY + 40 }) {
            return w
        }
        return valid.min { a, b in
            let da = min(abs(a.bounds.minX - x), abs(a.bounds.maxX - x))
            let db = min(abs(b.bounds.minX - x), abs(b.bounds.maxX - x))
            return da < db
        }
    }

    /// Dock 那条圆角栏的矩形（屏幕坐标）。宽度公开 API 拿不到，按设置的比例、居中估。
    func dockBarRect() -> CGRect? {
        guard target == nil else { return nil }
        let s = Screen.screenRect
        let wa = Screen.workArea
        let dockH = Double(s.maxY) - Double(wa.maxY)
        guard dockH > 8 else { return nil }                    // Dock 贴着屏幕底/自动隐藏：没有"边"可爬
        let bedW = Double(s.width) * art.dockBed
        return CGRect(x: Double(s.midX) - bedW / 2, y: Double(wa.maxY), width: bedW, height: dockH)
    }

    func dockTopY() -> Double { Screen.workArea.maxY - 2 }

    /// 某个窗口的停靠线（脚底 y）
    func perchY(for win: WinInfo) -> Double {
        let wanted = Double(win.bounds.minY)
        let lowestTop = Double(Screen.menuBarHeight) + catHeight() + 2
        return max(wanted, lowestTop)
    }

    func catHeight() -> Double {
        let f = art.actions[Act.idle].first
        return Double(f?.pointSize.height ?? 59)
    }

    func catWidth() -> Double {
        let f = art.actions[Act.idle].first
        return Double(f?.pointSize.width ?? 56)
    }

    // MARK: - 光标 / 拖拽

    func pollCursor(_ dt: Double) {
        let p = pointer()
        if !ptrInit {
            ptrInit = true
            lastPtr = p
            ptrVX = 0; ptrVY = 0
            return
        }
        let sdt = max(dt, 0.001)
        let dvx = (p.x - lastPtr.x) / sdt
        let dvy = (p.y - lastPtr.y) / sdt
        let d = hypot(p.x - lastPtr.x, p.y - lastPtr.y)
        ptrSpeed = ptrSpeed * 0.7 + (d / sdt) * 0.3
        ptrSpeed = min(ptrSpeed, 2400)
        let kv = 1 - exp(-sdt / 0.055)
        ptrVX += (dvx - ptrVX) * kv
        ptrVY += (dvy - ptrVY) * kv
        let vv = hypot(ptrVX, ptrVY)
        if vv > 1500 { ptrVX *= 1500 / vv; ptrVY *= 1500 / vv }
        lastPtr = p

        let buttons = NSEvent.pressedMouseButtons
        let down = (buttons & 1) != 0
        let right = (buttons & 2) != 0

        if down && !prevDown && !dragging {
            if cursorOnCat(p) {
                beginDrag(at: p)
            }
        }
        if right && !prevRight && !dragging {
            if cursorOnCat(p) {
                NotificationCenter.default.post(name: .wgTogglePanel, object: nil)
            } else if let hit = plantHitTest(p) {
                NotificationCenter.default.post(name: .wgPlantMenu, object: ["index": hit, "point": p])
            }
        }
        prevDown = down
        prevRight = right
    }

    func beginDrag(at p: CGPoint) {
        dragging = true
        dropFalling = false
        thrown = false
        rotAng = 0; rotOmega = 0
        rotMode = true
        pvX = ptrVX; pvY = ptrVY
        accX = 0; accY = 0
        swirlW = 0
        prevPtrDir = -1e9
        walkHome = false
        walkTray = false
        job = 0
        enterState(Act.swing)
        petKind = 0
    }

    func handleDrag(_ dt: Double) {
        guard dragging else { return }
        let p = pointer()
        let sdt = max(dt, 0.001)
        state = Act.swing

        var r = 0.52 * Double(currentSprite().0.pointSize.height)
        r = max(24, r)
        rotR = r

        let axr = clamp((ptrVX - pvX) / sdt, -1500, 1500)
        let ayr = clamp((ptrVY - pvY) / sdt, -1500, 1500)
        pvX = ptrVX; pvY = ptrVY
        let ka = 1 - exp(-sdt / 0.040)
        accX += (axr - accX) * ka
        accY += (ayr - accY) * ka

        let spd = hypot(ptrVX, ptrVY)
        let dirA = atan2(ptrVY, ptrVX)
        var ddir = 0.0
        if prevPtrDir > -1e8 && spd > 240 {
            var d = dirA - prevPtrDir
            while d > .pi { d -= 2 * .pi }
            while d < -.pi { d += 2 * .pi }
            ddir = d / sdt
        }
        prevPtrDir = spd > 240 ? dirA : -1e9
        let kw = 1 - exp(-sdt / 0.045)
        swirlW += (ddir - swirlW) * kw
        swirlW = clamp(swirlW, -22, 22)

        let acc = -(2400.0 / r) * sin(rotAng) + (accX * cos(rotAng) + accY * sin(rotAng)) / r
        rotOmega += acc * sdt
        rotOmega *= exp(-sdt * 1.55)
        rotOmega = clamp(rotOmega, -14, 14)
        rotAng += (rotOmega + swirlW) * sdt
        if rotAng > 6 { rotAng -= 2 * .pi }
        if rotAng < -6 { rotAng += 2 * .pi }

        rotMode = true
        rotCx = p.x - sin(rotAng) * r
        rotCy = p.y + cos(rotAng) * r
        x = p.x

        // 姿势档位
        let ct = cos(rotAng), st = sin(rotAng)
        let lv = (ptrVX * ct + ptrVY * st) - rotR * (rotOmega + swirlW)
        var tK = min(1.0, abs(lv) / 800.0)
        tK = tK * tK * (3 - 2 * tK)
        swingT = tK
        swingMirror = lv < 0
        let n = max(2, art.actions[Act.swing].count)
        let fpos = tK * Double(n - 1)
        var a0 = Int(fpos)
        if a0 > n - 2 { a0 = n - 2 }
        swingFrameA = a0
        swingFrameB = a0 + 1
        swingMix = fpos - Double(a0)
        frame = swingMix > 0.5 ? swingFrameB : swingFrameA

        if !(NSEvent.pressedMouseButtons & 1 != 0) {
            endDrag(at: p)
        }
    }

    func endDrag(at p: CGPoint) {
        dragging = false
        let r = rotR
        var vx = ptrVX - r * cos(rotAng) * rotOmega
        var vy = ptrVY - r * sin(rotAng) * rotOmega
        var sp = hypot(vx, vy)
        if sp > 1800 { vx *= 1800 / sp; vy *= 1800 / sp; sp = 1800 }

        if sp < 240 {
            // 轻轻放下：落到下面最近的窗沿
            rotMode = false
            rotAng = 0; rotOmega = 0
            let rc = positionOf(sprite: currentSprite().0)
            dropCx0 = rc.midX
            dropFootY0 = rc.maxY
            var landWin: WinInfo?
            var landTop: Double = 0
            if let w = underPoint(p) {
                landWin = w; landTop = perchY(for: w)
            } else if let w = edgeBelow(p) {
                landWin = w; landTop = perchY(for: w)
            }
            if let lw = landWin {
                target = lw
                updateEdge()
                edgeY = landTop
                if dropFootY0 > landTop + 120 { dropFootY0 = landTop - 12 }
            } else {
                landOnDesktop(atX: x)
            }
            x = clamp(x, edgeX0, edgeX1)
            dropCx1 = x
            dropFootY1 = edgeY
            dropT = 0
            let dist = abs(dropFootY1 - dropFootY0)
            dropDur = clamp(sqrt(2 * dist / 9000.0), 0.18, 0.62)
            enterState(Act.fall)
            dropFalling = true
            targetHoldUntil = now + 2.5
            goHomeAt = 0
            walkHome = false
            climbUp = false
            walkTray = false
            lastStayID = frontTargetCached()?.id ?? 0
            stayUntil = now + 3.0
        } else {
            // 甩出去
            thrVX = vx * 1.06
            thrVY = vy * 1.06
            thrown = true
            bounces = 0
            thrHome = target
            thrPrevFootY = edgeY
            rotMode = true
            dropFalling = false
            target = nil
            targetHoldUntil = now + 2.5
            goHomeAt = 0
            walkHome = false
            climbUp = false
            enterState(Act.flung)
        }
        petHoldUntil = now + 0.6
    }

    // MARK: - 甩飞 / 下落

    func handleThrown(_ dt: Double) {
        rotCy += thrVY * dt
        rotCx += thrVX * dt
        thrVY += 2400 * dt
        rotOmega *= exp(-dt * 0.8)
        rotAng += rotOmega * dt

        let footY = rotCy + Double(currentSprite().0.pointSize.height) / 2
        let s = Screen.screenRect

        // 撞左右屏边
        if rotCx < s.minX + 20 { rotCx = s.minX + 20; thrVX = abs(thrVX) * 0.6 }
        if rotCx > s.maxX - 20 { rotCx = s.maxX - 20; thrVX = -abs(thrVX) * 0.6 }

        // 自己那个窗口的顶沿能接住它
        if let hw = thrHome, let fresh = findWin(hw.id), WindowList.isValidTarget(fresh) {
            let top = perchY(for: fresh)
            if thrPrevFootY <= top && footY >= top && thrVY > 0 {
                land(at: fresh, footY: top)
                return
            }
        }

        // 落地：在草地上就停在 Dock 上沿，丢在草地外面就掉到屏幕最底
        var floor = Screen.workArea.maxY - 2
        if let bar = dockBarRect(), !(Double(bar.minX) - 6 <= Double(rotCx) && Double(rotCx) <= Double(bar.maxX) + 6) {
            floor = Screen.screenRect.maxY - 2
        }
        if footY >= floor {
            if bounces < 2 && abs(thrVY) > 260 {
                bounces += 1
                rotCy = floor - Double(currentSprite().0.pointSize.height) / 2 - 1
                thrVY = -abs(thrVY) * 0.42
                thrVX *= 0.72
                rotOmega *= -0.5
            } else {
                thrown = false
                rotMode = false
                rotAng = 0; rotOmega = 0
                x = rotCx
                landOnDesktop(atX: rotCx)
                enterState(Act.land)
                dizzyUntil = now + 1.9
                dropFalling = true
                dropCx0 = x; dropCx1 = x
                dropFootY0 = edgeY; dropFootY1 = edgeY
                dropT = 0; dropDur = 0.001
                goHomeAt = now + 2.4
                lastStayID = frontTargetCached()?.id ?? 0
                stayUntil = now + 3.0
            }
        }
        thrPrevFootY = footY
    }

    func land(at win: WinInfo, footY: Double) {
        thrown = false
        rotMode = false
        rotAng = 0; rotOmega = 0
        target = win
        updateEdge()
        edgeY = footY
        x = clamp(rotCx, edgeX0, edgeX1)
        enterState(Act.land)
        dizzyUntil = now + 1.2
        targetHoldUntil = now + 2.0
        goHomeAt = 0
    }

    /// 没有窗口可落：落在 Dock 草地上；丢到草地之外的桌面就落到屏幕最底（等会儿从 Dock 边上爬回来）
    func landOnDesktop(atX px: Double) {
        target = nil
        climbToDock = false
        if let bar = dockBarRect(), Double(bar.minX) - 6 <= px, px <= Double(bar.maxX) + 6 {
            belowDock = false
            edgeY = Double(bar.minY) - 2
            edgeX0 = Double(bar.minX) + 46
            edgeX1 = Double(bar.maxX) - 46
        } else if dockBarRect() != nil {
            belowDock = true
            belowSince = now
            wantRide = Int.random(in: 0..<100) < 30
            edgeY = Double(Screen.screenRect.maxY) - 2
            edgeX0 = Double(Screen.screenRect.minX) + 40
            edgeX1 = Double(Screen.screenRect.maxX) - 40
        } else {
            belowDock = false
            edgeY = Screen.workArea.maxY - 2
            edgeX0 = Screen.workArea.minX + 40
            edgeX1 = Screen.workArea.maxX - 40
        }
        x = clamp(px, edgeX0, edgeX1)
    }

    func startFallFromLedge() {
        guard !dropFalling, !dragging, !rotMode else { return }
        let from = edgeY
        let floor = Screen.workArea.maxY - 2
        guard floor - from > 40 else { return }
        dropCx0 = x; dropCx1 = x
        dropFootY0 = from; dropFootY1 = floor
        dropT = 0
        dropDur = clamp(sqrt(2 * abs(floor - from) / 9000.0), 0.22, 0.75)
        enterState(Act.fall)
        dropFalling = true
        landOnDesktop(atX: x)
        goHomeAt = now + 1.6
        lastStayID = frontTargetCached()?.id ?? 0
        stayUntil = now + 3.0
    }

    func handleDrop(_ dt: Double) {
        dropT += dt
        let p = min(1.0, dropT / max(0.001, dropDur))
        let e = p * p
        forcedFootY = dropFootY0 + (dropFootY1 - dropFootY0) * e
        x = dropCx0 + (dropCx1 - dropCx0) * p
        if p >= 1 {
            dropFalling = false
            forcedFootY = nil
            enterState(Act.land)
            if target == nil {
                goHomeAt = now + 1.8
                lastStayID = 0
            }
        }
    }

    // MARK: - 攀爬

    func beginGoHome(to win: WinInfo) {
        homeWin = win
        let c = win.bounds
        let wantLeft = x < c.midX
        var left = wantLeft
        guard let side = planClimbSide(win, wantLeft: wantLeft, left: &left) else { return }
        sideX = side
        climbWantLeft = left
        climbMirror = !left
        walkHome = true
        goHomeAt = 0
        climbReplanAt = now + 0.2
        walkLastX = x
        walkStillSince = 0
        walkStuck = false
        job = 0
    }

    func planClimbSide(_ win: WinInfo, wantLeft: Bool, left: inout Bool) -> Double? {
        let r = win.bounds
        let ww = max(0.0, Double(art.actions[Act.wall].first?.pointSize.width ?? 64))
        let s = Screen.rect(containing: r)
        var l = wantLeft
        let roomL = r.minX - ww - 3 >= s.minX
        let roomR = r.maxX + ww + 3 <= s.maxX
        if l && !roomL && roomR { l = false }
        else if !l && !roomR && roomL { l = true }
        else if !roomL && !roomR { l = (r.minX - s.minX) > (s.maxX - r.maxX) }
        left = l
        let gripIn = max(2, min(ww - 2, ww * 0.085))
        let off = l ? (ww - gripIn) : gripIn
        let pawX = l ? Double(r.minX) - 1 : Double(r.maxX) + 1
        var sx = pawX - off + ww / 2
        sx = clamp(sx, s.minX + 3 + ww / 2, s.maxX - 3 - ww / 2)
        return sx
    }

    func handleGoHome(_ dt: Double) {
        guard !debugNoWindow else { return }
        guard !rideActive else { return }
        guard target == nil, !dragging, !dropFalling, !climbUp, !ledgeUp else { return }

        // —— 被丢到 Dock 外面的桌面底边 ——
        if belowDock {
            guard let bar = dockBarRect() else { belowDock = false; return }
            if !walkHome {
                if now - belowSince < 0.9 { return }          // 先愣一下
                if wantRide {                                  // 这一趟让蝴蝶驮上去
                    wantRide = false
                    startButterflyRide(toY: Double(bar.minY) - 2)
                    return
                }
                let barWin = WinInfo(id: 0, pid: 0, owner: "__dock__", bounds: bar, alpha: 1, layer: 0)
                var left = x < bar.midX
                guard let side = planClimbSide(barWin, wantLeft: left, left: &left) else { return }
                sideX = side
                climbWantLeft = left
                climbMirror = !left
                homeWin = barWin
                climbToDock = true
                walkHome = true
                walkLastX = x
                walkStillSince = 0
                walkStuck = false
            }
        }

        if goHomeAt > 0 && now >= goHomeAt {
            goHomeAt = 0
            if let w = atColumn(x, topY: edgeY) {
                beginGoHome(to: w)
            } else {
                noWinTries += 1
                if noWinTries >= 2 {
                    walkTray = true
                    trayHomeX = Screen.workArea.maxX - 90
                    noWinTries = 0
                } else {
                    goHomeAt = now + 1.0
                }
            }
        }

        if walkTray {
            let d = trayHomeX - x
            if abs(d) > 10 {
                if state != Act.crawl { enterState(Act.crawl) }
                dir = d > 0 ? 1 : -1
            } else {
                walkTray = false
                enterState(Act.idle)
                goHomeAt = now + 2.0
            }
            return
        }

        if walkHome, let hw = homeWin {
            if now >= climbReplanAt {
                climbReplanAt = now + 0.2
                if let freshWin = findWin(hw.id) {
                    homeWin = freshWin
                    var l = climbWantLeft
                    if let fresh = planClimbSide(freshWin, wantLeft: climbWantLeft, left: &l) {
                        sideX = sideX + (fresh - sideX) * 0.4
                        if l != climbWantLeft { climbWantLeft = l; climbMirror = !l }
                    }
                }
            }
            // 卡住兜底
            if hovering {
                walkStillSince = 0; walkStuck = false
            } else if abs(x - walkLastX) < 0.6 {
                if walkStillSince == 0 { walkStillSince = now }
                else if now - walkStillSince > 1.8 { walkStuck = true }
            } else {
                walkStillSince = 0; walkStuck = false
            }
            walkLastX = x

            let d = sideX - x
            let arrived = abs(d) <= 3 || (d > 0 && x >= edgeX1 + 26) || (d < 0 && x <= edgeX0 - 26) || walkStuck
            if !arrived {
                if state != Act.crawl { enterState(Act.crawl) }
                dir = d > 0 ? 1 : -1
                x += Double(dir) * 105 * dt          // 回窗是小跑
                x = clamp(x, edgeX0 - 30, edgeX1 + 30)
            } else {
                startClimbing()
            }
        }
    }

    func startClimbing() {
        guard let hw = homeWin else { return }
        walkHome = false
        climbUp = true
        climbT = 0
        climbFootY0 = edgeY
        let r = hw.bounds
        let wallH = Double(art.actions[Act.wall].first?.pointSize.height ?? 120)
        // 抓到窗口上沿时，爪子位置对应的脚底 y
        climbFootY1 = r.minY + wallH * 0.10
        climbGrabY = min(r.maxY, climbFootY0)
        climbLeap = (climbFootY0 - climbGrabY) > 18 ? 0.58 : 0
        let dy = abs(climbFootY1 - climbGrabY)
        climbDur = 0.55 + dy / 150.0
        climbMirror = !climbWantLeft
        let inset = 26.0
        climbLandX = climbWantLeft ? Double(r.minX) + inset : Double(r.maxX) - inset
        climbLedgeY = Double(r.minY)
        climbStartX = x
        if !walkStuck { x = sideX }
        walkStuck = false
        walkStillSince = 0
        enterState(climbLeap > 0 ? Act.leap : Act.wall)
        frame = 0
        frameAcc = 0
    }

    func handleClimb(_ dt: Double) {
        guard let hw = homeWin else { climbUp = false; return }
        if now >= climbReplanAt {
            climbReplanAt = now + 0.2
            if let fresh = findWin(hw.id), WindowList.isValidTarget(fresh) {
                homeWin = fresh
                var l = climbWantLeft
                if let side = planClimbSide(fresh, wantLeft: climbWantLeft, left: &l) {
                    if l != climbWantLeft { climbWantLeft = l; climbMirror = !l }
                    sideX += (side - sideX) * 0.4
                }
                let r = fresh.bounds
                let wallH = Double(art.actions[Act.wall].first?.pointSize.height ?? 120)
                climbFootY1 = r.minY + wallH * 0.10
                climbGrabY = min(r.maxY, climbFootY0)
                climbLedgeY = Double(r.minY)
                climbLandX = climbWantLeft ? Double(r.minX) + 26 : Double(r.maxX) - 26
            }
        }
        climbT += dt
        let leaping = climbT < climbLeap
        if leaping {
            let t0 = 0.12
            var u = climbT < t0 ? 0 : (climbT - t0) / max(0.05, climbLeap - t0)
            u = clamp(u, 0, 1)
            let e = 1 - pow(1 - u, 3)
            forcedFootY = climbFootY0 + (climbGrabY - climbFootY0) * e
            x = sideX
        } else {
            if state != Act.wall { enterState(Act.wall) }
            let ct = climbT - climbLeap
            let p = clamp(climbDur > 0 ? ct / climbDur : 1, 0, 1)
            let foot = climbGrabY + (climbFootY1 - climbGrabY) * p
            let nf = max(1, art.actions[Act.wall].count)
            let fph = (Double(frame) + frameAcc / kDefs[Act.wall].frameMs) / Double(nf)
            let bob = 3.0 * sin(2 * .pi * fph * 2)
            forcedFootY = foot + bob
            x = sideX
            if p >= 1 {
                climbUp = false
                ledgeUp = true
                climbT = 0
                ledgeT = 0
                ledgeDur = 0.92
                ledgeX0 = x
                let ledgeH = Double(art.actions[Act.ledge].first?.pointSize.height ?? 70)
                ledgeHgt = ledgeH
                xfPrev = currentSprite().0
                xfT = 0
                enterState(Act.ledge)
            }
        }
    }

    var ledgeT = 0.0
    var ledgeDur = 0.92
    var ledgeX0 = 0.0
    var ledgeHgt = 70.0

    func handleLedge(_ dt: Double) {
        ledgeT += dt
        let t = clamp(ledgeT / ledgeDur, 0, 1)
        // 挂住那帧爪子在上、身子垂下；蹲好那帧脚踩在沿上
        let drop: Double = 0.72 * pow(1 - t, 2) + 0.01
        forcedFootY = climbLedgeY + ledgeHgt * drop
        var xt = (t - 0.30) / 0.70
        xt = clamp(xt, 0, 1)
        xt = xt * xt * (3 - 2 * xt)
        x = ledgeX0 + (climbLandX - ledgeX0) * xt
        if t >= 1 {
            ledgeUp = false
            forcedFootY = nil
            if climbToDock {
                climbToDock = false
                belowDock = false
                target = nil
                homeWin = nil
                edgeY = dockTopY()
                updateEdge()
                x = clamp(climbLandX, edgeX0, edgeX1)
            } else if let hw = homeWin {
                target = hw
                homeWin = nil
                updateEdge()
                x = clamp(climbLandX, edgeX0, edgeX1)
            }
            xfPrev = currentSprite().0
            xfT = 0
            enterState(Act.idle)
            targetHoldUntil = now + 1.2
        }
    }

    // MARK: - 待机 / 走路

    func handleHover(_ dt: Double) {
        guard !dragging, !dropFalling, !climbUp, !ledgeUp, !thrown, now >= petHoldUntil else {
            hovering = false
            return
        }
        let p = Screen.mouse
        let inside = hovering ? cursorInCatBox(p, pad: 22) : cursorOnCat(p)
        if inside {
            if !hovering {
                hovering = true
                hoverStart = now
            }
            // 定住
            if now - hoverStart > 0.35 {
                if petKind == 0 || now > petUntil {
                    let kind = (petKind == 1) ? 2 : 1
                    petKind = kind
                    petUntil = now + 1.2 + Double.random(in: 0...1.3)
                    lastPetAt = now
                    enterState(kind == 1 ? Act.pet1 : Act.pet2)
                }
            }
        } else {
            if hovering {
                hovering = false
                if petKind != 0 {
                    petKind = 0
                    if state == Act.pet1 || state == Act.pet2 { enterState(Act.idle) }
                }
            }
        }
        if hovering { busy = max(0, busy - dt * 0.4) }
    }

    func handleIdle(_ dt: Double) {
        if job != 0 { return }
        if hovering || petKind != 0 { return }
        if walkTray || walkHome { return }
        if state == Act.rest && now >= restUntil { enterState(Act.idle); nextIdleAction = now + 3 }
        if state == Act.sleep && now >= sleepUntil { enterState(Act.idle); nextIdleAction = now + 3 }
        if state == Act.idle && now > nextIdleAction { chooseIdleAction() }
        if state == Act.crawl { /* 走动在 handleWalk 里 */ }
    }

    func chooseIdleAction() {
        if state == Act.rest { nextIdleAction = now + 4 + Double.random(in: 0...5); return }
        if state == Act.sleep { nextIdleAction = now + 3 + Double.random(in: 0...3); return }

        if busy > 38 {
            busy = 0
            enterState(Act.sleep)
            sleepUntil = now + 9 + Double.random(in: 0...11)
            nextIdleAction = sleepUntil + 2
            return
        }
        let r = Int.random(in: 0..<100)
        if r < 44 {
            enterState(Act.crawl)
            nextIdleAction = now + 5 + Double.random(in: 0...6)
        } else if r < 60 {
            if startTendJob() { nextIdleAction = now + 6.5 + Double.random(in: 0...4) }
            else { enterState(Act.idle); nextIdleAction = now + 3 }
        } else if r < 70 {
            enterState(Act.water)
            nextIdleAction = now + 5 + Double.random(in: 0...6)
        } else if r < 84 {
            enterState(Act.rest)
            restUntil = now + 5 + Double.random(in: 0...7)
            nextIdleAction = restUntil + 3
        } else {
            enterState(Act.idle)
            nextIdleAction = now + 5 + Double.random(in: 0...6)
        }
    }

    func handleWalk(_ dt: Double) {
        guard state == Act.crawl, !walkHome, !walkTray, job == 0 else { return }
        let mul = 1.0
        x += Double(dir) * 62.0 * mul * dt
        if x >= edgeX1 { x = edgeX1; dir = -1 }
        if x <= edgeX0 { x = edgeX0; dir = 1 }
    }

    func advanceFrames(_ dt: Double) {
        if dragging { return }
        let def = kDefs[state]
        frameAcc += dt * 1000
        let fr = def.frameMs
        while frameAcc >= fr {
            frameAcc -= fr
            if frame < def.frames - 1 { frame += 1 }
            else if def.loop { frame = 0 }
            else if thrown || rotMode { /* 停在末帧 */ }
            else {
                if job == 2 || job == 4 { finishJob() }
                enterState(Act.idle)
                break
            }
        }
    }

    func enterState(_ s: Int) {
        if state == s && frame == 0 { return }
        if [Act.wall, Act.ledge, Act.land, Act.leap].contains(s) && state != s {
            let sameFamily = [Act.wall, Act.ledge, Act.leap].contains(state)
            if sameFamily {
                xfPrev = currentSprite().0
                xfT = 0
            } else {
                xfPrev = nil
                xfT = 1
            }
        }
        state = s
        frame = 0
        frameAcc = 0
    }

    // MARK: - 花园

    func ensureGarden(for win: WinInfo) -> GardenState? {
        let key = win.owner
        guard !key.isEmpty else { return nil }
        if let g = gardens[key], g.width > 0 {
            g.winID = win.id
            garden = g
            return g
        }
        let g = GardenState(winID: win.id)
        g.ownerKey = key
        g.species = stableHash(key) % 8
        g.width = Double(gardenRect.width)
        gardens[key] = g
        garden = g
        if let saved = loadedGardens[key], saved.count >= 2 {
            restore(g, from: saved)
        } else {
            layoutGarden(g)
            g.graceUntil = now + 6
        }
        return g
    }

    func restore(_ g: GardenState, from saved: [PlantSave]) {
        g.plants = saved.map { s in
            var p = Plant()
            p.u = clamp(s.u, 0.03, 0.97)
            p.species = clamp(s.sp, 0, 7)
            p.stage = clamp(s.st, 0, 2)
            p.water = clamp(s.water, 0, 1)
            p.grow = Double.random(in: 0...0.4)
            p.swayPhase = Double.random(in: 0...6)
            return p
        }
        g.width = Double(gardenRect.width)
    }

    func gardenSnapshot() -> [String: [PlantSave]] {
        var out: [String: [PlantSave]] = [:]
        for (k, g) in gardens where !g.plants.isEmpty {
            out[k] = g.plants.map { PlantSave(u: $0.u, sp: $0.species, st: $0.stage, water: $0.water) }
        }
        return out
    }

    func setSpecies(index: Int, species: Int) {
        guard let g = garden, !g.plants.isEmpty else { return }
        let sp = clamp(species, 0, 7)
        if index >= 0, index < g.plants.count {
            g.plants[index].species = sp
            g.plants[index].pop = 0.9
        } else {
            // 空地新种：找一个不挤的位置
            var u = Double.random(in: 0.08...0.92)
            if let t = target { u = clamp((pointer().x - Double(t.bounds.minX)) / Double(t.bounds.width), 0.05, 0.95) }
            if g.plants.count < 12 {
                var p = Plant()
                p.u = u
                p.species = sp
                p.stage = 0
                p.water = 1.0
                p.pop = 1.0
                p.swayPhase = Double.random(in: 0...6)
                g.plants.append(p)
                g.plants.sort { $0.u < $1.u }
            }
        }
    }

    func removePlant(index: Int) {
        guard let g = garden, index >= 0, index < g.plants.count else { return }
        g.plants.remove(at: index)
    }

    func layoutGarden(_ g: GardenState) {
        let w = max(200.0, Double(gardenRect.width))
        let count = max(2, min(8, Int(w / 130)))
        if g.plants.count == count { return }
        var plants: [Plant] = []
        let startStage = [2, 1, 0, 1, 2, 0]
        for i in 0..<count {
            var p = Plant()
            p.u = (Double(i) + 1.0) / (Double(count) + 1.0) + Double.random(in: -0.02...0.02)
            p.u = clamp(p.u, 0.04, 0.96)
            p.species = (i == 0) ? g.species : ((Int.random(in: 0..<100) < 62) ? g.species : Int.random(in: 0..<8))
            p.stage = startStage[i % 6]
            p.water = 1.0
            p.grow = Double.random(in: 0...0.45)
            p.pop = 0.75
            p.swayPhase = Double(i) * 1.7
            plants.append(p)
        }
        g.plants = plants
    }

    func plantWorldX(_ g: GardenState, _ i: Int) -> Double {
        return Double(gardenRect.minX) + g.plants[i].u * Double(gardenRect.width)
    }

    func gardenHeight() -> Double {
        max(30, 30 * art.plantMul * 1.15 + 12)
    }

    func updateGarden(_ dt: Double) {
        // 草地只跟着"软件窗口"：猫被丢到桌面 / Dock 上时，草地留在原窗口不动
        var host: WinInfo?
        if let t = target, let fresh = findWin(t.id), WindowList.isValidTarget(fresh) {
            gardenHost = t.id
            host = fresh
        } else if gardenHost != 0, let fresh = findWin(gardenHost), WindowList.isValidTarget(fresh) {
            host = fresh
        }
        guard let hw = host else {
            gardenAlpha = max(0, gardenAlpha - dt * 5)
            if gardenAlpha <= 0 { gardenPanel.hide() }
            return
        }
        // 贴着菜单栏的窗口（猫站窗口内沿）不长草，免得在人家工具栏上横一条
        let baseline = perchY(for: hw)
        guard baseline <= Double(hw.bounds.minY) + 0.5 else {
            gardenAlpha = max(0, gardenAlpha - dt * 6)
            if gardenAlpha <= 0 { gardenPanel.hide() }
            return
        }

        let gh = gardenHeight()
        let rect = CGRect(x: hw.bounds.minX, y: baseline - gh, width: hw.bounds.width, height: gh)
        if abs(rect.width - gardenRect.width) > 0.5 || abs(rect.minX - gardenRect.minX) > 0.5 {
            gardenImage = nil            // 换了窗口/窗口改了宽度：花槽要重画
        }
        gardenRect = rect

        guard let g = ensureGarden(for: hw) else { return }
        if abs(g.width - Double(gardenRect.width)) > 6 {
            g.width = Double(gardenRect.width)
            layoutGarden(g)
        }
        let soak = now < g.graceUntil
        for i in g.plants.indices {
            if !soak && g.plants[i].water > 0 {
                g.plants[i].water = max(0, g.plants[i].water - dt / 150.0)
            }
            if g.plants[i].water > 0.30 && g.plants[i].stage < 2 {
                g.plants[i].grow += dt / 95.0
                if g.plants[i].grow >= 1 {
                    g.plants[i].grow = 0
                    g.plants[i].stage += 1
                    g.plants[i].pop = 1
                }
            }
            if g.plants[i].pop > 0 { g.plants[i].pop = max(0, g.plants[i].pop - dt / 0.4) }
            if g.plants[i].wet > 0 { g.plants[i].wet = max(0, g.plants[i].wet - dt / 2.4) }
        }
        gardenAlpha = min(1, gardenAlpha + dt * 3)

        let gw = Double(rect.width)
        let views = g.plants.map {
            GardenPlantView(u: $0.u, species: $0.species, stage: $0.stage,
                            pop: $0.pop, wet: $0.wet, swayPhase: $0.swayPhase)
        }
        let needRebuild = gardenImage == nil || abs(gardenImgW - gw) > 0.5 || abs(gardenImgH - gh) > 0.5
            || now - lastGardenRender > 1.0 / 12.0 || !particles.isEmpty
        let center = CGPoint(x: Double(rect.minX) + gw / 2, y: baseline - gh / 2)
        let band = CGRect(x: rect.minX, y: baseline - gh, width: rect.width, height: gh + 6)

        if needRebuild {
            let gt0 = nowSec()
            defer { gardenMsSum += (nowSec() - gt0) * 1000 }
            if let img = GardenRenderer.render(widthPt: gw, heightPt: gh, lawn: art.lawn,
                                               plants: views, art: art, time: now,
                                               particles: particles, backing: art.backing,
                                               cornerRadius: 13, fadeEnds: false) {
                gardenImage = img
                gardenImgW = gw
                gardenImgH = gh
                lastGardenRender = now
            }
        }
        if let img = gardenImage {
            gardenPanel.show(image: img, center: center, alpha: CGFloat(gardenAlpha))
            gardenPanel.setClickThrough(!(band.contains(pointer()) && gardenAlpha > 0.5))
        }
    }


    // MARK: - 小花匠

    func thirstiest() -> Int? {
        guard let g = garden, !g.plants.isEmpty else { return nil }
        var bestGrow = -1
        var lowGrow = 0.55
        for i in g.plants.indices where g.plants[i].stage < 2 && g.plants[i].water < lowGrow {
            lowGrow = g.plants[i].water
            bestGrow = i
        }
        if bestGrow >= 0 { return bestGrow }
        var best = -1
        var low = 0.30
        for i in g.plants.indices where g.plants[i].water < low {
            low = g.plants[i].water
            best = i
        }
        return best >= 0 ? best : nil
    }

    func handleJob(_ dt: Double) {
        if walkHome || walkTray || climbUp || ledgeUp { return }
        guard let g = garden, !g.plants.isEmpty else { job = 0; return }
        if state == Act.crawl || state == Act.idle {
            if job == 0 {
                if let idx = thirstiest(), g.plants[idx].water < 0.30 {
                    startJob(kind: 1, plant: idx)
                }
            }
        }
        switch job {
        case 1, 3:
            let targetX = standX(for: jobPlant, side: jobSide)
            let d = targetX - x
            if abs(d) > 2.5 {
                if state != Act.crawl { enterState(Act.crawl) }
                dir = d > 0 ? 1 : -1
                x += Double(dir) * 70 * dt
                x = clamp(x, edgeX0, edgeX1)
            } else {
                // 到位，开始干活
                enterState(job == 1 ? waterAction() : Act.tend)
                job += 1
                let def = kDefs[state]
                jobEnd = now + Double(def.frames) * def.frameMs / 1000.0
            }
        case 2:
            if now >= jobEnd {
                applyWater()
                finishJob()
            }
        case 4:
            if now >= jobEnd {
                if let g = garden, jobPlant >= 0, jobPlant < g.plants.count {
                    g.plants[jobPlant].stage = min(2, g.plants[jobPlant].stage)
                }
                busy += 1.5
                finishJob()
            }
        default:
            break
        }
    }

    func standX(for idx: Int, side: Int) -> Double {
        guard let g = garden, idx >= 0, idx < g.plants.count else { return x }
        let px = plantWorldX(g, idx)
        let reach = 115.0 * art.catScale * 0.98
        return clamp(px - Double(side) * reach, edgeX0, edgeX1)
    }

    func waterAction() -> Int {
        var k = Int.random(in: 0..<3)
        if k == lastWaterKind { k = (k + 1) % 3 }
        lastWaterKind = k
        return [Act.water, Act.tailcan, Act.pee][k]
    }

    func startJob(kind: Int, plant idx: Int) {
        guard let g = garden, idx >= 0, idx < g.plants.count else { return }
        job = kind
        jobPlant = idx
        jobSide = plantWorldX(g, idx) < x ? -1 : 1
        enterState(Act.crawl)
        dir = jobSide
    }

    func applyWater() {
        guard let g = garden, jobPlant >= 0, jobPlant < g.plants.count else { return }
        g.plants[jobPlant].water = 1.0
        g.plants[jobPlant].wet = 1.0
        busy += 2.0
        let px = plantWorldX(g, jobPlant) - Double(gardenRect.minX)
        let gh = gardenHeight()
        for _ in 0..<12 {
            particles.append(Particle(x: px + Double.random(in: -4...4),
                                      y: Double.random(in: 2...10),
                                      vx: Double.random(in: -18...18),
                                      vy: Double.random(in: 30...90),
                                      size: Double.random(in: 0.8...1.8),
                                      life: 1.0))
        }
        _ = gh
    }

    func finishJob() {
        job = 0
        jobPlant = -1
        enterState(Act.idle)
        nextIdleAction = now + 2 + Double.random(in: 0...2)
    }

    func startTendJob() -> Bool {
        guard let g = garden, !g.plants.isEmpty else { return false }
        var best = -1
        var bestStage = 2
        for i in g.plants.indices where g.plants[i].stage < bestStage {
            bestStage = g.plants[i].stage
            best = i
        }
        guard best >= 0 else { return false }
        startJob(kind: 3, plant: best)
        return true
    }

    func updateParticles(_ dt: Double) {
        guard !particles.isEmpty else { return }
        for i in particles.indices {
            particles[i].x += particles[i].vx * dt
            particles[i].y += particles[i].vy * dt
            particles[i].vy -= 150 * dt          // 画布里 y 向上，水往上抛再落下
            particles[i].life -= dt / 0.7
        }
        particles.removeAll { $0.life <= 0 }
    }

    // MARK: - 骑蝴蝶

    func startButterflyRide(toY: Double) {
        guard !rideActive else { return }
        let catH = catHeight()
        rideActive = true
        rideT = 0
        rideFromY = edgeY - catH                 // 抓点从猫头顶开始
        rideToY = toY - catH
        rideX = x
        walkHome = false
        enterState(Act.dangle)                   // 悬垂帧：整只猫挂在抓点下面
        forcedFootY = rideFromY
        bflyAlive[0] = true
        if bflyKind[0] < 0 || bflyKind[0] >= art.bflies.count { bflyKind[0] = 0 }
        bflyX[0] = rideX
        bflyY[0] = rideFromY - 8
        belowSince = now
    }

    func handleRide(_ dt: Double) {
        rideT += dt
        let dur = 2.6
        let p = clamp(rideT / dur, 0, 1)
        let e = 1 - pow(1 - p, 3)
        let y = rideFromY + (rideToY - rideFromY) * e
        forcedFootY = y
        x = rideX + sin(rideT * 3.2) * 3
        bflyX[0] = x
        bflyY[0] = y - 8
        if p >= 1 {
            rideActive = false
            forcedFootY = nil
            belowDock = false
            edgeY = rideToY + catHeight()
            updateEdge()
            x = clamp(x, edgeX0, edgeX1)
            enterState(Act.land)
            bflyNextSpawn = now + 25
        }
    }

    // MARK: - 蝴蝶

    func handleButterfly(_ dt: Double) {
        // 招募：花园里有盛开的花就偶尔来一只
        let hasBloom = (garden?.plants.contains { $0.stage >= 2 }) ?? false
        if hasBloom, now > bflyNextSpawn, !bflyAlive.contains(true) {
            spawnBfly()
            bflyNextSpawn = now + 14 + Double.random(in: 0...10)
        }
        // 飞
        for i in 0..<2 where bflyAlive[i] {
            bflyPhase[i] += dt * 3.1
            bflyX[i] += bflyVX[i] * dt
            bflyY[i] += bflyVY[i] * dt
            let wob = sin(bflyPhase[i] * 1.7) * 24 * dt
            bflyY[i] += wob
            // 在自己花园区里来回
            if let g = garden, !g.plants.isEmpty {
                let left = Double(gardenRect.minX) + 20
                let right = Double(gardenRect.maxX) - 20
                if bflyX[i] < left { bflyX[i] = left; bflyVX[i] = abs(bflyVX[i]) }
                if bflyX[i] > right { bflyX[i] = right; bflyVX[i] = -abs(bflyVX[i]) }
                let top = edgeY - gardenHeight() - 70
                if bflyY[i] < top { bflyY[i] = top; bflyVY[i] = abs(bflyVY[i]) }
                if bflyY[i] > edgeY - 6 { bflyY[i] = edgeY - 6; bflyVY[i] = -abs(bflyVY[i]) }
            }
            bflyPhase[i] += 0
        }
        // 猫去抓
        if bgKind == 0, state == Act.idle || state == Act.crawl, let idx = nearestBfly(), now > petHoldUntil {
            if abs(bflyX[idx] - x) < 130 {
                startBflyAction(idx)
            }
        }
        if bgKind != 0 {
            if now >= bgUntil {
                // 结算
                if bgKind >= 1, let idx = nearestBfly(), abs(bflyX[idx] - x) < 90 {
                    catchBfly(idx)
                }
                bgKind = 0
                bgLift = 0
                bgDx = 0
                enterState(Act.idle)
                petHoldUntil = now + 1.0
                nextIdleAction = now + 3
            } else {
                let prog = 1 - (bgUntil - now) / max(0.001, bgUntil - bgStart)
                bgDx = bgDxMax * sin(min(1, max(0, prog)) * .pi * 0.5)
                bgLift = bgLiftMax * sin(min(1, max(0, prog)) * .pi)
            }
        }
    }

    var bgStart = 0.0, bgLiftMax = 0.0, bgDxMax = 0.0

    func startBflyAction(_ idx: Int) {
        let kinds = [Act.swat, Act.pounce, Act.reach, Act.jump]
        let kind = kinds.randomElement()!
        bgKind = kind == Act.swat ? 1 : (kind == Act.pounce ? 2 : (kind == Act.reach ? 3 : 4))
        bgLeft = bflyX[idx] < x
        dir = bgLeft ? -1 : 1
        enterState(kind)
        let def = kDefs[kind]
        bgStart = now
        bgUntil = now + Double(def.frames) * def.frameMs / 1000.0
        bgDxMax = min(abs(bflyX[idx] - x), 90) * (bgLeft ? -1 : 1)
        bgLiftMax = kind == Act.jump ? 46 : (kind == Act.reach ? 12 : 4)
        petHoldUntil = now + 1.2
        busy += 1.0
    }

    func nearestBfly() -> Int? {
        var best: Int? = nil
        var bd = 1e9
        for i in 0..<2 where bflyAlive[i] {
            let d = abs(bflyX[i] - x)
            if d < bd { bd = d; best = i }
        }
        return best
    }

    func spawnBfly() {
        for i in 0..<2 where !bflyAlive[i] {
            bflyAlive[i] = true
            bflyKind[i] = Int.random(in: 0..<max(1, art.bflies.count))
            let left = Double(gardenRect.minX) + 60
            let right = Double(gardenRect.maxX) - 60
            bflyX[i] = Double.random(in: left...max(left + 1, right))
            bflyY[i] = edgeY - gardenHeight() - Double.random(in: 20...70)
            bflyVX[i] = Double.random(in: -30...30)
            bflyVY[i] = Double.random(in: -12...12)
            bflyPhase[i] = Double.random(in: 0...6)
            return
        }
    }

    func catchBfly(_ idx: Int) {
        bflyAlive[idx] = false
        caught += 1
        catchUntil = now + 0.47
        catchX = bflyX[idx]
        catchY = bflyY[idx]
    }

    // MARK: - 调试

    func handleDebugCommands() {
        guard ProcessInfo.processInfo.environment["WG_DEBUG"] != nil else { return }
        let path = "/tmp/wg_cmd.txt"
        guard let raw = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(atPath: path)
        for cmd in raw.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch cmd {
            case let c where c.hasPrefix("pin"):
                let key = c.replacingOccurrences(of: "pin", with: "").trimmingCharacters(in: .whitespaces)
                if let w = list().first(where: { WindowList.isValidTarget($0) && (key.isEmpty || $0.owner.lowercased().contains(key.lowercased())) }) {
                    pinned = true
                    target = w
                    updateEdge()
                    NSLog("DBG pinned \(w.owner) \(w.bounds)")
                }
            case "unpin":
                pinned = false
            case "drop":
                target = nil
                lastStayID = 0
                startFallFromLedge()
                goHomeAt = now + 1.0
            case "dragtest":
                fakePointer = CGPoint(x: x, y: (forcedFootY ?? edgeY) - 25)
                dragScriptStart = now
                dragScriptActive = true
                beginDrag(at: fakePointer!)
            case "swingtest":
                fakePointer = CGPoint(x: x, y: (forcedFootY ?? edgeY) - 25)
                dragScriptStart = now - 1.4
                dragScriptActive = true
                beginDrag(at: fakePointer!)
            case "throw":
                thrown = true
                bounces = 0
                rotMode = true
                rotAng = 0.6
                rotOmega = 6
                thrVX = 900
                thrVY = -700
                rotCx = x
                rotCy = edgeY - 40
                target = nil
                enterState(Act.flung)
                goHomeAt = 0
            case "water":
                if let idx = thirstiest() { startJob(kind: 1, plant: idx) } else if let g = garden, !g.plants.isEmpty { startJob(kind: 1, plant: 0) }
            case "thirsty":
                if let g = garden { for i in g.plants.indices { g.plants[i].water = 0.05; g.plants[i].stage = 1 } }
            case "reset":
                resetGarden()
            case "bfly":
                forceButterfly()
            case "plantmenu":
                if let g = garden, !g.plants.isEmpty {
                    let mid = g.plants.count / 2
                    let px = Double(gardenRect.minX) + g.plants[mid].u * Double(gardenRect.width)
                    let py = edgeY - gardenHeight() * 0.5
                    NotificationCenter.default.post(name: .wgPlantMenu, object: ["index": mid, "point": CGPoint(x: px, y: py)])
                }
            case let c where c.hasPrefix("species"):
                let n = Int(c.replacingOccurrences(of: "species", with: "").trimmingCharacters(in: .whitespaces)) ?? 3
                if let g = garden, !g.plants.isEmpty { g.plants[g.plants.count / 2].species = n }
            case "panel":
                NotificationCenter.default.post(name: .wgTogglePanel, object: nil)
            case "nowin":
                debugNoWindow = true
                pinned = true
                target = nil
                lastStayID = 0
                stayUntil = 0
                gardens.removeAll()
                garden = nil
                startFallFromLedge()
                goHomeAt = 0
            case "below":
                pinned = true
                debugNoWindow = false
                target = nil
                belowDock = true
                belowSince = now
                wantRide = false
                edgeY = Double(Screen.screenRect.maxY) - 2
                x = Double(Screen.screenRect.minX) + 120
                goHomeAt = 0
                enterState(Act.fall)
            case "belowride":
                pinned = true
                debugNoWindow = false
                target = nil
                belowDock = true
                belowSince = now
                wantRide = true
                edgeY = Double(Screen.screenRect.maxY) - 2
                x = Double(Screen.screenRect.minX) + 120
                goHomeAt = 0
                enterState(Act.fall)
            case "nowinend":
                debugNoWindow = false
                pinned = false
            case "closewin":
                if let w = sandboxWinRef { w.close(); WindowList.sandboxID = 0 }
            case "forget":
                target = nil
                lastStayID = 0
                stayUntil = 0
                startFallFromLedge()
            case "quit":
                NSApp.terminate(nil)
            case "pause":
                paused.toggle()
            default:
                NSLog("DBG unknown cmd \(cmd)")
            }
            NSLog("DBG cmd \(cmd)")
        }
    }

    var lastDebug = 0.0
    var debugTrueTop: Double = -1
    var ticksSincePrint = 0
    var lastPrintAt = 0.0
    var dtMin = 1.0, dtMax = 0.0
    var lagSumAbs = 0.0
    var lagMaxAbs = 0.0
    var lagN = 0
    var tickMsSum = 0.0
    var tickMsMax = 0.0
    var tickCount = 0
    var gardenMsSum = 0.0
    func debugTick(_ t: Double) {
        guard ProcessInfo.processInfo.environment["WG_DEBUG"] != nil else { return }
        guard t - lastDebug > 1.0 else { return }
        lastDebug = t
        let (sp, _) = currentSprite()
        let r = positionOf(sprite: sp)
        let avg = tickCount > 0 ? tickMsSum / Double(tickCount) : 0
        let gavg = tickCount > 0 ? gardenMsSum / Double(tickCount) : 0
        tickMsSum = 0; tickMsMax = 0; tickCount = 0; gardenMsSum = 0
        if debugTrueTop > 0 {
            let l = abs(edgeY - debugTrueTop)
            lagSumAbs += l
            lagMaxAbs = max(lagMaxAbs, l)
            lagN += 1
        }
        let secs = t - (lastPrintAt == 0 ? t - 1 : lastPrintAt)
        let hz = lastPrintAt == 0 ? 0 : Double(ticksSincePrint) / secs
        ticksSincePrint = 0
        lastPrintAt = t
        let dmin = Int(dtMin * 1000), dmax = Int(dtMax * 1000)
        let lagAvg = lagN > 0 ? Int(lagSumAbs / Double(lagN)) : 0
        let lagMax = Int(lagMaxAbs)
        dtMin = 1.0; dtMax = 0.0
        lagSumAbs = 0; lagMaxAbs = 0; lagN = 0
NSLog("DBG grass=\(Int(gardenRect.minX)),\(Int(gardenRect.minY)),\(Int(gardenRect.width))x\(Int(gardenRect.height)) hz=\(Int(hz)) dt=\(dmin)..\(dmax)ms lagAvg=\(lagAvg)px lagMax=\(lagMax)px tickMS avg=\(Int(avg)) max=\(Int(tickMsMax)) gardenMS=\(Int(gavg)) sandbox=\(WindowList.sandboxID) ids=\(list().count) target=\(target?.owner ?? "-") edgeY=\(edgeY) x=\(x) st=\(state) f=\(frame) rect=\(r) drag=\(dragging) drop=\(dropFalling) walkHome=\(walkHome) side=\(sideX) home=\(homeWin?.owner ?? "-") climb=\(climbUp) ledge=\(ledgeUp) goHome=\(goHomeAt) garden=\(garden?.plants.count ?? 0) minW=\(garden.map { g in g.plants.map { $0.water }.min() ?? -1 } ?? -1) job=\(job) bfly=\(bflyAlive[0] ? "\(Int(bflyX[0])),\(Int(bflyY[0]))" : "no")")
    }

    func cancelErrands() {
        walkHome = false
        walkTray = false
        homeWin = nil
        goHomeAt = 0
        dropFalling = false
        if climbUp || ledgeUp {
            climbUp = false
            ledgeUp = false
            forcedFootY = nil
        }
        if job != 0 { job = 0; jobPlant = -1 }
        noWinTries = 0
    }

    // MARK: - 外部动作

    func resetGarden() {
        guard let g = garden else { return }
        for i in g.plants.indices {
            g.plants[i].stage = 0
            g.plants[i].grow = 0
            g.plants[i].water = 0.16 + 0.02 * Double(i)
            g.plants[i].pop = 0.75
        }
        g.graceUntil = now + 6
        busy = 0
    }

    func comeHome() {
        guard target == nil, !dragging, !thrown else { return }
        noWinTries = 0
        walkTray = false
        lastStayID = 0
        goHomeAt = now + 0.2
    }

    func forceButterfly() {
        bflyNextSpawn = 0
        spawnBfly()
    }

    /// 右键点在花园条上：返回花的下标（-1 = 空地），没点在花园上返回 nil
    func plantHitTest(_ p: CGPoint) -> Int? {
        guard let g = garden, !g.plants.isEmpty, target != nil else { return nil }
        let gh = gardenHeight()
        let rect = CGRect(x: gardenRect.minX, y: edgeY - gh, width: gardenRect.width, height: gh + 8)
        guard rect.contains(p) else { return nil }
        var best = -1
        var bestD = 26.0
        for (i, pl) in g.plants.enumerated() {
            let px = Double(gardenRect.minX) + pl.u * Double(gardenRect.width)
            let d = abs(Double(p.x) - px)
            if d < bestD { bestD = d; best = i }
        }
        return best
    }

    /// 瞳孔一直瞟着鼠标
    func updateGaze(_ dt: Double) {
        let (sp, _) = currentSprite()
        let r = positionOf(sprite: sp)
        let dim = Double(max(r.width, r.height))
        guard dim > 0 else { return }
        let faceX = Double(r.midX)
        let faceY = Double(r.minY) + Double(r.height) * 0.40
        let c = pointer()
        let dx = Double(c.x - faceX), dy = Double(c.y - faceY)
        let d = hypot(dx, dy)
        let r0 = dim * 0.7, r1 = dim * 2.6
        let wgt = d <= r0 ? 1.0 : (d >= r1 ? 0.0 : 1.0 - (d - r0) / (r1 - r0))
        let tx = clamp(dx / dim * 2.6, -1, 1) * wgt
        let ty = clamp(dy / dim * 2.6, -1, 1) * wgt
        let k = 1 - exp(-dt / 0.10)
        gazeX += (tx - gazeX) * k
        gazeY += (ty - gazeY) * k
    }

    // MARK: - 绘制

    func currentSprite() -> (Sprite, Bool) {
        let idx = min(max(frame, 0), max(0, art.actions[state].count - 1))
        var mirror = false
        switch state {
        case Act.crawl: mirror = dir < 0
        case Act.tend: mirror = jobSide < 0 && job != 0
        case Act.wall, Act.leap, Act.ledge: mirror = climbMirror
        case Act.swat, Act.pounce, Act.reach, Act.jump, Act.stalk: mirror = bgLeft
        case Act.swing, Act.flung: mirror = swingMirror
        default: mirror = false
        }
        let arr = mirror ? art.actionsMirrored[state] : art.actions[state]
        if arr.isEmpty { return (art.actions[Act.idle].first!, false) }
        return (arr[min(idx, arr.count - 1)], mirror)
    }

    /// 非旋转状态下猫在屏幕上的矩形
    func positionOf(sprite: Sprite) -> (CGRect) {
        let w = Double(sprite.pointSize.width)
        let h = Double(sprite.pointSize.height)
        let foot = forcedFootY ?? edgeY
        let cx = x + bgDx
        let anchorTop = kDefs[state].anchor == .top && !rotMode
        let top = anchorTop ? foot : foot - h
        return CGRect(x: cx - w / 2, y: top - bgLift, width: w, height: h)
    }

    func cursorOnCat(_ p: CGPoint) -> Bool {
        guard !rotMode else {
            let h = Double(currentSprite().0.pointSize.height)
            return CGRect(x: rotCx - h / 2, y: rotCy - h / 2, width: h, height: h).contains(p)
        }
        let (sprite, _) = currentSprite()
        let r = positionOf(sprite: sprite)
        guard r.contains(p) else { return false }
        let px = Int((p.x - r.minX) * art.backing)
        let py = Int((p.y - r.minY) * art.backing)
        return sprite.alphaAt(x: px, y: py) > 24
    }

    func cursorInCatBox(_ p: CGPoint, pad: CGFloat) -> Bool {
        let (sprite, _) = currentSprite()
        return positionOf(sprite: sprite).insetBy(dx: -pad, dy: -pad).contains(p)
    }

    func render() {
        // 被别的窗口盖住就躲起来
        let (sprite, mirror) = currentSprite()
        var image = sprite.image
        var center: CGPoint

        if rotMode {
            image = Canvas.rotated(sprite.image, angle: CGFloat(rotAng), backing: art.backing)
            center = CGPoint(x: rotCx, y: rotCy)
        } else {
            var part: [(CGImage, CGPoint, CGFloat)] = []
            if xfT < 1, let prev = xfPrev {
                let W = max(prev.pointSize.width, sprite.pointSize.width)
                let H = max(prev.pointSize.height, sprite.pointSize.height)
                part.append((prev.image, CGPoint(x: (W - prev.pointSize.width) / 2, y: 0), CGFloat(1 - xfT)))
                part.append((sprite.image, CGPoint(x: (W - sprite.pointSize.width) / 2, y: 0), CGFloat(xfT)))
                if let img = Canvas.compose(size: CGSize(width: W, height: H), backing: art.backing, parts: part) {
                    image = img
                    let foot = forcedFootY ?? edgeY
                    center = CGPoint(x: x + bgDx, y: foot - bgLift - Double(H) / 2)
                    petPanel.show(image: image, center: center)
                    petPanel.setClickThrough(!cursorOnCat(Screen.mouse))
                    return
                }
            }
            if xfT >= 1 {
                image = art.gazeImage(sprite, state: state, frame: frame,
                                      gaze: CGPoint(x: gazeX, y: gazeY), mirrored: mirror)
            }
            let r = positionOf(sprite: sprite)
            center = CGPoint(x: r.midX, y: r.midY)
        }

        // 甩出去还没醒：头顶转圈星星（简单用一个亮点代替）
        let targetVisible = !isCatCovered(center: center, size: imageSize(image))

        if targetVisible {
            petPanel.show(image: image, center: center)
        } else {
            petPanel.hide()
        }
        petPanel.setClickThrough(!cursorOnCat(Screen.mouse))
    }

    func renderButterflies() {
        for i in 0..<min(2, bflyPanels.count) {
            if bflyAlive[i], bflyKind[i] >= 0, bflyKind[i] < art.bflies.count {
                let sp = art.bflies[bflyKind[i]]
                let flap = abs(cos(bflyPhase[i] * 2.4))
                let img = Canvas.squashed(sp.image, sx: 0.28 + 0.72 * flap, backing: art.backing)
                bflyPanels[i].show(image: img, center: CGPoint(x: bflyX[i], y: bflyY[i]))
            } else {
                bflyPanels[i].hide()
            }
        }
    }

    func imageSize(_ img: CGImage) -> CGSize {
        CGSize(width: CGFloat(img.width) / art.backing, height: CGFloat(img.height) / art.backing)
    }

    func isCatCovered(center: CGPoint, size: CGSize) -> Bool {
        guard let t = target else { return false }
        // 猫自己就在窗台上，正常情况下不会被挡；只有在别的窗口盖住窗台上方时才躲
        let rect = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                          width: size.width, height: size.height)
        let list = list()
        return WindowList.isCovered(rect, win: t, list: list)
    }
}

// MARK: - 便捷

extension Array where Element == Sprite {
    subscript(safe i: Int) -> Sprite? { (i >= 0 && i < count) ? self[i] : nil }
}

extension Notification.Name {
    static let wgPlantMenu = Notification.Name("wg.plantMenu")
    static let wgTogglePanel = Notification.Name("wg.togglePanel")
    static let wgResetGarden = Notification.Name("wg.resetGarden")
}
