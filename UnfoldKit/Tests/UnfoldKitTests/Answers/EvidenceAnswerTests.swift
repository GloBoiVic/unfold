import Foundation
import Testing
@testable import UnfoldKit

/// The answer prototype's promises (issue #52): quotes are read from the
/// journal by validated passage, invented or stale references are rejected,
/// the AI sentence is checked and kept apart, "not found" names what was
/// searched, every failure falls back to search results, and answering never
/// writes anything or touches recording. Uses a stand-in model, so it runs
/// anywhere in milliseconds.
@Suite("Evidence-backed answers", .serialized)
struct EvidenceAnswerTests {
    // MARK: Quotes come from the journal

    @Test("A quote is read from the transcript with its entry, date and audio position, not copied from the model")
    func quotesComeFromStorage() async throws {
        let (answerer, _) = try Self.answerer { context, _ in
            let label = try #require(context.passages.first { $0.passage.entry == "e1" }?.label)
            return ModelReply(found: true, quotes: [QuotePick(label: label, words: "THEN I WAXED them with Beeswax")])
        }
        let answer = await answerer.answer("When did I use beeswax?", style: .quotesOnly)
        #expect(answer.outcome == .quoted)
        let quote = try #require(answer.citations.first)
        let shown = try #require(answerer.show(quote))
        #expect(shown.text == "Then I waxed them with beeswax")
        #expect(shown.context.contains("Then I waxed them with beeswax"))
        // The answer keeps a reference and fingerprints, never the words themselves.
        #expect(!String(describing: answer.citations).lowercased().contains("beeswax"))
        #expect(quote.entry == "e1")
        #expect(quote.recordedAt == Self.entries[0].recordedAt)
        #expect(quote.passageID.hasPrefix("e1@"))
        // Words are half a second apart; "Then" is the sixth word.
        #expect(shown.audioStart == 2.5)
        #expect(shown.audioEnd == 5.4)
    }

    @Test("A label the model invented is rejected; with nothing verified, search results are shown instead")
    func inventedLabelsAreRejected() async throws {
        let (answerer, _) = try Self.answerer { _, _ in
            ModelReply(found: true, quotes: [QuotePick(label: "P99", words: "Then I waxed them with beeswax")], sentence: "You waxed the drawers.")
        }
        let answer = await answerer.answer("When did I use beeswax?", style: .quotesAndSentence)
        #expect(answer.diagnostics.inventedLabels == ["P99"])
        #expect(answer.outcome == .searchResults(.noVerifiedQuotes))
        #expect(answer.sentence == nil)
        #expect(answer.citations.first?.entry == "e1")
    }

    @Test("Words found in another passage are cited where they are; words found nowhere cite the whole labeled passage")
    func mislabeledAndParaphrasedQuotes() async throws {
        let (answerer, _) = try Self.answerer { context, _ in
            let beeswax = try #require(context.passages.first { $0.passage.entry == "e1" })
            let other = try #require(context.passages.first { $0.passage.entry != "e1" })
            return ModelReply(found: true, quotes: [
                QuotePick(label: other.label, words: "Then I waxed them with beeswax"),
                QuotePick(label: beeswax.label, words: "I polished every drawer until it shone"),
            ])
        }
        let answer = await answerer.answer("beeswax bakery", style: .quotesOnly)
        #expect(answer.diagnostics.relabeled == 1)
        #expect(answer.diagnostics.widened == 1)
        // Both picks land in e1: the exact words, and the whole passage that contains them (shown once).
        #expect(answer.citations.count == 1)
        #expect(answer.citations.first?.entry == "e1")
        #expect(answer.citations.first.flatMap(answerer.show)?.text.contains("Then I waxed them with beeswax") == true)
    }

    // MARK: Stale passages

