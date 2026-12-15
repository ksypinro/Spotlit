import Foundation

/// Solution 2: do the slow part once. Each device is indexed when the list changes, and a keystroke only compares
/// units in place at the stored word starts.
///
/// Build: O(devices × text length). Per keystroke: O(devices × tokens × word starts).
final class PrecomputedSearch: DeviceSearching {

    private let aliases: [String: [String]]
    private var builder = ResultBuilder(devices: [])
    private var index: [DeviceIndex] = []

    init(aliases: [String: [String]]) {
        self.aliases = aliases
    }

    func search(devices: [DeviceListItem], query: String) -> [DeviceSearchResult] {
        if devices != builder.devices {
            builder = ResultBuilder(devices: devices)
            index = devices.map { DeviceIndex($0, aliases: aliases) }
        }

        let tokens = SearchText.tokens(query)
        let matched = index.indices.filter { device in
            tokens.allSatisfy(index[device].matches)
        }
        return builder.results(matching: matched, tokens: tokens)
    }
}
