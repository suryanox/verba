import SwiftUI

/// Popover with appearance controls. Everything here persists between launches.
struct ComposerSettingsView: View {
    @ObservedObject var preferences: ComposerPreferences

    private var theme: ComposerTheme {
        preferences.theme
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            preview

            section("Theme") {
                HStack(spacing: 10) {
                    ForEach(ComposerTheme.allCases) { option in
                        swatch(option)
                    }
                }
            }

            section("Typeface") {
                Picker("Typeface", selection: $preferences.font) {
                    ForEach(ComposerFont.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            section("Size", value: "\(Int(preferences.fontSize)) pt") {
                Slider(value: $preferences.fontSize, in: 14 ... 34, step: 1)
            }

            section("Line spacing", value: String(format: "%.2f", preferences.lineHeight)) {
                Slider(value: $preferences.lineHeight, in: 1.1 ... 2.0)
            }

            section("Column") {
                Picker("Column", selection: $preferences.column) {
                    ForEach(ComposerColumn.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Toggle(isOn: $preferences.focusMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Focus mode")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Hide the toolbar while you type. Move the mouse to bring it back.")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            .tint(theme.accent)

            Button("Reset typography") { preferences.resetTypography() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .background(theme.text.opacity(0.07), in: Capsule())
                .overlay(Capsule().stroke(theme.border))
                .contentShape(Capsule())
        }
        .foregroundStyle(theme.text)
        .tint(theme.accent)
        .padding(18)
        .frame(width: 310)
        .background(theme.background)
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }

    /// A sample line in the current typeface, size and spacing, so changes can be judged live.
    private var preview: some View {
        Text("The quick brown fox jumps over the lazy dog.")
            .font(.system(size: min(preferences.fontSize, 22), design: preferences.font.swiftUIDesign))
            .lineSpacing(CGFloat(preferences.fontSize) * (preferences.lineHeight - 1))
            .foregroundStyle(theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(theme.border))
    }

    private func section(
        _ title: String,
        value: String? = nil,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                Spacer()
                if let value {
                    Text(value)
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(theme.muted)

            content()
        }
    }

    private func swatch(_ option: ComposerTheme) -> some View {
        let isSelected = preferences.theme == option
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button {
            preferences.theme = option
        } label: {
            VStack(spacing: 6) {
                Text("Aa")
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(option.text)
                    .frame(width: 56, height: 42)
                    .background(option.background, in: shape)
                    .overlay(shape.stroke(isSelected ? option.accent : theme.border, lineWidth: isSelected ? 2 : 1))
                Text(option.title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isSelected ? theme.text : theme.muted)
            }
        }
        .buttonStyle(.plain)
        .help(option.title)
    }
}
