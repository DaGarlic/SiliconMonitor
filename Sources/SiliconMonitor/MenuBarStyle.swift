import AppKit

/// How worried a menu bar value should look. Nothing (nil) means fine: it keeps the plain menu bar colour.
enum MenuTint: Equatable { case warn, hot }

extension Monitor {
    static func tint(temperature celsius: Double?) -> MenuTint? {
        guard let celsius else { return nil }
        return celsius >= 95 ? .hot : celsius >= 85 ? .warn : nil
    }

    /// The kernel's memory pressure level: 1 normal, 2 warning, 4 critical.
    static func tint(memoryPressure level: Int) -> MenuTint? { level >= 4 ? .hot : level >= 2 ? .warn : nil }

    static func tint(freeDiskGB gb: Double) -> MenuTint? { gb < 8 ? .hot : gb < 20 ? .warn : nil }

    /// Visual turns per second for the menu bar fan: slow at the fan's minimum, quick at its maximum. It is not the
    /// real rpm (that would be a blur); it stays below a quarter turn per frame at 15 frames a second, so it never
    /// seems to run backwards.
    static func spinRate(rpm: Double, min: Double, max: Double) -> Double? {
        guard rpm > 100 else { return nil }
        let share = max > min ? Swift.min(Swift.max((rpm - min) / (max - min), 0), 1) : 0
        return 0.3 + 2.2 * share
    }
}

func menuTintColour(_ tint: MenuTint, dark: Bool) -> NSColor {
    switch tint {
    case .hot: return .systemRed
    case .warn: return dark ? .systemYellow : NSColor(srgbRed: 0.78, green: 0.5, blue: 0, alpha: 1)   // yellow vanishes on a light bar
    }
}

