import SwiftUI

struct PanelView: View {
    let store: UsageStore
    let settings: Settings
    let openSettings: () -> Void
    var openStats: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            if let snapshot = store.snapshot {
                // Só existe com o painel aberto, então a contagem não custa nada em repouso.
                TimelineView(.everyMinute) { context in
                    UsageSummary(snapshot: snapshot, style: settings.style, now: context.date)
                }
            } else if store.errorMessage == nil {
                ProgressView("Lendo seu uso…")
                    .frame(maxWidth: .infinity, minHeight: 160)
            }
            if let message = store.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            PanelFooter(store: store, openSettings: openSettings, openStats: openStats)
        }
        .padding(16)
        .frame(width: 280)
    }
}

struct UsageSummary: View {
    let snapshot: UsageSnapshot
    let style: RingStyle
    let now: Date

    private var reset: Date? { snapshot.session?.resetsAt.flatMap { $0 > now ? $0 : nil } }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                ring(style.sessionOutside ? .session : .week)
                ring(style.sessionOutside ? .week : .session)
                    .padding(15)
                VStack(spacing: 1) {
                    Text(reset.map(Format.time) ?? "Livre")
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                    Text(reset.map { "em \(Format.remaining(until: $0, from: now))" } ?? "sem janela")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 148, height: 148)
            .accessibilityElement(children: .combine)

            VStack(spacing: 10) {
                ForEach(snapshot.all) { limit in
                    LimitRow(limit: limit, color: color(limit, limit.id == snapshot.session?.id ? .session : .week), now: now)
                }
            }
        }
    }

    private func color(_ limit: UsageLimit?, _ kind: RingKind) -> Color {
        Color(nsColor: style.color(kind, percent: limit?.percent(at: now) ?? 0))
    }

    private func ring(_ kind: RingKind) -> some View {
        let limit = kind == .session ? snapshot.session : snapshot.week
        return Ring(percent: limit?.percent(at: now) ?? 0, color: color(limit, kind))
    }
}

struct Ring: View {
    let percent: Double
    let color: Color

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 11)
            if percent > 0 {
                Circle()
                    .trim(from: 0, to: min(percent / 100, 1))
                    .stroke(color, style: StrokeStyle(lineWidth: 11, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(5.5)
    }
}

struct LimitRow: View {
    let limit: UsageLimit
    let color: Color
    let now: Date

    var body: some View {
        let percent = limit.percent(at: now)
        HStack(spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(limit.title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(Format.percent(percent))
                .font(.title3.weight(.medium))
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        guard let reset = limit.resetsAt, reset > now else { return "Sem janela ativa" }
        return "Vira \(Format.reset(reset))"
    }
}

struct PanelFooter: View {
    let store: UsageStore
    let openSettings: () -> Void
    let openStats: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let date = store.snapshot?.fetchedAt {
                Text("Atualizado às \(Format.time(date))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Atualizar", systemImage: "arrow.clockwise") { store.refresh() }
                .disabled(store.isLoading)
            Button("Estatísticas", systemImage: "chart.bar.xaxis", action: openStats)
            Menu("Opções", systemImage: "gearshape") {
                Button("Ajustes…", action: openSettings)
                Divider()
                Button("Encerrar Rings") { NSApp.terminate(nil) }
            }
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }
}
