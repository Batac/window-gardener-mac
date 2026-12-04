import AppKit
import CoreGraphics
import Carbon.HIToolbox
import QuartzCore

// MARK: - 配置

struct PlantSave: Codable {
    var u: Double
    var sp: Int
    var st: Int
    var water: Double
}

struct Config: Codable {
    var schema: Int = 4
    var catMul: Double = 1.60
    var lawn: Double = 0.55
    var plantMul: Double = 1.40
    var gardens: [String: [PlantSave]] = [:]
    var dockBed: Double = 0.78

    static var url: URL {
        if let p = ProcessInfo.processInfo.environment["WG_CONFIG"] {
            return URL(fileURLWithPath: p)
        }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("WindowGardener", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }

    static func load() -> Config {
        guard let data = try? Data(contentsOf: url),
              var c = try? JSONDecoder().decode(Config.self, from: data) else { return Config() }
        // 老存档（没有 schema）：默认花朵调大了一档，还停在旧默认值的就跟着升上来
        if c.schema < 2 {
            if abs(c.plantMul - 1.0) < 0.001 { c.plantMul = 1.40 }
            c.schema = 2
        }
        if c.schema < 3 {
            // 还是"小/中"档的一律升到新默认；自己调得更大的保留
            if c.catMul <= 1.30 { c.catMul = 1.60 }
            c.schema = 3
        }
        if c.schema < 4 {
            if c.catMul <= 1.30 { c.catMul = 1.60 }
            c.schema = 4
        }
        return c
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            try? data.write(to: Config.url)
        }
    }
}

// MARK: - 设置面板

