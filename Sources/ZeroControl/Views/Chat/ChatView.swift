import SwiftUI

struct ChatView: View {
    @State private var inputText = ""
    @State private var scrollProxy: ScrollViewProxy?
    @FocusState private var isInputFocused: Bool

    let viewModel: ChatViewModel
    @Binding var showModelPicker: Bool

    var body: some View {
        VStack(spacing: 0) {
            chatScrollView
            Divider()
            inputBar
        }
        .background(.windowBackground)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                HStack(spacing: DesignTokens.Spacing.sm) {
                    StatusBadge(status: connectionStatusBadge)
                    Text(viewModel.displayModel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ToolbarItem(placement: .automatic) {
                Button(
                    action: { viewModel.clearMessages() },
                    label: { Image(systemName: "trash") }
                )
                .disabled(viewModel.messages.isEmpty)
            }
        }
    }

    private var connectionStatusBadge: StatusBadge.Status {
        switch viewModel.connectionStatus {
        case .connecting: .connecting
        case .connected: .connected
        case let .error(msg): .error(msg)
        case .disconnected: .disconnected
        }
    }

    private var chatScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: DesignTokens.Spacing.md) {
                    if viewModel.messages.isEmpty {
                        emptyStateView
                    }
                    ForEach(viewModel.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }
                    if viewModel.isStreaming {
                        TypingIndicatorView()
                            .padding(.leading, DesignTokens.Spacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(DesignTokens.Spacing.lg)
            }
            .defaultScrollAnchor(.bottom)
            .onAppear { scrollProxy = proxy }
            .onChange(of: viewModel.messages.count) { _, _ in
                if let last = viewModel.messages.last?.id {
                    withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
            .onChange(of: viewModel.messages.last?.content) { _, _ in
                if let last = viewModel.messages.last?.id {
                    withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                }
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: DesignTokens.Spacing.lg) {
            Spacer().frame(height: 100)
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.system(size: 48))
                .foregroundStyle(.secondary.opacity(0.5))
            Text("No messages yet")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Connect to a ZeroClaw server to start chatting")
                .font(.body)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private var inputBar: some View {
        VStack(spacing: 0) {
            if let error = viewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                    .padding(.top, DesignTokens.Spacing.xs)
            }
            HStack(alignment: .bottom, spacing: DesignTokens.Spacing.sm) {
                TextField("Message...", text: $inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($isInputFocused)
                    .lineLimit(1 ... 5)
                    .padding(.horizontal, DesignTokens.Spacing.md)
                    .padding(.vertical, DesignTokens.Spacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.input)
                            .fill(.quaternary)
                    )
                    .onSubmit { send() }
                    .accessibilityLabel("Message input")

                if viewModel.isStreaming {
                    Button(
                        action: { Task { await viewModel.stop() } },
                        label: {
                            Image(systemName: "stop.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.red)
                        }
                    )
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stop streaming")
                } else {
                    let isEmpty = inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button(
                        action: send,
                        label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title2)
                                .foregroundStyle(isEmpty ? Color.secondary : Color.blue)
                        }
                    )
                    .buttonStyle(.plain)
                    .disabled(isEmpty)
                    .accessibilityLabel("Send message")
                }
            }
            .padding(DesignTokens.Spacing.md)
        }
        .background(.thinMaterial)
    }

    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !viewModel.isStreaming else { return }
        inputText = ""
        Task { await viewModel.send(text) }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.sm) {
            if message.role == .assistant {
                agentAvatar
            }
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                if !message.content.isEmpty || !message.isStreaming {
                    contentView
                }
                if let reasoning = message.reasoningContent, !reasoning.isEmpty {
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
            if message.role == .user {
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
            .padding(.horizontal, DesignTokens.Spacing.md)
            .padding(.vertical, DesignTokens.Spacing.sm)
            .background(
                message.role == .user
                    ? Color.blue.opacity(0.15)
                    : Color.secondary.opacity(0.1)
            )
            .clipShape(BubbleShape(isUser: message.role == .user))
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
        DisclosureGroup(isExpanded: $isExpanded) {
            MarkdownText(text: content)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, DesignTokens.Spacing.xs)
        } label: {
            HStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: "brain")
                    .font(.caption)
                Text("Thinking")
                    .font(.caption)
                Text("\(content.count) chars")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(Color.purple.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.CornerRadius.button))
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

        var path = Path()
        let r = CGRect(
            x: isUser ? tailWidth : 0,
            y: 0,
            width: rect.width - tailWidth,
            height: rect.height
        )
        path.addRoundedRect(in: r, cornerRadii: RectangleCornerRadii(
            topLeading: radius,
            bottomLeading: isUser ? 0 : radius,
            bottomTrailing: isUser ? radius : radius,
            topTrailing: radius
        ))

        if isUser {
            path.move(to: CGPoint(x: tailWidth, y: rect.maxY - radius - tailHeight))
            path.addLine(to: CGPoint(x: 0, y: rect.maxY - radius))
            path.addLine(to: CGPoint(x: tailWidth, y: rect.maxY - radius + tailHeight))
        }

        return path
    }
}
