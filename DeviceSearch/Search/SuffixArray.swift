import Foundation

/// Every word start of every device, sorted by the text that begins there.
/// Rows beginning with the same letters are next to each other.
struct SuffixArray {
    let index: [DeviceIndex]
    /// Row `r` is the word start `rowStart[r]` of device `rowDevice[r]`.
    let rowDevice: [Int32]
    let rowStart: [Int32]
    /// Length of a bitset with one bit per device, in 64-bit words.
    let bitsetLength: Int

    init(devices: [DeviceListItem], aliases: [String: [String]]) {
        let index = devices.map { DeviceIndex($0, aliases: aliases) }
        var rows: [(device: Int32, start: Int32)] = []
        for (device, entry) in index.enumerated() {
            rows += entry.starts.map { (Int32(device), $0) }
        }
        rows.sort { a, b in
            let s = index[Int(a.device)].units, t = index[Int(b.device)].units
            var i = Int(a.start), j = Int(b.start)
            while s[i] == t[j], s[i] != separatorUnit {
                i += 1
                j += 1
            }
            return s[i] < t[j]
        }
        self.index = index
        self.rowDevice = rows.map(\.device)
        self.rowStart = rows.map(\.start)
        self.bitsetLength = (devices.count + 63) / 64
    }

    /// The unit `offset` places into row `row`.
    func unit(row: Int, offset: Int) -> UInt32 {
        index[Int(rowDevice[row])].units[Int(rowStart[row]) + offset]
    }

    /// The block of rows that begin with `token`, found with two binary searches.
    func rows(startingWith token: Units) -> Range<Int> {
        /// Negative: the row sorts before the token. Zero: the token is a prefix of the row. Positive: after.
        func compare(_ row: Int) -> Int {
            for offset in token.indices {
                let unit = unit(row: row, offset: offset)
                if unit != token[offset] { return unit < token[offset] ? -1 : 1 }
            }
            return 0
        }

        var low = 0, high = rowDevice.count
        while low < high {
            let middle = (low + high) / 2
            if compare(middle) < 0 { low = middle + 1 } else { high = middle }
        }
        let first = low
        high = rowDevice.count
        while low < high {
            let middle = (low + high) / 2
            if compare(middle) <= 0 { low = middle + 1 } else { high = middle }
        }
        return first..<low
    }
}

/// Indices of the set bits, ascending.
func setBits(_ mask: [UInt64]) -> [Int] {
    var indices: [Int] = []
    for (position, word) in mask.enumerated() {
        var remaining = word
        while remaining != 0 {
            indices.append(position * 64 + remaining.trailingZeroBitCount)
            remaining &= remaining - 1
        }
    }
    return indices
}
