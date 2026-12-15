import Foundation

/// Searches devices by name, room and type, and reports which parts of each text matched so the UI can highlight them.
///
/// Every implementation follows the same rules and returns the same results; they differ only in how they find them.
/// - Text is case folded and NFC normalized, then split into words of letters, combining marks and digits.
/// - A query word matches when it starts a word, and may run on into the following words of the same text.
/// - The texts of a device are its name, room name, type name and type aliases.
/// - A device matches when every query word matches one of its texts. An empty query matches everything.
protocol DeviceSearching {
    /// Returns the devices that match every word of `query`, in input order.
    /// Each result also lists the ranges to highlight in the device name, room name and type name.
    func search(devices: [DeviceListItem], query: String) -> [DeviceSearchResult]
}

/// A device that matched, with the matched ranges in each of its texts.
///
/// Each range indexes into the matching string: `device.device.name`, `device.roomName` or `device.typeName`.
/// Ranges are sorted and do not overlap. An empty array means nothing to highlight in that field.
struct DeviceSearchResult: Equatable {
    let device: DeviceListItem
    let nameMatches: [Range<String.Index>]
    let roomMatches: [Range<String.Index>]
    /// The matched part of the type name only. A match through an alias that is not in the type name
    /// (e.g. "tv" for Television) leaves this empty.
    let typeMatches: [Range<String.Index>]
}
