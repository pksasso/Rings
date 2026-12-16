import Foundation

/// Um limite do plano: a janela de 5 h, a semana ou a semana de um modelo.
struct UsageLimit: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let percent: Double
    let resetsAt: Date?

    /// Depois que a janela vira, o percentual antigo não vale mais.
    func percent(at now: Date) -> Double {
        if let resetsAt, resetsAt <= now { return 0 }
        return percent
    }
}

struct UsageSnapshot: Equatable, Sendable {
    var session: UsageLimit?
    var week: UsageLimit?
    var others: [UsageLimit] = []
    var fetchedAt: Date

    var all: [UsageLimit] { [session, week].compactMap(\.self) + others }
}

enum UsageError: LocalizedError, Equatable {
    case cliNotFound, timedOut, noLimits

    var errorDescription: String? {
        switch self {
        case .cliNotFound: "Não encontrei o comando claude neste Mac."
        case .timedOut: "O claude demorou demais para responder."
        case .noLimits: "O claude não informou os limites. Confira se ele está atualizado e com login feito."
        }
    }
}

enum UsageParser {
    private struct Line: Decodable {
        struct Report: Decodable { let rate_limits: RateLimits? }
        struct RateLimits: Decodable { let limits: [Limit]? }
        struct Limit: Decodable {
            let kind: String
            let percent: Double?
            let resets_at: String?
            let scope: Scope?
        }
        struct Scope: Decodable {
            struct Named: Decodable { let display_name: String? }
            let model: Named?
        }
        let usage_report: Report?
    }

    /// Lê a saída `stream-json` de `claude -p /usage` (um JSON por linha).
    static func parse(_ data: Data, now: Date = .now) throws -> UsageSnapshot {
        let decoder = JSONDecoder()
        for line in data.split(separator: UInt8(ascii: "\n")) {
            guard let limits = (try? decoder.decode(Line.self, from: line))?.usage_report?.rate_limits?.limits
            else { continue }

            var snapshot = UsageSnapshot(fetchedAt: now)
            for (index, limit) in limits.enumerated() {
                guard let percent = limit.percent else { continue }
                func make(_ title: String) -> UsageLimit {
                    UsageLimit(id: "\(limit.kind)-\(index)", title: title, percent: percent,
                               resetsAt: limit.resets_at.flatMap(parseDate))
                }
                switch limit.kind {
                case "session": snapshot.session = make("Janela de 5 h")
                case "weekly_all": snapshot.week = make("Semana")
                default: snapshot.others.append(make(limit.scope?.model?.display_name.map { "Semana · \($0)" } ?? "Outro limite"))
                }
            }
            if snapshot.session != nil || snapshot.week != nil { return snapshot }
        }
        throw UsageError.noLimits
    }

    /// O servidor manda horários como 16:59:59.778; arredonda ao minuto para virar 17:00.
    static func parseDate(_ text: String) -> Date? {
        let whole = text.replacing(/\.\d+/, with: "")
        guard let date = try? Date(whole, strategy: .iso8601) else { return nil }
        return Date(timeIntervalSince1970: (date.timeIntervalSince1970 / 60).rounded() * 60)
    }
}

/// Pergunta o uso ao CLI oficial. Não gasta tokens e não toca nas credenciais.
enum UsageFetcher {
    private static let home = FileManager.default.homeDirectoryForCurrentUser.path

    private static var cliPath: String? {
        ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude",
         "\(home)/.claude/local/claude", "\(home)/.npm-global/bin/claude"]
            .first(where: FileManager.default.isExecutableFile)
    }

    static func fetch() async throws -> UsageSnapshot {
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result { try run() })
            }
        }
        return try UsageParser.parse(data)
    }

    private static func run() throws -> Data {
        guard let cliPath else { throw UsageError.cliNotFound }
        let folder = URL.applicationSupportDirectory.appending(path: "Rings")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let process = Process()
        process.executableURL = URL(filePath: cliPath)
        process.arguments = ["-p", "/usage", "--output-format", "stream-json", "--verbose",
                             "--no-session-persistence", "--safe-mode"]
        process.currentDirectoryURL = folder
        process.qualityOfService = .utility
        process.environment = [
            "HOME": home, "USER": NSUserName(), "TMPDIR": NSTemporaryDirectory(),
            "PATH": "\((cliPath as NSString).deletingLastPathComponent):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin",
            "DISABLE_AUTOUPDATER": "1",
        ]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()

        let pid = process.processIdentifier
        let watchdog = DispatchWorkItem { kill(pid, SIGTERM) }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 45, execute: watchdog)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()
        if process.terminationReason == .uncaughtSignal { throw UsageError.timedOut }
        return data
    }
}
