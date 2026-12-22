import SwiftUI
import ServiceManagement

enum SettingsPane: Int, CaseIterable {
    case general, devices, shortcuts, advanced

    var title: String {
        switch self {
        case .general: "General"
        case .devices: "Devices"
        case .shortcuts: "Shortcuts"
        case .advanced: "Advanced"
        }
    }
}

@MainActor
final class SettingsSelection: ObservableObject {
    @Published var pane = SettingsPane.general
}

struct SettingsView: View {
    @ObservedObject var selection: SettingsSelection

    var body: some View {
        Group {
            switch selection.pane {
            case .general: GeneralSettings()
            case .devices: DeviceSettings()
            case .shortcuts: ShortcutSettings()
            case .advanced: AdvancedSettings()
            }
        }
        .frame(width: 620, height: 440)
    }
}

/// Puts the tabs in the toolbar as a native NSSegmentedControl. SwiftUI's
/// TabView and segmented Picker snap the selection pill to its destination on
/// mouse-up, cutting off the slide that began on mouse-down; AppKit's control
/// keeps animating through the selection change.
final class SettingsWindow: NSWindow, NSToolbarDelegate {
    private static let tabsItem = NSToolbarItem.Identifier("settingsTabs")
    private let selection = SettingsSelection()

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 440),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        title = "OnlyEQ Settings"
        titleVisibility = .hidden
        isReleasedWhenClosed = false
        contentViewController = NSHostingController(
            rootView: SettingsView(selection: selection).environmentObject(AppState.shared)
        )
        let toolbar = NSToolbar(identifier: "OnlyEQSettings")
        toolbar.delegate = self
        toolbar.centeredItemIdentifiers = [Self.tabsItem]
        toolbar.displayMode = .iconOnly
        self.toolbar = toolbar
        toolbarStyle = .unified
        center()
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [Self.tabsItem] }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [Self.tabsItem] }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let tabs = NSSegmentedControl(labels: SettingsPane.allCases.map(\.title), trackingMode: .selectOne,
                                      target: self, action: #selector(selectPane(_:)))
        tabs.segmentDistribution = .fillEqually
        tabs.selectedSegment = selection.pane.rawValue
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = "Settings"
        item.view = tabs
        return item
    }

    @objc private func selectPane(_ sender: NSSegmentedControl) {
        selection.pane = SettingsPane(rawValue: sender.selectedSegment) ?? .general
    }
}

// MARK: - General

struct GeneralSettings: View {
    @EnvironmentObject var state: AppState
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage("showLatency") private var showLatency = true

    var body: some View {
        Form {
            Toggle(isOn: $launchAtLogin) {
                Text("Launch at login")
                Text("Start OnlyEQ automatically when you log in.")
            }
            .onChange(of: launchAtLogin) { _, enabled in
                do {
                    if enabled { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                } catch {
                    launchAtLogin = SMAppService.mainApp.status == .enabled
                }
            }

            Toggle(isOn: $showLatency) {
                Text("Show latency in popover")
                Text("Display system audio latency in the popover.")
            }

            Toggle(isOn: $state.autoSuggestHeadphoneProfiles) {
                Text("Suggest profiles for new Bluetooth headphones")
                Text("Open preset search when an unrecognized Bluetooth output becomes active.")
            }

            Section {
                LabeledContent("OnlyEQ") {
                    Text(appVersion)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                LabeledContent("macOS") {
                    Text(systemVersion)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            } header: {
                Text("About")
            }
        }
        .formStyle(.grouped)
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "dev"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }

    private var systemVersion: String {
        ProcessInfo.processInfo.operatingSystemVersionString
            .replacingOccurrences(of: "Version ", with: "")
    }
}

// MARK: - Devices

struct DeviceSettings: View {
    @EnvironmentObject var state: AppState
    @State private var showAppPicker = false
    @State private var selectedExcluded: String?

    var body: some View {
        Form {
            Section {
                ForEach(state.devices) { device in
                    deviceRow(device)
                }
            } header: {
                Text("Output Devices")
            } footer: {
                Text("OnlyEQ switches presets automatically when a device connects.")
            }

            Section {
                List(selection: $selectedExcluded) {
                    ForEach(Array(state.excludedBundleIDs).sorted(), id: \.self) { bundleID in
                        Label {
                            Text(appName(for: bundleID))
                        } icon: {
                            appIcon(for: bundleID)
                        }
                        .tag(bundleID)
                    }
                }
                .frame(minHeight: 60)
                HStack(spacing: 8) {
                    Button {
                        pickApp()
                    } label: { Image(systemName: "plus") }
                    Button {
                        if let selected = selectedExcluded {
                            state.excludedBundleIDs.remove(selected)
                            selectedExcluded = nil
                        }
                    } label: { Image(systemName: "minus") }
                        .disabled(selectedExcluded == nil)
                    Spacer()
                }
                .controlSize(.small)
            } header: {
                Text("Excluded Apps")
            } footer: {
                Text("Audio from these apps is never processed. Add DAWs and call apps that manage their own audio.")
            }
        }
        .formStyle(.grouped)
    }

    private func deviceRow(_ device: AudioOutputDevice) -> some View {
        let profile = state.store.deviceProfiles[device.uid]
        return HStack {
            Label(device.name, systemImage: device.icon)
            Spacer()
            Menu {
                Button("None") {
                    state.store.setProfile(deviceUID: device.uid, deviceName: device.name, preset: nil,
                                           autoApply: profile?.autoApply ?? true)
                }
                Divider()
                ForEach(state.sortedPresets) { preset in
                    Button(preset.name) {
                        state.store.setProfile(deviceUID: device.uid, deviceName: device.name, preset: preset,
                                               autoApply: profile?.autoApply ?? true)
                    }
                }
            } label: {
                Text(profile?.presetName ?? "None")
                    .font(.system(size: 11))
            }
            .frame(maxWidth: 190)
            Toggle("", isOn: Binding(
                get: { profile?.autoApply ?? false },
                set: { enabled in
                    state.store.setAutoApply(enabled, deviceUID: device.uid, deviceName: device.name)
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
        }
    }

    private func pickApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            for url in panel.urls {
                if let bundleID = Bundle(url: url)?.bundleIdentifier {
                    state.excludedBundleIDs.insert(bundleID)
                }
            }
        }
    }

    private func appName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path)
        }
        return bundleID
    }

    private func appIcon(for bundleID: String) -> Image {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
        }
        return Image(systemName: "app.dashed")
    }
}

