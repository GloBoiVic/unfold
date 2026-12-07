import Foundation
import NaturalLanguage
import Observation
import SwiftData

/// One search result: a passage in the person's own words, read from the
/// journal through `PassageResolver`, so it always matches the transcript.
public struct SearchResult: Identifiable, Equatable, Sendable {
    public var id: UUID { entryID }
    public let entryID: UUID
    public let recordedAt: Date
    public let duration: TimeInterval
    /// The passage's words, exactly as in the transcript.
    public let text: String
    /// Where the passage is in the transcript (UTF-16), to show it in the entry.
    public let range: QuoteRange
    /// When the passage starts in the recording. Nil for entries transcribed
    /// before word timings, which play from the start.
    public let audioStart: TimeInterval?
    /// Words in `text` that match the question, for highlighting.
    public let matches: [Range<String.Index>]
    /// Recorded in a period the question names, so it was moved up.
    public let inNamedPeriod: Bool
}

/// What a search shows: results best first, and the periods it moved up.
public struct SearchResults: Equatable, Sendable {
    public let question: String
    public let scope: SearchScope
    public let results: [SearchResult]
    /// The question's words for each period moved up ("spring 2023"), to say
    /// "Showing spring 2023 first". Nothing is hidden because of them.
    public let namedPeriods: [String]
    /// Whether the order includes the second look by meaning.
    public let reranked: Bool
}

/// Explore's search for the app: keeps the index in step with the journal
/// and turns what the engine finds into the person's own passages. All
/// indexing and re-ranking happens in `SearchEngine`, off the main actor.
///
/// The journal never waits for search: it reports changes through hooks,
/// after saving them, and every failure here only means search is behind
/// or unavailable. The next launch rebuilds whatever was lost.
@Observable
public final class ExploreSearch {
    public enum IndexState: Equatable, Sendable {
        case notStarted
        /// Writing entries into the index; searching works meanwhile, over what's indexed so far.
        case preparing(done: Int, total: Int)
        case ready
        /// The index couldn't be opened or rebuilt. Recording and the journal are unaffected.
        case unavailable
    }

    public private(set) var indexState = IndexState.notStarted
    public private(set) var meaning = MeaningSearch.notChecked
    /// Results per search: entries, each shown by its best passage.
    public static let resultLimit = 25

    private let journal: Journal
    private let engine: SearchEngine
    @ObservationIgnored private var fullSyncPending = false
    @ObservationIgnored private var updatesPending: [UUID] = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var removals: Task<Void, Never>?
    @ObservationIgnored private var failures = 0
    @ObservationIgnored private var preparingMeaning = false

    public init(journal: Journal, engine: SearchEngine) {
        self.journal = journal
        self.engine = engine
        journal.onTranscriptSaved = { [weak self] id in self?.entryChanged(id) }
        journal.onEntryDeleted = { [weak self] id in self?.entryDeleted(id) }
    }

    // MARK: Keeping the index in step

    /// Compares the whole journal with the index, at launch.
    public func syncAll() {
        fullSyncPending = true
        startWorker()
    }

    /// Waits until every queued change has reached the index (tests).
    func idle() async {
        while worker != nil || removals != nil {
            await removals?.value
            await worker?.value
        }
    }

    func entryChanged(_ id: UUID) {
        if !updatesPending.contains(id) { updatesPending.append(id) }
        startWorker()
    }

    /// The journal has already deleted the entry. Its words leave the index
    /// right away, even in the middle of a full sync.
    func entryDeleted(_ id: UUID) {
        updatesPending.removeAll { $0 == id }
        let previous = removals
        let task = Task { [weak self, engine] in
            await previous?.value
            do {
                try await engine.remove(id)
            } catch {
                // The journal no longer has it, so the next full sync removes and scrubs it.
                await self?.recover()
            }
        }
        removals = task
        Task { [weak self] in
            await task.value
            if self?.removals == task { self?.removals = nil }
        }
    }

