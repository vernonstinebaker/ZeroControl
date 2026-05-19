# PLAN.md — ZeroControl Future Phases

## Architecture Philosophy

ZeroControl is a management client for ZeroClaw instances, following NullClawUI's
architecture (`~/Programming/Swift/NullClawUI`). ZeroClaw exposes two API surfaces:

1. **ACP WebSocket** (`/acp`) — agent chat sessions (already implemented)
2. **REST API** (`/api/*` + other endpoints) — configuration, management, monitoring

All management views talk to ZeroClaw's REST API via `ManagementClient`.
No MCP servers, providers, or tools are managed locally — they are configured on
the ZeroClaw daemon and surfaced through the REST API.

---
## Phase 4 — Agent Configuration (following NullClawUI AgentConfigView)

**Goal**: Edit agent parameters (model, temperature, limits, compaction) via REST API.

**Endpoints**:
- `GET /api/config/list?prefix=agents.<alias>` — list agent config properties
- `PUT /api/config/prop` — `{path: "agents.default.model_provider", value: "..."}` to set individual properties

**ManagementClient additions**:
```swift
func getAgentConfig(alias: String) async throws -> AgentConfig
func setAgentProperty(path: String, value: String) async throws
func reloadConfig() async throws
```

**UI**:
- `AgentConfigView` — modeler on NullClawUI's version
  - Model provider picker (reads from ACP initialize or `/api/config/list`)
  - Temperature slider (0.0–2.0)
  - Max tool iterations stepper (1–100)
  - Message timeout stepper (30–3600s)
  - Auto-compaction toggle + threshold stepper
  - Hot-reload vs restart indicators per property
- Accessible from `ServerDetailView` "Agent Config" link

**Tests**: `AgentConfigViewModelTests` — fetch, set, reload, hot-reload detection.

---
## Phase 5 — Autonomy & Safety (following NullClawUI AutonomyView)

**Goal**: Edit autonomy level, safety toggles, allowed commands.

**Endpoints**:
- `GET /api/config/list?prefix=risk_profiles` — read safety/autonomy config
- `PUT /api/config/prop` — set individual properties

**ManagementClient additions**:
```swift
func getAutonomyConfig() async throws -> AutonomyConfig
func setAutonomyProperty(path: String, value: String) async throws
```

**UI**:
- `AutonomyView`
  - Level segmented picker (full/supervised/restricted) with risk badge colors
  - Max actions/hour stepper
  - Block high-risk commands toggle
  - Require approval for medium-risk toggle
  - Allowed commands chips editor (add/remove)

**Tests**: `AutonomyViewModelTests` — load, save, validation.

---
## Phase 6 — Cron Jobs (following NullClawUI CronJobListView)

**Goal**: Full CRUD for scheduled cron jobs.

**Endpoints**:
- `GET /api/cron` — list all cron jobs
- `POST /api/cron` — add cron job
- `GET /api/cron/{id}/runs` — list recent runs
- `POST /api/cron/{id}/run` — trigger manual run
- `PATCH /api/cron/{id}` — update cron job
- `DELETE /api/cron/{id}` — remove cron job
- `GET /api/cron/settings` — scheduler settings
- `PATCH /api/cron/settings` — update scheduler settings

**ManagementClient additions**:
```swift
func listCronJobs() async throws -> [CronJob]
func createCronJob(_ job: CronJobCreate) async throws -> CronJob
func updateCronJob(id: String, _ job: CronJobUpdate) async throws -> CronJob
func deleteCronJob(id: String) async throws
func runCronJob(id: String) async throws -> CronRunResult
func listCronRuns(id: String, limit: Int) async throws -> [CronRun]
func getCronSettings() async throws -> CronSettings
func patchCronSettings(_ settings: CronSettingsPatch) async throws
```

**UI**:
- `CronJobListView`
  - List with status icon, name, schedule expression, next run
  - Swipe actions: Run Now, Pause/Resume, Delete
  - Tap to edit → `EditCronJobSheet`
  - "+" add button → `AddCronJobSheet`
- `AddCronJobSheet` / `EditCronJobSheet`
  - Job name, cron expression (with human-readable preview)
  - Job type: Agent Prompt / Shell Command
  - Prompt/command text editor
  - Model override picker
  - One-shot toggle
  - Delivery channel + recipient fields
- `CronRunHistoryView` — recent runs for a specific job
- Accessible from `ServerDetailView` "Cron Jobs" link

**Tests**: `CronJobViewModelTests` — full CRUD lifecycle, pause/resume, run-now.

---
## Phase 7 — Channels (following NullClawUI ChannelStatusListView)

**Goal**: View channel connection status, enable/disable channels.

**Endpoints**:
- `GET /api/channels` — list channels with status
- `GET /api/config/list?prefix=channels` — channel configuration

