import Foundation

/// An IoT device assigned to one room and one device type.
struct Device: Hashable {
    /// Unique identifier.
    let id: UUID
    /// Display name, at most 200 characters.
    var name: String
    /// The room this device is assigned to.
    var roomID: UUID
    /// The type of this device.
    var deviceTypeIdentifier: UUID
}

/// A place in the home, e.g. "Living Room". Name is at most 100 characters.
struct Room: Hashable {
    let id: UUID
    var name: String
}

/// One of the fixed device categories, e.g. "Light" or "Camera".
struct DeviceType: Hashable {
    let deviceTypeIdentifier: UUID
    var name: String
}

/// A device joined with its room and type names. This is what the list displays.
struct DeviceListItem: Hashable {
    let device: Device
    let roomName: String
    let typeName: String
}
