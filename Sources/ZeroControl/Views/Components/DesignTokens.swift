import SwiftUI

enum DesignTokens {
    enum CornerRadius {
        static let card: CGFloat = 16
        static let bubble: CGFloat = 16
        static let button: CGFloat = 12
        static let input: CGFloat = 20
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum FontSize {
        static let caption: CGFloat = 11
        static let body: CGFloat = 13
        static let title: CGFloat = 16
        static let largeTitle: CGFloat = 22
    }
}

// MARK: - Material Surfaces

struct GlassSurface<Content: View>: View {
    let content: Content
    var padding: CGFloat = 16

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.padding = padding
    }

    var body: some View {
        content
            .padding(padding)
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(.primary.opacity(0.08), lineWidth: 0.5)
            )
    }
}

struct InputSurface<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, DesignTokens.Spacing.sm)
            .padding(.vertical, 6)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
                    .stroke(.primary.opacity(0.1), lineWidth: 0.5)
            )
    }
}
