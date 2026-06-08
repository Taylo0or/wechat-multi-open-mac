import AppKit
import CoreGraphics

// 用 CoreGraphics 绘制 App 图标：微信绿渐变圆角方 + 双气泡
func drawIcon(size: CGFloat) -> CGImage {
    let w = Int(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    let ctx = CGContext(data: nil, width: w, height: w, bitsPerComponent: 8,
                        bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = size
    let rect = CGRect(x: 0, y: 0, width: s, height: s)

    // 背景圆角方
    let corner = s * 0.225
    let path = CGPath(roundedRect: rect.insetBy(dx: s * 0.04, dy: s * 0.04),
                      cornerWidth: corner, cornerHeight: corner, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    let grad = CGGradient(colorsSpace: cs, colors: [
        CGColor(red: 0.10, green: 0.84, blue: 0.45, alpha: 1),
        CGColor(red: 0.02, green: 0.60, blue: 0.30, alpha: 1)
    ] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // 双气泡（白色圆角矩形 + 绿点）
    func bubble(cx: CGFloat, cy: CGFloat, d: CGFloat, dots: Int) {
        let h = d * 0.82
        let r = CGRect(x: cx - d / 2, y: cy - h / 2, width: d, height: h)
        let bp = CGPath(roundedRect: r, cornerWidth: d * 0.42, cornerHeight: d * 0.42, transform: nil)
        ctx.setShadow(offset: .zero, blur: d * 0.10, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.18))
        ctx.addPath(bp); ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        let dd = d * 0.14
        let total = CGFloat(dots) * dd + CGFloat(dots - 1) * dd
        var x = cx - total / 2 + dd / 2
        for _ in 0..<dots {
            ctx.setFillColor(CGColor(red: 0.027, green: 0.757, blue: 0.376, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: x - dd / 2, y: cy - dd / 2, width: dd, height: dd))
            x += dd * 2
        }
    }
    bubble(cx: s * 0.44, cy: s * 0.56, d: s * 0.40, dots: 2)
    bubble(cx: s * 0.62, cy: s * 0.40, d: s * 0.28, dots: 2)

    return ctx.makeImage()!
}

func savePNG(_ img: CGImage, to path: String) {
    let rep = NSBitmapImageRep(cgImage: img)
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: path))
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let iconset = outDir + "/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)

let specs: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]
for (name, sz) in specs {
    savePNG(drawIcon(size: sz), to: "\(iconset)/\(name).png")
}
print("iconset written: \(iconset)")
