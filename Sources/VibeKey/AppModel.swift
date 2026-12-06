import AppKit
import ApplicationServices
import IOKit.hid
import Observation
import ServiceManagement

@Observable
final class AppModel {
    var mappings: [Mapping] = [] { didSet { save(); updateSeize() } }
    var enabled = UserDefaults.standard.object(forKey: "enabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(enabled, forKey: "enabled"); updateSeize() }
    }
    var learning = false
    var deviceNames: [String] = []
    var lastPress: ButtonSource?          // flashes the matching row in the UI
    var hasAccessibility = AXIsProcessTrusted()
    var hasInputMonitoring = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            do { launchAtLogin ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { NSLog("VibeKey: login item: %@", error.localizedDescription) }
        }
    }

    private let hid = HIDMonitor()
    private var held: [UUID: Shortcut] = [:]   // hold-mode shortcuts currently down

    init() {
        if let data = UserDefaults.standard.data(forKey: "mappings"),
           let saved = try? JSONDecoder().decode([Mapping].self, from: data) {
            mappings = saved
        }
        hid.onEvent = { [weak self] in self?.handle($0) }
        hid.onDevicesChanged = { [weak self] in self?.devicesChanged() }
        if !hasInputMonitoring { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
        hid.start()
        Log.write("start ax=\(hasAccessibility) inputMonitoring=\(hasInputMonitoring)")
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshPermissions() }
    }

    func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func openInputMonitoringSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    func delete(_ m: Mapping) { mappings.removeAll { $0.id == m.id } }

    // MARK: - Events

    private func handle(_ e: ButtonEvent) {
        Log.write("button \(e.source.buttonName) pressed=\(e.pressed) enabled=\(enabled) learning=\(learning)")
        if e.pressed { lastPress = e.source }
        else if lastPress?.matches(e.source) == true { lastPress = nil }

        if learning {
            guard e.pressed else { return }
            learning = false
            if let i = mappings.firstIndex(where: { $0.source.matches(e.source) }) {
                lastPress = mappings[i].source
            } else {
                mappings.append(Mapping(source: e.source))
            }
            return
        }

        let active = enabled ? mappings.first { $0.enabled && $0.shortcut != nil && $0.source.matches(e.source) } : nil
        guard let m = active, let s = m.shortcut else {
            // Unmapped button on a seized device: hand its media action back to macOS.
            if enabled, isSeized(e.source), e.source.usagePage == 0x0C {
                KeySender.passthroughConsumer(usage: e.source.usage, pressed: e.pressed)
            }
            // Mapping removed while held: still release.
            if !e.pressed { releaseHeld(for: e.source) }
            return
        }

        switch m.mode {
        case .tap:
            if e.pressed { KeySender.tap(s) }
        case .hold:
            if e.pressed {
                held[m.id] = s
                KeySender.down(s)
            } else if let h = held.removeValue(forKey: m.id) {
                KeySender.up(h)
            }
        }
    }

    private func releaseHeld(for src: ButtonSource) {
        for m in mappings where m.source.matches(src) {
            if let h = held.removeValue(forKey: m.id) { KeySender.up(h) }
        }
    }

    private func isSeized(_ src: ButtonSource) -> Bool {
        hid.devices.contains { $0.seized && $0.vendorID == src.vendorID && $0.productID == src.productID }
    }

    private func devicesChanged() {
        deviceNames = hid.devices.map(\.name)
        updateSeize()
    }

    private func updateSeize() {
        let wanted: Set<[Int]> = enabled
            ? Set(mappings.filter { $0.enabled && $0.shortcut != nil }.map { [$0.source.vendorID, $0.source.productID] })
            : []
        hid.setSeized(wanted)
        if !enabled { for (_, h) in held { KeySender.up(h) }; held.removeAll() }
    }

    private func refreshPermissions() {
        let ax = AXIsProcessTrusted()
        let im = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
        if ax != hasAccessibility { hasAccessibility = ax }
        if im != hasInputMonitoring { hasInputMonitoring = im }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(mappings) {
            UserDefaults.standard.set(data, forKey: "mappings")
        }
    }
}
