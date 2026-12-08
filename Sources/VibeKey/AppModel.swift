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
    var learning = false { didSet { pendingModifier = nil } }
    private var pendingModifier: ButtonSource?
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

    func delete(_ m: Mapping) {
        if let h = held.removeValue(forKey: m.id) { KeySender.up(h) }
        mappings.removeAll { $0.id == m.id }
    }

    // MARK: - Events

    private func handle(_ e: ButtonEvent) {
        // Don't log ordinary typing on external keyboards: only learning and mapped buttons.
        if learning || mappings.contains(where: { $0.source.matches(e.source) }) {
            Log.write("button \(e.source.buttonName) pressed=\(e.pressed) enabled=\(enabled) learning=\(learning)")
        }
        if e.pressed { lastPress = e.source }
        else if lastPress?.matches(e.source) == true { lastPress = nil }

        if learning {
            // A key combo (e.g. ⌃⌥⌘J from a keypad) arrives modifiers first: learn the key, not ⌃.
            let isModifier = e.source.usagePage == 0x07 && (0xE0...0xE7).contains(e.source.usage)
            if isModifier {
                if e.pressed { pendingModifier = e.source; return }
                guard pendingModifier?.matches(e.source) == true else { return }   // a key came in between
            } else if !e.pressed { return }
            pendingModifier = nil
            learning = false
            // A button can carry several gestures: give the new mapping the first unused one.
            let used = Set(mappings.filter { $0.source.matches(e.source) }.map(\.mode))
            let mode = [TriggerMode.tap, .doubleTap, .longPress].first { !used.contains($0) } ?? .tap
            mappings.append(Mapping(source: e.source, mode: mode))
            return
        }

        let active = enabled
            ? mappings.filter { $0.enabled && $0.shortcut != nil && $0.source.matches(e.source) } : []
        guard !active.isEmpty else {
            // Unmapped button on a seized device: hand its media action back to macOS.
            if enabled, isSeized(e.source), e.source.usagePage == 0x0C {
                KeySender.passthroughConsumer(usage: e.source.usage, pressed: e.pressed)
            }
            // Mapping removed while held: still release.
            if !e.pressed { releaseHeld(for: e.source) }
            return
        }
        recognize(e, active)
    }

    // MARK: - Gestures

    /// Per-button recognizer state.
    private struct GestureState {
        var taps = 0
        var longFired = false
        var tapTimer: DispatchWorkItem?
        var longTimer: DispatchWorkItem?
    }
    private var gestures: [String: GestureState] = [:]
    static let doubleTapWindow = 0.3   // seconds to wait for a second press
    static let longPressDelay = 0.5

    private func recognize(_ e: ButtonEvent, _ active: [Mapping]) {
        func mapping(_ mode: TriggerMode) -> Mapping? { active.first { $0.mode == mode } }
        let key = "\(e.source.vendorID):\(e.source.productID):\(e.source.usagePage):\(e.source.usage)"

        // Toggle: latch the shortcut down on one press, release on the next. For buttons that
        // only send short taps (e.g. Free3), this gives push-to-talk apps a held key.
        if let m = mapping(.toggle), let s = m.shortcut {
            guard e.pressed else { return }
            if let h = held.removeValue(forKey: m.id) { Log.write("gesture toggle off"); KeySender.up(h) }
            else { Log.write("gesture toggle on"); held[m.id] = s; KeySender.down(s) }
            return
        }

        // Hold sends the key down/up immediately, so it owns the button.
        if let m = mapping(.hold), let s = m.shortcut {
            if e.pressed { held[m.id] = s; KeySender.down(s) }
            else if let h = held.removeValue(forKey: m.id) { KeySender.up(h) }
            return
        }

        var st = gestures[key] ?? GestureState()
        if e.pressed {
            st.tapTimer?.cancel(); st.tapTimer = nil
            st.longFired = false
            if let m = mapping(.longPress), let s = m.shortcut {
                let work = DispatchWorkItem { [weak self] in
                    self?.gestures[key]?.longFired = true
                    self?.gestures[key]?.taps = 0
                    Log.write("gesture longPress")
                    KeySender.tap(s)
                }
                st.longTimer = work
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.longPressDelay, execute: work)
            }
        } else {
            st.longTimer?.cancel(); st.longTimer = nil
            if st.longFired { st = GestureState(); gestures[key] = st; return }
            st.taps += 1
            let single = mapping(.tap)?.shortcut
            if let double = mapping(.doubleTap)?.shortcut {
                if st.taps >= 2 {
                    Log.write("gesture doubleTap")
                    KeySender.tap(double)
                    st = GestureState()
                } else {
                    // Wait to see whether a second press follows.
                    let work = DispatchWorkItem { [weak self] in
                        self?.gestures[key] = GestureState()
                        if let single { Log.write("gesture tap"); KeySender.tap(single) }
                    }
                    st.tapTimer = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.doubleTapWindow, execute: work)
                }
            } else {
                st = GestureState()
                if let single { Log.write("gesture tap"); KeySender.tap(single) }
            }
        }
        gestures[key] = st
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
        if im != hasInputMonitoring {
            hasInputMonitoring = im
            if im { hid.reopenAll(); updateSeize() }   // devices opened before the grant get no input
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(mappings) {
            UserDefaults.standard.set(data, forKey: "mappings")
        }
    }
}
