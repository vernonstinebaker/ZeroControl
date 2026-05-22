# ZeroControl — Development Plan

> **THIS FILE MUST BE KEPT UP TO DATE.** Mark phases complete as they finish.
> After each phase: tests pass → commit → push. If a session is interrupted,
> any agent can resume by reading this file and picking up the next incomplete phase.

---

## Quality Gates (Every Phase)

1. **Write tests first** (UI or unit, as appropriate) before implementing the feature
2. **All existing tests must pass** before the phase is considered done
3. **`swiftformat --lint .`** — no formatting violations
4. **`swiftlint --strict`** — no lint violations (suppress only with inline comments)
5. **Commit** with conventional message: `phase N: <summary>`
6. **Push** to remote

If a phase introduces new source code files, add corresponding UI tests in
`UITests/ZeroControlUITests.swift` following the existing patterns (Radxa + Docker).

Test commands (run from project root on `vdsmacbookair`):
```bash
export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer
xcodebuild test -scheme ZeroControlUITests -destination 'platform=macOS' \
  -only-testing:'ZeroControlUITests/ZeroControlUITests/testRadxaXXX' \
  CODE_SIGN_IDENTITY='-' CODE_SIGNING_REQUIRED=NO CODE_SIGN_STYLE=Manual
```

> **NOTE:** The test runner has a ~26-test-per-session limit (app crashes after
> too many sequential navigations). When running many Radxa + Docker tests,
> split into batches of ≤20 tests. The `testDocker*` tests require
> `ZEROCLAW_DOCKER_URL=http://vdsmini:42617` in the environment.

---

## Phase 0: Foundation & Known Bugs (✓ Complete)

| Step | Status | Detail |
|---|---|---|
| 0.1 | ✓ | Fix `LogListView` hang — `ISO8601DateFormatter` stored property on View struct |
| 0.2 | ✓ | Fix `AgentConfigView` hang — `@State private var viewModel: @Observable` class |
| 0.3 | ✓ | Fix `AutonomyView` hang — `@State private var viewModel: @Observable` class |
| 0.4 | ✓ | Fix `CronJobListView` hang — `@State private var viewModel: @Observable` class |
| 0.5 | ✓ | Fix `presentationDetents` iOS-only API crash on macOS (AutonomyView, CronJobListView) |
| 0.6 | ✓ | Fix `swipeActions`+`NavigationLink` gesture conflict (CronJobListView → contextMenu on macOS) |
| 0.7 | ✓ | Fix `PersonalityView` double `loadFiles()` race condition |
| 0.8 | ✓ | Fix UI test section-header assertions (use cell-level text, not headers) |
| 0.9 | ✓ | Fix `tapFirstCell()` for macOS 26.5 (use coordinate-based click) |
| 0.10 | ✓ | Fix `LabeledContent` test assertions (`value BEGINSWITH` OR `label BEGINSWITH`) |
| 0.11 | ✓ | Map full API surface, produce `PLAN.md` |

### Files changed in Phase 0

- `Sources/ZeroControl/Views/Servers/LogListView.swift`
- `Sources/ZeroControl/Views/Servers/AgentConfigView.swift`
- `Sources/ZeroControl/Views/Servers/AutonomyView.swift`
- `Sources/ZeroControl/Views/Servers/CronJobListView.swift`
- `UITests/ZeroControlUITests.swift`

---

## Phase 1: Tool Catalog Browser (✓ Complete)

**API:** `GET /api/tools` → returns 41 tool definitions with name, description, JSON Schema parameters.

**Gap:** ZeroControl has no view to browse the server-side MCP tool catalog.

| Step | Status | Detail |
|---|---|---|
| 1.1 | ✓ | Create `ToolDefinition` + `ToolParameterSchema` + `ToolParameterProperty` + `LossyValue` models in `ManagementModels.swift` |
| 1.2 | ✓ | Add `fetchToolCatalog()` to `ManagementClient.swift` |
| 1.3 | ✓ | Write `testRadxaToolCatalog` + `testDockerToolCatalog` — navigate, assert "shell." or empty state |
| 1.4 | ✓ | Create `ToolCatalogView` (list with tool name + description) + `ToolDetailView` (detail with parameter schema) |
| 1.5 | ✓ | Add `nav_tools` link to Management section in `ServerDetailView` |
| 1.6 | ✓ | `swiftformat --lint .` clean |
| 1.7 | ✓ | `swiftlint --strict` — no new violations (pre-existing only) |
| 1.8 | ✓ | `testRadxaToolCatalog` + `testDockerToolCatalog` pass |
| 1.9 | ✓ | `testManagementLinksVisibleAfterSelectingServer` passes (includes `nav_tools`) |
| 1.10 | ✓ | Commit + push: `phase 1: add Tool Catalog browser` |

