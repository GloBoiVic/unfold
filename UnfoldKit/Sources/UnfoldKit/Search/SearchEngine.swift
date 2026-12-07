import Foundation
import NaturalLanguage

/// Whether search can also rank by meaning with Apple's on-device contextual
/// embedding, or matches words and dates only. Search works in every case.
public enum MeaningSearch: Equatable, Sendable {
    /// Not asked for yet (Explore hasn't been opened).
    case notChecked
    /// iOS is downloading Apple's language files.
    case downloading
    case ready
    case wordsOnly(WordsOnlyReason)
}

public enum WordsOnlyReason: Equatable, Sendable {
    /// Apple has no contextual embedding for the journal's language.
    case language
    /// iOS couldn't download the language files, for example while offline. Asked again next time.
    case assetsUnavailable
    /// The files are there but the model wouldn't load.
    case failed
}

/// A transcribed entry as the journal stores it, read on the main actor and
/// handed to the search engine, which decodes the timings off the main actor.
public struct IndexSource: Sendable, Equatable {
    public let id: UUID
    public let recordedAt: Date
    public let transcript: String
    public let timingsData: Data?

    public init(id: UUID, recordedAt: Date, transcript: String, timingsData: Data?) {
        self.id = id
        self.recordedAt = recordedAt
        self.transcript = transcript
        self.timingsData = timingsData
    }

    nonisolated var indexable: IndexableEntry {
        IndexableEntry(id: id.uuidString, recordedAt: recordedAt, transcript: transcript, timingsData: timingsData)
    }
}

/// What one search found, before the words are read from the journal.
nonisolated struct SearchOutcome: Sendable {
    let hits: [EntryHit]
    /// Periods the question names that were moved up ("spring 2023").
    let namedPeriods: [DateScope.Period]
    let reranked: Bool
}

