# AGENTS.md — ZeroControl

AI coding agent operating instructions for this repository.

## Project

ZeroControl is a SwiftUI client for the **ZeroClaw ACP (Agent Client Protocol)**. It
connects to a ZeroClaw daemon via WebSocket at `/acp` (or via stdio for local
subprocess integration), manages conversations, streams agent responses, handles
tool-approval prompts, and provides multi-session dashboard controls.

**Target platforms:** iOS 26+, macOS 15+

## Language & Architecture

- **Swift 6** with `-strict-concurrency=complete`.
- **SwiftUI** for all UI. No UIKit (except `UIViewControllerRepresentable` for document picker).
- **MVVM** — every screen has a ViewModel. ViewModels are `@MainActor @Observable`.
  Never `ObservableObject` or `@Published`.
- **Protocol seams** — `ACPClientProtocol` is the central plug point. All networking
  flows through it. ViewModels take `any ACPClientProtocol`, never a concrete client.
- **Actor-based concurrency** — mutable shared state lives in `actor`s or `@MainActor`
  classes. No `DispatchQueue`, no `NSLock`, no raw `pthread` usage.
- **ViewModels are testable** — pass a mock ACPClient constructor, assert UI state
  transitions.

## Quality Gates (pre-commit / CI)

```bash
swiftlint --strict
swiftformat --lint .
periphery scan
xcodebuild -project ZeroControl.xcodeproj -scheme ZeroControl test
```

- `swiftlint` — zero warnings in strict mode.
- `swiftformat --lint` — no formatting diffs.
- `periphery` — no unused public or internal declarations.
- All tests pass on both macOS and iOS simulators.

## Rules

1. **No force-unwraps** — except test fixtures. Use `guard let` or optional chaining.
2. **No global mutable state** — no `var` at file scope outside tests.
3. **One concern per file** — ViewModels stay separate from Views. Models stay
   separate from networking.
4. **Tests before merge** — every new public entry point gets at least one test.
5. **Commit hygiene** — conventional commits: `feat(acp):`, `fix(ui):`, `chore(build):`.
6. **No third-party dependencies** without explicit justification. Apple frameworks
   only unless there's a concrete need (the PiChat and LLMChat donor projects
   prove this is possible).

## Key File Map

| Path | Purpose |
|------|---------|
| `ZeroControl/Networking/ACPClient.swift` | ACP WebSocket + JSON-RPC 2.0 client |
| `ZeroControl/Networking/ACPTransport.swift` | Transport layer: WebSocket or stdio subprocess |
| `ZeroControl/Models/ACPMessages.swift` | JSON-RPC 2.0 envelope types |
| `ZeroControl/Models/ChatMessage.swift` | UI message model (streaming state, attachments) |
| `ZeroControl/ViewModels/ChatViewModel.swift` | Chat session state: send, stream, approve |
| `ZeroControl/Views/Chat/ChatView.swift` | Main chat UI with message bubbles, composer |
| `ZeroControl/Views/Chat/ChatBubbles.swift` | Message bubble components (reused from PiChat) |
| `ZeroControl/Views/Components/GlassCard.swift` | Reusable material card container |
| `ZeroControl/Views/Components/DesignTokens.swift` | Spacing, radius, animation constants |

## Harvested Components

ZeroControl extracts and adapts proven code from these donor projects:

- **PiChat** (`~/Programming/Swift/PiChat`) — chat bubbles, streaming, thinking extractor,
  code block parser, model format config, abort signal.
- **NullClawUI** (`~/Programming/Swift/NullClawUI`) — Liquid Glass design tokens,
  GlassCard, KeychainService, A2A message models (adapt for ACP), StatusBadge, HealthIndicator.
- **LLMChat** (`~/Programming/Swift/llmchat`) — conversation store, code rendering,
  model picker, MCP settings patterns.
- **llmservercontrol** (`~/Programming/Swift/llmservercontrol`) — SSE parser, chat
  playground layout, TestFixtures pattern.

## Build

Project is generated via **XcodeGen**:

```bash
xcodegen generate --spec project.yml
xcodebuild -project ZeroControl.xcodeproj -scheme ZeroControl build
```

The `.xcodeproj` is **gitignored** — regenerate after checkout.

## Commit Convention

```
phase N: <summary>
```
- `phase 1`: scaffolding, AGENTS.md, configs
- `phase 2`: ACP client + message models
- `phase 3`: chat UI with streaming
- `phase 4`: dashboard + multi-session
- `phase 5`: polish, tests, accessibility
