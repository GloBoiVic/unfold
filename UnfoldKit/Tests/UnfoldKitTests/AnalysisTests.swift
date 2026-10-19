import Foundation
import Testing
@testable import UnfoldKit

private func analyze(
    _ transcript: String,
    existingThemes: [String] = [],
    extractor: FakeExtractor
) async throws -> AnalysisResult {
    try await EntryAnalyzer(extractor: extractor).analyze(transcript, existingThemes: existingThemes)
}

private func candidates(_ passages: CandidatePassage..., themes: [CandidateTheme] = []) -> SectionCandidates {
    SectionCandidates(passages: passages, themes: themes)
}

@Suite("Quote validation")
struct QuoteValidationTests {
    let transcript = "Right, so. I finally rang the plumber about the boiler!  It was easier than I thought."

    @Test("A quote is found despite case, spacing and punctuation differences, and the transcript's exact words are stored")
    func tolerantMatchExactStorage() async throws {
        let fake = FakeExtractor { _ in candidates(CandidatePassage(quote: "i finally rang the plumber, about   the boiler", kind: .reportedAction)) }
        let result = try await analyze(transcript, extractor: fake)
        let passage = try #require(result.passages.first)
        #expect(passage.quote == "I finally rang the plumber about the boiler")
        #expect(passage.range.range(in: transcript).map { String(transcript[$0]) } == passage.quote)
    }

    @Test("Curly and straight apostrophes match each other")
    func apostrophes() throws {
        let locator = QuoteLocator("The landlord\u{2019}s man came round.")
        let range = try #require(locator.locate("the landlord's man"))
        #expect(locator.substring(range) == "The landlord\u{2019}s man")
    }

    @Test("A quote that isn't in the transcript is dropped")
    func inventedQuoteDropped() async throws {
        let fake = FakeExtractor { _ in candidates(CandidatePassage(quote: "I rang the electrician", kind: .reportedAction)) }
        #expect(try await analyze(transcript, extractor: fake).passages.isEmpty)
    }

    @Test("Fragments too short to be meaningful are dropped")
    func shortFragmentsDropped() async throws {
        let fake = FakeExtractor { _ in
            candidates(
                CandidatePassage(quote: "Right", kind: .observation),
                CandidatePassage(quote: "It was", kind: .observation),
                CandidatePassage(quote: "easier than I thought", kind: .observation)
            )
        }
        let result = try await analyze(transcript, extractor: fake)
        #expect(result.passages.map(\.quote) == ["easier than I thought"])
    }

    @Test("Hypotheticals, negations, past habits, jokes and other people's plans stay unlabeled")
    func notOwnOrNotRealDropped() async throws {
        let text = "If I won I'd buy a boat. I didn't call Sam. I used to swim daily. Ana is moving to Leeds. Sure, I'll run a marathon tomorrow."
        let fake = FakeExtractor { _ in
            candidates(
                CandidatePassage(quote: "I'd buy a boat", kind: .intention, reality: .hypothetical),
                CandidatePassage(quote: "I didn't call Sam", kind: .reportedAction, reality: .negated),
                CandidatePassage(quote: "I used to swim daily", kind: .reportedAction, reality: .pastHabit),
                CandidatePassage(quote: "Ana is moving to Leeds", kind: .commitment, subject: .someoneElse),
                CandidatePassage(quote: "I'll run a marathon tomorrow", kind: .commitment, reality: .joking)
            )
        }
        #expect(try await analyze(text, extractor: fake).passages.isEmpty)
    }

    @Test("A negated observation is still an observation")
    func negatedObservationKept() async throws {
        let fake = FakeExtractor { _ in candidates(CandidatePassage(quote: "I did not sleep well", kind: .observation, reality: .negated)) }
        let result = try await analyze("I did not sleep well last night.", extractor: fake)
        #expect(result.passages.map(\.kind) == [.observation])
    }

