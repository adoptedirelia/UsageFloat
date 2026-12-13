import AppKit

// Render at build time only. All drawing coordinates use a 1024-point, y-up canvas.
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    let channels = [16, 8, 0].map { CGFloat((rgb >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: channels + [alpha])!
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
}

func tile() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 512, y: 924))
    for side in 0..<4 {
        let turn = CGAffineTransform(translationX: 512, y: 512).rotated(by: -.pi / 2 * CGFloat(side))
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x, y: y).applying(turn)
        }
        path.addLine(to: p(156, 412))
        path.addCurve(to: p(357, 357), control1: p(267, 412), control2: p(317, 397))
        path.addCurve(to: p(412, 156), control1: p(397, 317), control2: p(412, 267))
    }
    path.closeSubpath()
    return path
}

func draw(_ ctx: CGContext, scale: CGFloat) {
    ctx.scaleBy(x: scale, y: scale)
    let base = tile()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -15 * scale),
                  blur: 22 * scale, color: color(0x000918, 0.32))
    ctx.setFillColor(color(0x0C1426))
    ctx.addPath(base)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(base)
    ctx.clip()
    ctx.drawLinearGradient(gradient([color(0x24354E), color(0x121F36), color(0x091227)]),
                           start: CGPoint(x: 430, y: 930), end: CGPoint(x: 590, y: 95),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.setLineWidth(9)
    ctx.setStrokeColor(color(0xDBEDFF, 0.15))
    ctx.addPath(base)
    ctx.strokePath()

    func gauge(_ center: CGFloat, _ height: CGFloat, _ tint: Int, _ light: Int, _ deep: Int) {
        let width: CGFloat = 128
        let bottom: CGFloat = 264
        func pill(_ h: CGFloat) -> CGPath {
            let rect = CGRect(x: center - width / 2, y: bottom, width: width, height: h)
            return CGPath(roundedRect: rect, cornerWidth: width / 2, cornerHeight: width / 2, transform: nil)
        }
        let bar = pill(height)
        let track = pill(496)
        ctx.setFillColor(color(0xB7CEED, 0.11))
        ctx.addPath(track)
        ctx.fillPath()
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 44 * scale, color: color(tint, 0.45))
        ctx.setFillColor(color(tint))
        ctx.addPath(bar)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(bar)
        ctx.clip()
        let top = bottom + height
        ctx.drawLinearGradient(gradient([color(light), color(tint), color(deep)]),
                               start: CGPoint(x: center, y: top), end: CGPoint(x: center, y: bottom),
                               options: [])
        ctx.setLineWidth(7)
        ctx.setStrokeColor(color(0xFFFFFF, 0.19))
        ctx.addPath(bar)
        ctx.strokePath()
        let highlight = CGPoint(x: center - 15, y: top - 4)
        ctx.drawRadialGradient(gradient([color(0xFFFFFF, 0.48), color(0xFFFFFF, 0)]),
                               startCenter: highlight, startRadius: 0,
                               endCenter: highlight, endRadius: 52, options: [])
        ctx.restoreGState()
    }
    gauge(316, 310, 0xFF986A, 0xFFBD8F, 0xF77959)
    gauge(512, 496, 0x6396FF, 0x93BCFF, 0x4873EA)
    gauge(708, 218, 0x43D5AE, 0x7BE8CF, 0x25B798)
}

func render(_ pixels: Int) throws -> Data {
    // Supersampling keeps the curves smooth at Finder's small icon sizes.
    let size = max(256, pixels)
    func canvas(_ side: Int) -> CGContext {
        CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    let context = canvas(size)
    draw(context, scale: CGFloat(size) / 1024)
    let output = canvas(pixels)
    output.interpolationQuality = .high
    output.draw(context.makeImage()!, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let bitmap = NSBitmapImageRep(cgImage: output.makeImage()!)
    guard let png = bitmap.representation(using: .png, properties: [:]) else {
        throw CocoaError(.fileWriteUnknown)
    }
    return png
}

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: swift Tools/Icon.swift OUTPUT.iconset\n", stderr)
    exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let suffix = factor == 2 ? "@2x" : ""
        let name = "icon_\(points)x\(points)\(suffix).png"
        try render(points * factor).write(to: folder.appendingPathComponent(name), options: .atomic)
    }
}
