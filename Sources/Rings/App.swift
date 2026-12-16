import AppKit
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let settings = Settings()
    private lazy var store = UsageStore(settings: settings)
    private lazy var settingsWindow = SettingsWindow(settings: settings)
    private lazy var tokens = TokenStore()
    private lazy var statsWindow = StatsWindow(store: tokens)
    private var statusItem: NSStatusItem!
    private var popover: NSPopover?
    private var shownIcon: StatusIcon?
    private var outsideClickMonitor: Any?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "Rings"
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        store.onChange = { [weak self] in self?.updateIcon() }
        settings.onStyleChange = { [weak self] in self?.updateIcon() }
        settings.onRefreshChange = { [weak self] in self?.store.scheduleNext() }
        NSApp.mainMenu = makeMenu()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(otherAppActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        updateIcon()
        store.start()
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        let now = Date.now
        let session = store.snapshot?.session
        let week = store.snapshot?.week
        let reset = session?.resetsAt.flatMap { $0 > now ? $0 : nil }

        let style = settings.style
        let icon = StatusIcon(session: session?.percent(at: now) ?? 0, week: week?.percent(at: now) ?? 0,
                              center: style.showsTimeInside ? reset.map(Format.hour) ?? "–" : "",
                              isDimmed: store.isStale, style: style)
        if icon != shownIcon {
            button.image = icon.image()
            shownIcon = icon
        }

        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.title = style.showsTimeOutside ? reset.map { " \(Format.time($0))" } ?? "" : ""
        button.imagePosition = button.title.isEmpty ? .imageOnly : .imageLeading

        let summary = store.snapshot.map { snapshot in
            snapshot.all.map { "\($0.title): \(Format.percent($0.percent(at: now)))" }.joined(separator: "\n")
                + (reset.map { "\nPróxima virada: \(Format.time($0))" } ?? "")
        } ?? store.errorMessage ?? "Lendo seu uso…"
        button.toolTip = summary
        button.setAccessibilityLabel("Uso do Claude. \(summary)")
    }

    @objc private func togglePanel() {
        if popover != nil { return closePanel() }
        guard let button = statusItem.button else { return }
        store.refresh(ifOlderThan: 60)

        let panel = PanelView(store: store, settings: settings,
                              openSettings: { [weak self] in self?.openSettings() },
                              openStats: { [weak self] in self?.openStats() })
        let controller = NSHostingController(rootView: panel)
        controller.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = controller
        popover.delegate = self
        self.popover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate()

        // O .transient só fecha sozinho se o macOS der o foco ao app, o que nem sempre acontece.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // O clique no próprio ícone já é tratado por togglePanel.
                if let icon = self.statusItem.button?.window?.frame, icon.contains(NSEvent.mouseLocation) { return }
                self.closePanel()
            }
        }
    }

    @objc private func openSettings() {
        closePanel()
        settingsWindow.show()
    }

    @objc private func openStats() {
        closePanel()
        statsWindow.show()
    }

    /// Abrir o app de novo pelo Finder leva aos ajustes.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return false
    }

    /// O menu não aparece num app de barra, mas é ele que faz ⌘W, ⌘, e ⌘Q funcionarem.
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Ajustes…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Estatísticas", action: #selector(openStats), keyEquivalent: "e").target = self
        menu.addItem(withTitle: "Fechar", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        menu.addItem(withTitle: "Encerrar Rings", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let root = NSMenu()
        root.addItem(withTitle: "Rings", action: nil, keyEquivalent: "").submenu = menu
        return root
    }

    private func closePanel() { popover?.close() }

    /// Trocar de app (Cmd+Tab, Dock) também fecha o painel, mesmo que este app nunca tenha tido o foco.
    @objc private func otherAppActivated(_ notification: Notification) {
        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if app != .current { closePanel() }
    }

    /// Fechado, o painel sai da memória.
    func popoverDidClose(_ notification: Notification) {
        popover = nil
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
    }
}
