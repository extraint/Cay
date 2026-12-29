// Gives the test Mac a colourful desktop, so that see-through glass shows in screenshots.
import AppKit

let url = URL(filePath: "/tmp/wallpaper.png")
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 768, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                              isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
for column in 0..<32 {
    NSColor(hue: CGFloat(column % 8) / 8, saturation: 0.7, brightness: 0.95, alpha: 1).setFill()
    NSRect(x: column * 32, y: 0, width: 32, height: 768).fill()
}
try bitmap.representation(using: .png, properties: [:])!.write(to: url)
try NSWorkspace.shared.setDesktopImageURL(url, for: NSScreen.main!)
print("Reduce transparency:", NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency)
