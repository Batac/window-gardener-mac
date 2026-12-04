import AppKit
import CoreGraphics
import ImageIO

// MARK: - 动作定义（对应 Windows 版 kDefs[26]）

enum Anchor {
    case bottom   // 脚底对齐锚点线
    case top      // 头顶对齐（被拎着时用）
}

struct ActionDef {
    let name: String
    let frames: Int
    let frameMs: Double
    let anchor: Anchor
    let loop: Bool
}

enum Act {
    static let idle = 0, crawl = 1, climb = 2, tend = 3, water = 4, drop = 5, dangle = 6, hold = 7
    static let fall = 8, rest = 9, land = 10, wall = 11, sleep = 12, pet1 = 13, pet2 = 14
    static let ledge = 15, leap = 16, swat = 17, pounce = 18, reach = 19, jump = 20, stalk = 21
    static let tailcan = 22, pee = 23, swing = 24, flung = 25
    static let count = 26
}

let kDefs: [ActionDef] = [
    .init(name: "idle", frames: 4, frameMs: 200, anchor: .bottom, loop: true),
    .init(name: "crawl", frames: 4, frameMs: 150, anchor: .bottom, loop: true),
    .init(name: "climb", frames: 4, frameMs: 110, anchor: .bottom, loop: false),
    .init(name: "tend", frames: 4, frameMs: 190, anchor: .bottom, loop: false),
    .init(name: "water", frames: 6, frameMs: 250, anchor: .bottom, loop: false),
    .init(name: "drop", frames: 4, frameMs: 110, anchor: .bottom, loop: false),
    .init(name: "dangle", frames: 4, frameMs: 120, anchor: .top, loop: true),
    .init(name: "hold", frames: 4, frameMs: 120, anchor: .top, loop: true),
    .init(name: "fall", frames: 2, frameMs: 95, anchor: .bottom, loop: true),
    .init(name: "rest", frames: 2, frameMs: 340, anchor: .bottom, loop: true),
    .init(name: "land", frames: 3, frameMs: 95, anchor: .bottom, loop: false),
    .init(name: "wall", frames: 12, frameMs: 80, anchor: .bottom, loop: true),
    .init(name: "sleep", frames: 4, frameMs: 420, anchor: .bottom, loop: true),
    .init(name: "pet1", frames: 3, frameMs: 170, anchor: .bottom, loop: true),
    .init(name: "pet2", frames: 3, frameMs: 170, anchor: .bottom, loop: true),
    .init(name: "ledge", frames: 6, frameMs: 160, anchor: .bottom, loop: false),
    .init(name: "leap", frames: 3, frameMs: 200, anchor: .bottom, loop: false),
    .init(name: "swat", frames: 4, frameMs: 150, anchor: .bottom, loop: false),
    .init(name: "pounce", frames: 5, frameMs: 165, anchor: .bottom, loop: false),
    .init(name: "reach", frames: 5, frameMs: 180, anchor: .bottom, loop: false),
    .init(name: "jump", frames: 7, frameMs: 135, anchor: .bottom, loop: false),
    .init(name: "stalk", frames: 4, frameMs: 200, anchor: .bottom, loop: true),
    .init(name: "tailcan", frames: 5, frameMs: 300, anchor: .bottom, loop: false),
    .init(name: "pee", frames: 4, frameMs: 375, anchor: .bottom, loop: false),
    .init(name: "swing", frames: 4, frameMs: 130, anchor: .top, loop: true),
    .init(name: "flung", frames: 4, frameMs: 90, anchor: .bottom, loop: true),
]

// MARK: - 单张缩放后的图

struct Sprite {
    let image: CGImage
    let pointSize: CGSize      // 逻辑尺寸（pt），像素尺寸 = pointSize * backing
    let pixels: [UInt8]        // RGBA 预乘，用于逐像素命中判定
    let pw: Int
    let ph: Int

    func alphaAt(x: Int, y: Int) -> UInt8 {
        guard x >= 0, y >= 0, x < pw, y < ph else { return 0 }
        return pixels[(y * pw + x) * 4 + 3]
    }
}

