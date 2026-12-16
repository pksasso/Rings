import AppKit

/// O ícone da barra: dois anéis (semana e janela de 5 h) e, se ligado, a hora da virada no centro.
struct StatusIcon: Equatable {
    var session: Double
    var week: Double
    var center: String
    var isDimmed: Bool
    var style = RingStyle()

    static let side: CGFloat = 22
    private static let gap: CGFloat = 0.75

    /// `foreground` é a cor do texto e dos trilhos; a barra usa labelColor, que acompanha claro e escuro.
    @MainActor func image(scale: CGFloat = 1, foreground: NSColor = .labelColor) -> NSImage {
        let side = Self.side * scale
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            NSGraphicsContext.current?.cgContext.scaleBy(x: scale, y: scale)
            draw(in: NSRect(x: 0, y: 0, width: Self.side, height: Self.side), foreground: foreground)
            return true
        }
        // Redesenha quando a barra troca entre claro e escuro.
        image.cacheMode = .never
        return image
    }

    private func draw(in rect: NSRect, foreground: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setAlpha(isDimmed ? 0.45 : 1)

        let lineWidth = style.effectiveLineWidth
        let outer = rect.width / 2 - lineWidth / 2
        let inner = outer - lineWidth - Self.gap
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        func ring(_ kind: RingKind, _ radius: CGFloat) {
            let percent = kind == .session ? session : week
            context.setLineWidth(lineWidth)
            context.setLineCap(.round)
            drawRing(context, middle, radius, percent, track: foreground.withAlphaComponent(style.trackOpacity),
                     color: style.color(kind, percent: percent, foreground: foreground))
        }
        ring(style.sessionOutside ? .session : .week, outer)
        ring(style.sessionOutside ? .week : .session, inner)

        guard !center.isEmpty else { return }
        let hole = 2 * inner - lineWidth

        let text = NSAttributedString(string: center, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: min(8, hole * 0.66), weight: .bold),
            .foregroundColor: foreground,
            .kern: -0.4,
        ])
        // Centraliza pelo desenho dos dígitos, não pela altura da linha.
        let line = CTLineCreateWithAttributedString(text)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.textPosition = CGPoint(x: middle.x - bounds.midX, y: middle.y - bounds.midY)
        CTLineDraw(line, context)
    }

    private func drawRing(_ context: CGContext, _ center: CGPoint, _ radius: CGFloat, _ percent: Double,
                          track: NSColor, color: NSColor) {
        context.setStrokeColor(track.cgColor)
        context.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))

        let fraction = min(max(percent / 100, 0), 1)
        guard fraction > 0 else { return }
        context.setStrokeColor(color.cgColor)
        context.addArc(center: center, radius: radius, startAngle: .pi / 2,
                       endAngle: .pi / 2 - 2 * .pi * fraction, clockwise: true)
        context.strokePath()
    }
}
