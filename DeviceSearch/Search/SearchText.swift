import Foundation

/// Unicode scalar values of normalized text.
typealias Units = [UInt32]

/// Marks a word break. It is never part of a word, and is smaller than every word unit
/// (the suffix array relies on that when sorting).
let separatorUnit: UInt32 = 0x1F

/// A run of word characters, with its normalized units and where each character sits in the original text.
struct SearchWord {
    struct Piece {
        let range: Range<String.Index>
        let unitCount: Int
    }

    let units: Units
    let pieces: [Piece]

    var range: Range<String.Index> {
        pieces[0].range.lowerBound..<pieces[pieces.count - 1].range.upperBound
    }
}

/// The one definition of normalizing and word splitting, shared by every algorithm and by highlighting.
enum SearchText {

    static func words(in text: String) -> [SearchWord] {
        var words: [SearchWord] = []
        var units = Units()
        var pieces: [SearchWord.Piece] = []

        func finishWord() {
            if !units.isEmpty {
                words.append(SearchWord(units: units, pieces: pieces))
            }
            units = []
            pieces = []
        }

        for index in text.indices {
            let character = text[index]
            guard isWordCharacter(character) else {
                finishWord()
                continue
            }
            let folded = fold(character)
            units += folded
            pieces.append(SearchWord.Piece(range: index..<text.index(after: index), unitCount: folded.count))
        }
        finishWord()
        return words
    }

    /// The query as normalized units, with one `separatorUnit` for each character that is not part of a word.
    static func queryUnits(_ query: String) -> Units {
        var units = Units()
        for character in query {
            if isWordCharacter(character) {
                units += fold(character)
            } else {
                units.append(separatorUnit)
            }
        }
        return units
    }

    /// The query's words, duplicates removed.
    static func tokens(_ query: String) -> [Units] {
        var seen = Set<Units>()
        return queryUnits(query)
            .split(separator: separatorUnit)
            .map { Units($0) }
            .filter { seen.insert($0).inserted }
    }

    /// NFC, then case folding without locale rules.
    private static func fold(_ character: Character) -> Units {
        if let ascii = character.asciiValue {
            let isUppercase = ascii >= UInt8(ascii: "A") && ascii <= UInt8(ascii: "Z")
            return [UInt32(isUppercase ? ascii + 32 : ascii)]
        }
        return String(character)
            .precomposedStringWithCanonicalMapping
            .folding(options: .caseInsensitive, locale: nil)
            .unicodeScalars
            .map(\.value)
    }

    /// A character is part of a word when its first scalar is a letter, combining mark or digit.
    private static func isWordCharacter(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark,
             .decimalNumber, .letterNumber, .otherNumber:
            return true
        default:
            return false
        }
    }
}