    @Test("A passage re-transcribed after the prompt was built is rejected, even when a same-length edit keeps its ID")
    func retranscribedPassagesAreRejected() async throws {
        var entries = Self.entries
        let (answerer, _) = try Self.answerer(lookup: { id in entries.first { $0.id == id } })
        let hits = try answerer.search("beeswax")
        let context = await ContextPacker.pack(
            question: "beeswax", hits: hits, lookup: { id in entries.first { $0.id == id } }, overheadTokens: 0,
            limits: PackingLimits(), calendar: Self.utc, count: EvidenceAnswerer.estimateTokens
        )
        let packed = try #require(context.passages.first { $0.passage.entry == "e1" })

        // "beeswax" becomes "cheeses": the same number of characters, so the passage ID doesn't change.
        let changed = entries[0].transcript.replacingOccurrences(of: "beeswax", with: "cheeses")
        entries[0] = IndexableEntry(id: "e1", recordedAt: entries[0].recordedAt, transcript: changed, timings: evenlyTimed(changed).words)
        let sameID = PassageChunker.passages(entry: "e1", transcript: changed, timings: [], maxWords: 40).map(\.id)
        #expect(sameID.contains(packed.passage.id))

        let reply = GeneratedReply(reply: ModelReply(found: true, quotes: [QuotePick(label: packed.label, words: "Then I waxed them with beeswax")]), totalSeconds: 0)
        let answer = answerer.assemble(reply, context: context, style: .quotesOnly, hits: hits, diagnostics: AnswerDiagnostics())
        #expect(answer.diagnostics.rejectedStale == [packed.passage.id])
        #expect(answer.citations.isEmpty)
    }

    @Test("New timings for the same words withdraw a shown quote, because its audio position would be wrong")
    func retimedQuotesAreWithdrawn() async throws {
        var entries = Self.entries
        let (answerer, _) = try Self.answerer(lookup: { id in entries.first { $0.id == id } })
        let hits = try answerer.search("beeswax")
        let context = await ContextPacker.pack(
            question: "beeswax", hits: hits, lookup: { id in entries.first { $0.id == id } }, overheadTokens: 0,
            limits: PackingLimits(), calendar: Self.utc, count: EvidenceAnswerer.estimateTokens
        )
        let packed = try #require(context.passages.first { $0.passage.entry == "e1" })
        let reply = GeneratedReply(reply: ModelReply(found: true, quotes: [QuotePick(label: packed.label, words: "Then I waxed them with beeswax")]), totalSeconds: 0)
        let shown = answerer.assemble(reply, context: context, style: .quotesOnly, hits: hits, diagnostics: AnswerDiagnostics())
        #expect(shown.citations.first.flatMap(answerer.show)?.audioStart == 2.5)

        // Same words, spoken a second later.
        let shifted = entries[0].timings.map { WordTiming(range: $0.range, start: $0.start + 1, end: $0.end + 1) }
        entries[0] = IndexableEntry(id: "e1", recordedAt: entries[0].recordedAt, transcript: entries[0].transcript, timings: shifted)
        #expect(answerer.revalidated(shown).outcome == .sourcesRemoved)
        let late = answerer.assemble(reply, context: context, style: .quotesOnly, hits: hits, diagnostics: AnswerDiagnostics())
        #expect(late.citations.isEmpty)
        #expect(late.diagnostics.rejectedStale == [packed.passage.id])
    }

    @Test("Deleting an entry removes its quotes from an answer on screen, and the AI sentence with them")
    func deletionRemovesDerivedResults() async throws {
        var entries = Self.entries
        let (answerer, _) = try Self.answerer(lookup: { id in entries.first { $0.id == id } })
        let hits = try answerer.search("beeswax allotment")
        let context = await ContextPacker.pack(
            question: "beeswax allotment", hits: hits, lookup: { id in entries.first { $0.id == id } }, overheadTokens: 0,
            limits: PackingLimits(), calendar: Self.utc, count: EvidenceAnswerer.estimateTokens
        )
        let picks = context.passages.map { QuotePick(label: $0.label, words: Self.words($0)) }
        let reply = GeneratedReply(reply: ModelReply(found: true, quotes: picks, sentence: "You waxed drawers and planted beans."), totalSeconds: 0)
        let shown = answerer.assemble(reply, context: context, style: .quotesAndSentence, hits: hits, diagnostics: AnswerDiagnostics())
        #expect(Set(shown.citations.map(\.entry)) == ["e1", "e2"])
        #expect(shown.sentence != nil)

        entries.removeAll { $0.id == "e1" }
        let afterOne = answerer.revalidated(shown)
        #expect(afterOne.citations.map(\.entry) == ["e2"])
        #expect(afterOne.sentence == nil)
        #expect(afterOne.diagnostics.rawSentence == nil, "the AI text derived from the deleted entry goes too")
        #expect(afterOne.outcome == .quoted)

        entries.removeAll { $0.id == "e2" }
        let afterBoth = answerer.revalidated(afterOne)
        #expect(afterBoth.citations.isEmpty)
        #expect(afterBoth.outcome == .sourcesRemoved)

        // A deleted entry's passages are rejected when a reply arrives after the deletion, too.
        let late = answerer.assemble(reply, context: context, style: .quotesOnly, hits: hits, diagnostics: AnswerDiagnostics())
        #expect(late.citations.isEmpty)
        #expect(late.diagnostics.rejectedStale.count == context.passages.count)
    }

