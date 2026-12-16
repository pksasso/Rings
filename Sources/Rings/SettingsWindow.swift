import AppKit
import ServiceManagement
import SwiftUI

/// Janela de ajustes no padrão do macOS, com as abas na barra de ferramentas.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let settings: Settings
    private(set) var window: NSWindow?

    init(settings: Settings) { self.settings = settings }

    func show(tab: Int = 0) {
        if window == nil { window = makeWindow(tab: tab) }
        // Com a janela aberta, vira um app comum: ganha foco e aparece no Dock e no Cmd+Tab.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }

    func makeWindow(tab: Int) -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(item("Geral", "gearshape", GeneralSettingsView(settings: settings)))
        tabs.addTabViewItem(item("Visual", "paintpalette", AppearanceSettingsView(settings: settings)))
        tabs.selectedTabViewItemIndex = tab

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    private func item(_ title: String, _ symbol: String, _ view: some View) -> NSTabViewItem {
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = .preferredContentSize
        controller.title = title
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }

    /// Fechada, a janela sai da memória.
    func windowWillClose(_ notification: Notification) {
        if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() }
        window = nil
        NSApp.becomeAccessoryUnlessWindowsRemain(closing: notification.object as? NSWindow)
    }
}

struct GeneralSettingsView: View {
    @Bindable var settings: Settings

    var body: some View {
        Form {
            Section { LoginToggle() }
            Section {
                Picker("Atualizar a cada", selection: $settings.refreshMinutes) {
                    ForEach([2, 5, 10, 15, 30], id: \.self) { Text("\($0) min").tag($0) }
                }
            } footer: {
                Text("O uso também é lido logo após cada virada e ao abrir o painel. No modo de pouca energia, o intervalo é de pelo menos 15 min.")
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct LoginToggle: View {
    @State private var status = SMAppService.mainApp.status
    @State private var errorMessage: String?

    var body: some View {
        Toggle(isOn: Binding(get: { status == .enabled || status == .requiresApproval }, set: setEnabled)) {
            Text("Abrir ao iniciar o Mac")
            if let errorMessage {
                Text(errorMessage)
            } else if status == .requiresApproval {
                Text("Falta permitir em Ajustes do Sistema › Geral › Itens de Início.")
            }
        }
        if status == .requiresApproval {
            Button("Abrir Itens de Início") { SMAppService.openSystemSettingsLoginItems() }
        }
    }

    private func setEnabled(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }
}

struct AppearanceSettingsView: View {
    @Bindable var settings: Settings

    var body: some View {
        Form {
            Section { IconPreview(style: settings.style) }
            Section("Horário da virada") {
                Toggle("Mostrar dentro dos anéis", isOn: $settings.style.showsTimeInside)
                Toggle("Mostrar ao lado dos anéis", isOn: $settings.style.showsTimeOutside)
            }
            Section("Cores") {
                Picker("Estilo", selection: $settings.style.isMonochrome) {
                    Text("Colorido").tag(false)
                    Text("Monocromático").tag(true)
                }
                .pickerStyle(.segmented)
                if !settings.style.isMonochrome {
                    HexColorPicker("Janela de 5 h", hex: $settings.style.sessionHex, color: settings.style.sessionColor)
                    HexColorPicker("Semana", hex: $settings.style.weekHex, color: settings.style.weekColor)
                }
                Toggle("Mudar de cor perto do limite", isOn: $settings.style.alertsNearLimit)
                if settings.style.alertsNearLimit {
                    HexColorPicker("A partir de 75%", hex: $settings.style.warningHex, color: settings.style.warningColor)
                    HexColorPicker("A partir de 90%", hex: $settings.style.criticalHex, color: settings.style.criticalColor)
                }
            }
            Section("Anéis") {
                Picker("Anel de fora", selection: $settings.style.sessionOutside) {
                    Text("Semana").tag(false)
                    Text("Janela de 5 h").tag(true)
                }
                Slider(value: lineWidth, in: 1...settings.style.maxLineWidth) { Text("Espessura") }
                Slider(value: $settings.style.trackOpacity, in: 0...0.5) { Text("Fundo dos anéis") }
            }
            Section {
                Button("Restaurar padrão") { settings.style = RingStyle() }
                    .disabled(settings.style == RingStyle())
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 620)
    }

    private var lineWidth: Binding<Double> {
        Binding(get: { settings.style.effectiveLineWidth }, set: { settings.style.lineWidth = $0 })
    }
}

/// Mostra os anéis ampliados numa barra clara e numa escura, com uso normal e perto do limite.
struct IconPreview: View {
    let style: RingStyle

    var body: some View {
        HStack(spacing: 12) {
            bar(background: Color(white: 0.95), foreground: .black)
            bar(background: Color(white: 0.13), foreground: .white)
        }
        .accessibilityHidden(true)
    }

    private func bar(background: Color, foreground: NSColor) -> some View {
        HStack(spacing: 14) {
            sample(session: 45, week: 25, foreground: foreground)
            sample(session: 80, week: 92, foreground: foreground)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 76)
        .background(background, in: .rect(cornerRadius: 10))
    }

    private func sample(session: Double, week: Double, foreground: NSColor) -> some View {
        let icon = StatusIcon(session: session, week: week, center: style.showsTimeInside ? "17" : "",
                              isDimmed: false, style: style)
        return HStack(spacing: 4) {
            Image(nsImage: icon.image(scale: 2, foreground: foreground))
            if style.showsTimeOutside {
                Text("17:00")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(Color(nsColor: foreground))
                    .fixedSize()
            }
        }
    }
}

struct HexColorPicker: View {
    let title: LocalizedStringKey
    @Binding var hex: String?
    let color: NSColor

    init(_ title: LocalizedStringKey, hex: Binding<String?>, color: NSColor) {
        self.title = title
        _hex = hex
        self.color = color
    }

    var body: some View {
        ColorPicker(title, selection: Binding(get: { Color(nsColor: color) }, set: { hex = NSColor($0).hex }),
                    supportsOpacity: false)
    }
}
