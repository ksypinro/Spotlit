import CoreSpotlight

/// A Spotlight result for a collection of devices. Names can change or overlap, so route by ID.
enum SpotlightGroup: Hashable {
    case room(UUID)
    case deviceType(UUID)

    var identifier: String {
        switch self {
        case .room(let id): return "room/\(id.uuidString)"
        case .deviceType(let id): return "type/\(id.uuidString)"
        }
    }

    func contains(_ item: DeviceListItem) -> Bool {
        switch self {
        case .room(let id): return item.device.roomID == id
        case .deviceType(let id): return item.device.deviceTypeIdentifier == id
        }
    }

    func name(for member: DeviceListItem) -> String {
        switch self {
        case .room: return member.roomName
        case .deviceType: return member.typeName
        }
    }
}

/// What the user asked for when they came to the app from Spotlight.
enum SpotlightRoute: Equatable {
    /// They tapped a device in the results.
    case device(UUID)
    case group(SpotlightGroup)
    /// They tapped "Search in App", carrying the text they had typed.
    case search(String)

    init?(_ activity: NSUserActivity) {
        switch activity.activityType {
        case CSSearchableItemActionType:
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return nil }
            let parts = identifier.components(separatedBy: "/")
            guard parts.count <= 2, let last = parts.last, let id = UUID(uuidString: last) else { return nil }
            switch parts.dropLast().first {
            case nil, "DeviceEntity": self = .device(id)
            case "room": self = .group(.room(id))
            case "type": self = .group(.deviceType(id))
            default: return nil
            }
        case CSQueryContinuationActionType:
            guard let query = activity.userInfo?[CSSearchQueryString] as? String else { return nil }
            self = .search(query)
        default:
            return nil
        }
    }
}
