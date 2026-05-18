import Foundation
import SwiftUI

@MainActor
@Observable
final class ModelPickerViewModel {
    private(set) var models: [ModelInfo] = []
    private(set) var favorites: Set<String> = []
    private(set) var selectedModel: String = ""

    var filteredModels: [ModelInfo] {
        if favorites.isEmpty {
            return models
        }
        return models.sorted { a, b in
            let aFav = favorites.contains(a.id)
            let bFav = favorites.contains(b.id)
            if aFav != bFav { return aFav }
            return a.displayName < b.displayName
        }
    }

    init() {
        favorites = Set(UserDefaults.standard.stringArray(forKey: "favoriteModels") ?? [])
    }

    func loadFromMetadata(_ meta: ZeroClawMetaInfo) {
        if let model = meta.defaultModel {
            models = [ModelInfo(id: model, displayName: model)]
            if selectedModel.isEmpty {
                selectedModel = model
            }
        }
    }

    func setCustomModels(_ modelList: [String]) {
        models = modelList.map { ModelInfo(id: $0, displayName: $0) }
    }

    func selectModel(_ id: String) {
        selectedModel = id
    }

    func toggleFavorite(_ id: String) {
        if favorites.contains(id) {
            favorites.remove(id)
        } else {
            favorites.insert(id)
        }
        UserDefaults.standard.set(Array(favorites), forKey: "favoriteModels")
    }

    func isFavorite(_ id: String) -> Bool {
        favorites.contains(id)
    }
}

struct ModelInfo: Identifiable, Equatable {
    let id: String
    let displayName: String
}

struct ModelPickerView: View {
    let viewModel: ModelPickerViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            if !viewModel.favorites.isEmpty {
                Section("Favorites") {
                    ForEach(viewModel.filteredModels.filter { viewModel.isFavorite($0.id) }) { model in
                        ModelRow(
                            model: model,
                            isSelected: viewModel.selectedModel == model.id,
                            isFavorite: true,
                            onSelect: { viewModel.selectModel(model.id) },
                            onToggleFavorite: { viewModel.toggleFavorite(model.id) }
                        )
                    }
                }
            }
            Section("All Models") {
                ForEach(viewModel.filteredModels.filter { !viewModel.isFavorite($0.id) }) { model in
                    ModelRow(
                        model: model,
                        isSelected: viewModel.selectedModel == model.id,
                        isFavorite: false,
                        onSelect: { viewModel.selectModel(model.id) },
                        onToggleFavorite: { viewModel.toggleFavorite(model.id) }
                    )
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
    }
}

private struct ModelRow: View {
    let model: ModelInfo
    let isSelected: Bool
    let isFavorite: Bool
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.displayName)
                    .font(.body)
                if
                    let namespace = model.displayName.split(separator: "/").first,
                    model.displayName.contains("/")
                {
                    Text(String(namespace))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(.blue)
            }
            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? .yellow : .secondary)
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture { onSelect() }
    }
}