    @Test("The second-opinion check can reject a plan or action, but observations skip it")
    func verificationRejects() async throws {
        let fake = FakeExtractor { _ in
            candidates(
                CandidatePassage(quote: "I finally rang the plumber", kind: .reportedAction),
                CandidatePassage(quote: "It was easier than I thought", kind: .observation)
            )
        }
        fake.onVerify = { _ in .rejected("routineOrIncidental") }
        let result = try await analyze(transcript, extractor: fake)
        #expect(result.passages.map(\.kind) == [.observation])
        #expect(fake.verifications.map(\.quote) == ["I finally rang the plumber"])
        #expect(fake.verifications.first?.context.contains("about the boiler") == true)
    }

    @Test("A plan the checker reads as already done is kept unless the actions pass also called it done")
    func planTenseTieBreak() async throws {
        let text = "I'm sanding the hull this Saturday. I booked the ferry for May."
        let fake = FakeExtractor { _ in
            candidates(
                CandidatePassage(quote: "I'm sanding the hull this Saturday", kind: .commitment),
                CandidatePassage(quote: "I booked the ferry for May", kind: .commitment),
                CandidatePassage(quote: "I booked the ferry", kind: .reportedAction)
            )
        }
        fake.onVerify = { $0.proposedKind == .reportedAction ? .confirmed : .thoughtAlreadyDone }
        let result = try await analyze(text, extractor: fake)
        #expect(result.passages.map(\.kind) == [.commitment, .reportedAction])
        #expect(result.passages.map(\.quote) == ["I'm sanding the hull this Saturday", "I booked the ferry"])
    }

    @Test("An observation on the same words as a proposed plan or action is left unlabeled")
    func ambiguousObservationDropped() async throws {
        let fake = FakeExtractor { _ in
            candidates(
                CandidatePassage(quote: "I finally rang the plumber", kind: .reportedAction),
                CandidatePassage(quote: "rang the plumber about the boiler", kind: .observation)
            )
        }
        fake.onVerify = { _ in .rejected("other") }
        #expect(try await analyze(transcript, extractor: fake).passages.isEmpty)
    }

    @Test("When the model labels the same words twice, the passage is kept once")
    func overlappingKeptOnce() async throws {
        let fake = FakeExtractor { _ in
            candidates(
                CandidatePassage(quote: "I finally rang the plumber", kind: .reportedAction),
                CandidatePassage(quote: "rang the plumber about the boiler", kind: .commitment)
            )
        }
        let result = try await analyze(transcript, extractor: fake)
        #expect(result.passages.count == 1)
        #expect(result.passages.first?.kind == .reportedAction)
    }

    @Test("When a quote occurs twice, the occurrence in the section it came from is used")
    func prefersOwnSection() async throws {
        let first = "I went for a walk today. " + Array(repeating: "Nothing much happened here at all.", count: 6).joined(separator: " ")
        let text = first + " Later on I went for a walk today again."
        let fake = FakeExtractor { request in
            request.text.contains("Later") ? candidates(CandidatePassage(quote: "I went for a walk today", kind: .reportedAction)) : SectionCandidates()
        }
        fake.sectionTokenBudget = 20
        let result = try await analyze(text, extractor: fake)
        let passage = try #require(result.passages.first)
        let laterStart = text.utf16.count - "Later on I went for a walk today again.".utf16.count
        #expect(passage.range.location > laterStart)
    }
}

@Suite("Long recordings in sections")
struct SectioningTests {
    @Test("Sentences are found with their exact ranges")
    func sentences() {
        let text = "First thought. Second one here! And a third?"
        let ranges = Sectioning.sentenceRanges(in: text)
        let locator = QuoteLocator(text)
        #expect(ranges.compactMap { locator.substring($0) } == ["First thought.", "Second one here!", "And a third?"])
    }

