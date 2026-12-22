import Foundation

/// Presets pessoais persistidos como JSON em Documents.
/// Exportar = compartilhar esse arquivo; importar entra numa fase seguinte.
@MainActor
final class PresetStore: ObservableObject {
    @Published private(set) var userPresets: [CameraPreset] = []

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("meus-presets.json")
    }

    init() { load() }

    var allPresets: [CameraPreset] {
        CameraPreset.builtIns + userPresets.sorted {
            ($0.isFavorite ? 0 : 1, $0.name) < ($1.isFavorite ? 0 : 1, $1.name)
        }
    }

    func add(_ preset: CameraPreset) {
        userPresets.append(preset)
        save()
    }

    func toggleFavorite(_ preset: CameraPreset) {
        guard let index = userPresets.firstIndex(where: { $0.id == preset.id }) else { return }
        userPresets[index].isFavorite.toggle()
        save()
    }

    func duplicate(_ preset: CameraPreset) {
        var copy = preset
        copy.id = UUID()
        copy.name = preset.name + " cópia"
        copy.isBuiltIn = false
        userPresets.append(copy)
        save()
    }

    func rename(_ preset: CameraPreset, to name: String) {
        guard let index = userPresets.firstIndex(where: { $0.id == preset.id }),
              !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        userPresets[index].name = name
        save()
    }

    func delete(_ preset: CameraPreset) {
        userPresets.removeAll { $0.id == preset.id }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([CameraPreset].self, from: data)
        else { return }
        userPresets = decoded
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(userPresets) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