### Files changed

- `Sources/ZeroControl/Models/ManagementModels.swift` — added tool models
- `Sources/ZeroControl/Models/ManagementClient.swift` — added `fetchToolCatalog()`
- `Sources/ZeroControl/Views/Servers/ToolCatalogView.swift` — new file
- `Sources/ZeroControl/App.swift` — added nav link in ServerDetailView
- `UITests/ZeroControlUITests.swift` — added tests + `nav_tools` to nav tour + link check

---

## Phase 2: Cron Settings View (✓ Complete)

**API:** `GET /api/cron/settings`, `PATCH /api/cron/settings`

**Gap:** `ManagementClient` already has `getCronSettings()` and `patchCronSettings()`,
but there is no view to edit cron scheduler settings (concurrency, timeouts, etc.).

| Step | Status | Detail |
|---|---|---|
| 2.1 | ✓ | Confirm existing `CronSettings` + `CronSettingsResponse` models match API response (enabled, catch_up_on_startup, max_run_history) |
| 2.2 | ✓ | Create `CronSettingsView` — Form with Toggle(Enabled), Toggle(Catch up on startup), Stepper(Max run history), Save Changes button |
| 2.3 | ✓ | Add gear toolbar button + sheet in `CronJobListView` (accessibilityIdentifier "cron_settings_button") |
| 2.4 | ✓ | Write `testRadxaCronSettings` + `testDockerCronSettings` — open sheet, assert "Enabled" or "Max run history", close |
| 2.5 | ✓ | All existing cron tests pass (no regression from toolbar button) |
| 2.6 | ✓ | `swiftformat --lint .` clean |
| 2.7 | ✓ | `swiftlint --strict` — no new violations |
| 2.8 | ✓ | Commit + push: `phase 2: add Cron Settings view` |

### Files changed

- `Sources/ZeroControl/Views/Servers/CronSettingsView.swift` — new file
- `Sources/ZeroControl/Views/Servers/CronJobListView.swift` — added settings toolbar button + sheet
- `UITests/ZeroControlUITests.swift` — added cron settings tests

---

## Phase 3: Session Search & Active Session Panel (✓ Complete)

**API:** `GET /api/sessions?query=...` (server returns all sessions; client-side filtering),
`POST /api/sessions/active` (405 on daemon — skipped)

**Gap:** The session list is unfiltered. No search bar or active-session indicator.

| Step | Status | Detail |
|---|---|---|
| 3.1 | ✓ | Add optional `query` param to `ManagementClient.listSessions(query:)` — passes `?query=` to server |
| 3.2 | ✓ | Add `.searchable()` to SessionListView with client-side filtering (matches name, session_id, agent_alias, channel_id) |
| 3.3 | ✓ | Add "Active" badge (green dot + label) for sessions with `lastActivity` within last 30 minutes |
| 3.4 | ✓ | Write `testRadxaSessionSearch` + `testDockerSessionSearch` — type "discord", assert results or "No Results" |
| 3.5 | ✓ | All existing session tests pass (no regression) |
| 3.6 | ✓ | `swiftformat --lint .` + `swiftlint --strict` clean (no new violations) |
| 3.7 | ✓ | Commit + push: `phase 3: add session search and active badge` |

### Files changed

- `Sources/ZeroControl/Models/ManagementClient.swift` — added `query` param to `listSessions()`
- `Sources/ZeroControl/Views/Servers/SessionListView.swift` — search bar, active badge, client-side filtering
- `UITests/ZeroControlUITests.swift` — added session search tests

---

## Phase 4: Config Tree Explorer (✓ Complete)

**API:** `GET /api/config` → returns the full configuration object tree (68 top-level sections)

**Gap:** The full server configuration is available as one JSON blob, but there is
no UI to browse it. Currently only individual properties are shown.

