import AppKit

@main struct AppIcon {
    static func main() throws {
        let dir = URL(fileURLWithPath: CommandLine.arguments[1])
        for n in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let s = n * scale
                let bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: s, pixelsHigh: s, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                    bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
                NSGraphicsContext.current = ctx
                ctx.cgContext.scaleBy(x: CGFloat(s) / 1024, y: CGFloat(s) / 1024)
                ctx.cgContext.translateBy(x: 0, y: 1024)
                ctx.cgContext.scaleBy(x: 1, y: -1)
                let shadow = NSShadow()
                shadow.shadowBlurRadius = 26
                shadow.shadowOffset = NSSize(width: 0, height: -13)
                shadow.shadowColor = NSColor(0x102221, 0.25)
                shadow.set()
                brand(CGRect(x: 100, y: 100, width: 824, height: 824))
                NSGraphicsContext.restoreGraphicsState()
                let suffix = scale == 1 ? "" : "@2x"
                let url = dir.appendingPathComponent("icon_\(n)x\(n)\(suffix).png")
                try bitmap.representation(using: .png, properties: [:])!.write(to: url)
            }
        }
    }
}
