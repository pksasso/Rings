import Foundation
import Observation

enum StatsPeriod: String, CaseIterable, Identifiable {
    case day, week, month, year

    var id: Self { self }

    var title: String {
        switch self {
        case .day: "Dia"
        case .week: "Semana"
        case .month: "Mês"
        case .year: "Ano"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    /// O pedaço de tempo de cada barra do gráfico.
    var bin: Calendar.Component {
        switch self {
        case .day: .hour
        case .week, .month: .day
        case .year: .month
        }
    }
}

enum StatsBreakdown: String, CaseIterable, Identifiable {
    case model, kind

    var id: Self { self }

    var title: String {
        switch self {
        case .model: "Por modelo"
        case .kind: "Por tipo"
        }
    }
}

/// Os números de um período: um dia, uma semana, um mês ou um ano.
struct TokenStats {
    struct Point: Identifiable {
        var id: String { "\(date.timeIntervalSince1970)-\(series)" }
        let date: Date
        let series: String
        let tokens: Int
    }

    struct Share: Identifiable {
        var id: String { name }
        let name: String
        let counts: TokenCounts
    }

    let period: StatsPeriod
    let interval: DateInterval
    /// Dias do período até agora; um período futuro conta como 1.
    let elapsedDays: Int
    private(set) var total = TokenCounts()
    private(set) var models: [Share] = []
    private(set) var projects: [Share] = []
    private(set) var activeDays = 0
    private var bins: [Date: [String: TokenCounts]] = [:]

    init(buckets: [TokenBucket], period: StatsPeriod, reference: Date, now: Date = .now, calendar: Calendar = .current) {
        self.period = period
        interval = calendar.dateInterval(of: period.component, for: reference)
            ?? DateInterval(start: calendar.startOfDay(for: reference), duration: 86_400)
        let end = min(now, interval.end)
        elapsedDays = max(1, Int((end.timeIntervalSince(interval.start) / 86_400).rounded(.up)))

        var byModel: [String: TokenCounts] = [:]
        var byProject: [String: TokenCounts] = [:]
        var days: Set<Date> = []
        for bucket in buckets where bucket.hour >= interval.start && bucket.hour < interval.end {
            let model = Format.model(bucket.model)
            let bin = calendar.dateInterval(of: period.bin, for: bucket.hour)?.start ?? bucket.hour
            bins[bin, default: [:]][model, default: TokenCounts()] += bucket.counts
            byModel[model, default: TokenCounts()] += bucket.counts
            byProject[bucket.project, default: TokenCounts()] += bucket.counts
            total += bucket.counts
            days.insert(calendar.startOfDay(for: bucket.hour))
        }
        activeDays = days.count
        models = Self.ranked(byModel)
        projects = Self.ranked(byProject)
    }

    private static func ranked(_ totals: [String: TokenCounts]) -> [Share] {
        totals.map { Share(name: $0.key, counts: $0.value) }
            .sorted { ($0.counts.total, $1.name) > ($1.counts.total, $0.name) }
    }

    var averagePerDay: Int { total.total / elapsedDays }

    /// A barra mais alta do gráfico.
    var peak: (date: Date, tokens: Int)? {
        bins.map { entry in (date: entry.key, tokens: entry.value.values.reduce(TokenCounts(), +).total) }
            .max { $0.tokens < $1.tokens }
    }

    func points(_ breakdown: StatsBreakdown) -> [Point] {
        bins.sorted { $0.key < $1.key }.flatMap { entry -> [Point] in
            switch breakdown {
            case .model:
                return entry.value.sorted { $0.key < $1.key }
                    .map { Point(date: entry.key, series: $0.key, tokens: $0.value.total) }
            case .kind:
                let counts = entry.value.values.reduce(TokenCounts(), +)
                return Self.kinds(counts).map { Point(date: entry.key, series: $0.name, tokens: $0.tokens) }
            }
        }
    }

    /// Os quatro tipos de token, na ordem em que aparecem empilhados.
    static func kinds(_ counts: TokenCounts) -> [(name: String, tokens: Int)] {
        [("Saída", counts.output), ("Entrada", counts.input),
         ("Cache: escrita", counts.cacheWrite), ("Cache: leitura", counts.cacheRead)]
    }
}

/// Mantém os totais de tokens em dia. Só lê os registros quando a janela de estatísticas pede.
@MainActor @Observable
final class TokenStore {
    private(set) var buckets: [TokenBucket] = []
    private(set) var isScanning = false
    private(set) var lastScan: Date?

    @ObservationIgnored private var ledger: TokenLedger?
    private let roots: [URL]
    private let fileURL: URL

    init(roots: [URL] = TokenScanner.defaultRoots(), fileURL: URL = TokenLedger.fileURL) {
        self.roots = roots
        self.fileURL = fileURL
    }

    /// Para as imagens do README e os testes.
    convenience init(buckets: [TokenBucket]) {
        self.init(roots: [], fileURL: FileManager.default.temporaryDirectory.appending(path: "rings-preview.json"))
        self.buckets = buckets
        lastScan = .now
    }

    func refresh() {
        guard !isScanning, !roots.isEmpty else { return }
        isScanning = true
        let (current, roots, fileURL) = (ledger, self.roots, self.fileURL)
        Task {
            let updated = await Task.detached(priority: .utility) {
                var ledger = current ?? TokenLedger.load(from: fileURL)
                if TokenScanner.scan(&ledger, roots: roots) { try? ledger.save(to: fileURL) }
                return ledger
            }.value
            ledger = updated
            buckets = updated.allBuckets
            lastScan = .now
            isScanning = false
        }
    }
}