final class SettingsPanel: NSPanel {
    private var sliders: [NSSlider] = []
    var onChange: ((Int, Double) -> Void)?
    var onReset: (() -> Void)?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 320, height: 236),
                   styleMask: [.titled, .closable, .utilityWindow],
                   backing: .buffered, defer: false)
        title = "窗口园丁"
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        build()
    }

    private func build() {
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 236))
        var y: CGFloat = 180

        func addRow(_ title: String, _ minV: Double, _ maxV: Double, _ value: Double, tag: Int) {
            let label = NSTextField(labelWithString: title)
            label.frame = NSRect(x: 22, y: y + 22, width: 200, height: 18)
            label.font = .systemFont(ofSize: 12, weight: .medium)
            label.textColor = .labelColor
            content.addSubview(label)

            let valueLabel = NSTextField(labelWithString: String(format: "%.2f×", value))
            valueLabel.frame = NSRect(x: 236, y: y + 22, width: 62, height: 18)
            valueLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
            valueLabel.textColor = .secondaryLabelColor
            valueLabel.tag = 100 + tag
            content.addSubview(valueLabel)

            let s = NSSlider(value: value, minValue: minV, maxValue: maxV, target: self,
                             action: #selector(sliderChanged(_:)))
            s.frame = NSRect(x: 22, y: y, width: 276, height: 20)
            s.tag = tag
            s.isContinuous = true
            content.addSubview(s)
            sliders.append(s)
            y -= 52
        }

        addRow("小猫大小", 0.85, 2.10, ArtStore.shared.catMul, tag: 0)
        addRow("草坪浓密", 0.0, 1.0, ArtStore.shared.lawn, tag: 1)
        addRow("花朵大小", 0.70, 2.60, ArtStore.shared.plantMul, tag: 2)

        let reset = NSButton(title: "重置这一排花", target: self, action: #selector(resetTapped))
        reset.frame = NSRect(x: 22, y: 12, width: 140, height: 26)
        reset.bezelStyle = .rounded
        content.addSubview(reset)

        let close = NSButton(title: "完成", target: self, action: #selector(closeTapped))
        close.frame = NSRect(x: 200, y: 12, width: 96, height: 26)
        close.bezelStyle = .rounded
        close.keyEquivalent = "\r"
        content.addSubview(close)

        contentView = content
    }

    @objc private func sliderChanged(_ s: NSSlider) {
        let v = s.doubleValue
        if let l = contentView?.viewWithTag(100 + s.tag) as? NSTextField {
            l.stringValue = String(format: "%.2f×", v)
        }
        onChange?(s.tag, v)
    }

    @objc private func resetTapped() { onReset?() }
    @objc private func closeTapped() { orderOut(nil) }

    func refresh() {
        let vals = [ArtStore.shared.catMul, ArtStore.shared.lawn, ArtStore.shared.plantMul]
        for (i, s) in sliders.enumerated() where i < vals.count {
            s.doubleValue = vals[i]
            if let l = contentView?.viewWithTag(100 + i) as? NSTextField {
                l.stringValue = String(format: "%.2f×", vals[i])
            }
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    let engine = PetEngine()
    let ticker = DisplayTicker()
    var statusItem: NSStatusItem?
    var settings: SettingsPanel?
    var picker: FlowerPicker?
    var pickerTarget: Int = -1
    var config = Config.load()
    var hotKeyRefs: [EventHotKeyRef?] = []
    var isPaused = false
    var isHidden = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ensureSingleInstance() else {
            NSApp.terminate(nil)
            return
        }
        // 不被 App Nap 降频：桌宠要跟手
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated], reason: "窗口园丁动画")
        // 素材
        ArtStore.shared.lawn = config.lawn
        ArtStore.shared.catMul = config.catMul
        ArtStore.shared.plantMul = config.plantMul
        ArtStore.shared.dockBed = config.dockBed
        if let v = ProcessInfo.processInfo.environment["WG_CAT"], let d = Double(v) { ArtStore.shared.catMul = d }
        if let v = ProcessInfo.processInfo.environment["WG_PLANT"], let d = Double(v) { ArtStore.shared.plantMul = d }
        if let v = ProcessInfo.processInfo.environment["WG_LAWN"], let d = Double(v) { ArtStore.shared.lawn = d }
        ArtStore.shared.loadAll()
        config.save()          // 首次运行就把默认配置落盘，方便用户手改

        buildStatusItem()
        installHotKeys()

        NotificationCenter.default.addObserver(forName: .wgTogglePanel, object: nil, queue: .main) { [weak self] _ in
            self?.toggleSettings()
        }
        NotificationCenter.default.addObserver(forName: .wgResetGarden, object: nil, queue: .main) { [weak self] _ in
            self?.resetGarden()
        }
        NotificationCenter.default.addObserver(forName: .wgPlantMenu, object: nil, queue: .main) { [weak self] note in
            self?.showPlantMenu(note)
        }

        if ProcessInfo.processInfo.environment["WG_SANDBOX"] != nil {
            makeSandboxWindow()
        }
        engine.loadedGardens = config.gardens
        engine.start()
        // 主循环：跟显示器刷新（vsync）对齐
        ticker.onTick = { [weak self] in self?.step() }
        ticker.start()
    }

    var sandboxWin: NSWindow?

    /// 测试用：开一个固定的"窗台"窗口
    func makeSandboxWindow() {
        let cgY: CGFloat = 300, h: CGFloat = 640, w: CGFloat = 1100, x: CGFloat = 420
        let primaryH = NSScreen.screens.first?.frame.height ?? 1440
        let rect = NSRect(x: x, y: primaryH - cgY - h, width: w, height: h)
        let win = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .resizable],
                           backing: .buffered, defer: false)
        win.title = "窗口园丁 · 测试窗台"
        let red = NSView()
        red.wantsLayer = true
        red.layer?.backgroundColor = NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.22, alpha: 1).cgColor
        win.contentView = red
        win.isMovableByWindowBackground = false
        win.isMovable = false
        win.setFrame(rect, display: true)
        win.level = .normal
        win.makeKeyAndOrderFront(nil)
        sandboxWin = win
        WindowList.sandboxID = CGWindowID(win.windowNumber)
        engine.sandboxWinRef = win
        NSApp.activate(ignoringOtherApps: true)
    }

    var activity: NSObjectProtocol?
    var lastSave = Date()
    var pickerMouseWasDown = false

    @objc func step() {
        // 点面板外面就收起小花选择器
        if let p = picker, p.isVisible {
            let down = (NSEvent.pressedMouseButtons & 1) != 0
            if down && !pickerMouseWasDown {
                let m = Screen.mouse
                let inside = p.frame.contains(NSPoint(x: m.x, y: Screen.primaryHeight - m.y))
                if !inside { p.orderOut(nil) }
            }
            pickerMouseWasDown = down
        }
        if Date().timeIntervalSince(lastSave) > 60 {
            lastSave = Date()
            saveGardens()
        }
        if let w = sandboxWin, ProcessInfo.processInfo.environment["WG_WIGGLE"] != nil {
            let t = Date().timeIntervalSince1970
            let dy = sin(t * 2.2) * 120
            let dx = sin(t * 1.1) * 260
            let primaryH = NSScreen.screens.first?.frame.height ?? 1440
            let base = NSRect(x: 420 + dx, y: primaryH - 300 - 640 + dy, width: 1100, height: 640)
            w.setFrame(base, display: false)
            engine.debugTrueTop = Double(primaryH - base.maxY)
        }
        if let w = sandboxWin {
            let cgY: CGFloat = 300, h: CGFloat = 640, ww: CGFloat = 1100, x: CGFloat = 420
            let primaryH = NSScreen.screens.first?.frame.height ?? 1440
            let want = NSRect(x: x, y: primaryH - cgY - h, width: ww, height: h)
            if w.frame != want { w.setFrame(want, display: false) }
        }
        engine.tick()
        if let p = settings, p.isVisible { p.refresh() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        ticker.stop()
        if let a = activity { ProcessInfo.processInfo.endActivity(a) }
        config.catMul = ArtStore.shared.catMul
        config.lawn = ArtStore.shared.lawn
        config.plantMul = ArtStore.shared.plantMul
        config.gardens = engine.gardenSnapshot()
        config.dockBed = ArtStore.shared.dockBed
        config.save()
        removeSingleInstance()
    }

    // MARK: 菜单栏

    func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = item.button {
            if let img = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "窗口园丁") {
                b.image = img
                b.image?.isTemplate = true
            } else {
                b.title = "🐱"
            }
            b.toolTip = "窗口园丁"
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "设置…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "暂停 / 继续", action: #selector(togglePause), keyEquivalent: "p")
        menu.addItem(.separator())
        menu.addItem(withTitle: "重置这一排花", action: #selector(resetGarden), keyEquivalent: "r")
        menu.addItem(withTitle: "回到最近的窗口", action: #selector(comeHome), keyEquivalent: "")
        menu.addItem(withTitle: "抓一只蝴蝶", action: #selector(spawnBflyNow), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出", action: #selector(quit), keyEquivalent: "q")
        for it in menu.items { it.target = self }
        item.menu = menu
        statusItem = item
    }

    @objc func openSettings() { toggleSettings() }

    func toggleSettings() {
        if settings == nil {
            let p = SettingsPanel()
            p.center()
            p.onChange = { [weak self] tag, v in
                guard let self else { return }
                switch tag {
                case 0:
                    ArtStore.shared.catMul = v
                    ArtStore.shared.rebuildCat()
                    self.engine.updateEdge()
                case 1:
                    ArtStore.shared.lawn = v
                case 2:
                    ArtStore.shared.plantMul = v
                    ArtStore.shared.rebuildPlants()
                default: break
                }
                self.config.catMul = ArtStore.shared.catMul
                self.config.lawn = ArtStore.shared.lawn
                self.config.plantMul = ArtStore.shared.plantMul
                self.config.save()
            }
            p.onReset = { [weak self] in self?.resetGarden() }
            settings = p
        }
        guard let p = settings else { return }
        if p.isVisible {
            p.orderOut(nil)
            NSApp.hide(nil)
        } else {
            p.refresh()
            NSApp.activate(ignoringOtherApps: true)
            p.makeKeyAndOrderFront(nil)
        }
    }

    /// 右键花 / 空地：弹出小花选择器
    func showPlantMenu(_ note: Notification) {
        guard let info = note.object as? [String: Any],
              let idx = info["index"] as? Int,
              let pt = info["point"] as? CGPoint else { return }
        if picker == nil {
            let p = FlowerPicker()
            p.onPick = { [weak self] sp in
                self?.engine.setSpecies(index: self?.pickerTarget ?? -1, species: sp)
                self?.saveGardens()
                self?.picker?.orderOut(nil)
            }
            p.onRemove = { [weak self] in
                guard let i = self?.pickerTarget else { return }
                self?.engine.removePlant(index: i)
                self?.saveGardens()
                self?.picker?.orderOut(nil)
            }
            picker = p
        }
        pickerTarget = idx
        picker?.configure(canRemove: idx >= 0, title: idx >= 0 ? "换一株" : "在这里种一株")
        picker?.place(near: pt)
        picker?.makeKeyAndOrderFront(nil)
    }

    func saveGardens() {
        config.gardens = engine.gardenSnapshot()
        config.dockBed = ArtStore.shared.dockBed
        config.save()
    }

    @objc func resetGarden() {
        engine.resetGarden()
        saveGardens()
    }

    @objc func togglePause() {
        isPaused.toggle()
        engine.paused = isPaused
    }

    @objc func comeHome() {
        engine.comeHome()
    }

    @objc func spawnBflyNow() {
        engine.forceButterfly()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }

    // MARK: 全局热键 ⌥⌘P / ⌥⌘Q

    func installHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let me = Unmanaged<AppDelegate>.fromOpaque(userData).takeUnretainedValue()
            switch hk.id {
            case 1: me.togglePause()
            case 2: me.quit()
            default: break
            }
            return noErr
        }, 1, &spec, selfPtr, nil)

        var ref1: EventHotKeyRef?
        var ref2: EventHotKeyRef?
        let id1 = EventHotKeyID(signature: OSType(0x5747_4450), id: 1)   // WGDP
        let id2 = EventHotKeyID(signature: OSType(0x5747_4450), id: 2)
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(cmdKey | optionKey), id1, GetApplicationEventTarget(), 0, &ref1)
        RegisterEventHotKey(UInt32(kVK_ANSI_Q), UInt32(cmdKey | optionKey), id2, GetApplicationEventTarget(), 0, &ref2)
        hotKeyRefs = [ref1, ref2]
    }

    // MARK: 单实例

    var lockFD: Int32 = -1
    var lockPath: String {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
            .appendingPathComponent("WindowGardener", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("instance.lock").path
    }

    func ensureSingleInstance() -> Bool {
        // 已有实例在跑就不开第二只
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "com.windowgardener.pet")
        if running.count > 1 { return false }
        let fd = open(lockPath, O_CREAT | O_RDWR, 0o600)
        if fd < 0 { return true }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            return false
        }
        lockFD = fd
        return true
    }

    func removeSingleInstance() {
        if lockFD >= 0 {
            flock(lockFD, LOCK_UN)
            close(lockFD)
            lockFD = -1
        }
    }
}

