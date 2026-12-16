import AppKit
import SwiftUI
import Testing
@testable import Rings

/// Gera as imagens do README com dados de exemplo: RENDER_DIR=docs swift test
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["RENDER_DIR"] != nil))
struct RenderTests {
    private let folder = URL(filePath: ProcessInfo.processInfo.environment["RENDER_DIR"] ?? ".")

    private func settings() throws -> Rings.Settings {
        let name = "RingsRender"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return Rings.Settings(defaults: defaults)
    }

    @Test func menuBar() throws {
        var mono = RingStyle()
        mono.isMonochrome = true
        var outside = RingStyle()
        outside.showsTimeInside = false
        outside.showsTimeOutside = true
        outside.lineWidth = 3
        let samples = [(RingStyle(), 42.0, 18.0), (RingStyle(), 80, 92), (mono, 42, 18), (outside, 42, 18)]

        func bar(_ background: Color, _ foreground: NSColor) -> some View {
            HStack(spacing: 44) {
                ForEach(samples.indices, id: \.self) { index in
                    let (style, session, week) = samples[index]
                    HStack(spacing: 8) {
                        Image(nsImage: StatusIcon(session: session, week: week, center: style.showsTimeInside ? "17" : "",
                                                  isDimmed: false, style: style).image(scale: 3, foreground: foreground))
                        if style.showsTimeOutside {
                            Text("17:00").font(.system(size: 36)).monospacedDigit().foregroundStyle(Color(nsColor: foreground))
                        }
                    }
                }
            }
            .frame(width: 620, height: 104)
            .background(background, in: .rect(cornerRadius: 16))
        }
        let renderer = ImageRenderer(content: VStack(spacing: 12) {
            bar(Color(white: 0.13), .white)
            bar(Color(white: 0.93), .black)
        })
        renderer.scale = 2
        try save(NSBitmapImageRep(cgImage: #require(renderer.cgImage)), "menu-bar.png")
    }

    @Test func panel() async throws {
        let now = Date.now
        // Vira às 17:00 em ponto, para bater com as outras imagens.
        let calendar = Calendar.current
        let reset = try #require(calendar.nextDate(after: now, matching: DateComponents(hour: 17, minute: 0), matchingPolicy: .nextTime))
        let week = try #require(calendar.date(byAdding: .day, value: 4, to: calendar.startOfDay(for: now)))
        let snapshot = UsageSnapshot(session: UsageLimit(id: "s", title: "Janela de 5 h", percent: 42, resetsAt: reset),
                                     week: UsageLimit(id: "w", title: "Semana", percent: 18, resetsAt: week + 9 * 3600),
                                     fetchedAt: now)
        let settings = try settings()
        let view = PanelView(store: UsageStore(settings: settings, snapshot: snapshot), settings: settings) {}
            .background(Color(nsColor: .windowBackgroundColor))
        let host = NSHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        try await capture(host, "panel.png", cornerRadius: 14)
    }

    @Test func settingsWindow() async throws {
        let window = SettingsWindow(settings: try settings()).makeWindow(tab: 1)
        window.delegate = nil
        window.appearance = NSAppearance(named: .aqua)
        window.layoutIfNeeded()
        try await capture(try #require(window.contentView?.superview), "settings.png", cornerRadius: 14)
    }

    private func capture(_ view: NSView, _ name: String, cornerRadius: CGFloat) async throws {
        try await Task.sleep(for: .seconds(1))
        view.layoutSubtreeIfNeeded()
        let size = view.bounds.size
        func bitmap() throws -> NSBitmapImageRep {
            let rep = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            rep.size = size
            return rep
        }
        let source = try bitmap()
        view.cacheDisplay(in: view.bounds, to: source)

        let rounded = try bitmap()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rounded)
        let rect = NSRect(origin: .zero, size: size)
        NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).addClip()
        source.draw(in: rect)
        // Borda fina, para a janela clara não sumir numa página branca.
        NSColor.gray.withAlphaComponent(0.4).setStroke()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: cornerRadius, yRadius: cornerRadius).stroke()
        NSGraphicsContext.restoreGraphicsState()
        try save(rounded, name)
    }

    private func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: folder.appending(path: name))
    }
}
