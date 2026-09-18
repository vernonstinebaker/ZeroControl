# AGENTS.md — ZeroControl

AI coding agent operating instructions for this repository.

## Overarching Goal

**ZeroControl is a management client for ZeroClaw instances.** It connects to one
or more ZeroClaw daemons via the ACP (Agent Client Protocol) WebSocket and
provides a chat interface, dashboard, and instance management surface.

ZeroControl does **NOT** have its own:
- MCP servers or MCP client — these live on the ZeroClaw daemon
- Model providers — these are configured in the ZeroClaw daemon's config.toml
- Agent tools — tools execute on the server side; ZeroControl only displays them
- Local inference — all LLM work happens on the ZeroClaw daemon

ZeroControl's job:
1. Connect to ZeroClaw instances via ACP
2. Create and manage chat sessions per instance
3. Display instance status, models, tools (read-only from the daemon)
4. Manage multiple server connections

**If a feature request implies adding agent/server functionality to the client
(e.g., MCP servers, providers, tool execution), challenge the request. Ask whether
it belongs on the ZeroClaw daemon instead.**

## Reference Pattern

ZeroControl follows the architecture of **LLMServerControl**
(`~/Programming/Swift/llmservercontrol`): a TabView-based management app for
a backend service. LLMServerControl manages `llmserverplus` instances;
ZeroControl manages ZeroClaw instances.

## Language & Architecture

- **Swift 6** with `-strict-concurrency=complete`
- **SwiftUI** — `TabView` for navigation (llmservercontrol pattern)
- **MVVM** — `@MainActor @Observable` ViewModels
- **Protocol seams** — `ACPClientProtocol` is the central plug point
- **Zero external dependencies** — Apple frameworks only
- **Single source tree** (`Sources/ZeroControl/`) shared by macOS and iOS targets

## Platform Targets

- **ZeroControlMac** (macOS 15+) — native `WindowGroup` app
- **ZeroControl** (iOS 26+) — native iPhone/iPad app
- Both pull from the same `Sources/ZeroControl/` directory

## Quality Gates

```bash
swiftformat --lint .
swiftlint --strict
xcodebuild -project ZeroControl.xcodeproj -scheme ZeroControlMac test
```

## Key Rules

1. **No server-side features in the client** — MCP, providers, tools belong on the daemon
2. **No force-unwraps** (except test fixtures)
3. **All ViewModels are `@MainActor @Observable`**
4. **One concern per file**
5. **Test before merge** — every new public entry point gets a test
6. **Conventional commits**: `feat(acp):`, `fix(ui):`, `chore(build):`

## Build

```bash
xcodebuild -project ZeroControl.xcodeproj -scheme ZeroControlMac build
```

## Commit Convention

`phase N: <summary>`

## Skills

Apple-published agent skills are installed in `~/.agents/skills/` (exported from Xcode 27 with `xcrun agent skills export`) and are auto-discovered by OpenCode. Load the relevant skill before working in its area — do not rely on training memory for these topics.

- **`swiftui-whats-new-27`** — SDK 27 SwiftUI changes. **Read before fixing any SwiftUI compile error after an SDK bump** — `@State` became a macro and the obvious fix is wrong (`references/state-macro.md`). Also `reorderable()` drag-to-reorder, `swipeActions()` outside `List`, toolbar overflow/visibility, `sheet(item:)` dialogs, `AsyncImage` caching.
- **`swiftui-specialist`** — Idiomatic SwiftUI — dataflow, `@Observable` invalidation, Environment/`@Entry`, animation, `ForEach`/`List` row identity, localization, soft-deprecated APIs.
- **`device-interaction`** — Verify UI on device or simulator — screenshots, UI hierarchy, touch interactions. Use when asked to confirm a UI change actually works.
- **`audit-xcode-security-settings`** — Audit and enable Xcode security build settings — compiler warnings, static analyzer checkers, Enhanced Security (pointer authentication, memory tagging, typed allocators, checked pointer arithmetic).
