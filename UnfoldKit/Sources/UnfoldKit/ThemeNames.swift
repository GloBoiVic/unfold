import Foundation

/// Keeps theme names consistent across entries, so "the boat" today and
/// "Boat" next week are one recurring theme.
public enum ThemeNames {
    /// Comparison key: lowercased, accents folded, punctuation and leading
    /// articles or possessives dropped, simple plurals singularized.
    public static func key(_ name: String) -> String {
        var words = QuoteLocator.words(in: name).map(\.key)
        while let first = words.first, words.count > 1, leadingFillers.contains(first) {
            words.removeFirst()
        }
        return words.map(singular).joined(separator: " ")
    }

    /// Tidied display name: single spaces, no stray punctuation, first letter
    /// capitalized. Other casing is kept so names like "Jo" survive.
    public static func clean(_ name: String) -> String {
        let collapsed = name
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?\"'#"))
        guard let first = collapsed.first else { return "" }
        return first.uppercased() + collapsed.dropFirst()
    }

    /// The name to store: an existing theme's name when it is the same
    /// subject, otherwise the cleaned new name. Nil for empty names, moods
    /// and diagnoses, which are never themes.
    public static func resolve(_ proposed: String, existing: [String]) -> String? {
        let name = clean(proposed)
        let key = key(name)
        guard !key.isEmpty, key.count >= 2, !notSubjects.contains(key) else { return nil }
        guard QuoteLocator.wordCount(name) <= 5 else { return nil }

        if let match = existing.first(where: { Self.key($0) == key }) {
            return match
        }
        // "boat" joins an existing "boat repair"; "Jo" joins "sister Jo".
        let words = Set(key.split(separator: " "))
        if let match = existing.first(where: { candidate in
            let existingWords = Set(Self.key(candidate).split(separator: " "))
            return existingWords.count <= 3 && words.isSubset(of: existingWords)
                && words.contains { $0.count >= 2 && !leadingFillers.contains(String($0)) }
        }) {
            return match
        }
        return name
    }

    private static func singular(_ word: String) -> String {
        guard word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss"), !word.hasSuffix("us") else { return word }
        return String(word.dropLast())
    }

    private static let leadingFillers: Set<String> = ["the", "a", "an", "my", "our", "his", "her", "their"]

    /// Moods, feelings and diagnoses. Themes are subjects of a life, never a
    /// judgment of the person, so a theme that is only one of these is dropped.
    static let notSubjects: Set<String> = [
        "anxiety", "anxious", "depression", "depressed", "sadness", "sad", "happiness", "happy",
        "anger", "angry", "frustration", "frustrated", "loneliness", "lonely", "guilt", "shame",
        "fear", "worry", "stress", "stressed", "mood", "emotion", "feeling", "burnout", "insomnia",
        "adhd", "ocd", "trauma", "grief", "joy", "excitement", "boredom", "nostalgia",
        "mental health", "self esteem", "overwhelm", "exhaustion", "procrastination",
    ]
}
