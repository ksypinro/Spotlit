import Foundation

/// Solution 5: a suffix array plus a stack. The rows in the current block already agree on the letters typed,
/// so a new letter narrows the block by comparing that one letter only. The survivors that still own a row are
/// then found the cheaper of two ways.
///
/// Per letter: O(log block + min(block + devices / 64, survivors × log word starts)). Backspace pops a frame.
final class CursorSearch: DeviceSearching {

    private struct Frame {
        /// The suffix array block of the current token.
        var rows: Range<Int>
        var tokenLength = 0
        /// Matching devices, ascending, and the same set as a bitset.
        var result: [Int32]
        var mask: [UInt64]
    }

    private let aliases: [String: [String]]
    private var builder = ResultBuilder(devices: [])
    private var suffixes = SuffixArray(devices: [], aliases: [:])
    /// The rows of each device, ascending.
    private var deviceRows: [[Int32]] = []
    /// The units of the previous query. `stack[n]` describes its first `n` units.
    private var typed = Units()
    private var stack = [Frame(rows: 0..<0, result: [], mask: [])]

    init(aliases: [String: [String]]) {
        self.aliases = aliases
    }

    func search(devices: [DeviceListItem], query: String) -> [DeviceSearchResult] {
        if devices != builder.devices {
            build(devices)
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

    private func build(_ devices: [DeviceListItem]) {
        builder = ResultBuilder(devices: devices)
        suffixes = SuffixArray(devices: devices, aliases: aliases)

        deviceRows = Array(repeating: [], count: devices.count)
        for row in suffixes.rowDevice.indices {
            deviceRows[Int(suffixes.rowDevice[row])].append(Int32(row))
        }

        var all = [UInt64](repeating: 0, count: suffixes.bitsetLength)
        for device in devices.indices {
            all[device >> 6] |= 1 << UInt64(device & 63)
        }
        typed = []
        stack = [Frame(rows: suffixes.rowDevice.indices, result: devices.indices.map(Int32.init), mask: all)]
    }

    private func step(from frame: Frame, with unit: UInt32) -> Frame {
        let allRows = suffixes.rowDevice.indices
        guard unit != separatorUnit else {
            return Frame(rows: allRows, result: frame.result, mask: frame.mask)
        }

        // 1. Narrow the block: its rows agree on the first `offset` units, so compare just the next one.
        let offset = frame.tokenLength
        let block = offset == 0 ? allRows : frame.rows
        var low = block.lowerBound, high = block.upperBound
        while low < high {
            let middle = (low + high) / 2
            if suffixes.unit(row: middle, offset: offset) < unit { low = middle + 1 } else { high = middle }
        }
        let first = low
        high = block.upperBound
        while low < high {
            let middle = (low + high) / 2
            if suffixes.unit(row: middle, offset: offset) <= unit { low = middle + 1 } else { high = middle }
        }
        let rows = first..<low

        // 2. Keep the survivors that own a row in the narrowed block.
        var next = Frame(
            rows: rows,
            tokenLength: offset + 1,
            result: [],
            mask: [UInt64](repeating: 0, count: suffixes.bitsetLength)
        )
        // 4 is about log2 of the word starts per device.
        if rows.count + suffixes.bitsetLength <= frame.result.count * 4 {
            // Scan the block.
            for row in rows {
                let device = Int(suffixes.rowDevice[row])
                let bit: UInt64 = 1 << UInt64(device & 63)
                if frame.mask[device >> 6] & bit != 0 {
                    next.mask[device >> 6] |= bit
                }
            }
            next.result = setBits(next.mask).map { Int32($0) }
        } else {
            // Probe each survivor's rows.
            for device in frame.result {
                let owned = deviceRows[Int(device)]
                var left = 0, right = owned.count
                while left < right {
                    let middle = (left + right) / 2
                    if Int(owned[middle]) < rows.lowerBound { left = middle + 1 } else { right = middle }
                }
                if left < owned.count, Int(owned[left]) < rows.upperBound {
                    next.result.append(device)
                    next.mask[Int(device) >> 6] |= 1 << UInt64(Int(device) & 63)
                }
            }
        }
        return next
    }
}
