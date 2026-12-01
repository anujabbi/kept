import Foundation
import GRDB
import Testing
@testable import KeptData

/// The store's tables against Android's exported schema, version 10: the same tables, columns and
/// indexes, less what only Android needs.
struct SchemaSmokeTests {
    private struct Column: Equatable {
        var name: String
        var type: String
        var notNull: Bool
    }

    private static let androidOnlyTables: Set<String> = ["allowed_apps"]
    private static let androidOnlyColumns: [String: Set<String>] = ["day_records": ["lockedMillis"]]

    @Test func tablesAndColumnsAreAndroidsVersionTenLessWhatOnlyAndroidNeeds() throws {
        let repo = URL(fileURLWithPath: #filePath)  // ios/Packages/KeptData/Tests/KeptDataTests/…
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = repo.appendingPathComponent("app/schemas/com.example.kept.core.data.db.KeptDatabase/10.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let entities = try #require((json?["database"] as? [String: Any])?["entities"] as? [[String: Any]])

        var expectedTables: [String: [Column]] = [:]
        var expectedIndexes: Set<String> = []
        for entity in entities {
            let table = try #require(entity["tableName"] as? String)
            if Self.androidOnlyTables.contains(table) { continue }
            let fields = try #require(entity["fields"] as? [[String: Any]])
            expectedTables[table] = fields.compactMap { field in
                guard let name = field["columnName"] as? String, let type = field["affinity"] as? String else { return nil }
                if Self.androidOnlyColumns[table]?.contains(name) == true { return nil }
                return Column(name: name, type: type, notNull: field["notNull"] as? Bool ?? false)
            }
            for index in entity["indices"] as? [[String: Any]] ?? [] {
                expectedIndexes.insert(try #require(index["name"] as? String))
            }
        }

        let database = try KeptDatabase.inMemory()
        let (tables, indexes) = try database.writer.read { db -> ([String: [Column]], Set<String>) in
            var tables: [String: [Column]] = [:]
            let names = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%'")
            for name in names {
                tables[name] = try Row.fetchAll(db, sql: "PRAGMA table_info(\(name))").map {
                    Column(name: $0["name"], type: $0["type"], notNull: $0["notnull"])
                }
            }
            let indexes = try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'")
            return (tables, Set(indexes))
        }

        var mine = tables
        let preferences = mine.removeValue(forKey: "preferences")
        #expect(preferences == [Column(name: "key", type: "TEXT", notNull: true), Column(name: "value", type: "", notNull: false)])
        #expect(mine == expectedTables)
        #expect(indexes == expectedIndexes)
        #expect(expectedTables.count == 8)
    }

    @Test func aStoreOnDiskOpensAgainWithItsRows() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("kept-data-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(KeptDatabase.fileName)

        do {
            let first = try KeptDatabase.open(at: url)
            _ = try await first.habitDao().insert(HabitEntity(title: "Read", iconKey: "book", proofType: .photo, targetValue: 1, unit: "photo", createdAt: 7))
            try await KeptPreferences(database: first).updateSettings { stored in
                var changed = stored
                changed.dueMinute = 20 * 60
                return changed
            }
        }
        let again = try KeptDatabase.open(at: url, role: .appExtension)
        let habits = try await again.habitDao().active()
        #expect(habits == [HabitEntity(id: 1, title: "Read", iconKey: "book", proofType: .photo, targetValue: 1, unit: "photo", createdAt: 7)])
        #expect(try await KeptPreferences(database: again).currentSettings().dueMinute == 20 * 60)
        #expect(try await again.writer.read { try String.fetchOne($0, sql: "PRAGMA journal_mode") } == "wal")
    }
}
