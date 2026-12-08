import SwiftUI
import AppKit

// MARK: - Main window

struct MainView: View {
    @Bindable var model: AppModel
    @AppStorage("showInMenuBar") private var showInMenuBar = false

    private var multipleDevices: Bool { Set(model.mappings.map(\.source.deviceName)).count > 1 }

    var body: some View {
        VStack(spacing: 0) {
            Header(model: model)

            ScrollView {
                VStack(spacing: 10) {
                    if !model.hasAccessibility || !model.hasInputMonitoring {
                        PermissionCard(model: model)
                    }
                    ForEach($model.mappings) { $m in
                        MappingCard(mapping: $m,
                                    pressed: model.lastPress.map { m.source.matches($0) } ?? false,
                                    showDevice: multipleDevices,
                                    onDelete: { withAnimation(.snappy) { model.delete(m) } })
                            .transition(.scale(scale: 0.96).combined(with: .opacity))
                    }
                    AddCard(learning: model.learning, hero: model.mappings.isEmpty) {
                        withAnimation(.snappy) { model.learning.toggle() }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 6)
                .animation(.snappy, value: model.mappings)
            }
            .scrollContentBackground(.hidden)

            Footer(model: model, showInMenuBar: $showInMenuBar)
        }
        .frame(minWidth: 620, minHeight: 380)
        .background(VisualEffect().ignoresSafeArea())
    }
}

private struct Header: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            AppGlyph(size: 30)
            Text("VibeKey").font(.system(size: 18, weight: .bold, design: .rounded))
            Spacer()
            DeviceChip(names: model.deviceNames)
            Toggle("", isOn: $model.enabled.animation(.snappy))
                .toggleStyle(.switch)
                .labelsHidden()
                .help(model.enabled ? "Pause" : "Resume")
        }
        .padding(.leading, 20)
        .padding(.trailing, 20)
        .padding(.top, 32)     // clear the traffic lights
        .padding(.bottom, 14)
    }
}

private struct DeviceChip: View {
    let names: [String]
    var body: some View {
        let connected = !names.isEmpty
        HStack(spacing: 6) {
            Circle()
                .fill(connected ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 7, height: 7)
                .shadow(color: connected ? .green.opacity(0.6) : .clear, radius: 3)
            Text(connected ? Array(Set(names)).sorted().joined(separator: ", ") : "No device")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(connected ? .primary : .secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(.primary.opacity(0.06)))
    }
}

private struct Footer: View {
    @Bindable var model: AppModel
    @Binding var showInMenuBar: Bool

    var body: some View {
        HStack(spacing: 18) {
            Toggle("Launch at Login", isOn: $model.launchAtLogin)
            Toggle("Show in Menu Bar", isOn: $showInMenuBar)
            Spacer()
            Button("Quit") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .toggleStyle(.checkbox)
        .font(.system(size: 12))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.primary.opacity(0.03))
        .overlay(alignment: .top) { Divider().opacity(0.6) }
    }
}

// MARK: - Cards

private struct CardBackground: ViewModifier {
    var highlighted = false
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
                    .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(highlighted ? Color.accentColor : Color.primary.opacity(0.08),
                                  lineWidth: highlighted ? 2 : 1)
            )
            .shadow(color: highlighted ? Color.accentColor.opacity(0.45) : .clear, radius: 12)
    }
}

struct MappingCard: View {
    @Binding var mapping: Mapping
    var pressed: Bool
    var showDevice: Bool
    var onDelete: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 14) {
            SourceBadge(usagePage: mapping.source.usagePage, usage: mapping.source.usage, active: pressed)
            VStack(alignment: .leading, spacing: 2) {
                Text(mapping.source.buttonName)
                    .font(.system(size: 14, weight: .semibold))
                if showDevice {
                    Text(mapping.source.deviceName).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 96, alignment: .leading)

            Image(systemName: "arrow.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.tertiary)

            ShortcutRecorder(shortcut: $mapping.shortcut)

            Spacer(minLength: 8)

            Picker("", selection: $mapping.mode) {
                ForEach(TriggerMode.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Tap · Double tap · Long press (0.5 s) · Hold: key stays down while the button is held · Toggle: one press holds the key down, the next releases it")

            Toggle("", isOn: $mapping.enabled.animation(.snappy))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(hovering ? 1 : 0)
            .help("Remove")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .modifier(CardBackground(highlighted: pressed))
        .opacity(mapping.enabled ? 1 : 0.55)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

private struct AddCard: View {
    var learning: Bool
    var hero: Bool
    var action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: hero ? 14 : 8) {
                ZStack {
                    if learning {
                        ForEach(0..<2) { i in
                            Circle()
                                .stroke(Color.accentColor.opacity(0.5), lineWidth: 2)
                                .scaleEffect(pulse ? 2.1 : 1)
                                .opacity(pulse ? 0 : 1)
                                .animation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)
                                    .delay(Double(i) * 0.8), value: pulse)
                        }
                    }
                    Circle()
                        .fill(learning ? AnyShapeStyle(LinearGradient.brand) : AnyShapeStyle(Color.primary.opacity(0.07)))
                    Image(systemName: learning ? "mic.fill" : "plus")
                        .font(.system(size: hero ? 22 : 15, weight: .semibold))
                        .foregroundStyle(learning ? Color.white : Color.secondary)
                }
                .frame(width: hero ? 54 : 34, height: hero ? 54 : 34)

                Text(learning ? "Press the button on your device" : "Add Button")
                    .font(.system(size: hero ? 15 : 13, weight: .semibold))
                    .foregroundStyle(learning ? .primary : .secondary)
                if learning {
                    Text("Click to cancel").font(.system(size: 11)).foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, hero ? 44 : 16)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(learning ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.15),
                                  style: StrokeStyle(lineWidth: 1.5, dash: learning ? [] : [6, 5]))
            )
        }
        .buttonStyle(.plain)
        .onAppear { pulse = learning }
        .onChange(of: learning) { _, l in pulse = l }
    }
}

