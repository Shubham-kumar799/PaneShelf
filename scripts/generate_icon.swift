import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output_icns_path>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
let fileManager = FileManager.default
let tempRoot = fileManager.temporaryDirectory.appendingPathComponent("PaneShelfIcon-\(UUID().uuidString)")
let iconsetURL = tempRoot.appendingPathComponent("AppIcon.iconset")

do {
    try fileManager.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
} catch {
    fputs("Failed to create temp iconset directory: \(error)\n", stderr)
    exit(1)
}

defer {
    try? fileManager.removeItem(at: tempRoot)
}

func renderIcon(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        return nil
    }

    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    guard let nsContext = NSGraphicsContext(bitmapImageRep: rep) else {
        NSGraphicsContext.restoreGraphicsState()
        return nil
    }
    NSGraphicsContext.current = nsContext
    let ctx = nsContext.cgContext

    ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // Apple HIG squircle outer inset
    let inset = size * 0.08
    let iconRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = iconRect.width * 0.225

    // Subtle drop shadow
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -size * 0.018),
        blur: size * 0.04,
        color: CGColor(red: 0.04, green: 0.05, blue: 0.12, alpha: 0.35)
    )
    let squirclePath = CGPath(
        roundedRect: iconRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )
    ctx.addPath(squirclePath)
    ctx.setFillColor(CGColor(red: 0.09, green: 0.11, blue: 0.21, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for gradient & interior elements
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.16, green: 0.20, blue: 0.42, alpha: 1.0),
        CGColor(red: 0.09, green: 0.11, blue: 0.24, alpha: 1.0),
        CGColor(red: 0.06, green: 0.07, blue: 0.16, alpha: 1.0)
    ] as CFArray
    let locations: [CGFloat] = [0.0, 0.52, 1.0]
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: locations) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
            end: CGPoint(x: iconRect.maxX, y: iconRect.minY),
            options: []
        )
    }

    // Subtle radial highlight in top-right corner
    let glowColors = [
        CGColor(red: 0.38, green: 0.52, blue: 0.98, alpha: 0.32),
        CGColor(red: 0.38, green: 0.52, blue: 0.98, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        let center = CGPoint(x: iconRect.maxX * 0.85, y: iconRect.maxY * 0.85)
        ctx.drawRadialGradient(
            glow,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: iconRect.width * 0.72,
            options: []
        )
    }

    // Inner layout frame
    let pad = iconRect.width * 0.115
    let innerRect = iconRect.insetBy(dx: pad, dy: pad)
    let gap = innerRect.width * 0.065

    // Frosted left sidebar strip
    let sidebarWidth = innerRect.width * 0.29
    let sidebarRect = CGRect(
        x: innerRect.minX,
        y: innerRect.minY,
        width: sidebarWidth,
        height: innerRect.height
    )
    let panelRadius = innerRect.width * 0.085
    let sidebarPath = CGPath(
        roundedRect: sidebarRect,
        cornerWidth: panelRadius,
        cornerHeight: panelRadius,
        transform: nil
    )
    ctx.saveGState()
    ctx.addPath(sidebarPath)
    ctx.setFillColor(CGColor(red: 0.88, green: 0.92, blue: 1.0, alpha: 0.22))
    ctx.fillPath()
    ctx.addPath(sidebarPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.36))
    ctx.setLineWidth(max(1.0, size * 0.008))
    ctx.strokePath()
    ctx.restoreGState()

    // Window-row pills inside sidebar
    let pillMarginX = sidebarRect.width * 0.16
    let pillWidth = sidebarRect.width - pillMarginX * 2
    let pillHeight = sidebarRect.height * 0.095
    let pillSpacing = sidebarRect.height * 0.075
    let pillColors: [CGColor] = [
        CGColor(red: 0.42, green: 0.68, blue: 1.0, alpha: 0.95),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.68),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.45),
        CGColor(red: 0.48, green: 0.86, blue: 0.72, alpha: 0.82)
    ]

    for (idx, pillColor) in pillColors.enumerated() {
        let topY = sidebarRect.maxY - sidebarRect.height * 0.18 - CGFloat(idx) * (pillHeight + pillSpacing)
        let pillRect = CGRect(
            x: sidebarRect.minX + pillMarginX,
            y: topY - pillHeight,
            width: idx == 2 ? pillWidth * 0.76 : pillWidth,
            height: pillHeight
        )
        let pillPath = CGPath(
            roundedRect: pillRect,
            cornerWidth: pillHeight * 0.48,
            cornerHeight: pillHeight * 0.48,
            transform: nil
        )
        ctx.addPath(pillPath)
        ctx.setFillColor(pillColor)
        ctx.fillPath()
    }

    // Two crisp tiled window panes on the right
    let rightX = sidebarRect.maxX + gap
    let rightWidth = innerRect.maxX - rightX
    let topPaneHeight = innerRect.height * 0.56 - gap * 0.5
    let bottomPaneHeight = innerRect.height - topPaneHeight - gap

    let topPaneRect = CGRect(
        x: rightX,
        y: innerRect.minY + bottomPaneHeight + gap,
        width: rightWidth,
        height: topPaneHeight
    )
    let bottomPaneRect = CGRect(
        x: rightX,
        y: innerRect.minY,
        width: rightWidth,
        height: bottomPaneHeight
    )

    func drawPane(_ rect: CGRect, fillTop: CGColor, fillBottom: CGColor, accentDot: CGColor) {
        let path = CGPath(
            roundedRect: rect,
            cornerWidth: panelRadius,
            cornerHeight: panelRadius,
            transform: nil
        )
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        if let paneGrad = CGGradient(colorsSpace: colorSpace, colors: [fillTop, fillBottom] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                paneGrad,
                start: CGPoint(x: rect.minX, y: rect.maxY),
                end: CGPoint(x: rect.maxX, y: rect.minY),
                options: []
            )
        }

        // Top window chrome bar
        let barHeight = rect.height * 0.24
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.28))
        ctx.fill(CGRect(x: rect.minX, y: rect.maxY - barHeight, width: rect.width, height: barHeight))

        // Tiny indicator dot on window chrome
        let dotSize = max(1.5, barHeight * 0.42)
        let dotRect = CGRect(
            x: rect.minX + barHeight * 0.42,
            y: rect.maxY - (barHeight + dotSize) * 0.5,
            width: dotSize,
            height: dotSize
        )
        ctx.setFillColor(accentDot)
        ctx.fillEllipse(in: dotRect)

        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.42))
        ctx.setLineWidth(max(1.0, size * 0.008))
        ctx.strokePath()
        ctx.restoreGState()
    }

    drawPane(
        topPaneRect,
        fillTop: CGColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 0.92),
        fillBottom: CGColor(red: 0.77, green: 0.85, blue: 1.0, alpha: 0.84),
        accentDot: CGColor(red: 0.30, green: 0.54, blue: 0.98, alpha: 1.0)
    )
    drawPane(
        bottomPaneRect,
        fillTop: CGColor(red: 0.72, green: 0.82, blue: 1.0, alpha: 0.42),
        fillBottom: CGColor(red: 0.46, green: 0.58, blue: 0.96, alpha: 0.30),
        accentDot: CGColor(red: 0.34, green: 0.80, blue: 0.66, alpha: 1.0)
    )

    // Crisp outer rim highlight
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.24))
    ctx.setLineWidth(max(1.0, size * 0.009))
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in entries {
    guard let data = renderIcon(pixelSize: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    do {
        try data.write(to: iconsetURL.appendingPathComponent(filename))
    } catch {
        fputs("Failed to write \(filename): \(error)\n", stderr)
        exit(1)
    }
}

let outputDir = outputURL.deletingLastPathComponent()
do {
    try fileManager.createDirectory(at: outputDir, withIntermediateDirectories: true)
} catch {
    fputs("Failed to create output directory: \(error)\n", stderr)
    exit(1)
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]

do {
    try process.run()
    process.waitUntilExit()
    if process.terminationStatus != 0 {
        fputs("iconutil failed with status \(process.terminationStatus)\n", stderr)
        exit(process.terminationStatus)
    }
} catch {
    fputs("Failed to invoke iconutil: \(error)\n", stderr)
    exit(1)
}

print("Generated icon at \(outputURL.path)")
