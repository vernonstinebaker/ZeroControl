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