/// Draws the readout as compact stacked cells (a tiny label over the value, or over a tiny graph) in one image.
/// Each cell has a fixed width, so nothing shifts as the numbers change.
///
/// `base` nil makes a template image that macOS colours for the light or dark menu bar. Colour (a warning, or the
/// orange throttle alert) can't live in a template, so then `base` is the plain text colour and `dark` says which
/// tints to use. `angle` turns the fan glyph on cells that have one.
func menuBarImage(_ cells: [Monitor.MenuCell], angle: CGFloat = 0, base: NSColor? = nil, dark: Bool = false) -> NSImage {
    let neutral = base ?? .black
    let labelFont = NSFont.systemFont(ofSize: 6.5, weight: .semibold)
    let valueFont = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .medium)
    let labelAttrs: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: neutral.withAlphaComponent(0.6), .kern: 0.3]
    let valueAttrs: [NSAttributedString.Key: Any] = [.font: valueFont, .foregroundColor: neutral]
    let graphWidth: CGFloat = 32, gap: CGFloat = 7
    let fanSize: CGFloat = 15, fanGap: CGFloat = 3
    let iconBox: CGFloat = 12, iconGap: CGFloat = 3

    func colour(of cell: Monitor.MenuCell) -> NSColor { cell.tint.map { menuTintColour($0, dark: dark) } ?? neutral }
    /// "CPU 23%" over a graph: larger than a plain label so it stays readable, the label quiet, the value in the cell's colour.
    func topLine(_ cell: Monitor.MenuCell, value: String) -> NSAttributedString {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
        let s = NSMutableAttributedString(string: cell.label + " ", attributes: [.font: font, .foregroundColor: neutral.withAlphaComponent(0.65)])
        s.append(NSAttributedString(string: value, attributes: [.font: font, .foregroundColor: colour(of: cell)]))
        return s
    }

    let widths = cells.map { cell -> CGFloat in
        if cell.history != nil { return max(topLine(cell, value: cell.sample).size().width, graphWidth).rounded(.up) }
        let sampleWidth = NSAttributedString(string: cell.sample, attributes: valueAttrs).size().width
        if cell.spinRPS != nil { return (fanSize + fanGap + sampleWidth).rounded(.up) }   // the fan sits beside its number
        if cell.icon != nil { return (iconBox + iconGap + sampleWidth).rounded(.up) }   // the icon sits beside its number
        return max(sampleWidth, NSAttributedString(string: cell.label, attributes: labelAttrs).size().width).rounded(.up)
    }
    let total = widths.reduce(0, +) + gap * CGFloat(max(cells.count - 1, 0))
    let size = NSSize(width: max(total, 1), height: 22)
    // Drawn at twice the size and scaled down, so it stays smooth when it turns.
    let fan = NSImage(systemSymbolName: "fan", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: fanSize * 2, weight: .medium)).map { coloured($0, neutral) }

    /// A small symbol for a cell's icon, painted in the quiet label colour.
    func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .semibold)).map { coloured($0, neutral.withAlphaComponent(0.8)) }
    }

    let img = NSImage(size: size, flipped: false) { rect in
        var x: CGFloat = 0
        for (cell, w) in zip(cells, widths) {
            let value = NSAttributedString(string: cell.value, attributes: {
                var a = valueAttrs; a[.foregroundColor] = colour(of: cell); return a
            }())
            if let history = cell.history {
                let top = topLine(cell, value: cell.value)
                top.draw(at: NSPoint(x: x + (w - top.size().width) / 2, y: rect.height - top.size().height))
                drawSparkline(history, capacity: cell.capacity, in: NSRect(x: x, y: 1, width: w, height: 8), colour: colour(of: cell))
            } else {
                if cell.spinRPS != nil {
                    // A fan icon beside its number: big enough to read, and no cramped stacking.
                    if let fan, let g = NSGraphicsContext.current?.cgContext {
                        g.saveGState()
                        g.translateBy(x: x + fanSize / 2, y: rect.height / 2)
                        g.rotate(by: -angle)
                        g.interpolationQuality = .high
                        fan.draw(in: NSRect(x: -fanSize / 2, y: -fanSize / 2, width: fanSize, height: fanSize))
                        g.restoreGState()
                    }
                    let room = w - fanSize - fanGap   // the number is centred in what the icon leaves, so it doesn't shift as it changes
                    value.draw(at: NSPoint(x: x + fanSize + fanGap + (room - value.size().width) / 2, y: (rect.height - valueFont.capHeight) / 2 + valueFont.descender - 0.7))   // digits centred on the fan
                } else if let name = cell.icon, let icon = symbol(name) {
                    // Icon on the left, number (and its bar) in the space that is left, centred so it doesn't shift.
                    let fit = iconBox / max(icon.size.width, icon.size.height)
                    let iw = icon.size.width * fit, ih = icon.size.height * fit
                    icon.draw(in: NSRect(x: x + (iconBox - iw) / 2, y: (rect.height - ih) / 2, width: iw, height: ih))
                    let left = x + iconBox + iconGap, room = w - iconBox - iconGap
                    // Line the digits up with the icon's own height, not the text line box, so they sit on its centre line.
                    let digitsHeight = valueFont.capHeight
                    let toBox = -valueFont.descender + 0.7   // the baseline sits this far above the bottom of the line box (plus a measured nudge: the font's line spacing is not symmetric)
                    if let level = cell.level {
                        // Digits over a bar: the pair together fills the icon's height, bar level with its bottom edge.
                        let barHeight: CGFloat = 2, barGap: CGFloat = 2
                        let bottom = (rect.height - (barHeight + barGap + digitsHeight)) / 2
                        value.draw(at: NSPoint(x: left + (room - value.size().width) / 2, y: bottom + barHeight + barGap - toBox))
                        neutral.withAlphaComponent(0.28).setFill()
                        NSBezierPath(roundedRect: NSRect(x: left, y: bottom, width: room, height: barHeight), xRadius: 1, yRadius: 1).fill()
                        colour(of: cell).setFill()
                        NSBezierPath(roundedRect: NSRect(x: left, y: bottom, width: max(2, room * CGFloat(min(max(level, 0), 100) / 100)), height: barHeight),
                                     xRadius: 1, yRadius: 1).fill()
                    } else {
                        value.draw(at: NSPoint(x: left + (room - value.size().width) / 2, y: (rect.height - digitsHeight) / 2 - toBox))   // on the icon's centre line
                    }
                } else {
                    let l = NSAttributedString(string: cell.label, attributes: labelAttrs)
                    l.draw(at: NSPoint(x: x + (w - l.size().width) / 2, y: rect.height - l.size().height - 1.5))
                    value.draw(at: NSPoint(x: x + (w - value.size().width) / 2, y: 1))   // right-aligned digits would jitter; centre instead
                }
            }
            x += w + gap
        }
        return true
    }
    img.isTemplate = base == nil
    return img
}

/// A line with a faint fill under it. `values` are 0-100; with fewer than `capacity` of them the line starts part
/// way across and grows leftwards as the minute fills, like the graphs in the card.
private func drawSparkline(_ values: [Double], capacity: Int, in r: NSRect, colour: NSColor) {
    let n = values.count
    guard n > 1 else { return }
    let cap = max(capacity, n, 2)
    func point(_ i: Int) -> NSPoint {
        NSPoint(x: r.minX + r.width * CGFloat(i + cap - n) / CGFloat(cap - 1),
                y: r.minY + r.height * CGFloat(min(max(values[i], 0), 100) / 100))
    }
    let line = NSBezierPath()
    line.move(to: point(0))
    for i in 1..<n { line.line(to: point(i)) }
    let fill = line.copy() as! NSBezierPath
    fill.line(to: NSPoint(x: point(n - 1).x, y: r.minY))
    fill.line(to: NSPoint(x: point(0).x, y: r.minY))
    fill.close()
    colour.withAlphaComponent(0.28).setFill()
    fill.fill()
    colour.setStroke()
    line.lineWidth = 1.2
    line.lineJoinStyle = .round
    line.stroke()
}
