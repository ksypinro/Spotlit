import Foundation

/// Solution 1: follow the rules literally. Nothing is prepared, so every keystroke splits and joins every text again.
/// Simple enough to trust, which makes it the reference the others are checked against.
///
/// Per keystroke: O(devices × tokens × word starts × text length).
final class BruteForceSearch: DeviceSearching {

    private let aliases: [String: [String]]
    private var builder = ResultBuilder(devices: [])

    init(aliases: [String: [String]]) {
        self.aliases = aliases
    }

    func search(devices: [DeviceListItem], query: String) -> [DeviceSearchResult] {
        if devices != builder.devices {
            builder = ResultBuilder(devices: devices)
        }

        let tokens = SearchText.tokens(query)
        let matched = devices.indices.filter { device in
            tokens.allSatisfy { token in
                devices[device].searchTexts(aliases: aliases).contains { text in
                    let words = SearchText.words(in: text)
                    return words.indices.contains { start in
                        words[start...].flatMap(\.units).starts(with: token)
                    }
                }
            }
        }
        return builder.results(matching: matched, tokens: tokens)
    }
}