    /// One change at a time, in order: a full sync, then single entries,
    /// each read from the journal as it is when its turn comes.
    private func startWorker() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            await self?.drain()
            self?.worker = nil
        }
    }

    private func drain() async {
        while true {
            if fullSyncPending {
                fullSyncPending = false
                await runFullSync()
            } else if !updatesPending.isEmpty {
                await runUpdate(updatesPending.removeFirst())
            } else {
                return
            }
        }
    }

    private func runFullSync() async {
        do {
            let sources = try await readSources()
            try await engine.sync(sources) { [weak self] done, total in
                await self?.showProgress(done: done, total: total)
            }
            indexState = .ready
            failures = 0
        } catch is SearchEngine.IndexReplaced {
            // An error elsewhere reset the index mid-sync; that recovery queued a fresh full sync.
        } catch {
            await recover()
        }
    }

    private func runUpdate(_ id: UUID) async {
        do {
            guard let source = try source(for: id) else { return }
            try await engine.update(source)
        } catch {
            await recover()
        }
    }

    private func showProgress(done: Int, total: Int) {
        // A handful of entries (one new transcription) isn't worth a progress bar.
        indexState = total > 0 && done < total ? .preparing(done: done, total: total) : .ready
    }

    /// The index is derived data: on an error, delete its files and start
    /// again from the journal. The files go every time, even after repeated
    /// failures, so a removal that failed can't leave a deleted entry's words
    /// behind. If they can't be deleted, or after repeated failures, search
    /// says it's unavailable; the next error, or the next launch, tries again.
    private func recover() async {
        failures += 1
        do {
            try await engine.reset()
        } catch {
            indexState = .unavailable
            return
        }
        guard failures <= 2 else {
            indexState = .unavailable
            return
        }
        fullSyncPending = true
        startWorker()
    }

    /// Every transcribed entry, read in small batches so the main actor stays responsive.
    private func readSources() async throws -> [IndexSource] {
        let transcribed = EntryStatus.transcribed.rawValue
        var all = FetchDescriptor<Entry>(predicate: #Predicate { $0.statusRaw == transcribed }, sortBy: [SortDescriptor(\.createdAt)])
        all.propertiesToFetch = [\.id]
        let ids = try journal.context.fetch(all).map(\.id)
        var sources: [IndexSource] = []
        for start in stride(from: 0, to: ids.count, by: 50) {
            let batch = Array(ids[start..<min(start + 50, ids.count)])
            let descriptor = FetchDescriptor<Entry>(predicate: #Predicate { batch.contains($0.id) && $0.statusRaw == transcribed })
            sources += try journal.context.fetch(descriptor).compactMap(Self.source)
            await Task.yield()
        }
        return sources
    }

    private func source(for id: UUID) throws -> IndexSource? {
        try journal.context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.id == id })).first.flatMap(Self.source)
    }

    private static func source(_ entry: Entry) -> IndexSource? {
        guard entry.status == .transcribed, let transcript = entry.transcript else { return nil }
        return IndexSource(id: entry.id, recordedAt: entry.createdAt, transcript: transcript, timingsData: entry.wordTimingsData)
    }

    // MARK: Searching by meaning

    /// Asks iOS for Apple's language files if they're missing, then loads the
    /// model. Called when the person opens Explore; asked again on a later
    /// visit if the files couldn't be downloaded (for example offline).
    public func prepareMeaning(language: NLLanguage?) async {
        guard !preparingMeaning, meaning != .ready, meaning != .wordsOnly(.language), meaning != .wordsOnly(.failed) else { return }
        preparingMeaning = true
        defer { preparingMeaning = false }
        meaning = await engine.prepareMeaning(language: language) { [weak self] in
            await self?.setMeaning(.downloading)
        }
    }

    private func setMeaning(_ value: MeaningSearch) {
        meaning = value
    }

    /// The language the journal is transcribed in, for the contextual embedding.
    public static func language(for locale: Locale) -> NLLanguage? {
        locale.language.languageCode.map { NLLanguage(rawValue: $0.identifier) }
    }

    // MARK: Search

    /// Results for `question` within `scope`. With `reranked`, also the
    /// second look by meaning when it's ready (slower; cancel the task to
    /// stop it). Every passage is read from the journal as it is now: one
    /// the index hasn't caught up with is left out and re-indexed.
    public func search(_ question: String, scope: SearchScope, reranked: Bool, now: Date = .now, calendar: Calendar = .current) async throws -> SearchResults {
        let outcome = try await engine.search(
            question, scope: scope.interval(now: now, calendar: calendar), rerank: reranked,
            limit: Self.resultLimit, now: now, calendar: calendar
        )
        try Task.checkCancellation()
        let ids = outcome.hits.compactMap { UUID(uuidString: $0.entry) }
        let entries = try journal.context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(entries.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let terms = SearchText.terms(in: question)
        var results: [SearchResult] = []
        for hit in outcome.hits {
            guard let entry = byID[hit.entry], let id = UUID(uuidString: hit.entry), let passage = hit.passages.first else { continue }
            let current = Self.source(entry)?.indexable
            switch PassageResolver.resolve(passage, in: current) {
            case .current(let text, _, let range, let audioStart, _):
                results.append(SearchResult(
                    entryID: id, recordedAt: entry.createdAt, duration: entry.duration, text: text, range: range,
                    audioStart: audioStart, matches: SearchText.matches(of: terms, in: text), inNamedPeriod: hit.inNamedPeriod
                ))
            case .stale:
                entryChanged(id)
            case .missing:
                continue
            }
        }
        return SearchResults(
            question: question, scope: scope, results: results,
            namedPeriods: outcome.namedPeriods.map(\.phrase), reranked: outcome.reranked
        )
    }
}
