import AppKit
import Testing
@testable import SiliconMonitor

@Suite @MainActor struct MenuBarStyleTests {
    @Test func warningThresholds() {
        #expect(Monitor.tint(temperature: 70) == nil)
        #expect(Monitor.tint(temperature: 85) == .warn)
        #expect(Monitor.tint(temperature: 95) == .hot)
        #expect(Monitor.tint(temperature: nil) == nil)
        #expect(Monitor.tint(memoryPressure: 1) == nil)
        #expect(Monitor.tint(memoryPressure: 2) == .warn)
        #expect(Monitor.tint(memoryPressure: 4) == .hot)
        #expect(Monitor.tint(freeDiskGB: 100) == nil)
        #expect(Monitor.tint(freeDiskGB: 15) == .warn)
        #expect(Monitor.tint(freeDiskGB: 5) == .hot)
    }

    @Test func fanSpinsOnlyWhileTheFanTurnsAndNeverTooFast() throws {
        #expect(Monitor.spinRate(rpm: 0, min: 2000, max: 8000) == nil)
        let slow = try #require(Monitor.spinRate(rpm: 2000, min: 2000, max: 8000))
        let fast = try #require(Monitor.spinRate(rpm: 9000, min: 2000, max: 8000))
        #expect(slow < fast)
        #expect(fast <= 2.5)   // under a quarter turn per frame at 15 frames a second
    }

    @Test func plainReadoutStaysATemplateAndColouredOneDoesNot() {
        let cells = [Monitor.MenuCell(label: "CPU", value: "23%", sample: "100%")]
        #expect(menuBarImage(cells).isTemplate)
        #expect(!menuBarImage(cells, base: .white, dark: true).isTemplate)
    }

    @Test func graphCellDrawsAndTintShowsInThePixels() throws {
        var hot = Monitor.MenuCell(label: "CPU°", value: "97°", sample: "212°")
        hot.tint = .hot
        var graph = Monitor.MenuCell(label: "GPU", value: "40%", sample: "100%")
        graph.history = (0..<30).map { Double($0 * 3) }
        var fan = Monitor.MenuCell(label: "FAN", value: "2400", sample: "9999")
        fan.spinRPS = 1
        let image = menuBarImage([hot, graph, fan], angle: 1, base: .white, dark: true)
        #expect(image.size.height == 22 && image.size.width > 60)
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        var reds = 0
        for x in 0..<rep.pixelsWide { for y in 0..<rep.pixelsHigh {
            if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), c.alphaComponent > 0.5, c.redComponent > 0.8, c.greenComponent < 0.4 { reds += 1 }
        } }
        #expect(reds > 5)   // the hot value is drawn red
    }

    @Test func compactStyleSwapsLabelsForIconsAndPercentSignsForBars() {
        let cpu = Monitor.compact(Monitor.MenuCell(label: "CPU", value: "23%", sample: "100%"))
        #expect(cpu.icon == "cpu" && cpu.value == "23" && cpu.sample == "100" && cpu.level == 23)
        let temp = Monitor.compact(Monitor.MenuCell(label: "CPU°", value: "97°", sample: "212°"))
        #expect(temp.icon == "cpu" && temp.value == "97°" && temp.level == nil)
        var fan = Monitor.MenuCell(label: "FAN", value: "0", sample: "9999"); fan.spinRPS = 0
        #expect(Monitor.compact(fan).icon == nil)   // the fan already has its own glyph
        var graph = Monitor.MenuCell(label: "CPU", value: "23%", sample: "100%"); graph.history = [1, 2, 3]
        #expect(Monitor.compact(graph).icon == nil)   // graphs keep their text header
    }
}

@Suite @MainActor struct MenuBarExclusiveTests {
    @Test func iconsAndGraphsTurnEachOtherOff() {
        let m = Monitor()
        m.menuCompact = true; m.menuGraphs = true
        #expect(m.menuGraphs && !m.menuCompact)
        m.menuCompact = true
        #expect(m.menuCompact && !m.menuGraphs)
    }
}