// MARK: - Shortcuts

struct ShortcutSettings: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        Form {
            Section {
                ForEach(HotKeyManager.Action.allCases) { action in
                    HStack {
                        Text(action.title)
                        Spacer()
                        Text(action.chordDescription)
                            .font(.system(size: 11, design: .monospaced))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(.quaternary.opacity(0.6)))
                        Toggle("", isOn: Binding(
                            get: { HotKeyManager.shared.isEnabled(action) },
                            set: { HotKeyManager.shared.setEnabled(action, $0) }
                        ))
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .labelsHidden()
                    }
                }
            } header: {
                Text("Global Shortcuts")
            } footer: {
                Text("Shortcuts work in any app while OnlyEQ is running.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Advanced

struct AdvancedSettings: View {
    @EnvironmentObject var state: AppState
    @State private var confirmReset = false

    var body: some View {
        Form {
            Picker(selection: $state.bufferFrames) {
                Text("128 frames").tag(128)
                Text("256 frames").tag(256)
                Text("512 frames").tag(512)
                Text("1024 frames").tag(1024)
            } label: {
                Text("Buffer Size")
                Text("Larger = more stable, more latency. Current latency ≈ \(state.latencyMilliseconds) ms.")
            }

            Section {
                Toggle(isOn: $state.limiterEnabled) {
                    Text("Limiter")
                    Text("Prevent clipping by limiting output level.")
                }
                if state.limiterEnabled {
                    LabeledContent("Ceiling") {
                        Slider(value: $state.limiterCeilingDB, in: -6.0...(-0.1)) {
                            Text("Ceiling")
                        }
                        Text(String(format: "%.1f dBFS", state.limiterCeilingDB))
                            .font(.system(size: 11).monospacedDigit())
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }

            Picker(selection: $state.maxBoostPercent) {
                Text("100% (no boost)").tag(100.0)
                Text("150%").tag(150.0)
                Text("200%").tag(200.0)
            } label: {
                Text("Boost Range")
                Text("Maximum volume boost allowed.")
            }

            Toggle(isOn: $state.idleReleaseEnabled) {
                Text("Pause EQ when nothing is playing")
                Text("Lets your Mac sleep. The first moment of playback skips the EQ and can sound louder. EQ stays on for outputs without their own volume control and above 100% volume.")
            }

            Section {
                LabeledContent {
                    Button("Reset…", role: .destructive) { confirmReset = true }
                } label: {
                    Text("Reset all settings…")
                    Text("This will reset all preferences to their defaults.")
                }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset all OnlyEQ settings?", isPresented: $confirmReset) {
            Button("Reset Everything", role: .destructive) { resetAll() }
        } message: {
            Text("Presets, device profiles, and preferences will be removed.")
        }
    }

    private func resetAll() {
        state.resetToDefaults()
    }
}
