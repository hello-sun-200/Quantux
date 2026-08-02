import Foundation

@MainActor
final class StateRepository {
    private let fileManager: FileManager
    private let stateURL: URL

    init(fileManager: FileManager = .default, baseURL: URL? = nil) {
        self.fileManager = fileManager
        let directory = baseURL ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Quantux", isDirectory: true)
        try? fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        stateURL = directory.appendingPathComponent("state.json")
    }

    func load() -> PetSnapshot {
        guard let data = try? Data(contentsOf: stateURL) else { return PetSnapshot() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            let snapshot = try decoder.decode(PetSnapshot.self, from: data)
            guard snapshot.schemaVersion == 1 else { return PetSnapshot() }
            return snapshot
        } catch {
            let backup = stateURL.deletingPathExtension().appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? fileManager.copyItem(at: stateURL, to: backup)
            return PetSnapshot()
        }
    }

    func save(_ snapshot: PetSnapshot) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        do {
            try data.write(to: stateURL, options: [.atomic])
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: stateURL.path)
        } catch {
            // State is convenience data. A failed save must not crash the pet.
        }
    }
}
