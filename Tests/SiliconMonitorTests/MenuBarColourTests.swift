import AppKit
import Testing
@testable import SiliconMonitor

@Suite @MainActor struct MenuBarColourTests {
    @Test func throttledReadoutIsPaintedOrangeNotBlack() throws {
        let black = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.black.setFill(); rect.fill(); return true
        }
        black.isTemplate = true
        let image = coloured(black, .systemOrange)
        #expect(!image.isTemplate)
        let data = try #require(image.tiffRepresentation)
        let pixel = try #require(NSBitmapImageRep(data: data)?.colorAt(x: 1, y: 1)?.usingColorSpace(.sRGB))
        #expect(pixel.redComponent > 0.8 && pixel.greenComponent > 0.3 && pixel.blueComponent < 0.4)
    }
}