**ManagementClient additions**:
```swift
func listChannels() async throws -> [ChannelInfo]
func getChannelConfig(name: String) async throws -> ChannelConfig
```

**UI**:
- `ChannelStatusListView`
  - List of configured channels with icon, display name, type
  - Connection status badge (Connected/Offline/Unknown)
  - Color-coded by channel type
  - Tap to view channel detail (token, guild, etc.)
- Accessible from `ServerDetailView` "Channels" link

**Tests**: `ChannelStatusViewModelTests` — list, filter, status parsing.

---
## Phase 8 — Memory (following NullClawUI memory endpoints)

**Goal**: View and search agent memory entries.

**Endpoints**:
- `GET /api/memory` — list/search memory entries
- `POST /api/memory` — store memory entry
- `DELETE /api/memory/{key}` — delete memory entry

**ManagementClient additions**:
```swift
func listMemory(query: String?, limit: Int, offset: Int) async throws -> [MemoryEntry]
func storeMemory(key: String, content: String, category: String?) async throws
func deleteMemory(key: String) async throws
func searchMemory(query: String) async throws -> [MemoryEntry]
```

**UI**:
- `MemoryListView`
  - Searchable list of memory entries with key, category, preview
  - Swipe to delete
  - Tap to view full entry
- `MemoryDetailView` — full markdown content with copy
- Accessible from `ServerDetailView` "Memory" link

**Tests**: `MemoryViewModelTests` — list, search, store, delete.

---
## Phase 9 — Sessions (following NullClawUI session management)

**Goal**: View and manage active sessions.

**Endpoints**:
- `GET /api/sessions` — list sessions
- `GET /api/sessions/{id}/messages` — load transcript
- `POST /api/sessions/{id}/messages` — push notification to session
- `DELETE /api/sessions/{id}` — delete session
- `POST /api/sessions/{id}/abort` — abort in-flight response

**ManagementClient additions**:
```swift
func listSessions() async throws -> [SessionInfo]
func getSessionMessages(id: String) async throws -> [Message]
func deleteSession(id: String) async throws
func abortSession(id: String) async throws
```

**UI**:
- `SessionsView` (enhanced from current SessionsSheet)
  - List of active sessions with ID, agent, message count, last activity
  - Swipe to delete
  - Tap to view transcript
- `SessionTranscriptView` — scrollable message history
- Accessible from `ServerDetailView` "Sessions" link

**Tests**: `SessionViewModelTests` — list, delete, abort.

---
## Phase 10 — Model & Provider Management

**Goal**: View and switch model providers, list available models.

**Endpoints**:
- `GET /api/config/list?prefix=providers.models` — provider/model configuration
- `GET /api/onboard/catalog/models?model_provider=<name>` — list available models per provider

**ManagementClient additions**:
```swift
func listModelProviders() async throws -> [ModelProvider]
func listModels(provider: String) async throws -> [ModelInfo]
func setModelProvider(alias: String, provider: String) async throws
```

**UI**:
- `ModelProviderView` — list of configured model providers with status
- `ModelListView` — searchable, grouped by provider, favorites
- `ModelDetailView` — model info, pricing, capabilities
- Accessible from ServerDetailView

**Tests**: `ModelProviderViewModelTests` — list, switch, validate.

---
## Phase 11 — Skills Management

**Goal**: View and manage skills.

**Endpoints**:
- `GET /api/skills/bundles` — list skill bundles
- `GET /api/skills/bundles/{alias}/skills` — list skills in bundle
- `GET /api/skills/bundles/{alias}/skills/{name}` — read skill
- `PUT /api/skills/bundles/{alias}/skills/{name}` — update skill
- `DELETE /api/skills/bundles/{alias}/skills/{name}` — delete skill

**ManagementClient additions**:
```swift
func listSkillBundles() async throws -> [SkillBundle]
func listSkills(bundle: String) async throws -> [SkillInfo]
func readSkill(bundle: String, name: String) async throws -> SkillDetail
func writeSkill(bundle: String, name: String, frontmatter: String, body: String?) async throws
func deleteSkill(bundle: String, name: String, purge: Bool) async throws
```

**UI**:
- `SkillsListView` — per-bundle skill list with description, markdown preview
- `SkillDetailView` — full markdown rendering with edit mode
- Accessible from ServerDetailView

**Tests**: `SkillsViewModelTests` — list, read, edit, delete.

---
## Phase 12 — Cost & Usage Tracking

**Goal**: View cost breakdown and set spend limits.

**Endpoints**:
- `GET /api/cost` — cost summary (daily, monthly, per-model)
- `GET /api/config/list?prefix=cost` — cost configuration

**ManagementClient additions**:
```swift
func getCostSummary(from: Date?, to: Date?) async throws -> CostSummary
func getCostConfig() async throws -> CostConfig
func setCostLimit(type: String, amount: Double) async throws
```