    // MARK: Not found

    @Test("Not found shows no quotes and says what was searched, never that the journal lacks it")
    func notFoundNamesTheScope() async throws {
        let (answerer, _) = try Self.answerer { context, _ in
            ModelReply(found: false, quotes: [QuotePick(label: context.passages[0].label, words: Self.words(context.passages[0]))], sentence: "You never went.")
        }
        let answer = await answerer.answer("When did I go to the beeswax festival?", style: .quotesAndSentence)
        #expect(answer.outcome == .notFound)
        #expect(answer.abstained)
        #expect(answer.citations.isEmpty)
        #expect(answer.sentence == nil)
        #expect(answer.related.map(\.entry) == ["e1"], "the closest search results stay available")
        #expect(answer.headline == "Not found in the 1 passage searched (1 entry recorded Nov 2023).")
        #expect(answer.headline.contains("recorded"))
        #expect(!answer.headline.lowercased().contains("your journal"))
    }

    @Test("Search results under a \"not found\" lose a deleted entry too")
    func revalidationFiltersRelatedResults() async throws {
        var entries = Self.entries
        let (answerer, _) = try Self.answerer(lookup: { id in entries.first { $0.id == id } })
        let notFound = await answerer.answer("beeswax allotment", style: .quotesOnly)
        #expect(notFound.outcome == .notFound)
        #expect(Set(notFound.related.map(\.entry)) == ["e1", "e2"])
        entries.removeAll { $0.id == "e1" }
        #expect(answerer.revalidated(notFound).related.map(\.entry) == ["e2"])
    }

    @Test("When entries match but none of their passages are current, the answer says so instead of \"not found\"")
    func stalePassagesAreNotCalledNotFound() async throws {
        // The journal was re-transcribed after the index was built, and sync hasn't run yet.
        let changed = Self.entries.map { IndexableEntry(id: $0.id, recordedAt: $0.recordedAt, transcript: $0.transcript + " Added later.", timings: $0.timings) }
        let (answerer, generator) = try Self.answerer(lookup: { id in changed.first { $0.id == id } })
        let answer = await answerer.answer("beeswax", style: .quotesOnly)
        #expect(answer.outcome == .searchResults(.indexOutOfDate))
        #expect(!answer.headline.contains("Not found"))
        #expect(answer.citations.isEmpty)
        #expect(generator.calls == 0)

        let (empty, _) = try Self.answerer()
        let nothing = await empty.answer("zeppelin", style: .quotesOnly)
        #expect(nothing.headline == "No passages matched the search.")
    }

    @Test("A question that matches nothing is not found without asking the model")
    func noMatchesSkipTheModel() async throws {
        let (answerer, generator) = try Self.answerer { _, _ in Issue.record("model asked"); return ModelReply(found: true, quotes: []) }
        let answer = await answerer.answer("zeppelin", style: .quotesOnly)
        #expect(answer.outcome == .notFound)
        #expect(answer.scope.passages == 0)
        #expect(generator.calls == 0)
    }

    // MARK: The AI sentence

    @Test("The AI sentence is shown only when its numbers, dates and names are in the quotes")
    func sentenceIsChecked() throws {
        let quote = [(words: "Theo just lent me eight hundred pounds to cover it", recordedAt: Self.date(2023, 6, 14))]
        #expect(SentenceCheck.problems(in: "Theo lent you eight hundred pounds in June 2023.", quotes: quote, calendar: Self.utc).isEmpty)
        #expect(SentenceCheck.problems(in: "Theo lent you eight hundred pounds on the 14th.", quotes: quote, calendar: Self.utc).isEmpty)
        #expect(SentenceCheck.problems(in: "Theo lent you five hundred pounds.", quotes: quote, calendar: Self.utc) == ["five"])
        #expect(SentenceCheck.problems(in: "Marta lent you eight hundred pounds.", quotes: quote, calendar: Self.utc) == ["Marta"])
        #expect(SentenceCheck.problems(in: "Theo lent you the money in 2024.", quotes: quote, calendar: Self.utc) == ["2024"])
        #expect(SentenceCheck.problems(in: "Theo's loan was eight hundred pounds.", quotes: quote, calendar: Self.utc).isEmpty)
        #expect(SentenceCheck.problems(in: "You", quotes: quote, calendar: Self.utc) == ["too short to be an answer"])
    }

