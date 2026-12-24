import Testing
import Foundation
@testable import GriddleLib

@Suite("ConfigStore persistence")
struct ConfigStorePersistenceTests {
    /// Runs `body` with a config path inside a fresh temporary directory.
    private func withTemporaryConfigURL(_ body: (URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("griddle-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try body(dir.appendingPathComponent("config.json"))
    }

    @Test("invalid config is left untouched at startup and backed up")
    func invalidConfigPreserved() throws {
        try withTemporaryConfigURL { url in
            let broken = Data(#"{"activeLayoutID": "mine", "layouts": [}"#.utf8)
            try broken.write(to: url)

            let store = ConfigStore(configURL: url)
            #expect(store.config.activeLayoutID == GriddleConfig.default.activeLayoutID)
            let contents1 = try Data(contentsOf: url)
            #expect(contents1 == broken)

            // A later change saves over the broken file, but the backup still has the original.
            store.setActiveLayout(id: "3x3")
            let saved2 = try GriddleConfig.read(from: url)
            #expect(saved2?.activeLayoutID == "3x3")
            let backup = ConfigStore.invalidConfigBackupURL(for: url)
            let contents3 = try Data(contentsOf: backup)
            #expect(contents3 == broken)
        }
    }

    @Test("invalid config is never overwritten when it can't be backed up")
    func invalidConfigWithoutBackup() throws {
        try withTemporaryConfigURL { url in
            let broken = Data("not json".utf8)
            try broken.write(to: url)
            // A non-empty directory at the backup path makes the backup fail.
            let blocker = ConfigStore.invalidConfigBackupURL(for: url).appendingPathComponent("child")
            try FileManager.default.createDirectory(at: blocker, withIntermediateDirectories: true)

            let store = ConfigStore(configURL: url)
            store.setActiveLayout(id: "3x3")
            #expect(store.config.activeLayoutID == "3x3")
            let contents4 = try Data(contentsOf: url)
            #expect(contents4 == broken)
        }
    }

    @Test("missing config is created with defaults")
    func missingConfigCreated() throws {
        try withTemporaryConfigURL { url in
            _ = ConfigStore(configURL: url)
            let saved5 = try GriddleConfig.read(from: url)
            #expect(saved5?.activeLayoutID == GriddleConfig.default.activeLayoutID)
        }
    }

    @Test("valid config loads and changes are saved")
    func validConfigRoundtrip() throws {
        try withTemporaryConfigURL { url in
            var config = GriddleConfig.default
            config.activeLayoutID = "3x2"
            config.save(to: url)

            let store = ConfigStore(configURL: url)
            #expect(store.config.activeLayoutID == "3x2")
            store.setActiveLayout(id: "3x3")
            #expect(ConfigStore(configURL: url).config.activeLayoutID == "3x3")
            let backup = ConfigStore.invalidConfigBackupURL(for: url)
            #expect(!FileManager.default.fileExists(atPath: backup.path))
        }
    }

    @Test("store created from an in-memory config does no file I/O")
    func inMemoryStoreDoesNotSave() {
        func modified() -> Date? {
            try? FileManager.default.attributesOfItem(atPath: GriddleConfig.configURL.path)[.modificationDate] as? Date
        }
        let before = modified()
        let store = ConfigStore(config: .default)
        store.setActiveLayout(id: "3x3")
        #expect(store.config.activeLayoutID == "3x3")
        #expect(modified() == before)
    }
}
