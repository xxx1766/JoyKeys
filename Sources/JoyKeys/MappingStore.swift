import Foundation
import Combine

final class MappingStore: ObservableObject {
    /// Keyed by ControllerButton.id (a stable string).
    @Published var mappings: [String: Action] = [:]
    @Published var enabled: Bool = true
    @Published var recordingFor: ControllerButton? = nil

    private let url: URL = {
        let dir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("JoyKeys")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("mappings.json")
    }()

    init() { load() }

    func set(_ btn: ControllerButton, _ action: Action?) {
        if let a = action { mappings[btn.id] = a } else { mappings.removeValue(forKey: btn.id) }
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: url) else { return }
        if let dict = try? JSONDecoder().decode([String: Action].self, from: data) {
            mappings = dict
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(mappings) else { return }
        try? data.write(to: url)
    }

    // MARK: - Import / Export

    enum ImportResult {
        case ok(count: Int)
        case failed(String)
    }

    func exportData() throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(mappings)
    }

    @discardableResult
    func importData(_ data: Data, merge: Bool) -> ImportResult {
        do {
            let dict = try JSONDecoder().decode([String: Action].self, from: data)
            // Drop unknown button ids — keeps imports forward-compatible.
            let filtered = dict.filter { ButtonRegistry.byId[$0.key] != nil }
            if merge {
                for (k, v) in filtered { mappings[k] = v }
            } else {
                mappings = filtered
            }
            save()
            return .ok(count: filtered.count)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    var configFileURL: URL { url }
}
