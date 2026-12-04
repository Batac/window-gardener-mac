import AppKit
import CoreGraphics
import QuartzCore

// MARK: - 覆盖层窗口

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override var isFloatingPanel: Bool { get { true } set { } }
}

final class SpritePanel {
    let panel: OverlayPanel
    private let layer = CALayer()
    let backing: CGFloat

    init(backing: CGFloat) {
        self.backing = max(1, backing)
        panel = OverlayPanel(contentRect: NSRect(x: 0, y: 0, width: 8, height: 8),
                             styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 8, height: 8))
        host.wantsLayer = true
        host.layer = CALayer()
        host.layer?.masksToBounds = false
        panel.contentView = host
        layer.contentsScale = self.backing
        layer.magnificationFilter = .linear
        layer.minificationFilter = .linear
        host.layer?.addSublayer(layer)
        panel.orderFrontRegardless()
        WindowList.ownWindowIDs.insert(CGWindowID(panel.windowNumber))
    }

    func show(image: CGImage, center: CGPoint, alpha: CGFloat = 1.0) {
        let w = CGFloat(image.width) / backing
        let h = CGFloat(image.height) / backing
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = backing
        layer.contents = image
        layer.frame = CGRect(x: 0, y: 0, width: w, height: h)
        layer.opacity = Float(alpha)
        CATransaction.commit()
        let rect = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        let ak = Screen.appKitRect(rect)
        panel.setFrame(ak, display: false)
        if panel.alphaValue != 1.0 { panel.alphaValue = 1.0 }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func setClickThrough(_ through: Bool) {
        if panel.ignoresMouseEvents != through { panel.ignoresMouseEvents = through }
    }

    func hide() {
        layer.contents = nil
        if panel.isVisible { panel.orderOut(nil) }
    }

    var isVisible: Bool { panel.isVisible }
}

// MARK: - 画布合成

