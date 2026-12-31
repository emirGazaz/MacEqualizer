// Run from the repository root with make icons. Coordinates use a 1024-unit canvas.
import AppKit

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

func draw(_ size: Int, to path: String, menu: Bool = false, bypass: Bool = false) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    func capsule(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height),
               cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
    func gradient(_ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
        // Use a deterministic ramp. Dithering adds noise and bloats large PNGs.
        let dx = end.x - start.x, dy = end.y - start.y
        let ramp = colors.map { $0.components! }
        let bitmap = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                               bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let bytes = bitmap.data!.assumingMemoryBound(to: UInt8.self)
        for row in 0..<size {
            let y = (CGFloat(size - row) - 0.5) * 1024 / CGFloat(size)
            for col in 0..<size {
                let x = (CGFloat(col) + 0.5) * 1024 / CGFloat(size)
                let t = ((x - start.x) * dx + (y - start.y) * dy) / (dx * dx + dy * dy)
                let position = max(0, min(1, t)) * CGFloat(ramp.count - 1)
                let i = min(Int(position), ramp.count - 2)
                let f = position - CGFloat(i)
                let offset = row * bitmap.bytesPerRow + col * 4
                for k in 0..<3 {
                    let v = ramp[i][k] * (1 - f) + ramp[i + 1][k] * f
                    bytes[offset+k] = UInt8((v * 255).rounded())
                }
                bytes[offset+3] = 255
            }
        }
        ctx.draw(bitmap.makeImage()!, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
    }
    let factor = CGFloat(size) / (menu ? 18 : 1024)
    ctx.scaleBy(x: factor, y: factor)
    if menu {
        ctx.setFillColor(color(0))
        for (index, height) in (bypass ? [6, 10, 4, 10, 6] : [6, 16, 8, 16, 6]).enumerated() {
            ctx.addPath(capsule(CGFloat(2 + 3 * index), CGFloat(9 - height / 2), 2, CGFloat(height), 1))
            ctx.fillPath()
        }
    } else {
        let tile = capsule(100, 100, 824, 824, 190)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -12 * factor), blur: 24 * factor, color: color(0x021027, 0.3))
        ctx.addPath(tile)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(tile)
        ctx.clip()
        gradient([color(0x28384f), color(0x131e30), color(0x080f1c)],
                 CGPoint(x: 330, y: 930), CGPoint(x: 605, y: 100))
        ctx.addPath(tile)
        ctx.setStrokeColor(color(0xffffff, 0.16))
        ctx.setLineWidth(6)
        ctx.strokePath()
        ctx.restoreGState()

        // Twin peaks form an M. The same silhouette is used in the status bar.
        let heights: [CGFloat] = [198, 488, 252, 488, 198]
        for (i, height) in heights.enumerated() {
            let x = CGFloat(224 + 122 * i)
            ctx.addPath(capsule(x, 512 - height / 2, 88, height, 44))
        }
        ctx.clip()
        gradient([color(0x99ffbb), color(0x44ebd7), color(0x55b3ff)],
                 CGPoint(x: 300, y: 720), CGPoint(x: 724, y: 300))
    }
    let data = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: path))
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        try draw(size * scale, to: "build/AppIcon.iconset/icon_\(size)x\(size)\(suffix).png")
    }
}
try draw(256, to: "Artwork/Logo.png")
for scale in [1, 2] {
    let suffix = scale == 1 ? "" : "@2x"
    try draw(18 * scale, to: "Resources/EqualizerTemplate\(suffix).png", menu: true)
    try draw(18 * scale, to: "Resources/BypassTemplate\(suffix).png", menu: true, bypass: true)
}
