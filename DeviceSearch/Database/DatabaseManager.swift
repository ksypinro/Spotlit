import Foundation
import SQLite3

enum DatabaseError: LocalizedError {
    case open(code: Int32, message: String)
    case sqlite(code: Int32, message: String)

    var errorDescription: String? {
        switch self {
        case let .open(code, message):
            return "Could not open the database (\(code)): \(message)"
        case let .sqlite(code, message):
            return "Database error (\(code)): \(message)"
        }
    }
}

/// Tells SQLite to copy bound strings immediately instead of keeping a pointer to them.
let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// SQLite-backed storage for rooms, device types and devices.
///
/// All reads go through `queue`, a serial queue, so the single connection is never used concurrently.
final class DatabaseManager {

    private var connection: OpaquePointer?
    private let queue = DispatchQueue(label: "com.example.DeviceSearch.database", qos: .userInitiated)

    /// Opens (creating it if needed), builds the schema and seeds it on first launch.
    /// - Parameter url: Database file. Defaults to `Application Support/DeviceSearch.sqlite`.
    init(url: URL? = nil) throws {
        let fileURL = try url ?? Self.defaultURL()

        var handle: OpaquePointer?
        let code = sqlite3_open_v2(fileURL.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard code == SQLITE_OK, let opened = handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "no handle returned"
            sqlite3_close(handle)
            throw DatabaseError.open(code: code, message: message)
        }
        connection = opened

        try execute("PRAGMA foreign_keys = ON;")
        try createSchema()
        try seedIfEmpty()
    }

    deinit {
        sqlite3_close(connection)
    }

    static func defaultURL() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support.appendingPathComponent("DeviceSearch.sqlite")
    }

    // MARK: - Public API

    /// Loads every device with its room and type names, sorted by name. `completion` is called on the main queue.
    /// Searching is done in memory by `DeviceSearch`, not in SQL.
    func loadAllDevices(completion: @escaping (Result<[DeviceListItem], Error>) -> Void) {
        queue.async {
            let result = Result { try self.fetchAllDevices() }
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    // MARK: - Queries (run on `queue`)

    private func fetchAllDevices() throws -> [DeviceListItem] {
        let sql = """
        SELECT d.id, d.name, d.room_id, d.device_type_identifier, r.name, t.name
        FROM device AS d
        JOIN room AS r ON r.id = d.room_id
        JOIN device_type AS t ON t.device_type_identifier = d.device_type_identifier
        ORDER BY d.name COLLATE NOCASE;
        """

        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        var items: [DeviceListItem] = []
        var status = sqlite3_step(statement)
        while status == SQLITE_ROW {
            if let id = uuidColumn(statement, 0),
               let roomID = uuidColumn(statement, 2),
               let typeID = uuidColumn(statement, 3) {
                let device = Device(
                    id: id,
                    name: textColumn(statement, 1),
                    roomID: roomID,
                    deviceTypeIdentifier: typeID
                )
                items.append(DeviceListItem(
                    device: device,
                    roomName: textColumn(statement, 4),
                    typeName: textColumn(statement, 5)
                ))
            }
            status = sqlite3_step(statement)
        }
        guard status == SQLITE_DONE else { throw sqliteError() }
        return items
    }

    // MARK: - Schema

    private func createSchema() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS room (
            id   TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 100)
        );

        CREATE TABLE IF NOT EXISTS device_type (
            device_type_identifier TEXT PRIMARY KEY NOT NULL,
            name                   TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 100)
        );

        CREATE TABLE IF NOT EXISTS device (
            id                     TEXT PRIMARY KEY NOT NULL,
            name                   TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 200),
            room_id                TEXT NOT NULL REFERENCES room (id) ON DELETE CASCADE,
            device_type_identifier TEXT NOT NULL REFERENCES device_type (device_type_identifier)
        );

        CREATE INDEX IF NOT EXISTS idx_device_name ON device (name COLLATE NOCASE);
        CREATE INDEX IF NOT EXISTS idx_device_room ON device (room_id);
        """)
    }

    // MARK: - Low-level helpers (shared with seeding; call only on `queue` or during init)

    /// Runs SQL that returns no rows. Multiple statements are allowed.
    func execute(_ sql: String) throws {
        var errorMessage: UnsafeMutablePointer<CChar>?
        let code = sqlite3_exec(connection, sql, nil, nil, &errorMessage)
        guard code == SQLITE_OK else {
            let message = errorMessage.map { String(cString: $0) } ?? "unknown error"
            sqlite3_free(errorMessage)
            throw DatabaseError.sqlite(code: code, message: message)
        }
    }

    func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(connection, sql, -1, &statement, nil) == SQLITE_OK,
              let prepared = statement else {
            throw sqliteError()
        }
        return prepared
    }

    func bindText(_ statement: OpaquePointer, index: Int32, value: String) throws {
        guard sqlite3_bind_text(statement, index, value, -1, sqliteTransient) == SQLITE_OK else {
            throw sqliteError()
        }
    }

    /// Steps a statement that should finish without returning rows (INSERT, UPDATE, ...).
    func runStatement(_ statement: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else { throw sqliteError() }
    }

    func scalarInt(_ sql: String) throws -> Int {
        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { throw sqliteError() }
        return Int(sqlite3_column_int64(statement, 0))
    }

    func sqliteError() -> DatabaseError {
        .sqlite(code: sqlite3_errcode(connection), message: String(cString: sqlite3_errmsg(connection)))
    }

    // MARK: - Private helpers

    private func uuidColumn(_ statement: OpaquePointer, _ index: Int32) -> UUID? {
        guard let text = sqlite3_column_text(statement, index) else { return nil }
        return UUID(uuidString: String(cString: text))
    }

    private func textColumn(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let text = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: text)
    }
}
