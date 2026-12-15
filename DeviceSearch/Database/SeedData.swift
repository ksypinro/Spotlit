import Foundation
import SQLite3

/// Fixed reference data and the generator for the initial devices.
enum SeedData {

    /// Bump this when the seed data changes. Existing databases are reseeded once when it is higher than their stored version.
    static let version = 3

    static let deviceCount = 500

    /// The ten fixed device types. Their identifiers never change.
    static let deviceTypes: [DeviceType] = [
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000001")!, name: "Light"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000002")!, name: "Fan"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000003")!, name: "AC"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000004")!, name: "Television"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000005")!, name: "Camera"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000006")!, name: "Smart Plug"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000007")!, name: "Thermostat"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000008")!, name: "Door Lock"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000009")!, name: "Speaker"),
        DeviceType(deviceTypeIdentifier: UUID(uuidString: "D0000000-0000-4000-8000-000000000010")!, name: "Motion Sensor"),
    ]

    /// The twenty rooms. Some are chosen to show a search rule: "Bedroom" against "Master Bed Room",
    /// the apostrophe in "Kids' Room", and a Bangla name.
    static let roomNames: [String] = [
        "Living Room", "Bedroom", "Master Bed Room", "Guest Room", "Kids' Room",
        "TV Room", "Dining Room", "Kitchen", "Bathroom", "Study",
        "Home Office", "Home Theater", "Garage", "Basement", "Attic",
        "Hallway", "Balcony", "Front Porch", "Rooftop Garden", "বসার ঘর",
    ]

    /// Search words per device type. The type name itself is always searchable too.
    static let typeAliases: [String: [String]] = [
        "Light": ["light", "bulb"],
        "Fan": ["fan"],
        "AC": ["ac", "air conditioner", "aircon"],
        "Television": ["television", "tv"],
        "Camera": ["camera", "cam"],
        "Smart Plug": ["plug", "outlet", "socket"],
        "Thermostat": ["thermostat"],
        "Door Lock": ["lock", "door lock"],
        "Speaker": ["speaker"],
        "Motion Sensor": ["sensor", "motion sensor"],
    ]

    struct SeedDevice {
        let name: String
        let room: String
        let type: String
    }

    /// Hand-picked devices, each showing something the search can do. The first ten are the problem statement's examples.
    static let showcaseDevices: [SeedDevice] = [
        SeedDevice(name: "Ceiling Lamp", room: "Living Room", type: "Light"),
        SeedDevice(name: "Samsung Frame", room: "Bedroom", type: "Television"),       // found by the alias "tv"
        SeedDevice(name: "Bedside Lamp", room: "Bedroom", type: "Light"),             // "bed lamp": room and name
        SeedDevice(name: "Daikin Split", room: "Living Room", type: "AC"),            // found by "ac" or "aircon"
        SeedDevice(name: "Ceiling Fan", room: "Living Room", type: "Fan"),            // "ceilingfan"
        SeedDevice(name: "Mom's TV", room: "TV Room", type: "Television"),            // "moms", "tv room"
        SeedDevice(name: "Lamp2", room: "Kids' Room", type: "Light"),                 // "2" does not find it
        SeedDevice(name: "Reading Light", room: "Master Bed Room", type: "Light"),    // "bed room" and "bedroom"
        SeedDevice(name: "Front Door", room: "Hallway", type: "Door Lock"),           // "front lock"
        SeedDevice(name: "Table Fan", room: "বসার ঘর", type: "Fan"),                   // "ঘর fan"
        SeedDevice(name: "টেবিল বাতি", room: "বসার ঘর", type: "Light"),                  // Bangla name and room
        SeedDevice(name: "পড়ার ঘরের ফ্যান", room: "Study", type: "Fan"),
        SeedDevice(name: "Night Light 🌙", room: "Kids' Room", type: "Light"),        // emoji separate words
        SeedDevice(name: "Wi-Fi Coffee Maker", room: "Kitchen", type: "Smart Plug"),  // "wifi" joins "Wi-Fi"
        SeedDevice(name: "Wall-Mount Bravia", room: "TV Room", type: "Television"),   // "wallmount"
        SeedDevice(name: "Grandma's Rocking Chair Fan", room: "Balcony", type: "Fan"),
        SeedDevice(name: "Baby Monitor", room: "Kids' Room", type: "Camera"),
        SeedDevice(name: "Doorbell Cam", room: "Front Porch", type: "Camera"),
        SeedDevice(name: "Sonos Move", room: "Rooftop Garden", type: "Speaker"),
        SeedDevice(name: "Stairway Night Watcher", room: "Hallway", type: "Motion Sensor"),
    ]

    /// Words that combine into names such as "Philips Hue Lantern" or "Mom's Bravia".
    private struct NamePool {
        let type: String
        let owners: [String]
        let things: [String]
        /// Rooms where such a device makes sense.
        let rooms: [String]
    }

    private static let indoorRooms = [
        "Living Room", "Bedroom", "Master Bed Room", "Guest Room", "Kids' Room", "TV Room",
        "Dining Room", "Study", "Home Office", "Home Theater", "বসার ঘর",
    ]
    private static let entranceRooms = [
        "Front Porch", "Hallway", "Garage", "Balcony", "Basement", "Attic", "Home Office", "Study",
    ]

    private static let namePools: [NamePool] = [
        NamePool(
            type: "Light",
            owners: ["Philips Hue", "IKEA", "Yeelight", "Mom's", "Dad's", "Corner", "Bedside", "Reading", "Vintage", "Warm"],
            things: ["Lamp", "Spotlight", "Lantern", "Light Strip", "Sconce", "Pendant", "Chandelier", "Night Light"],
            rooms: roomNames
        ),
        NamePool(
            type: "Fan",
            owners: ["Dyson", "Usha", "Orient", "Walton", "Dad's", "Grandma's", "Quiet", "Turbo", "Havells", "Crompton"],
            things: ["Tower Fan", "Ceiling Fan", "Desk Fan", "Pedestal Fan", "Exhaust Fan", "Air Circulator"],
            rooms: roomNames
        ),
        NamePool(
            type: "AC",
            owners: ["Daikin", "Gree", "LG", "Samsung", "Walton", "General", "Carrier", "Panasonic", "Hitachi", "Midea"],
            things: ["Split", "Inverter", "Window Unit", "Cassette", "Portable Cooler", "Dual-Zone"],
            rooms: indoorRooms
        ),
        NamePool(
            type: "Television",
            owners: ["Sony", "Samsung", "LG", "TCL", "Xiaomi", "Walton", "Mom's", "Dad's", "Gaming", "Family"],
            things: ["Bravia", "OLED", "QLED", "Frame", "Smart Display", "Projector"],
            rooms: indoorRooms
        ),
        NamePool(
            type: "Camera",
            owners: ["Ring", "Arlo", "Wyze", "Eufy", "Tapo", "Baby", "Pet", "Night Vision", "Wi-Fi", "Corner"],
            things: ["Cam", "Eye", "Monitor", "Watcher", "Viewer", "Guard"],
            rooms: ["Front Porch", "Garage", "Hallway", "Rooftop Garden", "Kids' Room", "Living Room", "Balcony", "Home Office"]
        ),
        NamePool(
            type: "Smart Plug",
            owners: ["Coffee Maker", "Rice Cooker", "Router", "Kettle", "Space Heater", "Holiday Lights", "Fish Tank",
                     "Phone Charger", "Iron", "Aroma Diffuser"],
            things: ["Switch", "Outlet", "Socket", "Plug", "Power Strip", "Controller"],
            rooms: roomNames
        ),
        NamePool(
            type: "Thermostat",
            owners: ["Nest", "Ecobee", "Honeywell", "Tado", "Netatmo", "Dad's", "Mom's", "Night", "Eco", "Winter"],
            things: ["Thermostat", "Climate Dial", "Temperature Hub", "Comfort Panel", "Heat Control", "Dial"],
            rooms: indoorRooms
        ),
        NamePool(
            type: "Door Lock",
            owners: ["Yale", "August", "Schlage", "Godrej", "Aqara", "Nuki", "Kwikset", "Samsung", "Ultraloq", "Smart"],
            things: ["Deadbolt", "Door Lock", "Latch", "Keypad", "Gate Lock", "Handle"],
            rooms: entranceRooms
        ),
        NamePool(
            type: "Speaker",
            owners: ["Sonos", "JBL", "Bose", "Marshall", "Echo", "HomePod", "Harman", "Anker", "Dad's", "Party"],
            things: ["Soundbar", "Boombox", "Subwoofer", "Speaker", "Mini", "Dot"],
            rooms: roomNames
        ),
        NamePool(
            type: "Motion Sensor",
            owners: ["Aqara", "Hue", "Entry", "Stairway", "Window", "Corner", "Night", "Pet", "Door", "Presence"],
            things: ["Motion Sensor", "Detector", "Watcher", "Tripwire", "Sentry", "Radar"],
            rooms: roomNames
        ),
    ]

    /// All devices to seed: the showcase devices, then generated ones, split evenly across the types.
    /// The same every time, so a search gives the same results after a reinstall.
    static func devices() -> [SeedDevice] {
        var random = SeededGenerator(state: 2026)
        var devices = showcaseDevices
        let taken = Set(showcaseDevices.map(\.name))

        var candidates = namePools.map { pool in
            pool.owners
                .flatMap { owner in pool.things.map { "\(owner) \($0)" } }
                .filter { !taken.contains($0) }
                .shuffled(using: &random)
        }

        var next = 0
        while devices.count < deviceCount {
            let index = next % namePools.count
            next += 1
            let pool = namePools[index]
            guard !candidates[index].isEmpty,
                  let room = pool.rooms.randomElement(using: &random) else { continue }
            devices.append(SeedDevice(name: candidates[index].removeLast(), room: room, type: pool.type))
        }
        return devices
    }

    /// A small repeatable random number generator (SplitMix64).
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}