enum Canvas {
    /// 把若干张图按各自放大/透明度画到同一张画布（都以画布中心对齐，底部对齐可选）
    static func compose(size: CGSize, backing: CGFloat, parts: [(CGImage, CGPoint, CGFloat)]) -> CGImage? {
        let w = max(1, Int((size.width * backing).rounded()))
        let h = max(1, Int((size.height * backing).rounded()))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        for (img, originPt, alpha) in parts {
            ctx.saveGState()
            ctx.setAlpha(alpha)
            let iw = CGFloat(img.width) / backing
            let ih = CGFloat(img.height) / backing
            ctx.draw(img, in: CGRect(x: originPt.x * backing, y: originPt.y * backing,
                                     width: iw * backing, height: ih * backing))
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    /// 绕中心旋转
    static func rotated(_ img: CGImage, angle: CGFloat, backing: CGFloat) -> CGImage {
        let iw = CGFloat(img.width) / backing
        let ih = CGFloat(img.height) / backing
        let c = abs(cos(angle)), s = abs(sin(angle))
        let w = iw * c + ih * s
        let h = iw * s + ih * c
        guard let ctx = CGContext(data: nil, width: max(1, Int((w * backing).rounded())),
                                  height: max(1, Int((h * backing).rounded())),
                                  bitsPerComponent: 8, bytesPerRow: max(1, Int((w * backing).rounded())) * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.translateBy(x: w * backing / 2, y: h * backing / 2)
        ctx.rotate(by: -angle)                 // 屏幕坐标 y 向下，取反才是看上去的顺时针
        ctx.draw(img, in: CGRect(x: -CGFloat(img.width) / 2, y: -CGFloat(img.height) / 2,
                                 width: CGFloat(img.width), height: CGFloat(img.height)))
        return ctx.makeImage() ?? img
    }

    /// 横向压扁（蝴蝶扇翅膀）
    static func squashed(_ img: CGImage, sx: CGFloat, backing: CGFloat) -> CGImage {
        let w = max(1, Int((CGFloat(img.width) * sx).rounded()))
        let h = img.height
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? img
    }

    static func bbox(_ size: CGSize, angle: CGFloat) -> CGSize {
        let c = abs(cos(angle)), s = abs(sin(angle))
        return CGSize(width: size.width * c + size.height * s, height: size.width * s + size.height * c)
    }
}

// MARK: - 窗台花园渲染

struct GardenPlantView {
    var u: Double          // 0..1 横向位置
    var species: Int
    var stage: Int
    var pop: Double        // 刚长出来弹一下 1→0
    var wet: Double        // 刚浇过水的高光
    var swayPhase: Double
}

enum GardenRenderer {
    private static var cachedKey = ""
    private static var cachedImage: CGImage?

    private static func lawnImage(w: Int, h: Int, lawn: Double, backing: CGFloat) -> CGImage? {
        let key = "\(w)x\(h)x\(Int(lawn * 100))x\(backing)"
        if key == cachedKey, let img = cachedImage { return img }
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        let baseH = (3.0 + 1.8 * lawn) * Double(backing)
        let grassH = (5.5 + 7.5 * lawn) * Double(backing)
        ctx.setFillColor(CGColor(red: 0.26, green: 0.48, blue: 0.24, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: Double(w), height: baseH))

        var seed: UInt64 = 0x9E3779B97F4A7C15
        func rnd() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)
        }
        let step = max(1.4, 1.7 * Double(backing))
        var x = 0.0
        while x < Double(w) {
            let hh = grassH * (0.42 + 0.58 * rnd())
            let lean = (rnd() - 0.5) * 2.4 * Double(backing)
            let a = 0.5 + 0.5 * rnd()
            let g0 = 0.52 + 0.14 * rnd()
            ctx.setFillColor(CGColor(red: 0.30 + 0.16 * rnd(), green: g0, blue: 0.26, alpha: a))
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x, y: baseH * 0.2))
            path.addLine(to: CGPoint(x: x + lean - 0.9 * Double(backing), y: baseH + hh))
            path.addLine(to: CGPoint(x: x + lean + 1.1 * Double(backing), y: baseH + hh * 0.9))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.fillPath()
            x += step
        }
        let img = ctx.makeImage()
        cachedKey = key
        cachedImage = img
        return img
    }

    /// 画一条"窗台草坪 + 花"的横条：画布底边 = 窗台上沿，草和花都从底边往上长。
    /// 注意：CGContext 坐标系 y 向上，这里所有局部 y 都从底边往上算。
    static func render(widthPt: Double, heightPt: Double, lawn: Double,
                       plants: [GardenPlantView], art: ArtStore,
                       time: Double, particles: [Particle], backing: CGFloat,
                       cornerRadius: Double = 13, fadeEnds: Bool = false) -> CGImage? {
        let w = max(1, Int((widthPt * backing).rounded()))
        let h = max(1, Int((heightPt * backing).rounded()))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))

        // 底下两个角按窗口圆角裁掉，草才不会从圆角外面支出去
        let cr = max(0, min(cornerRadius, widthPt / 3))
        if cr > 0.5 {
            let c = CGFloat(cr * Double(backing))
            let W = CGFloat(w), H = CGFloat(h)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: c, y: 0))
            path.addArc(center: CGPoint(x: c, y: c), radius: c, startAngle: .pi, endAngle: .pi * 1.5, clockwise: false)
            path.addLine(to: CGPoint(x: W - c, y: 0))
            path.addArc(center: CGPoint(x: W - c, y: c), radius: c, startAngle: .pi * 1.5, endAngle: 2 * .pi, clockwise: false)
            path.addLine(to: CGPoint(x: W, y: H))
            path.addLine(to: CGPoint(x: 0, y: H))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.clip()
        }

        // —— 草坪：静态草皮（缓存），每帧只贴一次 ——
        if let lawnImg = lawnImage(w: w, h: h, lawn: lawn, backing: backing) {
            ctx.draw(lawnImg, in: CGRect(x: 0, y: 0, width: Double(w), height: Double(h)))
        }

        // —— 花 ——
        for p in plants {
            let ai = p.species * 3 + p.stage
            guard ai >= 0, ai < art.plants.count else { continue }
            let img = art.plants[ai].image
            let iw = Double(img.width) / Double(backing)
            let ih = Double(img.height) / Double(backing)
            let popK = 1.0 + 0.16 * sin(p.pop * Double.pi)
            let drawW = iw * popK, drawH = ih * popK
            let cx = p.u * widthPt
            let sway = sin(time * 1.15 + p.swayPhase) * 0.04
            ctx.saveGState()
            ctx.translateBy(x: cx * Double(backing), y: 0)
            ctx.rotate(by: sway)
            ctx.draw(img, in: CGRect(x: -drawW * Double(backing) / 2, y: 0,
                                     width: drawW * Double(backing), height: drawH * Double(backing)))
            ctx.restoreGState()
            if p.wet > 0.02 {
                ctx.saveGState()
                ctx.setAlpha(p.wet * 0.30)
                ctx.setBlendMode(.plusLighter)
                ctx.setFillColor(CGColor(red: 0.75, green: 1.0, blue: 0.9, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: (cx - drawW * 0.28) * Double(backing), y: drawH * 0.45 * Double(backing),
                                           width: drawW * 0.56 * Double(backing), height: drawH * 0.32 * Double(backing)))
                ctx.restoreGState()
            }
        }

        // —— 水花粒子（y 从底边往上）——
        for pt in particles {
            let r = max(0.7, pt.size * Double(backing))
            ctx.setFillColor(CGColor(red: 0.60, green: 0.82, blue: 1.0, alpha: max(0, min(1, pt.life))))
            ctx.fillEllipse(in: CGRect(x: pt.x * Double(backing) - r, y: pt.y * Double(backing) - r,
                                       width: r * 2, height: r * 2))
        }

        // 落在 Dock 上时，两头做一段渐隐，草地就不会像一条被切断的横杠
        if fadeEnds {
            let fade = 90.0 * Double(backing)
            ctx.setBlendMode(.destinationOut)
            for fx in [0.0, Double(w) - fade] {
                let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [CGColor(red: 0, green: 0, blue: 0, alpha: 1),
                                               CGColor(red: 0, green: 0, blue: 0, alpha: 0)] as CFArray,
                                      locations: [0, 1])!
                ctx.saveGState()
                ctx.clip(to: CGRect(x: fx, y: 0, width: fade, height: Double(h)))
                if fx == 0 {
                    ctx.drawLinearGradient(grad, start: CGPoint(x: fx, y: 0), end: CGPoint(x: fx + fade, y: 0), options: [])
                } else {
                    ctx.drawLinearGradient(grad, start: CGPoint(x: fx + fade, y: 0), end: CGPoint(x: fx, y: 0), options: [])
                }
                ctx.restoreGState()
            }
            ctx.setBlendMode(.normal)
        }

        return ctx.makeImage()
    }
}

struct Particle {
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var size: Double
    var life: Double = 1.0
}
