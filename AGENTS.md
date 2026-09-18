# AGENTS.md — ZeroControl

AI coding agent operating instructions.

## Project

**ZeroControl is a management client for ZeroClaw instances.** It connects to
ZeroClaw daemons via ACP (Agent Client Protocol) and presents a chat interface,
dashboard, and management surface — mirroring NullClawUI's role for NullClaw.

ZeroControl does NOT have its own MCP servers, providers, or tools.
Those are server-side concerns, configured on the ZeroClaw daemon.

## Reference

ZeroControl follows the architecture of **NullClawUI** (`../NullClawUI`):
GatewayStore with per-gateway profiles, GlassCard design system, @Observable
MVVM, NavigationSplitView on macOS / TabView on iOS.

## Architecture

- **Swift 6** with `-strict-concurrency=complete`
- **@MainActor @Observable** ViewModels (never ObservableObject)
- **Single source tree** (`Sources/ZeroControl/`) shared by macOS and iOS
- **Zero external dependencies** — Apple frameworks only
- **Protocol seams** — `ACPClientProtocol` for chat, `ManagementClientProtocol` for REST

## Quality Gates

```bash
swiftformat --lint .
swiftlint --strict
xcodebuild -project ZeroControl.xcodeproj -scheme ZeroControlMac test
```

## Rules

1. No server-side features in the client (MCP, providers, tools)
2. No force-unwraps (except test fixtures)
3. All ViewModels are `@MainActor @Observable`
4. One concern per file, tests before merge
5. Conventional commits: `phase N: <summary>`

## Commit Convention

`phase N: <summary>`

## Skills

Apple-published agent skills are installed in `~/.agents/skills/` (exported from Xcode 27 with `xcrun agent skills export`) and are auto-discovered by OpenCode. Load the relevant skill before working in its area — do not rely on training memory for these topics.

- **`swiftui-whats-new-27`** — SDK 27 SwiftUI changes. **Read before fixing any SwiftUI compile error after an SDK bump** — `@State` became a macro and the obvious fix is wrong (`references/state-macro.md`). Also `reorderable()` drag-to-reorder, `swipeActions()` outside `List`, toolbar overflow/visibility, `sheet(item:)` dialogs, `AsyncImage` caching.
- **`swiftui-specialist`** — Idiomatic SwiftUI — dataflow, `@Observable` invalidation, Environment/`@Entry`, animation, `ForEach`/`List` row identity, localization, soft-deprecated APIs.
- **`device-interaction`** — Verify UI on device or simulator — screenshots, UI hierarchy, touch interactions. Use when asked to confirm a UI change actually works.
- **`modernize-tests`** — Modernize tests — migrate XCTest to Swift Testing and adopt current patterns (`@Suite`, `@Test`, `#expect`).
- **`audit-xcode-security-settings`** — Audit and enable Xcode security build settings — compiler warnings, static analyzer checkers, Enhanced Security (pointer authentication, memory tagging, typed allocators, checked pointer arithmetic).

## Xcode project format

`ZeroControl.xcodeproj` uses the Xcode 27.2 JSON project format (`project.xcproj`, not
`project.pbxproj`) — the preferred format across this workspace. `project.xcproj` is the
source of truth: edit it directly (hierarchical JSON, no UUID wrangling), then canonicalize
with `xcprojformatter --update ZeroControl.xcodeproj`. For build settings,
targets, and groups prefer the `xcodeproj` CLI. Full reference: the workspace root `AGENTS.md`.
