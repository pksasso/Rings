import Foundation
import Testing
@testable import Rings

/// Uma resposta no formato dos registros do Claude Code, só com os campos que o app lê.
private func line(_ id: String, at time: String, model: String = "claude-opus-5-5", input: Int = 2, output: Int = 466,
                  write: Int = 21282, read: Int = 56749, cwd: String = "/Users/x/projects/Rings") -> String {
    #"{"type":"assistant","timestamp":"\#(time)","cwd":"\#(cwd)","requestId":"req_\#(id)","message":{"id":"msg_\#(id)","model":"\#(model)","usage":{"input_tokens":\#(input),"cache_creation_input_tokens":\#(write),"cache_read_input_tokens":\#(read),"output_tokens":\#(output),"output_tokens_details":{"thinking_tokens":99}}}}"#
}

@Test func readsAResponse() throws {
    let entry = try #require(TokenLogParser.entry(from: Data(line("a", at: "2026-11-22T16:32:56.649Z").utf8)))
    #expect(entry.id == "msg_a")
    #expect(entry.model == "claude-opus-5-5")
    #expect(entry.project == "Rings")
    #expect(entry.counts == TokenCounts(input: 2, output: 466, cacheWrite: 21282, cacheRead: 56749, responses: 1))
    let second = try Date("2026-11-22T16:32:56Z", strategy: .iso8601)
    #expect(abs(entry.date.timeIntervalSince(second) - 0.649) < 0.001)
}

@Test func skipsLinesWithoutUsage() {
    let user = #"{"type":"user","timestamp":"2026-11-22T16:32:56Z","message":{"role":"user","content":"usage"}}"#
    let synthetic = line("s", at: "2026-11-22T16:32:56Z", model: "<synthetic>", input: 0, output: 0, write: 0, read: 0)
    for text in [user, synthetic, "not json", ""] {
        #expect(TokenLogParser.entry(from: Data(text.utf8)) == nil)
    }
}

@Test func countsEachResponseOnce() throws {
    var ledger = TokenLedger()
    let entry = try #require(TokenLogParser.entry(from: Data(line("a", at: "2026-11-22T16:32:56Z").utf8)))
    // Fora do #expect: a macro não aceita chamar um método mutating.
    let first = ledger.add(entry)
    let second = ledger.add(entry)
    #expect(first)
    #expect(!second)
    #expect(ledger.allBuckets.map(\.counts.responses) == [1])
}

@Test func readsOnlyWhatWasAppended() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: "rings-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let folder = root.appending(path: "-Users-x-projects-Rings")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appending(path: "session.jsonl")

    // A mesma resposta duas vezes, e uma linha que ainda está sendo escrita.
    let first = line("a", at: "2026-11-22T16:32:56Z")
    let second = line("b", at: "2026-11-22T17:10:00Z", model: "claude-sonnet-5-5")
    let half = second.index(second.startIndex, offsetBy: 40)
    try (first + "\n" + first + "\n" + second[..<half]).write(to: file, atomically: true, encoding: .utf8)

    var ledger = TokenLedger()
    #expect(TokenScanner.scan(&ledger, roots: [root]))
    #expect(ledger.allBuckets.reduce(0) { $0 + $1.counts.responses } == 1)

    let handle = try FileHandle(forWritingTo: file)
    try handle.seekToEnd()
    try handle.write(contentsOf: Data((second[half...] + "\n").utf8))
    try handle.close()

    #expect(TokenScanner.scan(&ledger, roots: [root]))
    #expect(ledger.allBuckets.reduce(0) { $0 + $1.counts.responses } == 2)
    #expect(Set(ledger.allBuckets.map(\.model)) == ["claude-opus-5-5", "claude-sonnet-5-5"])
    #expect(!TokenScanner.scan(&ledger, roots: [root]))

    // Salvo e lido de volta, continua de onde parou.
    let saved = root.appending(path: "tokens.json")
    try ledger.save(to: saved)
    var loaded = TokenLedger.load(from: saved)
    #expect(!TokenScanner.scan(&loaded, roots: [root]))
    #expect(loaded.allBuckets.count == ledger.allBuckets.count)
}

@Test func weekStatistics() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    calendar.firstWeekday = 1
    func date(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }
    func bucket(_ time: String, _ model: String, _ project: String, output: Int) throws -> TokenBucket {
        TokenBucket(hour: try date(time), model: model, project: project,
                    counts: TokenCounts(input: 10, output: output, responses: 1))
    }
    let buckets = [
        try bucket("2026-12-14T10:00:00Z", "claude-opus-5-5", "Rings", output: 990),
        try bucket("2026-12-16T09:00:00Z", "claude-opus-5-5-20261101", "Rings", output: 490),
        try bucket("2026-12-16T11:00:00Z", "claude-sonnet-5-5", "Site", output: 290),
        try bucket("2026-12-21T10:00:00Z", "claude-opus-5-5", "Rings", output: 5000), // semana seguinte
    ]
    let stats = TokenStats(buckets: buckets, period: .week, reference: try date("2026-12-16T12:00:00Z"),
                           now: try date("2026-12-16T12:00:00Z"), calendar: calendar)

    #expect(stats.interval.start == (try date("2026-12-13T00:00:00Z")))
    #expect(stats.total.total == 1800)
    #expect(stats.elapsedDays == 4)
    #expect(stats.averagePerDay == 450)
    #expect(stats.activeDays == 2)
    #expect(stats.models.map(\.name) == ["Opus 5.5", "Sonnet 5.5"])
    #expect(stats.projects.map(\.name) == ["Rings", "Site"])
    #expect(stats.peak?.tokens == 1000)
    #expect(stats.points(.model).count == 3)
    #expect(stats.points(.kind).count == 8)
}

@Test func modelNames() {
    #expect(Format.model("claude-opus-5-5") == "Opus 5.5")
    #expect(Format.model("claude-sonnet-4-5-20250929") == "Sonnet 4.5")
    #expect(Format.model("claude-3-5-haiku-20241022") == "Haiku 3.5")
    #expect(Format.model("claude-fable-5-2") == "Fable 5.2")
}