| Step | Status | Detail |
|---|---|---|
| 4.1 | ✓ | Add `fetchFullConfig()` to `ManagementClient` — returns `[String: Any]` via JSONSerialization |
| 4.2 | ✓ | Write `testRadxaConfigExplorer` + `testDockerConfigExplorer` — assert top-level keys like "agents", "channels", "cost" |
| 4.3 | ✓ | Create `ConfigExplorerView` — recursive DisclosureGroup-based tree, `.searchable()` for key search, color-coded values |
| 4.4 | ✓ | Add `nav_config_explorer` link in App.swift System section (after Logs) |
| 4.5 | ✓ | `testManagementLinksVisibleAfterSelectingServer` + nav tour pass (include `nav_config_explorer`) |
| 4.6 | ✓ | `swiftformat --lint .` + `swiftlint --strict` clean |
| 4.7 | ✓ | Commit + push: `phase 4: add Config Tree Explorer` |

### Files changed

- `Sources/ZeroControl/Models/ManagementClient.swift` — added `fetchFullConfig()`
- `Sources/ZeroControl/Views/Servers/ConfigExplorerView.swift` — new file
- `Sources/ZeroControl/App.swift` — added nav link in System section
- `UITests/ZeroControlUITests.swift` — added config explorer tests + nav link to tour/links arrays

---

## Phase 5: Memory Search & Category Filter (✓ Complete)

**API:** `GET /api/memory?query=...&category=...` (both params supported server-side)

**Gap:** `MemoryListView` already had a .searchable() binding but no category filter.

| Step | Status | Detail |
|---|---|---|
| 5.1 | ✓ | Confirm `GET /api/memory?query=roll` returns 47 filtered entries; `?category=daily` returns 1000 |
| 5.2 | ✓ | Add Picker section in List for category filter — derives unique categories from loaded entries |
| 5.3 | ✓ | Existing `.searchable()` passes search text as `query` param on submit |
| 5.4 | ✓ | Write `testRadxaMemorySearch` + `testDockerMemorySearch` — verify category filter button exists when entries loaded |
| 5.5 | ✓ | Write `testDockerMemoryCreateE2E` — UI sheet open/close, verify entries via API read path (NOTE: daemon POST /api/memory has server-side SQL bug, write test deferred) |
| 5.6 | ✓ | `swiftformat --lint .` + `swiftlint --strict` clean |
| 5.7 | ✓ | Commit + push |

### Files changed

- `Sources/ZeroControl/Views/Servers/MemoryListView.swift` — added Picker category filter, fixed toolbar (removed Menu that caused macOS hang)
- `UITests/ZeroControlUITests.swift` — added memory search + E2E tests

---

## Phase 6: Channel Enable/Disable Toggle (✓ Complete)

**API:** `PUT /api/config/prop` with path `channels.<name>.enabled` and value `true`/`false`

**Gap:** `ChannelStatusListView` was read-only. Users can now enable/disable channels.

| Step | Status | Detail |
|---|---|---|
| 6.1 | ✓ | Add `setChannelEnabled(name:enabled:)` to `ManagementClient` — delegates to `setConfigProperty` |
| 6.2 | ✓ | Add Toggle to each `ChannelStatusListView` row — Binding backed by API call, progress indicator during toggle, error display |
| 6.3 | ✓ | Write `testDockerChannelToggleE2E` — UI toggle discord.default, verify via API, toggle back, verify restoration |
| 6.4 | ✓ | Existing channel test + management links test pass |
| 6.5 | ✓ | `swiftformat --lint .` + `swiftlint --strict` clean |
| 6.6 | ✓ | Commit + push |

### Files changed

- `Sources/ZeroControl/Models/ManagementClient.swift` — added `setChannelEnabled()`
- `Sources/ZeroControl/Views/Servers/ChannelStatusListView.swift` — added Toggle per row with API-backed binding
- `UITests/ZeroControlUITests.swift` — added channel toggle E2E test

---

## Phase 7: Daemon Admin Actions (Restart / Shutdown) (✓ Complete)

**API:** `POST /admin/restart` (405 — not implemented on daemon), `POST /admin/shutdown` (403 — localhost only).
Also included: `POST /admin/reload` (already existed).

**Gap:** No UI to trigger daemon restart or shutdown.

