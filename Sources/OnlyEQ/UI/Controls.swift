import SwiftUI

/// macOS-switch lookalike drawn in pure SwiftUI. AppKit's NSSwitch doesn't
/// render its state when drawn into an offscreen window (which breaks the
/// --screenshots mode), and this also guarantees an identical look everywhere.
struct AccentSwitchStyle: ToggleStyle {
    var width: CGFloat = 34

    func makeBody(configuration: Configuration) -> some View {
        let height = width * 0.585
        return HStack {
            configuration.label
            Capsule()
                .fill(configuration.isOn ? Color.accentColor : Color.primary.opacity(0.18))
                .frame(width: width, height: height)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                        .padding(1.5)
                }
                .animation(.easeOut(duration: 0.12), value: configuration.isOn)
                .onTapGesture { configuration.isOn.toggle() }
        }
    }
}

/// Contents of the preset menus in the popover and the editor: pick, sort and
/// delete.
struct PresetMenuItems: View {
    @EnvironmentObject var state: AppState
    /// Observed directly: saving or deleting a preset changes only the store.
    @ObservedObject var store: PresetStore

    var body: some View {
        ForEach(state.sortedPresets) { preset in
            Button(preset.name) { state.apply(preset) }
        }
        if !store.customPresets.isEmpty {
            Divider()
            Picker("Sort Presets By", selection: $state.presetSortOrder) {
                ForEach(PresetSortOrder.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.menu)
            Menu("Delete Preset") {
                ForEach(state.sortedCustomPresets) { preset in
                    Button(preset.name, role: .destructive) { store.delete(preset) }
                }
            }
        }
    }
}
