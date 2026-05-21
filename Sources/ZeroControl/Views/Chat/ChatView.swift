import SwiftUI

struct ChatView: View {
    @State private var inputText = ""
    @State private var lastScrolledMessageID: String?
    @State private var showsThinking = true
    @FocusState private var isInputFocused: Bool

    let viewModel: ChatViewModel
    @Binding var showModelPicker: Bool

    var body: some View {
        chatScrollView
        .background(.windowBackground)
    }

    private var chatScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: DesignTokens.Spacing.md) {
                    connectionBanner
                    if viewModel.messages.isEmpty {
                        emptyStateView
                    }
                    ForEach(viewModel.messages) { message in
                        MessageBubble(message: message, showsThinking: showsThinking)
                            .id(message.id)
                    }
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                inputBar
            }
            .onChange(of: viewModel.messages.count) { _, _ in
                if let last = viewModel.messages.last?.id {
                    scrollIfNeeded(to: last, with: proxy)
                }
            }
            .onChange(of: viewModel.messages.last?.content) { _, _ in
                // Avoid continuous animated nudging while the response is streaming.
            }
        }
    }

    private func scrollIfNeeded(to id: String, with proxy: ScrollViewProxy) {
        guard lastScrolledMessageID != id else { return }
        lastScrolledMessageID = id
        withAnimation(.easeOut(duration: 0.18)) {
            proxy.scrollTo(id, anchor: .bottom)
        }
    }

    @ViewBuilder
    private var connectionBanner: some View {
        switch viewModel.connectionStatus {
        case .connected:
            EmptyView()
        case .disconnected:
            EmptyView()
        case .connecting:
            EmptyView()
        case let .error(message):
            banner(text: message, systemImage: "exclamationmark.triangle", color: .red)
        }
    }

    private func banner(text: String, systemImage: String, color: Color = .orange) -> some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            Image(systemName: systemImage)
            Text(text)
                .lineLimit(2)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.sm)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var emptyStateView: some View {
        ContentUnavailableView(
            "Start a Conversation",
            systemImage: "bubble.left.and.bubble.right",
            description: Text(viewModel.hasSelectedChatServer ? "Type a message below to get started." : "Select a ZeroClaw instance from the title bar to begin.")
        )
        .frame(maxWidth: .infinity, minHeight: 320)
    }

    private var inputBar: some View {
        VStack(spacing: 10) {
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                    .padding(.top, DesignTokens.Spacing.xs)
            }
            VStack(spacing: 10) {
                composerStatusRow

                HStack(alignment: .bottom, spacing: 10) {
                    TextField(inputPlaceholder, text: $inputText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .focused($isInputFocused)
                        .lineLimit(1 ... 6)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .disabled(!viewModel.canSendMessages || viewModel.isStreaming)
                        .onSubmit { send() }
                        .accessibilityLabel("Message input")

                    composerSendButton
                }

                composerFooterRow
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.secondary.opacity(0.06))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 14)
        .background {
            Rectangle()
                .fill(.bar)
                .overlay(alignment: .top) { Divider() }
        }
    }

    private var composerStatusRow: some View {
        HStack(spacing: 10) {
            Label(
                shortModelName(viewModel.selectedChatModelName).isEmpty ? "No model selected" : shortModelName(viewModel.selectedChatModelName),
                systemImage: "cpu"
            )
            .foregroundStyle(viewModel.selectedChatModelName.isEmpty ? .secondary : .primary)

            Spacer(minLength: 12)

            Label(
                viewModel.isStreaming ? "Generating" : "Cmd-Return sends",
                systemImage: viewModel.isStreaming ? "ellipsis.message" : "command"
            )
            .foregroundStyle(.secondary)
        }
        .font(.caption)
    }

    private var composerFooterRow: some View {
        HStack(spacing: 12) {
            composerChip(
                title: "Thinking",
                systemImage: "brain",
                isActive: showsThinking,
                tint: .purple,
                action: { showsThinking.toggle() }
            )

            Spacer()
        }
    }

    private var composerSendButton: some View {
        let isEmpty = inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return Button {
            if viewModel.isStreaming {
                Task { await viewModel.stop() }
            } else {
                send()
            }
        } label: {
            Image(systemName: viewModel.isStreaming ? "stop.fill" : "arrow.up")
                .font(.body.bold())
                .frame(width: 38, height: 38)
                .background(
                    viewModel.isStreaming
                        ? Color.red
                        : ((isEmpty || !viewModel.canSendMessages) ? Color.secondary.opacity(0.15) : Color.accentColor),
                    in: Circle()
                )
                .foregroundStyle(viewModel.isStreaming ? .white : ((isEmpty || !viewModel.canSendMessages) ? .secondary : .white))
        }
        .disabled((isEmpty || !viewModel.canSendMessages) && !viewModel.isStreaming)
        .buttonStyle(.plain)
        .keyboardShortcut(.return, modifiers: [.command])
        .accessibilityLabel(viewModel.isStreaming ? "Stop streaming" : "Send message")
    }

    private func composerChip(
        title: String,
        systemImage: String,
        isActive: Bool,
        tint: Color,
        action: (() -> Void)? = nil
    ) -> some View {
        Group {
            if let action {
                Button(action: action) {
                    composerChipLabel(title: title, systemImage: systemImage, isActive: isActive, tint: tint)
                }
                .buttonStyle(.plain)
            } else {
                composerChipLabel(title: title, systemImage: systemImage, isActive: isActive, tint: tint)
            }
        }
    }

    private func composerChipLabel(title: String, systemImage: String, isActive: Bool, tint: Color) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                isActive ? tint.opacity(0.14) : Color.secondary.opacity(0.08),
                in: Capsule()
            )
            .foregroundStyle(isActive ? tint : .secondary)
            .lineLimit(1)
    }

    private var inputPlaceholder: String {
        if !viewModel.hasSelectedChatServer {
            return "Select a server from the title bar"
        }
        if !viewModel.isConnected {
            return "Connecting..."
        }
        if viewModel.sessionId == nil {
            return "Starting conversation..."
        }
        return "Message..."
    }

    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !viewModel.isStreaming else { return }
        inputText = ""
        Task { await viewModel.send(text) }
    }

    private func shortModelName(_ id: String) -> String {
        id.components(separatedBy: "/").last ?? id
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: ChatMessage
    let showsThinking: Bool

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
            if message.role == .assistant {
                agentAvatar
            }
            if message.role == .user {
                Spacer(minLength: 40)
            }
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                if !message.content.isEmpty || !message.isStreaming {
                    contentView
                }
                if let reasoning = message.reasoningContent, !reasoning.isEmpty, showsThinking {
                    ThinkingBubble(content: reasoning)
                }
                if let toolCalls = message.toolCalls, !toolCalls.isEmpty {
                    ForEach(toolCalls) { call in
                        ToolCallChip(call: call)
                    }
                }
                if message.isStreaming, message.content.isEmpty, message.reasoningContent == nil {
                    TypingIndicatorView()
                }
            }
            .frame(maxWidth: message.role == .user ? 420 : 620, alignment: .leading)

            if message.role == .assistant {
                Spacer()
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.xs)
    }

    private var agentAvatar: some View {
        Image(systemName: "brain.head.profile")
            .font(.title3)
            .foregroundStyle(.blue)
            .frame(width: 28, height: 28)
    }

    private var contentView: some View {
        MarkdownText(text: message.content)
            .font(.body)
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .background(
                message.role == .user
                    ? Color.blue.opacity(0.15)
                    : Color.secondary.opacity(0.1)
            )
            .clipShape(BubbleShape(isUser: message.role == .user))
            .frame(maxWidth: .infinity, alignment: message.role == .user ? .trailing : .leading)
            .overlay(alignment: .bottomTrailing) {
                if message.role == .assistant, !message.content.isEmpty, !message.isStreaming {
                    CopyButton(text: message.content)
                        .padding(DesignTokens.Spacing.xs)
                }
            }
    }
}