    @Test("Sections stay within budget, cover every sentence, and overlap")
    func sectionsFitAndOverlap() {
        let sentences = (0..<20).map { Sentence(range: QuoteRange(location: $0 * 10, length: 9), tokens: 30) }
        let sections = Sectioning.sections(of: sentences, budget: 100, overlapTokens: 30)
        #expect(sections.count > 1)
        for section in sections {
            let inside = sentences.filter { $0.range.location >= section.range.location && $0.range.end <= section.range.end }
            #expect(inside.map(\.tokens).reduce(0, +) <= 100)
        }
        for sentence in sentences {
            #expect(sections.contains { $0.range.location <= sentence.range.location && $0.range.end >= sentence.range.end })
        }
        for (a, b) in zip(sections, sections.dropFirst()) {
            #expect(b.range.location < a.range.end, "consecutive sections should overlap")
            #expect(b.range.location > a.range.location, "sections must move forward")
        }
    }

    @Test("A run-on transcript with no punctuation is still split into sections that fit")
    func runOnSplit() async throws {
        let text = Array(repeating: "and then I kept talking", count: 60).joined(separator: " ")
        let fake = FakeExtractor()
        fake.sectionTokenBudget = 50
        let result = try await analyze(text, extractor: fake)
        #expect(result.sectionCount > 1)
        #expect(fake.requests.allSatisfy { QuoteLocator.wordCount($0.text) <= 50 })
        let lastWords = fake.requests.last.map { QuoteLocator.words(in: $0.text).suffix(1).map(\.key) }
        #expect(lastWords == ["talking"])
    }

    @Test("Later sections get a summary of earlier ones; the last section isn't asked for one")
    func runningSummary() async throws {
        let text = (1...12).map { "This is sentence number \($0) of the long entry." }.joined(separator: " ")
        let fake = FakeExtractor { request in
            SectionCandidates(summary: request.wantsSummary ? "Talked about part \(request.text.prefix(30))." : nil)
        }
        fake.sectionTokenBudget = 30
        _ = try await analyze(text, extractor: fake)
        #expect(fake.requests.count >= 3)
        #expect(fake.requests.first?.earlierSummary == nil)
        #expect(fake.requests.dropFirst().allSatisfy { $0.earlierSummary?.isEmpty == false })
        #expect(fake.requests.dropLast().allSatisfy { $0.wantsSummary })
        #expect(fake.requests.last?.wantsSummary == false)
    }

    @Test("A section the model declines is halved, and the rest of the entry is still organized")
    func declinedSectionHalved() async throws {
        let text = "I repainted the gate today. Something the model won't touch. I booked the dentist for Friday. More harmless words here."
        let fake = FakeExtractor { request in
            if request.text.contains("won't touch") { throw ExtractionError.declined }
            var found: [CandidatePassage] = []
            if request.text.contains("repainted") { found.append(CandidatePassage(quote: "I repainted the gate today", kind: .reportedAction)) }
            if request.text.contains("dentist") { found.append(CandidatePassage(quote: "I booked the dentist for Friday", kind: .reportedAction)) }
            return SectionCandidates(passages: found)
        }
        let result = try await analyze(text, extractor: fake)
        #expect(Set(result.passages.map(\.quote)) == ["I repainted the gate today", "I booked the dentist for Friday"])
        #expect(result.declinedSections >= 1)
    }

    @Test("A section too long for the model is halved and retried")
    func tooLongHalved() async throws {
        let text = "I fixed the shelf this morning. Then lunch happened slowly. I posted the letter after."
        let fake = FakeExtractor { request in
            if QuoteLocator.wordCount(request.text) > 8 { throw ExtractionError.sectionTooLong }
            if request.text.contains("shelf") { return candidates(CandidatePassage(quote: "I fixed the shelf", kind: .reportedAction)) }
            return SectionCandidates()
        }
        let result = try await analyze(text, extractor: fake)
        #expect(result.passages.map(\.quote) == ["I fixed the shelf"])
        #expect(result.declinedSections == 0)
    }

