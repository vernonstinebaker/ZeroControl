import SwiftUI

struct CostSummaryView: View {
    let server: ServerConnection
    let authToken: String
    @State private var cost: CostSummary?
    @State private var isLoading = false
    // Spend limits loaded from config
    @State private var costEnabled: Bool = true
    @State private var dailyLimitUsd: Double = 10.0
    @State private var monthlyLimitUsd: Double = 100.0
    @State private var warnAtPercent: Int = 80

    var body: some View {
        Form {
            if isLoading {
                Section {
                    HStack {
                        ProgressView().padding(.trailing, 8)
                        Text("Loading…").foregroundStyle(.secondary)
                    }
                }
            } else if let c = cost {
                totalsSection(c)
                spendLimitsSection
                if let byModel = c.byModel, !byModel.isEmpty {
                    byModelSection(byModel)
                }
                if let byAgent = c.byAgent, !byAgent.isEmpty {
                    byAgentSection(byAgent)
                }
            } else {
                Section {
                    ContentUnavailableView(
                        "No Cost Data",
                        systemImage: "dollarsign",
                        description: Text("Unable to load cost data from this server.")
                    )
                }
                spendLimitsSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Cost & Usage")
        .refreshable { await load() }
        .toolbar {
            if isLoading {
                ToolbarItem(placement: .automatic) { ProgressView() }
            }
        }
        .task { await load() }
    }

    // MARK: - Sections

    @ViewBuilder
    private func totalsSection(_ c: CostSummary) -> some View {
        Section("Totals") {
            if let s = c.sessionCostUsd {
                LabeledContent("Session", value: formatUsd(s))
            }
            if let d = c.dailyCostUsd {
                spendRow(label: "Today", spent: d, limit: dailyLimitUsd)
            }
            if let m = c.monthlyCostUsd {
                spendRow(label: "Month", spent: m, limit: monthlyLimitUsd)
            }
            if let t = c.totalTokens {
                LabeledContent("Total Tokens", value: "\(t)")
            }
            if let r = c.requestCount {
                LabeledContent("Requests", value: "\(r)")
            }
        }
    }

    private var spendLimitsSection: some View {
        Section("Spend Limits") {
            LabeledContent("Tracking") {
                Text(costEnabled ? "Enabled" : "Disabled")
                    .foregroundStyle(costEnabled ? .primary : .secondary)
            }
            LabeledContent("Daily limit", value: formatUsd(dailyLimitUsd))
            LabeledContent("Monthly limit", value: formatUsd(monthlyLimitUsd))
            LabeledContent("Warn at", value: "\(warnAtPercent)%")
        }
    }

    @ViewBuilder
    private func byModelSection(_ byModel: [String: ModelCostStats]) -> some View {
        Section("By Model") {
            ForEach(byModel.keys.sorted(), id: \.self) { key in
                if let stats = byModel[key] {
                    LabeledContent(key, value: formatUsd(stats.costUsd ?? 0))
                        .font(.callout)
                }
            }
        }
    }

    @ViewBuilder
    private func byAgentSection(_ byAgent: [String: AgentCostStats]) -> some View {
        Section("By Agent") {
            ForEach(byAgent.keys.sorted(), id: \.self) { key in
                if let stats = byAgent[key] {
                    LabeledContent(key, value: formatUsd(stats.costUsd ?? 0))
                        .font(.callout)
                }
            }
        }
    }

    // MARK: - Row helpers

    @ViewBuilder
    private func spendRow(label: String, spent: Double, limit: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                Spacer()
                Text("\(formatUsd(spent)) / \(formatUsd(limit))")
                    .font(.callout.monospaced())
                    .foregroundStyle(spent >= limit ? .red : .primary)
            }
            ProgressView(value: min(spent / max(limit, 0.0001), 1.0))
                .tint(spent / max(limit, 0.0001) >= Double(warnAtPercent) / 100.0 ? .orange : .blue)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Load

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        let client = ManagementClient(baseURL: server.url, token: authToken)
        async let costResult = client.fetchCost()
        async let enabledProp = client.getConfigPropertyOptional("cost.enabled")
        async let dailyProp = client.getConfigPropertyOptional("cost.daily_limit_usd")
        async let monthlyProp = client.getConfigPropertyOptional("cost.monthly_limit_usd")
        async let warnProp = client.getConfigPropertyOptional("cost.warn_at_percent")

        cost = try? await costResult
        if let v = try? await enabledProp { costEnabled = v.boolValue ?? true }
        if let v = try? await dailyProp {
            dailyLimitUsd = v.doubleValue ?? v.intValue.map(Double.init) ?? 10.0
        }
        if let v = try? await monthlyProp {
            monthlyLimitUsd = v.doubleValue ?? v.intValue.map(Double.init) ?? 100.0
        }
        if let v = try? await warnProp { warnAtPercent = v.intValue ?? 80 }
    }

    private func formatUsd(_ v: Double) -> String {
        String(format: "$%.4f", v)
    }
}
