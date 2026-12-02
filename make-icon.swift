// Рисует иконку Ластика и собирает Resources/AppIcon.icns
// Запуск: swift make-icon.swift
import AppKit

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.clear(CGRect(x: 0, y: 0, width: px, height: px))
    cg.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)

    // Плитка с полями: 824 из 1024, прозрачные углы
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.30).cgColor)
    NSColor.black.setFill(); tile.fill()
    cg.restoreGState()
    tile.addClip()
    NSGradient(colors: [NSColor(red: 0.20, green: 0.22, blue: 0.40, alpha: 1), NSColor(red: 0.36, green: 0.40, blue: 0.86, alpha: 1)])!
        .draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 60)
    // мягкий блик сверху
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), NSColor.white.withAlphaComponent(0)])!
        .draw(in: NSRect(x: 100, y: 512, width: 824, height: 412), angle: -90)

    // Ластик, повёрнутый на 35 градусов
    cg.saveGState()
    cg.translateBy(x: 540, y: 520)
    cg.rotate(by: 35 * .pi / 180)
    let w: CGFloat = 520, h: CGFloat = 270
    let body = NSRect(x: -w / 2, y: -h / 2, width: w, height: h)
    let shape = NSBezierPath(roundedRect: body, xRadius: 56, yRadius: 56)
    cg.setShadow(offset: CGSize(width: 0, height: -20), blur: 30, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor.white.setFill(); shape.fill()
    cg.setShadow(offset: .zero, blur: 0, color: nil)
    cg.saveGState()
    shape.addClip()
    // белая гильза
    NSGradient(colors: [NSColor(white: 1, alpha: 1), NSColor(white: 0.88, alpha: 1)])!
        .draw(in: NSRect(x: -w / 2, y: -h / 2, width: w * 0.58, height: h), angle: -90)
    // розовый рабочий конец
    NSGradient(colors: [NSColor(red: 1.0, green: 0.55, blue: 0.64, alpha: 1), NSColor(red: 0.98, green: 0.38, blue: 0.50, alpha: 1)])!
        .draw(in: NSRect(x: -w / 2 + w * 0.58, y: -h / 2, width: w * 0.42, height: h), angle: -90)
    // стык
    NSColor(white: 0, alpha: 0.10).setFill()
    NSRect(x: -w / 2 + w * 0.58 - 3, y: -h / 2, width: 6, height: h).fill()
    cg.restoreGState()
    cg.restoreGState()

    // Крошки от стирания
    let crumbs: [(CGFloat, CGFloat, CGFloat)] = [(262, 360, 26), (318, 300, 18), (230, 300, 14), (380, 262, 12), (290, 238, 9)]
    for (x, y, r) in crumbs {
        NSColor(red: 1.0, green: 0.62, blue: 0.70, alpha: 0.95).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let dir = CommandLine.arguments.dropFirst().first ?? "Resources"
let iconset = dir + "/AppIcon.iconset"
try? fm.removeItem(atPath: iconset)
try! fm.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: URL(fileURLWithPath: "\(iconset)/icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: URL(fileURLWithPath: "\(iconset)/icon_\(base)x\(base)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset, "-o", dir + "/AppIcon.icns"]
try! p.run(); p.waitUntilExit()
try? fm.removeItem(atPath: iconset)
try! render(1024).write(to: URL(fileURLWithPath: dir + "/icon-preview.png"))
print("готово")
