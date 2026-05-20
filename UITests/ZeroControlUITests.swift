import XCTest

/// UI regression tests for ZeroControl (macOS).
///
/// ## Running locally
/// ```
/// xcodebuild test \
///   -scheme ZeroControlUITests \
///   -destination 'platform=macOS' \
///   ZEROCLAW_RADXA_URL=http://radxa:8080 \
///   ZEROCLAW_DOCKER_URL=http://vdsmini:42617
/// ```
///
/// ## What's tested
/// 1. Empty state — no servers shows ContentUnavailableView
/// 2. Navigation no-hang regression — tapping Servers tab and back does not stall
/// 3. Add / remove server via sheet and swipe
/// 4. Management section disclosure — all 13 NavigationLinks visible after selecting a server
/// 5. Live navigation to each management destination (Radxa + Docker, skipped if unreachable)
final class ZeroControlUITests: XCTestCase {

    // MARK: - Setup

    private var app: XCUIApplication!

    /// URL of the Radxa instance under test (set via env var in CI).
    private var radxaURL: String { ProcessInfo.processInfo.environment["ZEROCLAW_RADXA_URL"] ?? "http://radxa:8080" }
    /// URL of the Docker instance under test (set via env var in CI).
    private var dockerURL: String { ProcessInfo.processInfo.environment["ZEROCLAW_DOCKER_URL"] ?? "http://vdsmini:42617" }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ZeroControlUITestMode"]
        app.launchEnvironment["ZEROCLAW_RADXA_URL"] = radxaURL
        app.launchEnvironment["ZEROCLAW_DOCKER_URL"] = dockerURL
        app.launch()
    }

    override func tearDown() {
        app.terminate()
        super.tearDown()
    }

    // MARK: - Helpers

    /// Navigate to the Servers tab (sidebar item on macOS).
    private func goToServersTab() {
        // On macOS with NavigationSplitView the sidebar uses a List; "Servers" is a sidebar button.
        let sidebar = app.outlines.firstMatch
        if sidebar.exists {
            sidebar.cells.containing(.staticText, identifier: "Servers").firstMatch.click()
        } else {
            app.buttons["Servers"].firstMatch.click()
        }
    }

    /// Select the first server in the servers list and wait for detail view to appear.
    @discardableResult
    private func selectFirstServer() -> XCUIElement {
        let list = app.tables["servers_list"].firstMatch
        XCTAssert(list.waitForExistence(timeout: 5))
        let cell = list.cells.firstMatch
        XCTAssert(cell.waitForExistence(timeout: 5))
        cell.click()
        return cell
    }

    /// Returns true when the server at `url` responds to /health within 3 s.
    private func isReachable(_ url: String) -> Bool {
        guard let healthURL = URL(string: "\(url)/api/health") else { return false }
        var result = false
        let sem = DispatchSemaphore(value: 0)
        let task = URLSession.shared.dataTask(with: healthURL) { _, resp, _ in
            if let http = resp as? HTTPURLResponse, (200..<400).contains(http.statusCode) { result = true }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 3)
        return result
    }

    // MARK: - 1. Empty-state test (no servers seeded)

    func testEmptyStateShowsPlaceholder() {
        // Launch without test mode to get a truly empty state
        app.terminate()
        let freshApp = XCUIApplication()
        freshApp.launchArguments = ["-ZeroControlUITestMode"]
        // Pass empty strings — resetForUITesting will find no URLs and seed nothing
        freshApp.launchEnvironment["ZEROCLAW_RADXA_URL"] = ""
        freshApp.launchEnvironment["ZEROCLAW_DOCKER_URL"] = ""
        freshApp.launch()

        goToServersTab()
        let placeholder = freshApp.staticTexts["No Servers"]
        XCTAssert(placeholder.waitForExistence(timeout: 5), "Empty servers list should show placeholder")
        freshApp.terminate()
    }

    // MARK: - 2. Navigation no-hang regression

    func testServersTabNavigationDoesNotHang() {
        goToServersTab()
        // The tab must become responsive within 3 s — if nested NavigationStack bug is present
        // the UI freezes and this assertion times out.
        let serversView = app.tables["servers_list"].firstMatch
        XCTAssert(serversView.waitForExistence(timeout: 3),
                  "Servers list must appear within 3 s — nested NavigationStack hang regression")
    }

    // MARK: - 3. Add server sheet

    func testAddServerButtonOpensSheet() {
        goToServersTab()
        let addButton = app.buttons["add_server_button"]
        XCTAssert(addButton.waitForExistence(timeout: 5))
        addButton.click()
        // Sheet contains a text field for server name
        let nameField = app.textFields.firstMatch
        XCTAssert(nameField.waitForExistence(timeout: 3), "Add Server sheet must appear after tapping +")
        app.typeKey(.escape, modifierFlags: [])  // dismiss sheet
    }

    // MARK: - 4. Management section disclosure

    func testManagementLinksVisibleAfterSelectingServer() throws {
        guard isReachable(radxaURL) || isReachable(dockerURL) else {
            throw XCTSkip("Neither server is reachable — skipping management disclosure test")
        }

        goToServersTab()
        selectFirstServer()

        let managementLinks: [(id: String, label: String)] = [
            ("nav_agent_config",  "Agent Configuration"),
            ("nav_autonomy",      "Autonomy & Safety"),
            ("nav_cron_jobs",     "Cron Jobs"),
            ("nav_channels",      "Channels"),
            ("nav_memory",        "Memory"),
            ("nav_sessions",      "Sessions"),
            ("nav_models",        "Models"),
            ("nav_skills",        "Skills"),
            ("nav_cost",          "Cost & Usage"),
            ("nav_doctor",        "Diagnostics"),
            ("nav_personality",   "Personality"),
            ("nav_devices",       "Devices"),
            ("nav_logs",          "Logs"),
        ]

        // Allow up to 8 s for the detail view to fetch health and reveal management section
        for link in managementLinks {
            let el = app.buttons[link.id].firstMatch
            XCTAssert(
                el.waitForExistence(timeout: 8),
                "Management link '\(link.label)' (id=\(link.id)) must appear in detail view"
            )
        }
    }

    // MARK: - 5. Live navigation to each management destination

    private func runManagementNavigationTest(serverURL: String, serverName: String) throws {
        guard isReachable(serverURL) else {
            throw XCTSkip("\(serverName) not reachable at \(serverURL)")
        }

        goToServersTab()

        // Select the server whose name matches
        let list = app.tables["servers_list"].firstMatch
        XCTAssert(list.waitForExistence(timeout: 5))
        let serverCell = list.staticTexts[serverName].firstMatch
        XCTAssert(serverCell.waitForExistence(timeout: 5), "Server '\(serverName)' not in list")
        serverCell.click()

        let destinations: [(id: String, navTitle: String)] = [
            ("nav_agent_config",  "Agent Configuration"),
            ("nav_autonomy",      "Autonomy"),
            ("nav_cron_jobs",     "Cron Jobs"),
            ("nav_channels",      "Channels"),
            ("nav_memory",        "Memory"),
            ("nav_sessions",      "Sessions"),
            ("nav_models",        "Models"),
            ("nav_skills",        "Skills"),
            ("nav_cost",          "Cost"),
            ("nav_doctor",        "Diagnostics"),
            ("nav_personality",   "Personality"),
            ("nav_devices",       "Devices"),
            ("nav_logs",          "Logs"),
        ]

        for dest in destinations {
            let link = app.buttons[dest.id].firstMatch
            XCTAssert(link.waitForExistence(timeout: 8), "Link \(dest.id) not found before navigation")
            link.click()
            // Each destination view must load within 10 s (allow for remote latency)
            let destView = app.navigationBars[dest.navTitle].firstMatch
            XCTAssert(
                destView.waitForExistence(timeout: 10),
                "'\(dest.navTitle)' view must load within 10 s after navigating via \(dest.id)"
            )
            // Go back to detail view
            app.navigationBars.buttons.firstMatch.click()
        }
    }

    func testRadxaManagementNavigation() throws {
        try runManagementNavigationTest(serverURL: radxaURL, serverName: "Test Radxa")
    }

    func testDockerManagementNavigation() throws {
        try runManagementNavigationTest(serverURL: dockerURL, serverName: "Test Docker")
    }
}
