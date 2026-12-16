import AppKit
import Testing
@testable import Rings

@Test func hexRoundTrip() {
    #expect(NSColor(hex: "D97757")?.hex == "D97757")
    #expect(NSColor(hex: "xyz") == nil)
    #expect(NSColor(hex: nil) == nil)
}

@Test func alertColorsOverrideOnlyWhenEnabled() {
    var style = RingStyle()
    #expect(style.color(.session, percent: 80) == .systemOrange)
    #expect(style.color(.week, percent: 95) == .systemRed)
    style.alertsNearLimit = false
    style.weekHex = "D97757"
    #expect(style.color(.week, percent: 95).hex == "D97757")
    style.isMonochrome = true
    #expect(style.color(.week, percent: 95, foreground: .white) == .white)
}

@MainActor @Test func settingsPersistAndMigrate() throws {
    let name = "RingsTests-\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.set(true, forKey: "showTime")
    let settings = Settings(defaults: defaults)
    #expect(settings.style.showsTimeOutside)
    #expect(settings.refreshMinutes == 5)
    settings.style.sessionHex = "112233"
    settings.refreshMinutes = 10
    let reloaded = Settings(defaults: defaults)
    #expect(reloaded.style == settings.style)
    #expect(reloaded.refreshMinutes == 10)
}
