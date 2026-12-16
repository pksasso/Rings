import AppKit
import Observation

/// Guarda a última leitura e decide quando vale a pena ler de novo.
@MainActor @Observable
final class UsageStore {
    private(set) var snapshot: UsageSnapshot?
    private(set) var errorMessage: String?
    private(set) var isLoading = false

    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var isPaused = false

    private static let lowPowerInterval: TimeInterval = 15 * 60

    private let settings: Settings

    init(settings: Settings, snapshot: UsageSnapshot? = nil) {
        self.settings = settings
        self.snapshot = snapshot
    }

    var isStale: Bool {
        guard let snapshot else { return true }
        return errorMessage != nil && -snapshot.fetchedAt.timeIntervalSinceNow > 2 * Self.lowPowerInterval
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(pause), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(resume), name: NSWorkspace.screensDidWakeNotification, object: nil)
        refresh()
    }

    func refresh(ifOlderThan age: TimeInterval = 0) {
        if let snapshot, errorMessage == nil, -snapshot.fetchedAt.timeIntervalSinceNow < age { return }
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                snapshot = try await UsageFetcher.fetch()
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoading = false
            onChange()
            scheduleNext()
        }
    }

    /// Com a tela apagada ninguém vê o ícone, então nada roda.
    @objc private func pause() {
        isPaused = true
        timer?.invalidate()
    }

    @objc private func resume() {
        isPaused = false
        onChange()
        // Dá um tempo para a rede voltar.
        schedule(after: 5)
    }

    func scheduleNext() {
        guard !isPaused else { return }
        var delay = TimeInterval(settings.refreshMinutes * 60)
        if ProcessInfo.processInfo.isLowPowerModeEnabled { delay = max(delay, Self.lowPowerInterval) }
        // Se uma janela vira antes disso, lê logo depois da virada.
        for reset in snapshot?.all.compactMap(\.resetsAt) ?? [] where reset > .now {
            delay = min(delay, reset.timeIntervalSinceNow + 5)
        }
        schedule(after: delay)
    }

    private func schedule(after delay: TimeInterval) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.onChange()
                self?.refresh()
            }
        }
        // Deixa o macOS juntar este despertar com outros.
        timer?.tolerance = min(delay * 0.1, 30)
    }
}