// MARK: - Thinking Bubble

struct ThinkingBubble: View {
    let content: String
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.spring(response: 0.3)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "brain")
                        .font(.caption)
                    Text("Thinking")
                        .font(.caption)
                        .fontWeight(.medium)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption2.bold())
                        .rotationEffect(.degrees(isExpanded ? 0 : -90))
                }
                .foregroundStyle(.secondary)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if isExpanded {
                MarkdownText(text: content)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.ultraThinMaterial, in: .rect(cornerRadius: 8))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial.opacity(0.5), in: .rect(cornerRadius: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Tool Call Chip

struct ToolCallChip: View {
    let call: ChatMessage.ToolCallData
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: "hammer")
                    .font(.caption)
                Text(call.name)
                    .font(.caption)
                    .fontWeight(.medium)
                Spacer()
                statusIcon
            }
            if isExpanded, let result = call.result {
                Text(result)
                    .font(.caption2)
                    .monospaced()
                    .foregroundStyle(.secondary)
                    .padding(.top, DesignTokens.Spacing.xs)
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(Color.orange.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.button))
        .onTapGesture { withAnimation { isExpanded.toggle() } }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch call.status {
        case .pending:
            Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
        case .running:
            ProgressView().scaleEffect(0.6)
        case .finished:
            Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
        case .error:
            Image(systemName: "xmark.circle.fill").font(.caption).foregroundStyle(.red)
        }
    }
}

// MARK: - Bubble Shape

struct BubbleShape: Shape {
    let isUser: Bool

    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = DesignTokens.CornerRadius.bubble
        let tailWidth: CGFloat = 8
        let tailHeight: CGFloat = 8

        if isUser {
            return Path { path in
                let bubbleRect = CGRect(
                    x: 0,
                    y: 0,
                    width: max(0, rect.width - tailWidth),
                    height: rect.height - tailHeight
                )
                path.addRoundedRect(in: bubbleRect, cornerRadii: RectangleCornerRadii(
                    topLeading: radius,
                    bottomLeading: radius,
                    bottomTrailing: radius,
                    topTrailing: radius
                ))

                let tailBaseX = bubbleRect.maxX - radius + 2
                let tailTopY = bubbleRect.maxY - tailHeight - 1
                path.move(to: CGPoint(x: tailBaseX, y: tailTopY))
                path.addLine(to: CGPoint(x: bubbleRect.maxX + tailWidth, y: bubbleRect.maxY - 2))
                path.addLine(to: CGPoint(x: tailBaseX - 4, y: bubbleRect.maxY))
                path.closeSubpath()
            }
        }

        return Path(roundedRect: rect, cornerRadius: radius)
    }
}
