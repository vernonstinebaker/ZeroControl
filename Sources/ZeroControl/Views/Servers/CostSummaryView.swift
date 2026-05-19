import SwiftUI

struct CostSummaryView: View {
    let server: ServerConnection
    let authToken: String
    @State private var cost: CostSummary?
    @State private var isLoading = false

    var body: some View {
        ScrollView {
            if isLoading {
                ProgressView()
            } else if let c = cost {
                VStack(spacing: 16) {
                    GroupBox("Totals") {
                        VStack(spacing: 8) {
                            if let s = c.sessionCostUsd {
                                LabeledContent("Session", value: formatUsd(s))
                            }
                            if let d = c.dailyCostUsd {
                                LabeledContent("Today", value: formatUsd(d))
                            }
                            if let m = c.monthlyCostUsd {
                                LabeledContent("Month", value: formatUsd(m))
                            }
                            if let t = c.totalTokens {
                                LabeledContent("Total Tokens", value: "\(t)")
                            }
                            if let r = c.requestCount {
                                LabeledContent("Requests", value: "\(r)")
                            }
                        }
                    }
                    if let byModel = c.byModel {
                        GroupBox("By Model") {
                            ForEach(Array(byModel.keys.sorted()), id: \.self) { key in
                                if let stats = byModel[key] {
                                    HStack {
                                        Text(key).font(.caption)
                                        Spacer()
                                        Text(formatUsd(stats.costUsd ?? 0)).font(.caption.monospaced())
                                    }
                                }
                            }
                        }
                    }
                    if let byAgent = c.byAgent {
                        GroupBox("By Agent") {
                            ForEach(Array(byAgent.keys.sorted()), id: \.self) { key in
                                if let stats = byAgent[key] {
                                    HStack {
                                        Text(key).font(.caption)
                                        Spacer()
                                        Text(formatUsd(stats.costUsd ?? 0)).font(.caption.monospaced())
                                    }
                                }
                            }
                        }
                    }
                }
                .padding()
            } else {
                ContentUnavailableView("No Cost Data", systemImage: "dollarsign", description: Text("Unable to load cost data"))
            }
        }
        .navigationTitle("Cost & Usage")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        isLoading = true
        let client = ManagementClient(baseURL: server.url, token: authToken)
        cost = try? await client.fetchCost()
        isLoading = false
    }

    private func formatUsd(_ v: Double) -> String {
        String(format: "$%.4f", v)
    }
}
