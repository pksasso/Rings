import Foundation
import Testing
@testable import Rings

private let sample = """
{"type":"system","subtype":"init"}
{"type":"assistant","usage_report":{"rate_limits":{"limits":[\
{"kind":"session","percent":42,"resets_at":"2026-12-16T19:59:59.778282+00:00","scope":null},\
{"kind":"weekly_all","percent":7.5,"resets_at":"2026-12-23T03:59:59.778305+00:00","scope":null},\
{"kind":"weekly_scoped","percent":3,"resets_at":null,"scope":{"model":{"display_name":"Opus"}}}]}}}
{"type":"result"}
"""

@Test func parsesLimitsAndRoundsResetToTheMinute() throws {
    let snapshot = try UsageParser.parse(Data(sample.utf8))
    #expect(snapshot.session?.percent == 42)
    #expect(snapshot.session?.resetsAt == (try Date("2026-12-16T20:00:00Z", strategy: .iso8601)))
    #expect(snapshot.week?.percent == 7.5)
    #expect(snapshot.others.map(\.title) == ["Semana · Opus"])
}

@Test func sessionWithoutActiveWindow() throws {
    let json = #"{"usage_report":{"rate_limits":{"limits":[{"kind":"session","percent":0,"resets_at":null}]}}}"#
    let snapshot = try UsageParser.parse(Data(json.utf8))
    #expect(snapshot.session?.resetsAt == nil)
    #expect(snapshot.week == nil)
}

@Test func missingLimitsIsAnError() {
    #expect(throws: UsageError.noLimits) { try UsageParser.parse(Data(#"{"usage_report":{"rate_limits":null}}"#.utf8)) }
}

@Test func percentDropsToZeroAfterReset() {
    let reset = Date(timeIntervalSince1970: 1000)
    let limit = UsageLimit(id: "s", title: "", percent: 80, resetsAt: reset)
    #expect(limit.percent(at: reset - 1) == 80)
    #expect(limit.percent(at: reset) == 0)
}
