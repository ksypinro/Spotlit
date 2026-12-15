import CoreSpotlight
import CryptoKit

/// Publishes devices to the system's Spotlight index with their names, rooms and types.
///
/// Following Apple's guidance, items go into a named index (the default one is meant only for prototyping) and are
/// written in one batch whose client state fingerprints what was indexed, so a launch with no changes writes nothing.
struct SpotlightIndexer {

    private static let indexName = "Devices"
    private static let domain = "devices"
    /// Bump when the item layout changes, so every device is written again.
    private static let schemaVersion = 5

    let aliases: [String: [String]]

    /// Brings the Spotlight index in line with `devices`.
    func index(_ devices: [DeviceListItem]) {
        guard CSSearchableIndex.isIndexingAvailable() else { return }

        let items = groupItems(for: devices) + devices.map(searchableItem)
        let state = Self.clientState(for: items)
        Task.detached(priority: .utility) {
            let index = CSSearchableIndex(name: Self.indexName, protectionClass: .completeUntilFirstUserAuthentication)
            do {
                if try await index.fetchLastClientState() == state { return }

                // Remove stale devices and groups together, including those indexed by older versions.
                try await index.deleteSearchableItems(withDomainIdentifiers: [Self.domain])
                index.beginBatch()
                index.indexSearchableItems(items, completionHandler: nil)
                try await index.endBatch(withClientState: state)
                NSLog("Spotlight: indexed %d items", items.count)
            } catch {
                NSLog("Spotlight: indexing failed: \(error.localizedDescription)")
            }
        }
    }

    // Home Screen Spotlight may only match displayName. Give each occupied room and type
    // its own result so its name is searchable without changing the device's display name.
    private func groupItems(for devices: [DeviceListItem]) -> [CSSearchableItem] {
        var groups: [SpotlightGroup: (name: String, count: Int)] = [:]
        for item in devices {
            let room = SpotlightGroup.room(item.device.roomID)
            let type = SpotlightGroup.deviceType(item.device.deviceTypeIdentifier)
            for group in [room, type] {
                groups[group, default: (group.name(for: item), 0)].count += 1
            }
        }

        return groups.map { group, info in
            let kind: String
            let attributes = CSSearchableItemAttributeSet(contentType: .item)
            switch group {
            case .room:
                kind = "Room"
                attributes.keywords = Self.keywords(for: [info.name])
            case .deviceType:
                kind = "Device type"
                attributes.keywords = Self.keywords(for: [info.name] + (aliases[info.name] ?? []))
            }
            let count = info.count == 1 ? "1 device" : "\(info.count) devices"
            attributes.displayName = info.name
            attributes.title = info.name
            // A group should be easy to find among devices that also contain its name.
            attributes.rankingHint = 100
            attributes.contentDescription = "\(kind) · \(count)"
            let result = CSSearchableItem(
                uniqueIdentifier: group.identifier,
                domainIdentifier: Self.domain,
                attributeSet: attributes
            )
            result.expirationDate = .distantFuture
            return result
        }
    }

    private func searchableItem(for item: DeviceListItem) -> CSSearchableItem {
        // Repeating room and type terms on every device can crowd their group out of Spotlight.
        let attributes = CSSearchableItemAttributeSet(contentType: .item)
        attributes.title = item.device.name
        attributes.displayName = item.device.name
        attributes.keywords = Self.keywords(for: [item.device.name])

        let searchableItem = CSSearchableItem(
            uniqueIdentifier: item.device.id.uuidString,
            domainIdentifier: Self.domain,
            attributeSet: attributes
        )
        // Items expire after a month by default.
        searchableItem.expirationDate = .distantFuture
        return searchableItem
    }

    /// A fingerprint of everything written, at most 250 bytes as the index requires.
    private static func clientState(for items: [CSSearchableItem]) -> Data {
        let lines = items
            .map { item -> String in
                let a = item.attributeSet
                return [item.uniqueIdentifier, a.title ?? "", a.displayName ?? "", a.contentDescription ?? "",
                        a.rankingHint?.stringValue ?? "", "\(a.keywords ?? [])"].joined(separator: "|")
            }
            .sorted()
        let text = "v\(schemaVersion)\n" + lines.joined(separator: "\n")
        return Data(SHA256.hash(data: Data(text.utf8)))
    }

    /// Include joined word runs for Core Spotlight queries.
    private static func keywords(for texts: [String]) -> [String] {
        var keywords: [String] = []
        var seen = Set<String>()
        func add(_ keyword: String) {
            if !keyword.isEmpty, seen.insert(keyword).inserted {
                keywords.append(keyword)
            }
        }

        for text in texts {
            add(text)
            let words = SearchText.words(in: text)
            for start in words.indices {
                var joined = String.UnicodeScalarView()
                for word in words[start...] {
                    joined.append(contentsOf: word.units.compactMap(Unicode.Scalar.init))
                }
                add(String(joined))
            }
        }
        return keywords
    }
}
