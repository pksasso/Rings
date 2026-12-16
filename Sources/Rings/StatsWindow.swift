import AppKit
import Charts
import SwiftUI

/// Janela com os gráficos de tokens. Só lê os registros enquanto está aberta.
@MainActor
final class StatsWindow: NSObject, NSWindowDelegate {
    private let store: TokenStore
    private var window: NSWindow?

    init(store: TokenStore) { self.store = store }

    func show() {
        if window == nil { window = makeWindow() }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    func makeWindow() -> NSWindow {
        let controller = NSHostingController(rootView: StatsView(store: store))
        controller.sizingOptions = .minSize
        let window = NSWindow(contentViewController: controller)
        window.title = "Estatísticas"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 760, height: 720))
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("Stats")
        return window
    }

    /// Fechada, a janela sai da memória.
    func windowWillClose(_ notification: Notification) {
        window = nil
        NSApp.becomeAccessoryUnlessWindowsRemain(closing: notification.object as? NSWindow)
    }
}

extension NSApplication {
    /// Volta a ser só um ícone na barra quando a última janela fecha.
    func becomeAccessoryUnlessWindowsRemain(closing: NSWindow?) {
        let others = windows.filter { $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) }
        if others.isEmpty { setActivationPolicy(.accessory) }
    }
}

struct StatsView: View {
    let store: TokenStore
    @State private var period = StatsPeriod.week
    @State private var reference = Date.now
    @State private var breakdown = StatsBreakdown.model

    var body: some View {
        let stats = TokenStats(buckets: store.buckets, period: period, reference: reference)
        VStack(alignment: .leading, spacing: 20) {
            header(stats)
            if store.buckets.isEmpty {
                emptyState
            } else {
                StatCards(stats: stats)
                chart(stats)
                HStack(alignment: .top, spacing: 32) {
                    ShareList(title: "Modelos", shares: stats.models, total: stats.total.total)
                    ShareList(title: "Projetos", shares: Array(stats.projects.prefix(6)), total: stats.total.total)
                }
            }
            Spacer(minLength: 0)
            footer
        }
        .padding(24)
        .frame(minWidth: 680, minHeight: 640, alignment: .topLeading)
        // Relê a cada minuto, só enquanto a janela existe.
        .task {
            while !Task.isCancelled {
                store.refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func header(_ stats: TokenStats) -> some View {
        HStack(spacing: 12) {
            Button("Anterior", systemImage: "chevron.left") { move(-1) }
            Text(Format.period(period, stats.interval))
                .font(.title2.weight(.semibold))
                .monospacedDigit()
            Button("Próximo", systemImage: "chevron.right") { move(1) }
                .disabled(stats.interval.end > .now)
            if !stats.interval.contains(.now) {
                Button("Hoje") { reference = .now }
            }
            Spacer()
            Picker("Período", selection: $period) {
                ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .labelStyle(.iconOnly)
    }

    private func move(_ step: Int) {
        reference = Calendar.current.date(byAdding: period.component, value: step, to: reference) ?? reference
    }

    private func chart(_ stats: TokenStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Tokens").font(.headline)
                Spacer()
                Picker("Separar", selection: $breakdown) {
                    ForEach(StatsBreakdown.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            Chart(stats.points(breakdown)) { point in
                BarMark(x: .value("Data", point.date, unit: period.bin), y: .value("Tokens", point.tokens))
                    .foregroundStyle(by: .value(breakdown.title, point.series))
            }
            .chartXScale(domain: stats.interval.start...stats.interval.end)
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel { if let tokens = value.as(Int.self) { Text(Format.tokens(tokens)) } }
                }
            }
            .chartLegend(position: .bottom, alignment: .leading)
            .frame(minHeight: 220)
        }
    }

    @ViewBuilder private var emptyState: some View {
        if store.isScanning || store.lastScan == nil {
            ProgressView("Lendo seus registros do Claude Code…")
                .frame(maxWidth: .infinity, minHeight: 300)
        } else {
            ContentUnavailableView("Nada por aqui ainda", systemImage: "chart.bar",
                                   description: Text("Não encontrei sessões do Claude Code neste Mac."))
                .frame(minHeight: 300)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("Conta o uso do Claude Code neste Mac. O claude.ai e outros aparelhos não aparecem aqui.")
            Spacer()
            if store.isScanning {
                ProgressView().controlSize(.small)
            } else if let date = store.lastScan {
                Text("Atualizado às \(Format.time(date))")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

struct StatCards: View {
    let stats: TokenStats

    var body: some View {
        HStack(spacing: 12) {
            let total = stats.total
            card("Total", Format.tokens(total.total),
                 "\(Format.tokens(total.input + total.output)) sem contar o cache")
            if stats.period == .day {
                card("Hora de pico", stats.peak.map { Format.time($0.date) } ?? "–",
                     stats.peak.map { Format.tokens($0.tokens) } ?? "sem uso")
            } else {
                card("Média por dia", Format.tokens(stats.averagePerDay),
                     "\(stats.activeDays) de \(stats.elapsedDays) \(stats.elapsedDays == 1 ? "dia" : "dias") com uso")
            }
            card("Respostas", Format.count(total.responses), "\(Format.tokens(total.output)) tokens de saída")
            card("Modelo principal", stats.models.first?.name ?? "–",
                 stats.models.first.map { share(of: $0.counts.total, in: total.total) } ?? "sem uso")
        }
    }

    private func card(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quinary, in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private func share(of part: Int, in whole: Int) -> String {
        "\(Format.percent(whole > 0 ? Double(part) / Double(whole) * 100 : 0)) dos tokens"
    }
}

struct ShareList: View {
    let title: String
    let shares: [TokenStats.Share]
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            if shares.isEmpty {
                Text("Sem uso no período").foregroundStyle(.secondary)
            }
            ForEach(shares) { share in
                let fraction = total > 0 ? Double(share.counts.total) / Double(total) : 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(share.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(Format.tokens(share.counts.total)).foregroundStyle(.secondary)
                        Text(Format.percent(fraction * 100)).frame(width: 40, alignment: .trailing)
                    }
                    .monospacedDigit()
                    ProgressView(value: fraction)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
