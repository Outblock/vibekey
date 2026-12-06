import SwiftUI
import AppKit

@main
struct VibeKeyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage("showInMenuBar") private var showInMenuBar = false

    var body: some Scene {
        MenuBarExtra(isInserted: $showInMenuBar) {
            MenuContent(model: delegate.model, openSettings: delegate.showWindow)
        } label: {
            Image(systemName: delegate.model.enabled ? "mic.fill" : "mic.slash")
        }
    }
}

/// Runs in the background. Opening the app again (Finder, Spotlight, Launchpad)
/// brings up the settings window, so no menu bar icon is needed.
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ note: Notification) {
        // Stay silent once set up (e.g. launched at login); otherwise show the window.
        if model.mappings.isEmpty || !model.hasAccessibility || !model.hasInputMonitoring {
            showWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    func showWindow() {
        if window == nil {
            let host = NSHostingController(rootView: MainView(model: model))
            let w = NSWindow(contentViewController: host)
            w.title = "VibeKey"
            w.setContentSize(NSSize(width: 680, height: 520))
            w.styleMask.insert([.resizable, .fullSizeContentView])
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.setActivationPolicy(.regular)   // Dock icon + ⌘-Tab while the window is open
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

struct MenuContent: View {
    @Bindable var model: AppModel
    var openSettings: () -> Void

    var body: some View {
        Toggle("Enabled", isOn: $model.enabled)
        Divider()
        ForEach(model.mappings.filter { $0.shortcut != nil }) { m in
            Text("\(m.source.buttonName)  →  \(m.shortcut!.display)")
        }
        Button("Settings…", action: openSettings).keyboardShortcut(",")
        Divider()
        Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