func naturalCompare(_ a: String, _ b: String) -> Bool {
    func split(_ s: String) -> [AnyHashable] {
        var out: [AnyHashable] = []
        var num = ""
        var txt = ""
        for ch in s {
            if ch.isNumber {
                if !txt.isEmpty { out.append(txt); txt = "" }
                num.append(ch)
            } else {
                if !num.isEmpty { out.append(Int(num) ?? 0); num = "" }
                txt.append(ch)
            }
        }
        if !num.isEmpty { out.append(Int(num) ?? 0) }
        if !txt.isEmpty { out.append(txt) }
        return out
    }
    let sa = split(a), sb = split(b)
    for i in 0..<min(sa.count, sb.count) {
        if let x = sa[i] as? Int, let y = sb[i] as? Int {
            if x != y { return x < y }
        } else if let x = sa[i] as? String, let y = sb[i] as? String {
            if x != y { return x < y }
        } else {
            return String(describing: sa[i]) < String(describing: sb[i])
        }
    }
    return sa.count < sb.count
}

// MARK: - 素材仓库

final class ArtStore {
    static let shared = ArtStore()

    private let artDir: URL
    private var rawCache: [String: [CGImage]] = [:]      // 原始帧
    private var scaledCache: [String: [Sprite]] = [:]     // 按当前缩放
    private var mirroredCache: [String: [Sprite]] = [:]

    var catMul: Double = 1.60
    var plantMul: Double = 1.0
    var lawn: Double = 0.55
    var dockBed: Double = 0.78      // Dock 草地占屏宽的比例
    var backing: CGFloat = 2.0
    var degenerate = false

    /// 动作帧表
    private(set) var actions: [[Sprite]] = Array(repeating: [], count: Act.count)
    private(set) var actionsMirrored: [[Sprite]] = Array(repeating: [], count: Act.count)

    /// 植物 24 张（8 种 × 3 阶段）
    private(set) var plants: [Sprite] = []
    private(set) var plantRaw: [CGImage] = []
    /// 蝴蝶 4 张
    private(set) var bflies: [Sprite] = []
    /// 图标
    private(set) var icon: NSImage?

    private init() {
        if let env = ProcessInfo.processInfo.environment["WINDOW_GARDENER_ART"] {
            artDir = URL(fileURLWithPath: env)
        } else {
            artDir = Bundle.main.resourceURL?.appendingPathComponent("art")
                ?? URL(fileURLWithPath: "Resources/art")
        }
        backing = NSScreen.main?.backingScaleFactor ?? 2.0
    }

    // MARK: 缩放基准
    /// 草帽 200px → 屏幕 41 * catMul（pt）
    var catScale: Double { (41.0 * catMul) / 200.0 }
    /// 最高一株 200px → 30 * plantMul（pt）
    var plantScale: Double { (30.0 * plantMul) / 200.0 }

    func loadAll() {
        for (i, d) in kDefs.enumerated() {
            let frames = loadRaw(dir: d.name)
            rawCache[d.name] = frames
            if frames.isEmpty { NSLog("art: 缺少动作 \(d.name)") }
            _ = i
        }
        plantRaw = loadRaw(dir: "plants")
        rawCache["bfly"] = loadRaw(dir: "bfly")
        if let iconURL = Bundle.main.resourceURL?.appendingPathComponent("appicon.png"),
           let img = NSImage(contentsOf: iconURL) {
            icon = img
        }
        rebuildCat()
        rebuildPlants()
        rebuildBflies()
    }