private struct PermissionCard: View {
    let model: AppModel
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 20))
                .foregroundStyle(.orange)
            Text("VibeKey needs permission to read your device and send keys.")
                .font(.system(size: 13, weight: .medium))
            Spacer()
            if !model.hasInputMonitoring {
                Button("Input Monitoring") { model.openInputMonitoringSettings() }
            }
            if !model.hasAccessibility {
                Button("Accessibility") { model.requestAccessibility() }
            }
        }
        .controlSize(.small)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.orange.opacity(0.12)))
    }
}

// MARK: - Pieces

struct SourceBadge: View {
    let usagePage: Int
    let usage: Int
    var active = false

    private var symbol: String {
        guard usagePage == 0x0C else { return usagePage == 0x0B ? "phone.fill" : "button.programmable" }
        switch usage {
        case 0xE9: return "speaker.wave.3.fill"
        case 0xEA: return "speaker.wave.1.fill"
        case 0xE2: return "speaker.slash.fill"
        case 0xCD, 0xB0, 0xB1: return "playpause.fill"
        case 0xB5: return "forward.fill"
        case 0xB6: return "backward.fill"
        default: return "button.programmable"
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient.brand)
                .opacity(active ? 1 : 0.9)
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: 38, height: 38)
        .scaleEffect(active ? 0.9 : 1)
    }
}

struct Keycap: View {
    let label: String
    var sub: String? = nil

    var body: some View {
        VStack(spacing: -1) {
            Text(label).font(.system(size: 13, weight: .semibold, design: .rounded))
            if let sub {
                Text(sub).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 30, minHeight: 30)
        .padding(.horizontal, 7)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.22), radius: 0, y: 1.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12))
        )
    }
}

/// Click, then press a key combo — or a lone modifier such as Right ⌥ or fn.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut?
    @State private var recording = false
    @State private var monitor: Any?
    @State private var blink = false

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Group {
                if recording {
                    Text("Type a shortcut…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                        .opacity(blink ? 0.4 : 1)
                        .animation(.easeInOut(duration: 0.7).repeatForever(), value: blink)
                        .frame(height: 30)
                        .padding(.horizontal, 12)
                        .background(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
                        .onAppear { blink = true }
                        .onDisappear { blink = false }
                } else if let shortcut {
                    HStack(spacing: 4) {
                        ForEach(Array(shortcut.keycaps.enumerated()), id: \.offset) { _, k in
                            Keycap(label: k.label, sub: k.sub)
                        }
                    }
                } else {
                    Text("Set Shortcut")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(height: 30)
                        .padding(.horizontal, 12)
                        .background(Capsule().strokeBorder(Color.primary.opacity(0.2),
                                                           style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Click to record a new shortcut")
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        var pendingModifier: UInt16?
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { e in
            let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
            if e.type == .keyDown {
                shortcut = Shortcut(keyCode: e.keyCode, modifiers: UInt64(mods.rawValue))
                stop()
                return nil
            }
            // flagsChanged: a modifier pressed and released alone becomes the shortcut.
            guard let flag = modifierKeyFlag[e.keyCode] else { return nil }
            let isDown = e.modifierFlags.rawValue & UInt(flag.rawValue) != 0
            if isDown {
                pendingModifier = e.keyCode
            } else if pendingModifier == e.keyCode {
                let others = mods.subtracting(NSEvent.ModifierFlags(rawValue: UInt(flag.rawValue)))
                shortcut = Shortcut(keyCode: e.keyCode, modifiers: UInt64(others.rawValue))
                stop()
            }
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

struct AppGlyph: View {
    var size: CGFloat
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: size * 1.24, height: size * 1.24)   // icon art has a built-in margin
    }
}

extension LinearGradient {
    static let brand = LinearGradient(
        colors: [Color(red: 0.42, green: 0.36, blue: 1.0), Color(red: 0.93, green: 0.33, blue: 0.62)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .underWindowBackground
        v.blendingMode = .behindWindow
        v.state = .followsWindowActiveState
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}
