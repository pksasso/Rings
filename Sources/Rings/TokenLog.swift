import Foundation

/// Tokens somados de uma ou mais respostas do modelo.
struct TokenCounts: Codable, Equatable, Sendable {
    var input = 0
    var output = 0
    var cacheWrite = 0
    var cacheRead = 0
    var responses = 0

    var total: Int { input + output + cacheWrite + cacheRead }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(input: lhs.input + rhs.input, output: lhs.output + rhs.output,
             cacheWrite: lhs.cacheWrite + rhs.cacheWrite, cacheRead: lhs.cacheRead + rhs.cacheRead,
             responses: lhs.responses + rhs.responses)
    }

    static func += (lhs: inout Self, rhs: Self) { lhs = lhs + rhs }
}

/// Uma resposta do modelo, como o Claude Code a registra.
struct TokenEntry: Equatable, Sendable {
    var id: String?
    var date: Date
    var model: String
    var project: String
    var counts: TokenCounts
}

/// Lê uma linha dos registros de sessão do Claude Code (`~/.claude/projects/**/*.jsonl`).
/// O formato não é documentado: se os gráficos ficarem vazios, comece por aqui.
enum TokenLogParser {
    private struct Line: Decodable {
        struct Message: Decodable {
            struct Usage: Decodable {
                let input_tokens: Int?
                let output_tokens: Int?
                let cache_creation_input_tokens: Int?
                let cache_read_input_tokens: Int?
            }
            let id: String?
            let model: String?
            let usage: Usage?
        }
        let type: String?
        let timestamp: String?
        let cwd: String?
        let message: Message?
    }

    /// Só as linhas com isto podem ter uso; as outras nem são decodificadas.
    private static let markers = [Data(#""usage""#.utf8), Data(#""assistant""#.utf8)]
    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

    static func entry(from line: Data, decoder: JSONDecoder = JSONDecoder(), fallbackProject: String = "") -> TokenEntry? {
        guard markers.allSatisfy({ line.range(of: $0) != nil }),
              let parsed = try? decoder.decode(Line.self, from: Data(line)),
              parsed.type == "assistant",
              let message = parsed.message, let usage = message.usage,
              let model = message.model, !model.hasPrefix("<"),
              let date = parsed.timestamp.flatMap(parseDate)
        else { return nil }

        let counts = TokenCounts(input: usage.input_tokens ?? 0, output: usage.output_tokens ?? 0,
                                 cacheWrite: usage.cache_creation_input_tokens ?? 0,
                                 cacheRead: usage.cache_read_input_tokens ?? 0, responses: 1)
        guard counts.total > 0 else { return nil }
        let folder = parsed.cwd.map { URL(filePath: $0).lastPathComponent } ?? ""
        return TokenEntry(id: message.id, date: date, model: model,
                          project: folder.isEmpty || folder == "/" ? fallbackProject : folder, counts: counts)
    }

    static func parseDate(_ text: String) -> Date? {
        (try? Date(text, strategy: fractional)) ?? (try? Date(text, strategy: .iso8601))
    }
}

/// Uma hora de uso de um modelo num projeto.
struct TokenBucket: Codable, Equatable, Sendable {
    var hour: Date
    var model: String
    var project: String
    var counts: TokenCounts
}

/// Os totais por hora, guardados em disco. O Claude Code apaga sessões antigas
/// (30 dias, por padrão), mas o que já foi somado aqui fica.
struct TokenLedger: Codable, Sendable {
    static let currentVersion = 1

    var version = Self.currentVersion
    private(set) var buckets: [String: TokenBucket] = [:]
    /// Até onde cada arquivo já foi lido, em bytes.
    var offsets: [String: UInt64] = [:]
    /// Respostas já contadas. O Claude Code grava a mesma resposta em várias linhas
    /// e copia o histórico ao retomar uma sessão.
    private(set) var seen: Set<String> = []

    var allBuckets: [TokenBucket] { Array(buckets.values) }

    @discardableResult
    mutating func add(_ entry: TokenEntry) -> Bool {
        if let id = entry.id, !seen.insert(id).inserted { return false }
        let hour = Date(timeIntervalSince1970: (entry.date.timeIntervalSince1970 / 3600).rounded(.down) * 3600)
        let key = "\(Int(hour.timeIntervalSince1970))|\(entry.model)|\(entry.project)"
        buckets[key, default: TokenBucket(hour: hour, model: entry.model, project: entry.project, counts: TokenCounts())]
            .counts += entry.counts
        return true
    }

    static var fileURL: URL { URL.applicationSupportDirectory.appending(path: "Rings/tokens.json") }

    static func load(from url: URL) -> TokenLedger {
        guard let data = try? Data(contentsOf: url),
              let ledger = try? JSONDecoder().decode(TokenLedger.self, from: data),
              ledger.version == currentVersion
        else { return TokenLedger() }
        return ledger
    }

    func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

/// Percorre os registros e soma só o que foi acrescentado desde a última leitura.
enum TokenScanner {
    static func defaultRoots() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [home.appending(path: ".claude/projects"), home.appending(path: ".config/claude/projects")]
    }

    private static let newline = UInt8(ascii: "\n")

    /// Devolve se algo mudou.
    static func scan(_ ledger: inout TokenLedger, roots: [URL]) -> Bool {
        let decoder = JSONDecoder()
        var changed = false
        var present: Set<String> = []

        for root in roots {
            guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey])
            else { continue }
            for case let url as URL in walker where url.pathExtension == "jsonl" {
                let path = url.path(percentEncoded: false)
                present.insert(path)
                guard let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize else { continue }
                let size = UInt64(fileSize)
                var start = ledger.offsets[path] ?? 0
                // Arquivo reescrito: lê de novo; as respostas repetidas são descartadas.
                if size < start { start = 0 }
                guard size > start else { continue }
                let project = url.pathComponents.dropFirst(root.pathComponents.count).first ?? "?"
                if let end = read(url, from: start, project: project, decoder: decoder, into: &ledger), end != start {
                    ledger.offsets[path] = end
                    changed = true
                }
            }
        }
        for path in ledger.offsets.keys where !present.contains(path) {
            ledger.offsets[path] = nil
            changed = true
        }
        return changed
    }

    /// Lê até a última linha completa; uma linha ainda sendo escrita fica para a próxima vez.
    private static func read(_ url: URL, from start: UInt64, project: String, decoder: JSONDecoder,
                             into ledger: inout TokenLedger) -> UInt64? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard (try? handle.seek(toOffset: start)) != nil else { return nil }

        var consumed = start
        var pending = Data()
        while let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            pending.append(chunk)
            guard let lastNewline = pending.lastIndex(of: newline) else { continue }
            for line in pending[..<lastNewline].split(separator: newline) {
                if let entry = TokenLogParser.entry(from: line, decoder: decoder, fallbackProject: project) {
                    ledger.add(entry)
                }
            }
            consumed += UInt64(pending.distance(from: pending.startIndex, to: lastNewline) + 1)
            pending = Data(pending[pending.index(after: lastNewline)...])
        }
        return consumed
    }
}
