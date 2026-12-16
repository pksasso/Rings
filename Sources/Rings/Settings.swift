import AppKit
import Observation

/// Tudo o que dá para mudar no visual dos anéis.
struct RingStyle: Codable, Equatable {
    var isMonochrome = false
    /// Cores em hexadecimal; nil usa a cor padrão do sistema.
    var sessionHex: String?
    var weekHex: String?
    var warningHex: String?
    var criticalHex: String?
    var alertsNearLimit = true
    var lineWidth = 2.0
    var trackOpacity = 0.2
    var sessionOutside = false
    var showsTimeInside = true
    var showsTimeOutside = false

    /// Com a hora no centro, traços mais grossos que isso espremem os números.
    var maxLineWidth: Double { showsTimeInside ? 2.5 : 4 }
    var effectiveLineWidth: Double { min(lineWidth, maxLineWidth) }

    func color(_ kind: RingKind, percent: Double, foreground: NSColor = .labelColor) -> NSColor {
        if alertsNearLimit {
            if percent >= 90 { return criticalColor }
            if percent >= 75 { return warningColor }
        }
        if isMonochrome { return foreground }
        return kind == .session ? sessionColor : weekColor
    }

    var sessionColor: NSColor { NSColor(hex: sessionHex) ?? .systemGreen }
    var weekColor: NSColor { NSColor(hex: weekHex) ?? .systemBlue }
    var warningColor: NSColor { NSColor(hex: warningHex) ?? .systemOrange }
    var criticalColor: NSColor { NSColor(hex: criticalHex) ?? .systemRed }
}

enum RingKind { case session, week }

extension NSColor {
    convenience init?(hex: String?) {
        guard let hex, hex.count == 6, let value = Int(hex, radix: 16) else { return nil }
        self.init(srgbRed: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255,
                  blue: Double(value & 255) / 255, alpha: 1)
    }

    var hex: String? {
        guard let color = usingColorSpace(.sRGB) else { return nil }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent]
        return parts.map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }
}

/// Preferências do app, salvas a cada mudança.
@MainActor @Observable
final class Settings {
    var style: RingStyle {
        didSet {
            guard style != oldValue else { return }
            defaults.set(try? JSONEncoder().encode(style), forKey: "style")
            onStyleChange()
        }
    }

    var refreshMinutes: Int {
        didSet {
            guard refreshMinutes != oldValue else { return }
            defaults.set(refreshMinutes, forKey: "refreshMinutes")
            onRefreshChange()
        }
    }

    @ObservationIgnored var onStyleChange: () -> Void = {}
    @ObservationIgnored var onRefreshChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var saved = defaults.data(forKey: "style").flatMap { try? JSONDecoder().decode(RingStyle.self, from: $0) }
        if saved == nil {
            saved = RingStyle()
            // Opção da primeira versão do app.
            saved?.showsTimeOutside = defaults.bool(forKey: "showTime")
        }
        style = saved ?? RingStyle()
        let minutes = defaults.integer(forKey: "refreshMinutes")
        refreshMinutes = minutes > 0 ? minutes : 5
    }
}