    @Test("A sentence that fails its check is withheld; the verified quotes still show")
    func failedSentenceIsWithheld() async throws {
        let (answerer, _) = try Self.answerer { context, _ in
            let e1 = try #require(context.passages.first { $0.passage.entry == "e1" })
            return ModelReply(found: true, quotes: [QuotePick(label: e1.label, words: "Then I waxed them with beeswax")], sentence: "You waxed them with beeswax on 3 March 2019.")
        }
        let answer = await answerer.answer("When did I use beeswax?", style: .quotesAndSentence)
        #expect(answer.outcome == .quoted)
        #expect(answer.citations.count == 1)
        #expect(answer.sentence == nil)
        #expect(answer.diagnostics.sentenceProblems == ["3", "March", "2019"])
    }

    @Test("Quotes only never shows AI text")
    func quotesOnlyHasNoSentence() async throws {
        let (answerer, _) = try Self.answerer { context, _ in
            ModelReply(found: true, quotes: [QuotePick(label: context.passages[0].label, words: Self.words(context.passages[0]))], sentence: "You waxed them.")
        }
        let answer = await answerer.answer("beeswax", style: .quotesOnly)
        #expect(answer.outcome == .quoted)
        #expect(answer.sentence == nil)
    }

    // MARK: Falling back to search

    @Test("When the model is unavailable, declines, overflows or fails, the person gets search results")
    func failuresFallBackToSearch() async throws {
        let cases: [(any Error, FallbackReason)] = [
            (ModelError.declined, .declined),
            (ModelError.sectionTooLong, .contextOverflow),
            (ModelError.busy, .busy),
            (TestFailure(), .failed(String(describing: TestFailure()))),
        ]
        for (error, reason) in cases {
            let (answerer, _) = try Self.answerer { _, _ in throw error }
            let answer = await answerer.answer("When did I use beeswax?", style: .quotesAndSentence)
            #expect(answer.outcome == .searchResults(reason))
            #expect(answer.citations.first?.entry == "e1", "\(reason)")
            #expect(answer.sentence == nil)
        }

        let (unavailable, generator) = try Self.answerer { _, _ in ModelReply(found: true, quotes: []) }
        generator.modelAvailability = .unavailable("Turn on Apple Intelligence.")
        let answer = await unavailable.answer("When did I use beeswax?", style: .quotesOnly)
        #expect(answer.outcome == .searchResults(.modelUnavailable("Turn on Apple Intelligence.")))
        #expect(answer.citations.first?.entry == "e1")
        #expect(generator.calls == 0)

        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(Self.entries)
        let noModel = EvidenceAnswerer(index: index, reranker: nil, generator: nil, calendar: Self.utc) { id in Self.entries.first { $0.id == id } }
        let plain = await noModel.answer("beeswax", style: .quotesOnly)
        #expect(plain.outcome == .searchResults(.modelUnavailable("Answers need Apple Intelligence.")))
        #expect(plain.citations.first.flatMap(noModel.show)?.text.contains("beeswax") == true)
    }

    // MARK: Context limits

