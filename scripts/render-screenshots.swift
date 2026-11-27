// Renders README screenshots offscreen from `vpnglance --demo` output. It never captures the screen.
// Usage: swift scripts/render-screenshots.swift [plugin] [outdir]
import AppKit

let args = CommandLine.arguments
let plugin = args.count > 1 ? args[1] : "./vpnglance.15s.sh"
let outDir = args.count > 2 ? args[2] : "docs/screenshots"
let scale: CGFloat = 2

func demo(_ state: String) -> [String] {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/bash")
    p.arguments = [plugin, "--demo", state]
    var env = ProcessInfo.processInfo.environment
    env["VPNGLANCE_CONFIG"] = "/nonexistent"
    p.environment = env
    let pipe = Pipe()
    p.standardOutput = pipe
    try! p.run()
    p.waitUntilExit()
    let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    return text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
}

struct Item {
    var text: String
    var params: [String: String]
    var separator: Bool { text == "---" }
}

func parse(_ line: String) -> Item {
    guard let r = line.range(of: " | ") else { return Item(text: line, params: [:]) }
    let text = String(line[..<r.lowerBound])
    var params: [String: String] = [:]
    let rest = String(line[r.upperBound...])
    let scanner = Scanner(string: rest)
    scanner.charactersToBeSkipped = .whitespaces
    while !scanner.isAtEnd {
        guard let key = scanner.scanUpToString("=") else { break }
        _ = scanner.scanString("=")
        var value = ""
        if scanner.scanString("\"") != nil {
            value = scanner.scanUpToString("\"") ?? ""
            _ = scanner.scanString("\"")
        } else {
            value = scanner.scanUpToCharacters(from: .whitespaces) ?? ""
        }
        params[key] = value
    }
    return Item(text: text, params: params)
}

func color(_ spec: String?, dark: Bool) -> NSColor? {
    guard let spec else { return nil }
    let parts = spec.split(separator: ",").map(String.init)
    var hex = (dark && parts.count > 1 ? parts[1] : parts[0])
    hex.removeFirst()
    guard let v = UInt32(hex, radix: 16) else { return nil }
    return NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
                   blue: CGFloat(v & 0xff) / 255, alpha: 1)
}

func symbol(_ name: String, size: CGFloat, color: NSColor) -> NSImage? {
    guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return nil }
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    return img.withSymbolConfiguration(cfg)
}

func render(width: CGFloat, height: CGFloat, dark: Bool, to name: String, draw: (CGFloat) -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    // A flipped context makes y grow downward like a menu, and text still draws upright.
    cg.translateBy(x: 0, y: height)
    cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
        draw(height)
    }
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(outDir)/\(name)"))
    print("wrote \(outDir)/\(name)")
}

func drawText(_ s: String, at p: NSPoint, font: NSFont, color: NSColor) -> CGFloat {
    let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    let size = a.size()
    a.draw(with: NSRect(x: p.x, y: p.y, width: size.width + 2, height: size.height),
           options: [.usesLineFragmentOrigin], context: nil)
    return size.width
}

