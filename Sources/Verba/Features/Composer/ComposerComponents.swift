import SwiftUI

/// Hover and press feedback shared by every button in the toolbar and header.
struct DockHover: ViewModifier {
    let theme: ComposerTheme
    var isPressed = false

    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isEnabled ? theme.text.opacity(0.88) : theme.muted.opacity(0.65))
            .background(Capsule().fill(theme.text.opacity(fillOpacity)))
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    private var fillOpacity: Double {
        guard isEnabled else { return 0 }
        if isPressed {
            return 0.16
        }
        return isHovered ? 0.08 : 0
    }
}

/// The card surface shared by the prompt, activity and error cards: one place to tune radius, border and shadow.
struct FloatingCardStyle: ViewModifier {
    let theme: ComposerTheme
    var verticalPadding: CGFloat = 10

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: 620, alignment: .leading)
            .background(theme.surface, in: shape)
            .overlay(shape.stroke(theme.border))
            .shadow(color: .black.opacity(theme.isDark ? 0.35 : 0.1), radius: 16, y: 6)
    }
}

extension View {
    func floatingCard(theme: ComposerTheme, verticalPadding: CGFloat = 10) -> some View {
        modifier(FloatingCardStyle(theme: theme, verticalPadding: verticalPadding))
    }
}

struct DockButtonStyle: ButtonStyle {
    let theme: ComposerTheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(DockHover(theme: theme, isPressed: configuration.isPressed))
    }
}

/// Icon with an optional title. Shows a small spinner while its action is running.
struct DockLabel: View {
    let title: String
    let icon: String
    var showTitle = true
    var isBusy = false

    var body: some View {
        HStack(spacing: 7) {
            ZStack {
                if isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .medium))
                }
            }
            .frame(width: 16, height: 16)

            if showTitle {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
            }
        }
        .padding(.horizontal, showTitle ? 12 : 9)
        .frame(minWidth: 34, minHeight: 34)
    }
}

/// Animated bars shown while the microphone is open.
struct WaveformView: View {
    let color: Color

    var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.5) {
                ForEach(0 ..< 5, id: \.self) { index in
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: 6 + 12 * abs(sin(time * 4 + Double(index) * 0.9)))
                }
            }
            .frame(height: 20)
        }
    }
}

/// Empty-state prompt aligned with the native editor's centered reading column.
struct EditorPlaceholder: View {
    let theme: ComposerTheme
    let fontSize: CGFloat
    let fontDesign: Font.Design
    let columnWidth: CGFloat
    let isRecording: Bool

    var body: some View {
        GeometryReader { proxy in
            let inset = max(28, (proxy.size.width - columnWidth) / 2) + 5
            VStack(alignment: .leading, spacing: 8) {
                Text(isRecording ? "Listening…" : "Start writing")
                    .font(.system(size: fontSize + 3, design: fontDesign))
                    .foregroundStyle(theme.muted.opacity(0.75))
                Text("Type here, or press ⌥Space and speak.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.muted.opacity(0.5))
            }
            .padding(.leading, inset)
            .padding(.trailing, 28)
            .padding(.top, 80)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }
}
