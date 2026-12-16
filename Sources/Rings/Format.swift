import Foundation

enum Format {
    private static let locale = Locale(identifier: "pt_BR")

    /// "17" — o que cabe no centro do ícone.
    static func hour(_ date: Date) -> String {
        String(Calendar.current.component(.hour, from: date))
    }

    /// "17:00"
    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(locale))
    }

    /// "hoje às 17:00" ou "qua., 23 de dez. às 01:00"
    static func reset(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return "hoje às \(time(date))" }
        if Calendar.current.isDateInTomorrow(date) { return "amanhã às \(time(date))" }
        let day = date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(locale))
        return "\(day) às \(time(date))"
    }

    /// "4 h 12 min"
    static func remaining(until date: Date, from now: Date) -> String {
        let minutes = max(0, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        let (days, hours, rest) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        if days > 0 { return hours > 0 ? "\(days) d \(hours) h" : "\(days) d" }
        if hours > 0 { return rest > 0 ? "\(hours) h \(rest) min" : "\(hours) h" }
        return "\(rest) min"
    }

    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))%" }
}