// Title pill as it appears in the menu bar.
func drawTitle(_ item: Item, at p: NSPoint, dark: Bool) {
    let fg = dark ? NSColor.white : NSColor.black
    let c = color(item.params["sfcolor"], dark: dark) ?? fg
    var x = p.x
    if let s = item.params["sfimage"], let img = symbol(s, size: 15, color: c) {
        img.draw(in: NSRect(x: x, y: p.y + 2, width: img.size.width, height: img.size.height),
                 from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        x += img.size.width + 6
    }
    _ = drawText(item.text, at: NSPoint(x: x, y: p.y), font: .systemFont(ofSize: 15, weight: .medium),
                 color: color(item.params["color"], dark: dark) ?? fg)
}

// 1. Every state's title, light and dark.
let states = ["vpn", "leak", "proxy", "split", "direct", "offline"]
render(width: 560, height: CGFloat(states.count) * 34 + 16, dark: false, to: "states.png") { _ in
    for (i, s) in states.enumerated() {
        let y = 8 + CGFloat(i) * 34
        _ = drawText(s, at: NSPoint(x: 14, y: y + 7), font: .monospacedSystemFont(ofSize: 13, weight: .regular),
                     color: .secondaryLabelColor)
        let title = parse(demo(s)[0])
        for (j, dark) in [false, true].enumerated() {
            let r = NSRect(x: 100 + CGFloat(j) * 230, y: y, width: 220, height: 30)
            (dark ? NSColor(white: 0.12, alpha: 1) : NSColor(white: 0.91, alpha: 1)).setFill()
            NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
            drawTitle(title, at: NSPoint(x: r.minX + 12, y: r.minY + 5), dark: dark)
        }
    }
}

// 2. Mocked dropdown for a demo state.
func dropdown(_ state: String, dark: Bool) {
    let lines = demo(state).filter { !$0.isEmpty }
    let title = parse(lines[0])
    let items = lines.dropFirst().map(parse).filter { (!$0.text.hasPrefix("--") || $0.separator) && !$0.text.hasPrefix("Demo data") }
    let rowH: CGFloat = 22, sepH: CGFloat = 11, menuW: CGFloat = 470
    var menuH: CGFloat = 10
    for it in items.dropFirst() { menuH += it.separator ? sepH : rowH }
    let width = menuW + 40, height = menuH + 60
    render(width: width, height: height, dark: dark, to: "dropdown-\(state)-\(dark ? "dark" : "light").png") { _ in
        let fg = dark ? NSColor.white : NSColor.black
        let dim = NSColor(white: 0.56, alpha: 1)
        (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
        NSRect(x: 0, y: 0, width: width, height: 28).fill()
        drawTitle(title, at: NSPoint(x: 26, y: 5), dark: dark)

        let menu = NSRect(x: 20, y: 34, width: menuW, height: menuH)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 12
        shadow.shadowOffset = NSSize(width: 0, height: -3)
        shadow.shadowColor = NSColor(white: 0, alpha: dark ? 0.6 : 0.25)
        shadow.set()
        (dark ? NSColor(white: 0.19, alpha: 1) : NSColor(white: 0.985, alpha: 1)).setFill()
        NSBezierPath(roundedRect: menu, xRadius: 9, yRadius: 9).fill()
        NSGraphicsContext.restoreGraphicsState()
        (dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.1)).setStroke()
        NSBezierPath(roundedRect: menu, xRadius: 9, yRadius: 9).stroke()

        var y = menu.minY + 5
        for it in items.dropFirst() {
            if it.separator {
                (dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.1)).setFill()
                NSRect(x: menu.minX + 12, y: y + sepH / 2, width: menuW - 24, height: 1).fill()
                y += sepH
                continue
            }
            let size = CGFloat(Double(it.params["size"] ?? "13") ?? 13)
            let font: NSFont = it.params["font"] == "Menlo" ? .monospacedSystemFont(ofSize: size - 0.5, weight: .regular)
                                                           : .systemFont(ofSize: size)
            let c = color(it.params["color"], dark: dark) ?? fg
            var x = menu.minX + 14
            if let s = it.params["sfimage"],
               let img = symbol(s, size: 12, color: color(it.params["sfcolor"], dark: dark) ?? (it.params["color"] != nil ? c : fg)) {
                img.draw(in: NSRect(x: x + (16 - img.size.width) / 2, y: y + (rowH - img.size.height) / 2,
                                    width: img.size.width, height: img.size.height),
                         from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                x += 22
            }
            let isHeader = it.params["size"] == "11" && it.params["color"] != nil && it.params["sfimage"] == nil
            _ = drawText(it.text, at: NSPoint(x: x, y: y + (rowH - size - 4) / 2),
                         font: isHeader ? .systemFont(ofSize: 11, weight: .semibold) : font, color: isHeader ? dim : c)
            y += rowH
        }
    }
}

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
for s in ["vpn", "leak", "split"] {
    dropdown(s, dark: false)
    dropdown(s, dark: true)
}
