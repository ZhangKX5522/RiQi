// 生成 App 图标：「最后一块砖」—— 2×2 方砖，三块青瓷由浅至深，最后一块是金缮金。
// 用法：swift Tools/make_icon.swift RiQi/Resources/Assets.xcassets/AppIcon.appiconset
import AppKit
import CoreGraphics

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func blend(_ c: UInt32, over bg: UInt32, _ a: CGFloat) -> CGColor {
    func ch(_ v: UInt32, _ s: UInt32) -> CGFloat { CGFloat((v >> s) & 0xFF) / 255 }
    let r = ch(c, 16) * a + ch(bg, 16) * (1 - a)
    let g = ch(c, 8) * a + ch(bg, 8) * (1 - a)
    let b = ch(c, 0) * a + ch(bg, 0) * (1 - a)
    return CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

func render(background: CGColor?, bricks: [CGColor], to url: URL) {
    let size = 1024
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if let background {
        ctx.setFillColor(background)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    }
    let pad: CGFloat = 248, gap: CGFloat = 44
    let brick = (CGFloat(size) - pad * 2 - gap) / 2
    let radius: CGFloat = 54
    // CoreGraphics 原点在左下：顺序为 左上、右上、左下、右下
    let origins = [
        CGPoint(x: pad, y: pad + brick + gap), CGPoint(x: pad + brick + gap, y: pad + brick + gap),
        CGPoint(x: pad, y: pad), CGPoint(x: pad + brick + gap, y: pad)
    ]
    for (o, color) in zip(origins, bricks) {
        let path = CGPath(roundedRect: CGRect(origin: o, size: CGSize(width: brick, height: brick)),
                          cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.addPath(path)
        ctx.setFillColor(color)
        ctx.fillPath()
    }
    let image = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let paper: UInt32 = 0xF6F5F1, ink: UInt32 = 0x141413

render(background: rgb(paper),
       bricks: [blend(0x7FA99B, over: paper, 0.40), blend(0x7FA99B, over: paper, 0.70),
                rgb(0x7FA99B), rgb(0xB8914A)],
       to: out.appendingPathComponent("AppIcon.png"))
render(background: rgb(ink),
       bricks: [blend(0x8FBBAC, over: ink, 0.40), blend(0x8FBBAC, over: ink, 0.70),
                rgb(0x8FBBAC), rgb(0xD2AE66)],
       to: out.appendingPathComponent("AppIcon-Dark.png"))
render(background: rgb(0x000000),
       bricks: [rgb(0xFFFFFF, 0.35), rgb(0xFFFFFF, 0.6), rgb(0xFFFFFF, 0.82), rgb(0xFFFFFF)],
       to: out.appendingPathComponent("AppIcon-Tinted.png"))
print("icons written to \(out.path)")