extension DatabaseManager {

    /// Replaces the stored seed data when the database is older than `SeedData.version`.
    /// A fresh database has version 0, so it is seeded on first launch.
    func seedIfEmpty() throws {
        guard try scalarInt("PRAGMA user_version;") < SeedData.version else { return }

        try execute("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try execute("DELETE FROM device; DELETE FROM room; DELETE FROM device_type;")
            try insertDeviceTypes()
            let roomIDs = try insertRooms()
            try insertDevices(roomIDs: roomIDs)
            try execute("PRAGMA user_version = \(SeedData.version);")
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func insertDeviceTypes() throws {
        let statement = try prepare("INSERT INTO device_type (device_type_identifier, name) VALUES (?, ?);")
        defer { sqlite3_finalize(statement) }

        for deviceType in SeedData.deviceTypes {
            sqlite3_reset(statement)
            try bindText(statement, index: 1, value: deviceType.deviceTypeIdentifier.uuidString)
            try bindText(statement, index: 2, value: deviceType.name)
            try runStatement(statement)
        }
    }

    /// Inserts the rooms and returns each one's new identifier by name.
    private func insertRooms() throws -> [String: UUID] {
        let statement = try prepare("INSERT INTO room (id, name) VALUES (?, ?);")
        defer { sqlite3_finalize(statement) }

        var roomIDs: [String: UUID] = [:]
        for roomName in SeedData.roomNames {
            let id = UUID()
            sqlite3_reset(statement)
            try bindText(statement, index: 1, value: id.uuidString)
            try bindText(statement, index: 2, value: roomName)
            try runStatement(statement)
            roomIDs[roomName] = id
        }
        return roomIDs
    }

    private func insertDevices(roomIDs: [String: UUID]) throws {
        let statement = try prepare(
            "INSERT INTO device (id, name, room_id, device_type_identifier) VALUES (?, ?, ?, ?);"
        )
        defer { sqlite3_finalize(statement) }

        let typeIDs = Dictionary(uniqueKeysWithValues: SeedData.deviceTypes.map { ($0.name, $0.deviceTypeIdentifier) })

        for device in SeedData.devices() {
            // Every room and type named by the seed data is in the lists above; the foreign keys reject anything else.
            guard let roomID = roomIDs[device.room], let typeID = typeIDs[device.type] else { continue }

            sqlite3_reset(statement)
            try bindText(statement, index: 1, value: UUID().uuidString)
            try bindText(statement, index: 2, value: device.name)
            try bindText(statement, index: 3, value: roomID.uuidString)
            try bindText(statement, index: 4, value: typeID.uuidString)
            try runStatement(statement)
        }
    }
}
