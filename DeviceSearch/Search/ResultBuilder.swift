import Foundation

/// Turns the indices an algorithm matched into results with highlight ranges.
///
/// Shared by every algorithm, so they all highlight the same way. A new one is made when the device list changes.
final class ResultBuilder {

    private struct Words {
        let name: [SearchWord]
        let room: [SearchWord]
        let type: [SearchWord]
    }

    let devices: [DeviceListItem]
    /// Words of each device's visible texts, split the first time the device is highlighted.
    private var cache: [Words?]

    init(devices: [DeviceListItem]) {
        self.devices = devices
        self.cache = Array(repeating: nil, count: devices.count)
    }

    func results(matching indices: [Int], tokens: [Units]) -> [DeviceSearchResult] {
        indices.map { index in
            let device = devices[index]
            guard !tokens.isEmpty else {
                return DeviceSearchResult(device: device, nameMatches: [], roomMatches: [], typeMatches: [])
            }
            let words = words(at: index)
            return DeviceSearchResult(
                device: device,
                nameMatches: Self.ranges(of: tokens, in: words.name),
                roomMatches: Self.ranges(of: tokens, in: words.room),
                typeMatches: Self.ranges(of: tokens, in: words.type)
            )
        }
    }

    private func words(at index: Int) -> Words {
        if let words = cache[index] { return words }
        let device = devices[index]
        let words = Words(
            name: SearchText.words(in: device.device.name),
            room: SearchText.words(in: device.roomName),
            type: SearchText.words(in: device.typeName)
        )
        cache[index] = words
        return words
    }

    /// Every part of a text that any token matches, sorted and without overlaps.
    private static func ranges(of tokens: [Units], in words: [SearchWord]) -> [Range<String.Index>] {
        var found: [Range<String.Index>] = []
        for token in tokens {
            for start in words.indices {
                found += ranges(of: token, startingAt: start, in: words)
            }
        }

        var merged: [Range<String.Index>] = []
        for range in found.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    /// One range per word covered by `token` when it starts at word `start`, or nothing if it does not match there.
    private static func ranges(of token: Units, startingAt start: Int, in words: [SearchWord]) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var matched = 0
        var index = start

        while matched < token.count, index < words.count {
            let word = words[index]
            var used = 0
            while used < word.units.count, matched < token.count {
                guard word.units[used] == token[matched] else { return [] }
                used += 1
                matched += 1
            }
            ranges.append(used == word.units.count ? word.range : partialRange(of: word, unitCount: used))
            index += 1
        }
        return matched == token.count ? ranges : []
    }

    /// The original characters of `word` that produce its first `unitCount` units.
    private static func partialRange(of word: SearchWord, unitCount: Int) -> Range<String.Index> {
        var taken = 0
        var upper = word.pieces[0].range.upperBound
        for piece in word.pieces {
            guard taken < unitCount else { break }
            upper = piece.range.upperBound
            taken += piece.unitCount
        }
        return word.pieces[0].range.lowerBound..<upper
    }
}