    @Test("Packing stays inside the token budget and never cuts a passage")
    func packingRespectsTheBudget() async throws {
        let (journal, _) = try MemoryBenchmark.load()
        let entries = journal.entries.map { IndexableEntry(id: $0.id, recordedAt: MemoryBenchmark.recordedDate($0.recordedAt)!, transcript: $0.transcript, timings: []) }
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let lookup = { (id: String) in entries.first { $0.id == id } }
        let hits = try index.search("work Halberd job steady salary", options: SearchOptions(rerank: false), limit: 10, calendar: Self.utc)

        for budget in [4_096, 1_200, 700] {
            let limits = PackingLimits(contextTokens: budget, replyTokens: 300, entries: 10, passagesPerEntry: 3)
            let context = await ContextPacker.pack(
                question: "How did I feel about my job?", hits: hits, lookup: lookup, overheadTokens: 250,
                limits: limits, calendar: Self.utc, count: EvidenceAnswerer.estimateTokens
            )
            #expect(context.promptTokens <= budget - limits.replyTokens, "budget \(budget)")
            #expect(context.prompt.hasSuffix("Question: How did I feel about my job?"))
            for packed in context.passages {
                let entry = try #require(lookup(packed.passage.entry))
                let words = try #require(ContextPacker.words(of: packed.passage, in: entry))
                #expect(QuoteLocator(entry.transcript).substring(packed.passage.range) == words)
                #expect(context.prompt.contains("[\(packed.label)] \(words)\n"))
            }
            if budget == 700 { #expect(context.passages.count < 10) }
        }
    }

    // MARK: Recording and storage are never touched

    @Test("Answering writes nothing, and a failing model leaves recording and stored entries untouched")
    func answeringNeverWrites() async throws {
        let transcriber = FakeTranscriber([.success("Sanded the drawer fronts and waxed them with beeswax."), .success("Planted broad beans at the allotment.")])
        let (journal, _) = try makeJournal(transcriber: transcriber)
        let first = try makeSavedEntry(in: journal)
        await journal.processPending()
        let stored = (first.transcript, first.wordTimingsData, first.statusRaw, first.summaryStatusRaw)

        let url = try RetrievalIndexTests.temporaryFile()
        let input = try RetrievalIndexTests.indexableEntries(in: journal)
        let index = try RetrievalIndex(url: url, maxWords: 40, embedder: nil)
        try index.sync(input)
        let before = try RetrievalIndexTests.files(at: url)

        let generator = FakeAnswerGenerator { _, _ in throw TestFailure() }
        let answerer = EvidenceAnswerer(index: index, reranker: nil, generator: generator, calendar: Self.utc) { id in input.first { $0.id == id } }
        let failed = await answerer.answer("beeswax", style: .quotesAndSentence)
        #expect(failed.outcome == .searchResults(.failed(String(describing: TestFailure()))))
        generator.onGenerate = { context, _ in ModelReply(found: true, quotes: [QuotePick(label: context.passages[0].label, words: Self.words(context.passages[0]))], sentence: "You waxed them.") }
        let answered = await answerer.answer("beeswax", style: .quotesAndSentence)
        #expect(answered.outcome == .quoted)

        #expect(try RetrievalIndexTests.files(at: url) == before)
        #expect(journal.context.hasChanges == false)
        let second = try makeSavedEntry(in: journal)
        await journal.processPending()
        #expect(second.status == .transcribed)
        #expect(journal.audio.fileExists(first.audioFileName) && journal.audio.fileExists(second.audioFileName))
        #expect((first.transcript, first.wordTimingsData, first.statusRaw, first.summaryStatusRaw) == stored)
    }

    // MARK: Fixtures

    static let entries = RetrievalIndexTests.entries

    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// The words of a packed passage in the original fixture entries, through the resolver.
    static func words(_ packed: PackedPassage) -> String {
        ContextPacker.words(of: packed.passage, in: entries.first { $0.id == packed.passage.entry }) ?? ""
    }

    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day))!
    }

    static func answerer(
        reply: @escaping (AnswerContext, AnswerStyle) throws -> ModelReply = { _, _ in ModelReply(found: false, quotes: []) },
        lookup: ((String) -> IndexableEntry?)? = nil
    ) throws -> (EvidenceAnswerer, FakeAnswerGenerator) {
        let index = try RetrievalIndex(url: nil, maxWords: 40, embedder: nil)
        try index.sync(entries)
        let generator = FakeAnswerGenerator(reply)
        let answerer = EvidenceAnswerer(index: index, reranker: nil, generator: generator, calendar: utc, lookup: lookup ?? { id in entries.first { $0.id == id } })
        answerer.searchOptions.rerank = false
        return (answerer, generator)
    }
}

/// Stands in for the on-device model. One token per three characters, like
/// the summarizer's estimate.
final class FakeAnswerGenerator: AnswerGenerator {
    var modelAvailability: ModelAvailability = .available
    var onGenerate: (AnswerContext, AnswerStyle) throws -> ModelReply
    private(set) var calls = 0

    init(_ onGenerate: @escaping (AnswerContext, AnswerStyle) throws -> ModelReply) {
        self.onGenerate = onGenerate
    }

    func availability() -> ModelAvailability { modelAvailability }
    func overheadTokens(for style: AnswerStyle) async -> Int { 400 }
    func tokenCount(_ text: String) async -> Int { EvidenceAnswerer.estimateTokens(text) }

    func generate(_ context: AnswerContext, style: AnswerStyle) async throws -> GeneratedReply {
        calls += 1
        return GeneratedReply(reply: try onGenerate(context, style), totalSeconds: 0)
    }
}