// MARK: - 小花选择器

final class FlowerPicker: NSPanel {
    var onPick: ((Int) -> Void)?
    var onRemove: (() -> Void)?
    private var thumbs: [NSButton] = []
    private var removeButton: NSButton?
    private let titleLabel = NSTextField(labelWithString: "换一株")

    private static let names = ["薄荷", "雏菊", "多肉", "玫瑰", "满天星", "向日葵", "郁金香", "绣球"]

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 380, height: 148),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovable = false
        build()
    }

    private func build() {
        let card = NSView(frame: NSRect(x: 0, y: 0, width: 380, height: 148))
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.97).cgColor
        card.layer?.cornerRadius = 12
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor.separatorColor.cgColor

        titleLabel.frame = NSRect(x: 14, y: 120, width: 200, height: 18)
        titleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        card.addSubview(titleLabel)

        for i in 0..<8 {
            let col = i % 4, row = i / 4
            let b = NSButton(frame: NSRect(x: 12 + col * 90, y: 66 - row * 56, width: 84, height: 52))
            b.isBordered = false
            b.wantsLayer = true
            b.layer?.cornerRadius = 8
            b.layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
            b.imagePosition = .imageAbove
            b.imageScaling = .scaleProportionallyDown
            if i < ArtStore.shared.plants.count {
                let sp = ArtStore.shared.plants[i * 3 + 2].image
                b.image = NSImage(cgImage: sp, size: NSSize(width: 26, height: 30))
            }
            b.title = Self.names[i]
            b.font = .systemFont(ofSize: 9)
            b.tag = i
            b.target = self
            b.action = #selector(pick(_:))
            card.addSubview(b)
            thumbs.append(b)
        }

        let rm = NSButton(title: "拔掉这一朵", target: self, action: #selector(removeTapped))
        rm.bezelStyle = .inline
        rm.font = .systemFont(ofSize: 11)
        rm.frame = NSRect(x: 250, y: 118, width: 118, height: 22)
        card.addSubview(rm)
        removeButton = rm

        contentView = card
    }

    func configure(canRemove: Bool, title: String) {
        titleLabel.stringValue = title
        removeButton?.isHidden = !canRemove
    }

    /// 弹在点击处附近（屏幕坐标）
    func place(near p: CGPoint) {
        let w: CGFloat = 380, h: CGFloat = 148
        var x = p.x - w / 2
        var y = p.y - h - 8
        let s = Screen.screenRect
        if x < s.minX + 8 { x = s.minX + 8 }
        if x + w > s.maxX - 8 { x = s.maxX - 8 - w }
        if y < s.minY + 8 { y = p.y + 20 }
        setFrame(Screen.appKitRect(CGRect(x: x, y: y, width: w, height: h)), display: true)
    }

    @objc private func pick(_ b: NSButton) { onPick?(b.tag) }
    @objc private func removeTapped() { onRemove?() }
}
