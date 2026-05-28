import SwiftUI

struct DeviceListView: View {
    let server: ServerConnection
    let authToken: String
    @State private var devices: [DeviceInfo] = []
    @State private var isLoading = false
    @State private var deleteConfirm: DeviceInfo?

    var body: some View {
        List {
            if isLoading {
                Section { HStack { Spacer()
                    ProgressView()
                    Spacer()
                } }
            }
            ForEach(devices) { device in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(device.name ?? device.id.prefix(8).description).font(.headline)
                        Spacer()
                        if let type = device.deviceType {
                            Text(type).font(.caption2).foregroundStyle(.secondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.secondary.opacity(0.1), in: Capsule())
                        }
                    }
                    if let ip = device.ipAddress {
                        Text(ip).font(.caption).foregroundStyle(.secondary)
                    }
                    HStack {
                        if let paired = device.pairedAt {
                            Text("Paired: \(paired)").font(.caption2).foregroundStyle(.tertiary)
                        }
                        if let seen = device.lastSeen {
                            Text("Seen: \(seen)").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    if let caps = device.capabilities, !caps.isEmpty {
                        Text("Capabilities: \(caps.joined(separator: ", "))").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            }
            .onDelete { indexSet in
                for i in indexSet {
                    deleteConfirm = devices[i]
                }
            }
        }
        .overlay {
            if !isLoading, devices.isEmpty {
                ContentUnavailableView("No Devices", systemImage: "ipad", description: Text("No paired devices found"))
            }
        }
        .navigationTitle("Devices")
        .refreshable { await load() }
        .task { await load() }
        .alert(
            "Delete Device",
            isPresented: .init(get: { deleteConfirm != nil }, set: { if !$0 { deleteConfirm = nil } })
        ) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delete \(deleteConfirm?.name ?? deleteConfirm?.id ?? "device")?")
        }
    }

    private func load() async {
        isLoading = true
        let client = ManagementClient(baseURL: server.url, token: authToken)
        devices = await (try? client.listDevices()) ?? []
        isLoading = false
    }

    private func delete() {
        guard let d = deleteConfirm else { return }
        Task {
            let client = ManagementClient(baseURL: server.url, token: authToken)
            try? await client.deleteDevice(id: d.id)
            devices.removeAll { $0.id == d.id }
            deleteConfirm = nil
        }
    }
}
