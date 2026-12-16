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

    /// "1,2 mi", "345 mil", "87"
    static func tokens(_ value: Int) -> String {
        value.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(locale))
    }

    /// "12.345"
    static func count(_ value: Int) -> String { value.formatted(.number.locale(locale)) }

    /// "claude-opus-5-5" vira "Opus 5.5"; "claude-3-5-sonnet-20241022" vira "Sonnet 3.5".
    static func model(_ id: String) -> String {
        let parts = id.lowercased().split(separator: "-")
            .filter { $0 != "claude" && !($0.count == 8 && $0.allSatisfy(\.isNumber)) }
        guard let family = parts.first(where: { !$0.allSatisfy(\.isNumber) }) else { return id }
        let version = parts.filter { $0.allSatisfy(\.isNumber) }.joined(separator: ".")
        return version.isEmpty ? family.capitalized : "\(family.capitalized) \(version)"
    }

    /// "Hoje", "14 de dez. – 20 de dez. de 2026", "Dezembro de 2026", "2026"
    static func period(_ period: StatsPeriod, _ interval: DateInterval, calendar: Calendar = .current) -> String {
        let start = interval.start
        switch period {
        case .day:
            if calendar.isDateInToday(start) { return "Hoje" }
            if calendar.isDateInYesterday(start) { return "Ontem" }
            return capitalized(start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale)))
        case .week:
            let last = interval.end.addingTimeInterval(-1)
            let first = start.formatted(.dateTime.day().month(.abbreviated).locale(locale))
            return "\(first) – \(last.formatted(.dateTime.day().month(.abbreviated).year().locale(locale)))"
        case .month:
            return capitalized(start.formatted(.dateTime.month(.wide).year().locale(locale)))
        case .year:
            return start.formatted(.dateTime.year().locale(locale))
        }
    }

    private static func capitalized(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
}
