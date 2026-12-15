import Foundation

/// Solution 3: typing can only shrink the result, so start from the survivors and check only the last token.
///
/// A stack holds one frame per typed unit. A new character checks the live positions once each, a backspace pops
/// a frame, and a paste or an edit in the middle pops to the shared prefix and replays from there.
final class IncrementalSearch: DeviceSearching {

    private struct Frame {
        /// Devices matching the query so far.
        var result: [Int32]
        /// Word starts where the last token still matches.
        var live: [(device: Int32, start: Int32)] = []
        /// Zero right after a separator.
        var tokenLength = 0
    }

    private let aliases: [String: [String]]
    private var builder = ResultBuilder(devices: [])
    private var index: [DeviceIndex] = []
    /// The units of the previous query. `stack[n]` describes its first `n` units.
    private var typed = Units()
    private var stack = [Frame(result: [])]

    init(aliases: [String: [String]]) {
        self.aliases = aliases
    }

    func search(devices: [DeviceListItem], query: String) -> [DeviceSearchResult] {
        if devices != builder.devices {
            builder = ResultBuilder(devices: devices)
            index = devices.map { DeviceIndex($0, aliases: aliases) }
            typed = []
            stack = [Frame(result: devices.indices.map(Int32.init))]
        }

        let units = SearchText.queryUnits(query)
        var common = 0
        while common < min(units.count, typed.count), units[common] == typed[common] {
            common += 1
        }
        stack.removeLast(stack.count - 1 - common)
        typed = units
        for unit in units[common...] {
            stack.append(step(from: stack[stack.count - 1], with: unit))
        }

        let matched = stack[stack.count - 1].result.map { Int($0) }
        return builder.results(matching: matched, tokens: SearchText.tokens(query))
    }

    private func step(from frame: Frame, with unit: UInt32) -> Frame {
        // A separator ends the token and filters nothing.
        guard unit != separatorUnit else { return Frame(result: frame.result) }

        var next = Frame(result: [], tokenLength: frame.tokenLength + 1)
        if frame.tokenLength == 0 {
            // First unit of a new token: try every word start of every survivor.
            for device in frame.result {
                let entry = index[Int(device)]
                var hit = false
                for start in entry.starts where entry.units[Int(start)] == unit {
                    next.live.append((device, start))
                    hit = true
                }
                if hit { next.result.append(device) }
            }
        } else {
            // The token grows: one check per live position.
            for (device, start) in frame.live
            where index[Int(device)].units[Int(start) + frame.tokenLength] == unit {
                next.live.append((device, start))
                if next.result.last != device { next.result.append(device) }
            }
        }
        return next
    }
}