    @Test("The fictional journal's long entries are organized in several overlapping sections")
    func fixtureLongEntries() async throws {
        let journal = try TestJournalFile.load()
        let long = journal.entries.filter { QuoteLocator.wordCount($0.transcript) >= 900 }
        #expect(long.count >= 3)
        for entry in long {
            let fake = FakeExtractor()
            let result = try await analyze(entry.transcript, extractor: fake)
            #expect(result.sectionCount >= 3, "\(entry.id) should need several sections")
            let covered = fake.requests.map(\.text).joined(separator: " ")
            #expect(QuoteLocator.wordCount(covered) >= QuoteLocator.wordCount(entry.transcript))
        }
    }
}

@Suite("Themes")
struct ThemeTests {
    @Test("Theme names are normalized so the same subject matches across entries")
    func normalization() {
        #expect(ThemeNames.key("The Boat") == ThemeNames.key("boat"))
        #expect(ThemeNames.key("my  garden.") == ThemeNames.key("Garden"))
        #expect(ThemeNames.key("Bills") == ThemeNames.key("bill"))
        #expect(ThemeNames.key("brother Sam") != ThemeNames.key("Sam's brother"))
    }

    @Test("A new theme reuses an existing name for the same subject")
    func reuse() {
        let existing = ["Boat repair", "Brother Sam", "Money"]
        #expect(ThemeNames.resolve("the boat repair", existing: existing) == "Boat repair")
        #expect(ThemeNames.resolve("boat", existing: existing) == "Boat repair")
        #expect(ThemeNames.resolve("Sam", existing: existing) == "Brother Sam")
        #expect(ThemeNames.resolve("cycling", existing: existing) == "Cycling")
    }

    @Test("Moods, feelings and diagnoses are never themes")
    func moodsRejected() {
        for mood in ["Anxiety", "stress", "Happiness", "insomnia", "the loneliness"] {
            #expect(ThemeNames.resolve(mood, existing: []) == nil, "\(mood)")
        }
        #expect(ThemeNames.resolve("work stress", existing: []) == "Work stress")
    }

    @Test("A theme without a quote from the transcript is dropped")
    func themeNeedsQuote() async throws {
        let fake = FakeExtractor { _ in
            SectionCandidates(themes: [
                CandidateTheme(name: "garden", quote: "planted the tulips"),
                CandidateTheme(name: "cooking", quote: "baked a pie"),
            ])
        }
        let result = try await analyze("I planted the tulips by the fence.", extractor: fake)
        #expect(result.themes.map(\.name) == ["Garden"])
        #expect(result.themes.first?.quote == "planted the tulips")
    }

    @Test("Existing themes are offered to the model, and a reworded one reuses the existing name")
    func reuseExisting() async throws {
        let fake = FakeExtractor { _ in SectionCandidates(themes: [CandidateTheme(name: "the allotment", quote: "the allotment")]) }
        let result = try await analyze("Spent the evening at the allotment.", existingThemes: ["Allotment", "Work"], extractor: fake)
        #expect(fake.requests.first?.existingThemes == ["Allotment", "Work"])
        #expect(result.themes.map(\.name) == ["Allotment"])
    }

    @Test("An entry keeps at most five themes, the most mentioned first to survive")
    func themeLimit() async throws {
        let names = ["alpha project", "bravo project", "charlie project", "delta project", "echo project", "foxtrot project"]
        let text = names.map { "We talked about the \($0) today." }.joined(separator: " ")
        let fake = FakeExtractor { _ in
            SectionCandidates(themes: names.map { CandidateTheme(name: $0, quote: "the \($0)") } + [CandidateTheme(name: "foxtrot project", quote: "the foxtrot project")])
        }
        let result = try await analyze(text, extractor: fake)
        #expect(result.themes.count == EntryAnalyzer.maximumThemes)
        #expect(result.themes.contains { $0.name == "Foxtrot project" })
    }
}
