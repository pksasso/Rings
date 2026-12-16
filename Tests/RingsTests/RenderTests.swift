import AppKit
import SwiftUI
import Testing
@testable import Rings

/// Gera imagens para conferência visual: RENDER_DIR=/tmp/x swift test
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["RENDER_DIR"] != nil))
func renderPreviews() throws {
    let folder = URL(filePath: ProcessInfo.processInfo.environment["RENDER_DIR"]!)
    let icons = [StatusIcon(session: 1, week: 0, center: "17", isDimmed: false),
                 StatusIcon(session: 42, week: 18, center: "9", isDimmed: false),
                 StatusIcon(session: 80, week: 55, center: "20", isDimmed: false),
                 StatusIcon(session: 96, week: 78, center: "23", isDimmed: false),
                 StatusIcon(session: 100, week: 100, center: "0", isDimmed: false),
                 StatusIcon(session: 30, week: 40, center: "–", isDimmed: true)]
    let scale = 6.0, cell = 30.0
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(cell * scale) * icons.count, pixelsHigh: Int(cell * scale) * 2,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
    for (row, name) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
        NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
            NSColor.windowBackgroundColor.setFill()
            NSRect(x: 0, y: Double(row) * cell, width: cell * Double(icons.count), height: cell).fill()
            for (column, icon) in icons.enumerated() {
                icon.image().draw(in: NSRect(x: Double(column) * cell + 4, y: Double(row) * cell + 4, width: 22, height: 22))
            }
        }
    }
    try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: "icons.png"))

    let now = Date.now
    let snapshot = UsageSnapshot(
        session: UsageLimit(id: "s", title: "Janela de 5 h", percent: 42, resetsAt: now + 4 * 3600 + 720),
        week: UsageLimit(id: "w", title: "Semana", percent: 78, resetsAt: now + 6.5 * 86400),
        others: [UsageLimit(id: "o", title: "Semana · Opus", percent: 12, resetsAt: now + 6.5 * 86400)], fetchedAt: now)
    let renderer = ImageRenderer(content: UsageSummary(snapshot: snapshot, style: RingStyle(), now: now).padding(16).frame(width: 280)
        .background(Color(white: 0.16)).environment(\.colorScheme, .dark))
    renderer.scale = 2
    try NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
        .write(to: folder.appending(path: "panel.png"))
}
