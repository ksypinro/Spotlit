import Foundation

/// Solution 4: sort every word start once, then binary search each token. Each token's block of rows becomes a
/// bitset of devices, and the bitsets are ANDed. Devices without the token are never touched.
///
/// Per query: O(Σ (token length × log rows + block size) + tokens × devices / 64).
final class SuffixArraySearch: DeviceSearching {

    private let aliases: [String: [String]]
    private var builder = ResultBuilder(devices: [])
    private var suffixes = SuffixArray(devices: [], aliases: [:])

    init(aliases: [String: [String]]) {
        self.aliases = aliases
    }

    func search(devices: [DeviceListItem], query: String) -> [DeviceSearchResult] {
        if devices != builder.devices {
            builder = ResultBuilder(devices: devices)
            suffixes = SuffixArray(devices: devices, aliases: aliases)
        }

        let tokens = SearchText.tokens(query)
        return builder.results(matching: match(tokens), tokens: tokens)
    }

    private func match(_ tokens: [Units]) -> [Int] {
        guard !tokens.isEmpty else { return Array(builder.devices.indices) }

        var matched = [UInt64](repeating: ~0, count: suffixes.bitsetLength)
        // Smallest block first.
        for rows in tokens.map(suffixes.rows(startingWith:)).sorted(by: { $0.count < $1.count }) {
            var mask = [UInt64](repeating: 0, count: suffixes.bitsetLength)
            for row in rows {
                let device = Int(suffixes.rowDevice[row])
                mask[device >> 6] |= 1 << UInt64(device & 63)
            }
            for position in matched.indices {
                matched[position] &= mask[position]
            }
        }
        return setBits(matched)
    }
}
