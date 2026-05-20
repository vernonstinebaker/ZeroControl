import SwiftUI

// MARK: - GlassCard

struct GlassCard<Content: View>: View {
    let content: Content
    var padding: CGFloat = DesignTokens.Spacing.md

    init(padding: CGFloat = DesignTokens.Spacing.md, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.padding = padding
    }

    var body: some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: .rect(cornerRadius: DesignTokens.CornerRadius.card))
    }
}

// MARK: - StatusBadge

struct StatusBadge: View {
    enum Status: Equatable {
        case connected, disconnected, connecting
        case error(String)

        var color: Color {
            switch self {
            case .connected: .green
            case .disconnected: .secondary
            case .connecting: .orange
            case .error: .red
            }
        }

        var label: String {
            switch self {
            case .connected: "Connected"
            case .disconnected: "Disconnected"
            case .connecting: "Connecting..."
            case let .error(msg): "Error: \(msg)"
            }
        }

        var isConnected: Bool {
            if case .connected = self { return true }
            return false
        }
    }

    let status: Status

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs) {
            Circle()
                .fill(status.color)
                .frame(width: 8, height: 8)
                .overlay(
                    Circle()
                        .fill(status.color.opacity(0.3))
                        .frame(width: 12, height: 12)
                        .opacity(status.isConnected ? 1 : 0)
                )
            Text(status.label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }
}

// MARK: - MarkdownText

struct MarkdownText: View {
    let text: String

    var body: some View {
        Text(attributedString)
            .textSelection(.enabled)
    }

    private var attributedString: AttributedString {
        do {
            return try AttributedString(
                markdown: text,
                options: AttributedString.MarkdownParsingOptions(
                    allowsExtendedAttributes: true,
                    interpretedSyntax: .inlineOnlyPreservingWhitespace
                )
            )
        } catch {
            return AttributedString(text)
        }
    }
}

// MARK: - CopyButton

struct CopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        Button {
            #if os(macOS)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            #else
                UIPasteboard.general.string = text
            #endif
            withAnimation {
                copied = true
            }
            Task {
                try? await Task.sleep(for: .seconds(2))
                withAnimation { copied = false }
            }
        } label: {
            Image(systemName: copied ? "checkmark" : "doc.on.doc")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - SettingsIcon

/// iOS Settings–style colored rounded icon pill for management list rows.
struct SettingsIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color)
                .frame(width: 30, height: 30)
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - TypingIndicator

struct TypingIndicatorView: View {
    @State private var phase = 0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0 ..< 3) { i in
                Circle()
                    .fill(.secondary.opacity(phase == i ? 1 : 0.3))
                    .frame(width: 6, height: 6)
                    .scaleEffect(phase == i ? 1 : 0.7)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
                phase = (phase + 1) % 3
            }
        }
    }
}