**UI**:
- `CostView` (NullClawUI UsageStatsView pattern)
  - Session cost, daily cost (progress bar vs limit), monthly cost
  - Total tokens, API request count
  - Spend limits: daily limit, monthly limit, warn-at percent
  - Enable/disable cost tracking toggle
- Accessible from ServerDetailView

**Tests**: `CostViewModelTests` — summary, config, set limits.

---
## Phase 13 — Doctor / Diagnostics

**Goal**: Run diagnostics and display results.

**Endpoints**:
- `GET /api/doctor` or `POST /api/doctor` — run diagnostics
- `GET /api/health` — component health

**ManagementClient additions**:
```swift
func runDiagnostics() async throws -> DiagnosticReport
func getComponentHealth() async throws -> HealthResponse
```

**UI**:
- `DoctorView` — diagnostic results with pass/fail/warn indicators
- Run button to trigger fresh diagnostics
- Component health table
- Accessible from ServerDetailView or toolbar

**Tests**: `DoctorViewModelTests` — run, parse results.

---
## Phase 14 — Personality Editor

**Goal**: Edit per-agent markdown personality files (SOUL.md, IDENTITY.md, etc.).

**Endpoints**:
- `GET /api/personality?agent=<alias>` — list personality files
- `GET /api/personality/{filename}?agent=<alias>` — read file
- `PUT /api/personality/{filename}?agent=<alias>` — write file
- `GET /api/personality/templates` — render templates

**ManagementClient additions**:
```swift
func listPersonalityFiles(agent: String) async throws -> [PersonalityFile]
func readPersonalityFile(agent: String, filename: String) async throws -> PersonalityContent
func writePersonalityFile(agent: String, filename: String, content: String, mtime: Int64?) async throws
func renderTemplates(preset: String) async throws -> [PersonalityFile]
```

**UI**:
- `PersonalityEditorView` — tabbed editor per file (SOUL, IDENTITY, USER, AGENTS, TOOLS, HEARTBEAT, MEMORY)
- CodeMirror-like monospace editor with markdown syntax support
- Preview/Edit toggle
- Template insert button
- Save with optimistic concurrency
- Accessible from ServerDetailView

**Tests**: `PersonalityViewModelTests` — list, read, write, conflict detection.

---
## Phase 15 — Devices & Pairing Management

**Goal**: View paired devices, revoke access, rotate tokens.

**Endpoints**:
- `GET /api/devices` — list paired devices
- `DELETE /api/devices/{id}` — revoke device
- `POST /api/devices/{id}/token/rotate` — rotate device token

**ManagementClient additions**:
```swift
func listDevices() async throws -> [DeviceInfo]
func revokeDevice(id: String) async throws
func rotateDeviceToken(id: String) async throws
```

**UI**:
- `DevicesView` — list of paired devices with name, type, last seen, IP
- Swipe to revoke
- Token rotation button
- Accessible from ServerDetailView or toolbar

**Tests**: `DevicesViewModelTests` — list, revoke, rotate.

---
## Phase 16 — Bonjour / LAN Discovery

**Goal**: Auto-discover ZeroClaw instances on the local network.

**Pattern**: Copy NullClawUI's `GatewayDiscoveryModel`:
- `NWBrowser` for `_zeroclaw._tcp` (or the service type ZeroClaw advertises)
- TXT record for port/version
- Populate the Add Server sheet with discovered instances

**Code**:
```swift
@Observable @MainActor
final class GatewayDiscoveryModel {
    var discovered: [DiscoveredGateway] = []
    func startBrowsing() { /* NWBrowser for _zeroclaw._tcp */ }
    func stopBrowsing() { /* cancel browser */ }
}
```

**UI**: Add "Discovered" section to Add Server sheet showing nearby ZeroClaw instances.

**Tests**: `GatewayDiscoveryModelTests` — browse, discover, stop.

---
## Phase 17 — Logs / Observability

**Goal**: Query daemon JSONL logs with filtering.

**Endpoints**:
- `GET /api/logs` — query logs with various filters

**ManagementClient additions**:
```swift
func queryLogs(
    since: Date?, until: Date?, action: String?, category: String?,
    outcome: String?, severity: String?, query: String?, limit: Int
) async throws -> LogQueryResult
```

**UI**:
- `LogsView` — filterable log table (timestamp, action, outcome, message)
- Severity color coding
- Date range picker
- Auto-refresh toggle
- Accessible from ServerDetailView

**Tests**: `LogsViewModelTests` — query, filter, pagination.

---
## Phase 18 — Accessibility & Polish

**Goal**: Production-quality accessibility, error handling, dark mode refinements.

