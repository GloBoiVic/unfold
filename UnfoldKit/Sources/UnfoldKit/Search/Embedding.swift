import Foundation
import NaturalLanguage

/// Turns text into unit-length vectors, so a dot product is cosine similarity.
nonisolated protocol PassageEmbedder {
    /// Changes when the model changes; stored vectors from another model are useless.
    var identifier: String { get }
    /// One vector for the whole text: the average of its content words' token vectors.
    func vector(for text: String) throws -> [Float]
    /// One vector per token, for late interaction. `contentOnly` drops tokens
    /// of common words ("the", "did").
    func tokenVectors(for text: String, contentOnly: Bool) throws -> [[Float]]
}

extension PassageEmbedder {
    /// Late interaction: each content word of the question finds its best
    /// match among the passage's tokens; the score is the average of those
    /// best matches. A question word matches a passage word with a similar
    /// meaning in context, not only the same spelling.
    nonisolated func lateInteraction(question: [[Float]], passage text: String) throws -> Float {
        let tokens = try tokenVectors(for: text, contentOnly: false)
        guard !question.isEmpty, !tokens.isEmpty else { return 0 }
        return question.reduce(0) { total, q in total + (tokens.map { dot(q, $0) }.max() ?? 0) } / Float(question.count)
    }
}

nonisolated enum EmbeddingError: LocalizedError {
    case unavailable(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let why): "The on-device embedding model isn't available: \(why)"
        }
    }
}

/// Apple's on-device contextual embedding (Natural Language): one vector per
/// token, each shaped by the words around it. Its assets are downloaded by
/// iOS, not by Unfold, so this returns nil until they are present and search
/// falls back to keywords.
nonisolated final class ContextualEmbedder: PassageEmbedder {
    let model: NLContextualEmbedding
    let language: NLLanguage
    let identifier: String

    convenience init?(language: NLLanguage = .english) {
        guard let model = NLContextualEmbedding(language: language), model.hasAvailableAssets else { return nil }
        self.init(loading: model, language: language)
    }

    /// A model whose assets are on the device; nil if it can't be loaded.
    init?(loading model: NLContextualEmbedding, language: NLLanguage) {
        do { try model.load() } catch { return nil }
        self.model = model
        self.language = language
        identifier = "\(model.modelIdentifier)-r\(model.revision)"
    }

    /// Longest input the model reads; anything after it is ignored.
    var maximumTokens: Int { model.maximumSequenceLength }

    func vector(for text: String) throws -> [Float] {
        let tokens = try tokenVectors(for: text, contentOnly: true)
        let all = tokens.isEmpty ? try tokenVectors(for: text, contentOnly: false) : tokens
        guard let first = all.first else { throw EmbeddingError.unavailable("no tokens") }
        var sum = [Float](repeating: 0, count: first.count)
        for vector in all { for i in vector.indices { sum[i] += vector[i] } }
        return normalized(sum)
    }

    func tokenVectors(for text: String, contentOnly: Bool) throws -> [[Float]] {
        // The framework's temporary objects are released per call, not when the run loop next turns.
        try autoreleasepool {
            let result = try model.embeddingResult(for: text, language: language)
            var vectors: [[Float]] = []
            result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, range in
                let word = QuoteLocator.words(in: String(text[range])).map(\.key).joined()
                if !contentOnly || (!word.isEmpty && !SearchText.stopWords.contains(word)) {
                    vectors.append(normalized(vector.map(Float.init)))
                }
                return true
            }
            return vectors
        }
    }
}

nonisolated func normalized(_ vector: [Float]) -> [Float] {
    let length = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
    return length > 0 ? vector.map { $0 / length } : vector
}

nonisolated func dot(_ a: [Float], _ b: [Float]) -> Float {
    var sum: Float = 0
    for i in 0..<min(a.count, b.count) { sum += a[i] * b[i] }
    return sum
}
