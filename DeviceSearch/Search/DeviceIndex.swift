import Foundation

extension DeviceListItem {
    /// The texts a device can be found by. A query word never spans two of them.
    func searchTexts(aliases: [String: [String]]) -> [String] {
        [device.name, roomName, typeName] + (aliases[typeName] ?? [])
    }
}

/// One device, prepared once: each text's words joined together, texts divided by `separatorUnit`,
/// plus the offset of every word start.
///
/// "Reading Light" / "Master Bed Room" becomes `readinglight␟masterbedroom␟…` with a start at each word.
struct DeviceIndex {
    private(set) var units = Units()
    private(set) var starts: [Int32] = []

    init(_ item: DeviceListItem, aliases: [String: [String]]) {
        for text in item.searchTexts(aliases: aliases) {
            for word in SearchText.words(in: text) {
                starts.append(Int32(units.count))
                units += word.units
            }
            units.append(separatorUnit)
        }
    }

    /// Whether `token` begins at any word start.
    func matches(_ token: Units) -> Bool {
        starts.contains { start in
            var offset = 0
            // The separator ends every text and is never in a token, so this stays in range.
            while offset < token.count, units[Int(start) + offset] == token[offset] {
                offset += 1
            }
            return offset == token.count
        }
    }
}