**Tasks**:
- `accessibilityLabel` / `accessibilityHint` on all interactive elements
- `accessibilityAddTraits` for headers/buttons/links
- Dynamic Type support verification
- VoiceOver navigation order audit
- Error recovery: auto-reconnect with exponential backoff
- Empty states: ContentUnavailableView for all empty lists
- Loading states: ProgressView for all async operations
- Dark mode: verify all semantic colors render correctly

**Tests**: Accessibility audit via Accessibility Inspector. Dark mode snapshot tests.

---
### File Map (post-completion)

```
Sources/ZeroControl/
  App.swift                              # Root (2 tabs: Servers + Chat)
  ACP/
    ACPClient.swift                      # ACP WebSocket client
    ACPClientProtocol.swift              # Protocol seam
    ACPConnectionConfig.swift            # URL + token config
    ACPMessages.swift                    # JSON-RPC 2.0 + ACP types
  Models/
    ChatMessage.swift                    # UI message model
    ConversationRecord.swift             # SwiftData entity
    ConversationStore.swift              # Persistence manager
    ServerManager.swift                  # Server profiles
    AppearanceManager.swift              # Light/dark/system
    ManagementClient.swift               # REST API client
    ManagementModels.swift               # Response models
    AgentConfig.swift                    # Agent config model [Phase 4]
    CronJob.swift                        # Cron job models [Phase 6]
    ChannelInfo.swift                    # Channel models [Phase 7]
    MemoryEntry.swift                    # Memory models [Phase 8]
    SessionInfo.swift                    # Session models [Phase 9]
    ModelProvider.swift                  # Provider models [Phase 10]
    SkillInfo.swift                      # Skill models [Phase 11]
    CostSummary.swift                    # Cost models [Phase 12]
    DiagnosticReport.swift               # Doctor models [Phase 13]
    PersonalityFile.swift                # Personality models [Phase 14]
    DeviceInfo.swift                     # Device models [Phase 15]
  ViewModels/
    ChatViewModel.swift                  # Chat state machine
    AgentConfigViewModel.swift           # [Phase 4]
    AutonomyViewModel.swift              # [Phase 5]
    CronJobViewModel.swift               # [Phase 6]
    ChannelStatusViewModel.swift         # [Phase 7]
    MemoryViewModel.swift                # [Phase 8]
    SessionViewModel.swift               # [Phase 9]
    ModelProviderViewModel.swift         # [Phase 10]
    SkillsViewModel.swift                # [Phase 11]
    CostViewModel.swift                  # [Phase 12]
    DoctorViewModel.swift                # [Phase 13]
    PersonalityViewModel.swift           # [Phase 14]
    DevicesViewModel.swift               # [Phase 15]
    LogsViewModel.swift                  # [Phase 17]
  Views/
    Chat/ChatView.swift                  # Streaming chat UI
    Chat/PermissionApprovalSheet.swift   # Tool approval modal
    Components/
      SharedComponents.swift             # StatusBadge, GlassCard, etc.
      DesignTokens.swift                 # Spacing, radius, fonts
      ModelPickerView.swift              # Model selector
    Servers/
      ServerCard.swift                   # [Phase 4] (extract from App.swift)
      ServerDetailView.swift             # [Phase 4] (extract from App.swift)
      AddServerSheet.swift               # [Phase 4]
      AgentConfigView.swift              # [Phase 4]
      AutonomyView.swift                 # [Phase 5]
      CronJobListView.swift              # [Phase 6]
      ChannelStatusListView.swift        # [Phase 7]
      MemoryListView.swift               # [Phase 8]
      SessionsView.swift                 # [Phase 9]
      ModelProviderView.swift            # [Phase 10]
      SkillsListView.swift               # [Phase 11]
      CostView.swift                     # [Phase 12]
      DoctorView.swift                   # [Phase 13]
      PersonalityEditorView.swift        # [Phase 14]
      DevicesView.swift                  # [Phase 15]
      LogsView.swift                     # [Phase 17]
    Settings/
      SettingsSheet.swift                # Appearance + about
```

---
### Commit Cadence

```
phase 4: AgentConfig — model, temperature, limits, compaction
phase 5: Autonomy — level, safety toggles, allowed commands
phase 6: Cron — full CRUD, run history
phase 7: Channels — status list
phase 8: Memory — list/search/delete
phase 9: Sessions — list/transcript/delete/abort
phase 10: Models & Providers — list/switch
phase 11: Skills — list/read/edit/delete
phase 12: Cost & Usage — summary, limits
phase 13: Doctor — diagnostics
phase 14: Personality — markdown file editor
phase 15: Devices — paired device management
phase 16: Bonjour Discovery — LAN auto-discovery
phase 17: Logs — JSONL query
phase 18: Accessibility & Polish
```

Each phase should:
1. Build cleanly (swiftformat --lint + swiftlint --strict + xcodebuild)
2. Include unit tests for new ViewModels and ManagementClient methods
3. Commit and push with the phase summary as the commit message
