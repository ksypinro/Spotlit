import Foundation

/// The selectable implementations of `DeviceSearching`.
enum SearchAlgorithm: CaseIterable {
    case bruteForce, precomputed, incremental, suffixArray, cursor

    var title: String {
        switch self {
        case .bruteForce: return "Brute Force"
        case .precomputed: return "Precomputed Index"
        case .incremental: return "Incremental"
        case .suffixArray: return "Suffix Array"
        case .cursor: return "Suffix Array Cursor"
        }
    }

    var summary: String {
        switch self {
        case .bruteForce: return "Normalizes every text on every keystroke"
        case .precomputed: return "Index built once, scans all devices"
        case .incremental: return "Re-checks only the previous survivors"
        case .suffixArray: return "Binary search over sorted word starts"
        case .cursor: return "Narrows the block one character at a time"
        }
    }

    func makeSearcher(aliases: [String: [String]]) -> DeviceSearching {
        switch self {
        case .bruteForce: return BruteForceSearch(aliases: aliases)
        case .precomputed: return PrecomputedSearch(aliases: aliases)
        case .incremental: return IncrementalSearch(aliases: aliases)
        case .suffixArray: return SuffixArraySearch(aliases: aliases)
        case .cursor: return CursorSearch(aliases: aliases)
        }
    }
}