    private func loadRaw(dir name: String) -> [CGImage] {
        let d = artDir.appendingPathComponent(name)
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: d.path) else { return [] }
        let pngs = files.filter { $0.lowercased().hasSuffix(".png") }.sorted(by: naturalCompare)
        var out: [CGImage] = []
        for f in pngs {
            guard let src = CGImageSourceCreateWithURL(d.appendingPathComponent(f) as CFURL, nil),
                  let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            out.append(img)
        }
        return out
    }

    func rebuildCat() {
        let s = catScale * Double(backing)
        actions = []
        actionsMirrored = []
        for d in kDefs {
            let raws = rawCache[d.name] ?? []
            var frames: [Sprite] = []
            frames.reserveCapacity(raws.count)
            for img in raws {
                let px = Int((Double(img.width) * s).rounded())
                let py = Int((Double(img.height) * s).rounded())
                frames.append(Sprite(image: scaleImage(img, to: max(1, px), max(1, py)),
                                     pointSize: CGSize(width: CGFloat(px) / backing, height: CGFloat(py) / backing),
                                     pixels: alphaBuffer(img, max(1, px), max(1, py), mirror: false),
                                     pw: max(1, px), ph: max(1, py)))
            }
            var mirrored: [Sprite] = []
            for img in raws {
                let px = Int((Double(img.width) * s).rounded())
                let py = Int((Double(img.height) * s).rounded())
                mirrored.append(Sprite(image: scaleImage(img, to: max(1, px), max(1, py), mirror: true),
                                       pointSize: CGSize(width: CGFloat(px) / backing, height: CGFloat(py) / backing),
                                       pixels: alphaBuffer(img, max(1, px), max(1, py), mirror: true),
                                       pw: max(1, px), ph: max(1, py)))
            }
            actions.append(frames)
            actionsMirrored.append(mirrored)
        }
    }

    func rebuildPlants() {
        let s = plantScale * Double(backing)
        plants = plantRaw.map { img in
            let px = max(1, Int((Double(img.width) * s).rounded()))
            let py = max(1, Int((Double(img.height) * s).rounded()))
            return Sprite(image: scaleImage(img, to: px, py),
                          pointSize: CGSize(width: CGFloat(px) / backing, height: CGFloat(py) / backing),
                          pixels: [], pw: px, ph: py)
        }
    }

    func rebuildBflies() {
        let s = catScale * 0.62 * Double(backing)     // 蝴蝶比猫小一档
        let raws = rawCache["bfly"] ?? []
        bflies = raws.map { img in
            let px = max(1, Int((Double(img.width) * s).rounded()))
            let py = max(1, Int((Double(img.height) * s).rounded()))
            return Sprite(image: scaleImage(img, to: px, py),
                          pointSize: CGSize(width: CGFloat(px) / backing, height: CGFloat(py) / backing),
                          pixels: [], pw: px, ph: py)
        }
    }

    // MARK: 缩放 / 镜像

    private func scaleImage(_ img: CGImage, to w: Int, _ h: Int, mirror: Bool = false) -> CGImage {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        if mirror {
            ctx.translateBy(x: CGFloat(w), y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? img
    }

    private func alphaBuffer(_ img: CGImage, _ w: Int, _ h: Int, mirror: Bool) -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        buf.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.interpolationQuality = .high
            if mirror {
                ctx.translateBy(x: CGFloat(w), y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return buf
    }
}

// MARK: - 眼神（瞳孔跟着鼠标）

struct EyeDef {
    var cx: Double, cy: Double      // 眼白中心（原始素材像素，帽檐 200 那套）
    var rx: Double, ry: Double      // 眼白半径
    var pr: Double                  // 瞳孔半径
    var ox: Double, oy: Double      // 瞳孔静态偏移（占 rx/ry 的比例）
}

enum EyeTable {
    static let idle0: [EyeDef] = [
        .init(cx: 72, cy: 100, rx: 21.5, ry: 21.5, pr: 15.5, ox: 0.13, oy: -0.05),
        .init(cx: 142, cy: 97.5, rx: 21.5, ry: 22.0, pr: 16.0, ox: -0.08, oy: -0.05),
    ]
    static let idle1: [EyeDef] = [
        .init(cx: 69, cy: 92, rx: 21.5, ry: 21.5, pr: 15.8, ox: 0.11, oy: -0.05),
        .init(cx: 139, cy: 91.5, rx: 22.5, ry: 22.0, pr: 16.0, ox: -0.08, oy: -0.06),
    ]
    static let idle2: [EyeDef] = [
        .init(cx: 68.5, cy: 101.5, rx: 21.0, ry: 21.0, pr: 15.0, ox: 0.14, oy: -0.06),
        .init(cx: 138, cy: 100, rx: 21.5, ry: 21.5, pr: 15.8, ox: -0.07, oy: -0.03),
    ]
    static let stalk: [[EyeDef]] = [
        [.init(cx: 124.5, cy: 89, rx: 23, ry: 21.5, pr: 16.8, ox: -0.08, oy: 0)],
        [.init(cx: 127, cy: 89, rx: 18.5, ry: 21.5, pr: 14.2, ox: -0.30, oy: 0.05)],
        [.init(cx: 128.5, cy: 92.5, rx: 18, ry: 21, pr: 14.2, ox: -0.29, oy: 0.02)],
        [.init(cx: 123, cy: 97.5, rx: 18.5, ry: 21, pr: 14.8, ox: -0.28, oy: 0.02)],
    ]

    /// 哪一帧能画眼睛：返回眼睛数据 + 该帧原始尺寸
    static func layout(state: Int, frame: Int) -> ([EyeDef], CGSize)? {
        if state == Act.idle {
            switch frame {
            case 0: return (idle0, CGSize(width: 219, height: 230))
            case 1: return (idle1, CGSize(width: 219, height: 230))
            case 2: return (idle2, CGSize(width: 219, height: 230))
            default: return nil
            }
        }
        if state == Act.stalk, frame >= 0, frame < stalk.count {
            return (stalk[frame], CGSize(width: 277, height: 191))
        }
        return nil
    }
}

extension ArtStore {
    /// 在已经缩放好的帧上重画眼白 + 瞳孔（瞳孔朝 gaze 方向偏），返回新图
    func gazeImage(_ sprite: Sprite, state: Int, frame: Int, gaze: CGPoint, mirrored: Bool) -> CGImage {
        guard let (eyes, raw) = EyeTable.layout(state: state, frame: frame), !eyes.isEmpty else {
            return sprite.image
        }
        let w = sprite.pw, h = sprite.ph
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return sprite.image }
        ctx.interpolationQuality = .high
        ctx.draw(sprite.image, in: CGRect(x: 0, y: 0, width: w, height: h))

        let kx = CGFloat(w) / raw.width
        let ky = CGFloat(h) / raw.height
        let gx = mirrored ? -gaze.x : gaze.x
        let gy = gaze.y

        for e in eyes {
            var rx = CGFloat(e.rx) * kx
            var ry = CGFloat(e.ry) * ky
            let pr = CGFloat(e.pr) * min(kx, ky)
            let roomX = rx - pr
            let roomY = ry - pr
            if roomX < 1.2 { continue }
            var cx = CGFloat(e.cx) * kx
            let cy = CGFloat(h) - CGFloat(e.cy) * ky        // 素材 y 从图顶算，CG 从图底算
            if mirrored { cx = CGFloat(w) - cx }
            var px = cx + CGFloat(e.ox) * rx + gx * roomX * 0.86
            var py = cy - CGFloat(e.oy) * ry - gy * roomY * 0.86
            px = min(max(px, cx - roomX), cx + roomX)
            py = min(max(py, cy - roomY), cy + roomY)

            // 眼白
            ctx.setFillColor(CGColor(red: 0.984, green: 0.984, blue: 0.984, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
            // 瞳孔
            ctx.setFillColor(CGColor(red: 0.05, green: 0.05, blue: 0.06, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2))
            // 高光
            let hr = 0.22 * pr
            ctx.setFillColor(CGColor(red: 0.99, green: 0.99, blue: 0.99, alpha: 0.95))
            ctx.fillEllipse(in: CGRect(x: px - 0.30 * pr - hr, y: py + 0.36 * pr - hr, width: hr * 2, height: hr * 2))
            _ = ry
        }
        return ctx.makeImage() ?? sprite.image
    }
}