| Step | Status | Detail |
|---|---|---|
| 7.1 | ✓ | Add `restartDaemon()` and `shutdownDaemon()` to `ManagementClient` |
| 7.2 | ✓ | Add "Admin" section in `ServerDetailView` with Restart/Shutdown buttons, error/success feedback |
| 7.3 | ✓ | Write `testDockerAdminActionsE2E` — click restart/shutdown buttons, verify error feedback (API returns 403 from non-localhost) |
| 7.4 | ✓ | Existing management links test + channel toggle + cron E2E still pass |
| 7.5 | ✓ | `swiftformat --lint .` + `swiftlint --strict` clean |
| 7.6 | ✓ | Commit + push |

### Files changed

- `Sources/ZeroControl/Models/ManagementClient.swift` — added `restartDaemon()`, `shutdownDaemon()`
- `Sources/ZeroControl/App.swift` — added Admin section with restart/shutdown buttons, `performAdmin()` method, error/success feedback
- `UITests/ZeroControlUITests.swift` — added admin actions E2E test

---

## Phase 8: Aggregate Dashboard Metrics (✓ Complete)

**API:** Per-server `GET /api/status`, `GET /api/channels`, `GET /api/sessions`, `GET /api/cron`, `GET /api/skills/bundles`
(composed via `ServerStatusViewModel.pollAll()`).

**Gap:** The Dashboard showed per-server cards but no cross-server aggregate totals.

| Step | Status | Detail |
|---|---|---|
| 8.1 | ✓ | Add `fleetSummary` GlassCard to DashboardView — aggregates channels, sessions, cron jobs, skills across all servers |
| 8.2 | ✓ | Health distribution bar: healthy/degraded/offline counts with colored dots |
| 8.3 | ✓ | Version distribution: unique sorted versions from all servers |
| 8.4 | ✓ | Write `testDockerDashboardAggregates` — verify "Fleet Summary", metric tiles, health indicators |
| 8.5 | ✓ | Management links test passes |
| 8.6 | ✓ | `swiftformat --lint .` + `swiftlint --strict` clean |
| 8.7 | ✓ | Commit + push |

### Files changed

- `Sources/ZeroControl/App.swift` — added `fleetSummary` to DashboardView with aggregate metrics
- `UITests/ZeroControlUITests.swift` — added dashboard aggregate test

---

## Phase 9: Config Export/Import

**API:** `GET /api/config/export` (503), `POST /api/config/import` (503)

**Gap:** Blocked by daemon. When the daemon ships these endpoints, add:
- Export button → download full config as JSON
- Import button → upload JSON file

**Tasks:**

1. **Add `exportConfig()` and `importConfig(data:)` to `ManagementClient`**
2. **Write UI test** — skip if endpoint returns 503
3. **Add buttons to `ConfigExplorerView` toolbar**
4. **Quality gate:** tests pass or skip gracefully
5. **Commit + push:** `phase 9: add config export/import`

---

## Backlog / Stretch (Daemon 503 endpoints)

The following routes exist in the daemon's router but return 503.
When the daemon implements them, add corresponding ZeroControl views:

| Route | Potential View |
|---|---|
| `GET /api/alerts` | Alert/notification inbox |
| `GET /api/activity` | Activity feed / audit log |
| `GET /api/analytics` | Usage analytics charts |
| `GET /api/preferences` | User preferences editor |
| `GET /api/webhooks` | Webhook CRUD manager |
| `GET /api/backup` | Backup scheduler / restore UI |
| `GET /api/metrics` | Prometheus metrics dashboard |
| `GET /api/providers` | Provider management UI |
| `GET /api/users` | User management (multi-tenant) |

Each of these becomes a future phase when the daemon ships support for the endpoint.

---

## Phase Checklist (Quick Reference)

```
[x] Phase 1: Tool Catalog Browser
[x] Phase 2: Cron Settings View
[x] Phase 3: Session Search & Active Session Panel
[x] Phase 4: Config Tree Explorer
[x] Phase 5: Memory Search & Category Filter
[x] Phase 6: Channel Enable/Disable Toggle
[x] Phase 7: Daemon Admin Actions (Restart / Shutdown)
[x] Phase 8: Aggregate Dashboard Metrics
[ ] Phase 9: Config Export/Import
[ ] (backlog) Alert/Notification Inbox
[ ] (backlog) Activity Feed
[ ] (backlog) Usage Analytics
[ ] (backlog) Preferences Editor
[ ] (backlog) Webhook Manager
[ ] (backlog) Backup & Restore
[ ] (backlog) Metrics Dashboard
[ ] (backlog) Provider Manager
[ ] (backlog) User Manager
```