/// Explore's search, off the main actor so indexing and re-ranking never
/// hold up the interface, recording or transcription. Owns the index file
/// (derived data, rebuilt whenever it can't be opened) and the on-device
/// contextual embedding used to re-rank the best keyword matches.
public actor SearchEngine {
    /// Keyword matches re-ranked by meaning: about 0.8 s on the owner's iPhone (#65).
    static let rerankDepth = 30
    /// Entries per transaction batch during a full sync; other work runs between batches.
    static let batchSize = 25

    private let location: URL?
    private var index: RetrievalIndex?
    private var reranker: (any PassageEmbedder)?

    /// `location` nil keeps the index in memory (tests).
    public init(location: URL?) {
        self.location = location
    }

    init(location: URL?, reranker: (any PassageEmbedder)?) {
        self.location = location
        self.reranker = reranker
    }

    /// Caches/Search/Index.sqlite: outside iPhone backups (iOS may clear it;
    /// it's rebuilt from the journal), with the journal's file protection.
    public static func defaultLocation() throws -> URL {
        try location(inCaches: FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
    }

    static func location(inCaches caches: URL) throws -> URL {
        let folder = caches.appendingPathComponent("Search", isDirectory: true)
        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: attributes)
        return folder.appendingPathComponent("Index.sqlite")
    }

    private func open() throws -> RetrievalIndex {
        if let index { return index }
        let opened = if let location {
            try RetrievalIndex.openOrRebuild(url: location, embedder: nil)
        } else {
            try RetrievalIndex(url: nil, embedder: nil)
        }
        index = opened
        return opened
    }

    /// Closes the index and deletes its files, after an error. The next call
    /// starts an empty index and the next full sync refills it.
    func reset() throws {
        index = nil
        if let location { try RetrievalIndex.removeFiles(at: location) }
    }

    /// A sync stopped because `reset` replaced the index while it was paused.
    struct IndexReplaced: Error {}

    /// Makes writes fail, as a full disk would (tests).
    private var failWrites = false
    func setFailWrites(_ fail: Bool) { failWrites = fail }

    private func writable() throws -> RetrievalIndex {
        if failWrites { throw IndexError.sqlite("disk I/O error") }
        return try open()
    }

    // MARK: Keeping up with the journal

    /// Brings the index in line with every transcribed entry. Batches of
    /// entries are written one after another with a pause between them, so a
    /// search or the person's delete can run in between (an entry deleted
    /// meanwhile is skipped). `progress` gets (done, total) entries to write.
    @discardableResult
    func sync(_ sources: [IndexSource], progress: @Sendable (Int, Int) async -> Void = { _, _ in }) async throws -> SyncReport {
        let index = try writable()
        let entries = sources.map(\.indexable)
        var report = try index.removeEntries(notIn: Set(entries.map(\.id)))
        let work = try index.changes(in: entries)
        report.unchanged = entries.count - work.count
        await progress(0, work.count)
        var done = 0
        while done < work.count {
            try Task.checkCancellation()
            // Other calls run during the pauses; if one reset the index, this
            // connection points at deleted files and must stop writing.
            guard self.index === index else { throw IndexReplaced() }
            let batch = Array(work[done..<min(done + Self.batchSize, work.count)])
            report = report + (try writable().update(batch))
            done += batch.count
            await progress(done, work.count)
            await Task.yield()
        }
        // A reset during the last pause emptied the index: this sync didn't fill it.
        guard self.index === index else { throw IndexReplaced() }
        return report
    }

    /// Indexes one entry after it was transcribed or re-transcribed. Old
    /// wording is scrubbed from the file.
    @discardableResult
    func update(_ source: IndexSource) throws -> SyncReport {
        try writable().update([source.indexable])
    }

    /// The person deleted the entry (the journal has already deleted it).
    /// Its words are scrubbed from the file and it can't come back.
    func remove(_ id: UUID) throws {
        try writable().delete(entry: id.uuidString)
    }

    var indexedEntryCount: Int {
        get throws { try open().count("entries") }
    }

    // MARK: Search

    /// Keyword and date search, then, when `rerank` is set and the
    /// embedding is ready, the best 30 keyword passages re-ranked by meaning.
    /// Cancelling the calling task stops re-ranking between passages.
    func search(_ question: String, scope: DateInterval?, rerank: Bool, limit: Int, now: Date, calendar: Calendar) throws -> SearchOutcome {
        let index = try open()
        let reranker = rerank ? reranker : nil
        var options = SearchOptions()
        options.rerankDepth = Self.rerankDepth
        // Entries from a named period that match no word have no ranked
        // passage; they're shown by their first one.
        let hits = try index.search(question, options: options, reranker: reranker, limit: limit, scope: scope, now: now, calendar: calendar)
            .map { hit in
                guard hit.passages.isEmpty else { return hit }
                return EntryHit(entry: hit.entry, passages: Array(try index.allPassages(of: hit.entry).prefix(1)), inNamedPeriod: hit.inNamedPeriod)
            }
        let periods = try index.namedPeriods(in: question, scope: scope, now: now, calendar: calendar)
        return SearchOutcome(hits: hits, namedPeriods: periods, reranked: reranker != nil)
    }

    // MARK: Searching by meaning

    var canRerank: Bool { reranker != nil }

    /// Asks iOS for Apple's contextual embedding files for `language` when
    /// they aren't on the device (iOS downloads them, as it does the speech
    /// model; Unfold sends nothing), then loads the model. `downloading` is
    /// called when a download is needed. Without them, search matches words.
    func prepareMeaning(language: NLLanguage?, downloading: @Sendable () async -> Void = {}) async -> MeaningSearch {
        if reranker != nil { return .ready }
        guard let language, let model = NLContextualEmbedding(language: language) else { return .wordsOnly(.language) }
        if !model.hasAvailableAssets {
            await downloading()
            let result = await withCheckedContinuation { (continuation: CheckedContinuation<NLContextualEmbedding.AssetsResult, Never>) in
                model.requestAssets { result, _ in continuation.resume(returning: result) }
            }
            guard result == .available else { return .wordsOnly(.assetsUnavailable) }
        }
        guard let embedder = ContextualEmbedder(loading: model, language: language) else { return .wordsOnly(.failed) }
        reranker = embedder
        return .ready
    }
}
