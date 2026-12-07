import CryptoKit
import Foundation
import SQLite3
@testable import UnfoldKit

// Research prototype for issue #50. Not used by the app.

/// What the index needs from a transcribed entry. The index only reads
/// entries; it never writes to the journal.
struct IndexableEntry: Sendable {
    let id: String
    let recordedAt: Date
    let transcript: String
    let timings: [WordTiming]

    /// Changes whenever the transcript or its timings change (re-transcription).
    var fingerprint: String {
        var data = Data(transcript.utf8)
        for word in timings { data.append(Data("|\(word.range.location),\(word.range.length),\(word.start),\(word.end)".utf8)) }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

struct SyncReport: Equatable {
    var added = 0
    var updated = 0
    var removed = 0
    var unchanged = 0
    /// Entries whose vectors were (re)computed.
    var embedded = 0
    /// Entries left keyword-only because embedding failed; the next sync retries them.
    var embeddingFailures = 0
}

enum IndexError: LocalizedError {
    case sqlite(String)

    var errorDescription: String? {
        switch self {
        case .sqlite(let message): "Search index error: \(message)"
        }
    }
}

/// A search result: an entry and its best passages, best first.
struct EntryHit: Sendable {
    let entry: String
    let passages: [Passage]
}

struct SearchOptions {
    /// Full-text ranking of passages (BM25).
    var keyword = true
    /// Ranking by the stored passage vectors; needs an index built with an embedder.
    var vectors = false
    /// Late interaction at search time over the top `rerankDepth` passages of
    /// the other rankings; needs a reranker.
    var rerank = true
    /// Rank entries recorded in periods the question names ("spring 2023") first.
    var dates = true
    /// Passages each ranking contributes.
    var depth = 50
    var rerankDepth = 30
    /// Reciprocal rank fusion constant; 60 is the usual default.
    var fusionK = 60.0
}

/// A private, rebuildable search index in one SQLite file: passages with
/// their transcript ranges and audio times, a full-text table (SQLite FTS5,
/// BM25 with Porter stemming) and, optionally, one on-device embedding vector
/// per passage. Everything in it can be recreated from the journal.
final class RetrievalIndex {
    let url: URL?
    let maxWords: Int
    let embedder: (any PassageEmbedder)?
    private var db: OpaquePointer?
    private var vectors: [(row: Int64, entry: String, vector: [Float])]?

    /// `url` nil keeps the index in memory only.
    init(url: URL?, maxWords: Int = 40, embedder: (any PassageEmbedder)?) throws {
        self.url = url
        self.maxWords = maxWords
        self.embedder = embedder
        let path = url?.path ?? ":memory:"
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            let message = db.map { String(cString: sqlite3_errmsg($0)) } ?? "can't open"
            sqlite3_close(db)
            db = nil
            throw IndexError.sqlite(message)
        }
        do {
            try exec("""
                PRAGMA secure_delete = ON;
                CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
                CREATE TABLE IF NOT EXISTS entries(
                    id TEXT PRIMARY KEY, recorded REAL NOT NULL, fingerprint TEXT NOT NULL, embedded INTEGER NOT NULL);
                CREATE TABLE IF NOT EXISTS passages(
                    row INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, entry TEXT NOT NULL,
                    location INTEGER NOT NULL, length INTEGER NOT NULL,
                    context_location INTEGER NOT NULL, context_length INTEGER NOT NULL,
                    audio_start REAL, audio_end REAL, vector BLOB);
                CREATE INDEX IF NOT EXISTS passages_by_entry ON passages(entry);
                CREATE VIRTUAL TABLE IF NOT EXISTS terms USING fts5(text, tokenize = 'porter unicode61 remove_diacritics 2');
                """)
            // Different chunking means different passages: start again.
            if try meta("chunking") != String(maxWords) {
                try clear()
                try setMeta("chunking", String(maxWords))
            }
            // Vectors from another model can't be compared with new ones.
            if let embedder, try meta("embedder") != embedder.identifier {
                try exec("UPDATE passages SET vector = NULL; UPDATE entries SET embedded = 0;")
                try setMeta("embedder", embedder.identifier)
            }
        } catch {
            sqlite3_close(db)
            db = nil
            throw error
        }
    }

    isolated deinit { sqlite3_close(db) }

    /// Opens the index, or starts an empty one if the file is unreadable. It
    /// holds only derived data, so the next sync refills it from the journal.
    static func openOrRebuild(url: URL, maxWords: Int = 40, embedder: (any PassageEmbedder)?) throws -> RetrievalIndex {
        do {
            return try RetrievalIndex(url: url, maxWords: maxWords, embedder: embedder)
        } catch {
            try removeFiles(at: url)
            return try RetrievalIndex(url: url, maxWords: maxWords, embedder: embedder)
        }
    }

    /// The index file and SQLite's companion files.
    static func removeFiles(at url: URL) throws {
        for suffix in ["", "-journal", "-wal", "-shm"] {
            let file = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
        }
    }

    // MARK: Keeping up with the journal

    /// Brings the index in line with the journal's transcribed entries: adds
    /// new ones, re-indexes changed ones (re-transcription), drops deleted
    /// ones and fills in vectors that failed before. Each entry is its own
    /// transaction, so an interrupted sync leaves a consistent index and the
    /// next sync finishes the job. Running it twice changes nothing.
    @discardableResult
    func sync(_ entries: [IndexableEntry]) throws -> SyncReport {
        var report = SyncReport()
        var stored: [String: (fingerprint: String, embedded: Bool)] = [:]
        try query("SELECT id, fingerprint, embedded FROM entries") { row in
            stored[text(row, 0)] = (text(row, 1), sqlite3_column_int(row, 2) != 0)
        }
        let current = Set(entries.map(\.id))
        for id in stored.keys.sorted() where !current.contains(id) {
            try transaction { try removeRows(of: id) }
            report.removed += 1
        }
        for entry in entries {
            let fingerprint = entry.fingerprint
            let old = stored[entry.id]
            if let old, old.fingerprint == fingerprint, old.embedded || embedder == nil {
                report.unchanged += 1
                continue
            }
            let passages = PassageChunker.passages(entry: entry.id, transcript: entry.transcript, timings: entry.timings, maxWords: maxWords)
            let locator = QuoteLocator(entry.transcript)
            let texts = passages.map { locator.substring($0.range) ?? "" }
            var vectors: [[Float]]?
            if let embedder {
                do {
                    vectors = try texts.map(embedder.vector(for:))
                    report.embedded += 1
                } catch {
                    report.embeddingFailures += 1
                }
            }
            try transaction {
                try removeRows(of: entry.id)
                try run("INSERT INTO entries(id, recorded, fingerprint, embedded) VALUES (?, ?, ?, ?)",
                        [.text(entry.id), .double(entry.recordedAt.timeIntervalSince1970), .text(fingerprint), .int(vectors == nil ? 0 : 1)])
                for (index, passage) in passages.enumerated() {
                    try run("""
                        INSERT INTO passages(id, entry, location, length, context_location, context_length, audio_start, audio_end, vector)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """, [
                            .text(passage.id), .text(passage.entry), .int(passage.range.location), .int(passage.range.length),
                            .int(passage.context.location), .int(passage.context.length),
                            passage.audioStart.map(Binding.double) ?? .null, passage.audioEnd.map(Binding.double) ?? .null,
                            vectors.map { .blob(Self.data($0[index])) } ?? .null,
                        ])
                    try run("INSERT INTO terms(rowid, text) VALUES (last_insert_rowid(), ?)", [.text(texts[index])])
                }
            }
            if old == nil { report.added += 1 } else if old?.fingerprint == fingerprint { report.unchanged += 1 } else { report.updated += 1 }
        }
        // Replaced wording must go as thoroughly as deleted entries.
        if report.removed > 0 || report.updated > 0 { try purgeDeletedText() }
        return report
    }

    /// Removes one entry right away, as when the person deletes it.
    func delete(entry id: String) throws {
        try transaction { try removeRows(of: id) }
        try purgeDeletedText()
    }

    /// Starts again from nothing; the next sync rebuilds everything.
    func clear() throws {
        try exec("DELETE FROM terms; DELETE FROM passages; DELETE FROM entries;")
        vectors = nil
        try purgeDeletedText()
    }

    private func removeRows(of entry: String) throws {
        try run("DELETE FROM terms WHERE rowid IN (SELECT row FROM passages WHERE entry = ?)", [.text(entry)])
        try run("DELETE FROM passages WHERE entry = ?", [.text(entry)])
        try run("DELETE FROM entries WHERE id = ?", [.text(entry)])
        vectors = nil
    }

    /// Full-text deletes are lazy: removed words stay in the file until the
    /// index is merged. Merging, with `secure_delete` on, overwrites them.
    private func purgeDeletedText() throws {
        try exec("INSERT INTO terms(terms) VALUES('optimize')")
    }

    // MARK: Search

    /// Entries for the question, best first, each with its passages best
    /// first. Each ranking orders passages; an entry takes the rank of its best
    /// passage, and entry ranks are combined by reciprocal rank fusion.
    /// `reranker` is used only at search time; nothing it computes is stored.
    func search(
        _ question: String,
        options: SearchOptions = SearchOptions(),
        reranker: (any PassageEmbedder)? = nil,
        limit: Int = 10,
        calendar: Calendar = .current
    ) throws -> [EntryHit] {
        var lists: [[Int64]] = []
        var keyword: [Int64] = []
        var vector: [Int64] = []
        if options.keyword {
            keyword = try keywordRanking(question, depth: options.depth)
            lists.append(keyword)
        }
        if options.vectors, embedder != nil {
            vector = try vectorRanking(question, depth: options.depth)
            lists.append(vector)
        }
        if options.rerank, let reranker {
            var seen = Set<Int64>()
            var pool = (keyword.prefix(options.rerankDepth) + vector.prefix(options.rerankDepth)).filter { seen.insert($0).inserted }
            if options.rerankDepth == .max {
                pool = []
                try query("SELECT row FROM passages ORDER BY row") { pool.append(sqlite3_column_int64($0, 0)) }
            }
            lists.append(try lateInteractionRanking(question, rows: pool, reranker: reranker))
        }

        let passages = try passages(Array(Set(lists.joined())))
        var entryScores: [String: Double] = [:]
        var passageScores: [Int64: Double] = [:]
        for list in lists {
            var seen = Set<String>()
            for (rank, row) in list.enumerated() {
                passageScores[row, default: 0] += 1 / (options.fusionK + Double(rank + 1))
                guard let entry = passages[row]?.entry, seen.insert(entry).inserted, seen.count <= options.depth else { continue }
                entryScores[entry, default: 0] += 1 / (options.fusionK + Double(seen.count))
            }
        }
        var order = entryScores.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key)
        if options.dates, let inScope = try entriesInPeriods(named: question, calendar: calendar) {
            // Entries from the named period first, including ones no ranking found.
            let found = Set(order)
            order = order.filter { inScope.keys.contains($0) }
                + inScope.filter { !found.contains($0.key) }.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key)
                + order.filter { !inScope.keys.contains($0) }
        }
        var byEntry: [String: [(Passage, Double)]] = [:]
        for (row, score) in passageScores { if let passage = passages[row] { byEntry[passage.entry, default: []].append((passage, score)) } }
        return order.prefix(limit).map { entry in
            let ranked = (byEntry[entry] ?? []).sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.range.location < $1.0.range.location }
            return EntryHit(entry: entry, passages: ranked.map(\.0))
        }
    }

    /// Entries recorded in the periods the question names, with their
    /// recording dates; nil when it names none or the journal has none there.
    private func entriesInPeriods(named question: String, calendar: Calendar) throws -> [String: Date]? {
        let periods = DateScope.periods(in: question, calendar: calendar)
        guard !periods.isEmpty else { return nil }
        var matching: [String: Date] = [:]
        try query("SELECT id, recorded FROM entries") { row in
            let date = Date(timeIntervalSince1970: sqlite3_column_double(row, 1))
            if periods.contains(where: { $0.contains(date) }) { matching[text(row, 0)] = date }
        }
        return matching.isEmpty ? nil : matching
    }

    /// The given passages ordered by late interaction with the question. The
    /// passages' token vectors are computed now and thrown away afterwards:
    /// storing them would take about 25 KB per passage.
    func lateInteractionRanking(_ question: String, rows: [Int64], reranker: any PassageEmbedder) throws -> [Int64] {
        guard !rows.isEmpty else { return [] }
        let target = try reranker.tokenVectors(for: question, contentOnly: true)
        guard !target.isEmpty else { return [] }
        var texts: [Int64: String] = [:]
        try query("SELECT rowid, text FROM terms WHERE rowid IN (\(rows.map(String.init).joined(separator: ",")))") { row in
            texts[sqlite3_column_int64(row, 0)] = text(row, 1)
        }
        let scored = try rows.map { ($0, try reranker.lateInteraction(question: target, passage: texts[$0] ?? "")) }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map(\.0)
    }

    /// Passage rows by BM25 over the question's words, common words dropped.
    func keywordRanking(_ question: String, depth: Int) throws -> [Int64] {
        var seen = Set<String>()
        let words = QuoteLocator.words(in: question).map(\.key)
            .filter { !KeywordBaseline.stopWords.contains($0) && seen.insert($0).inserted }
        guard !words.isEmpty else { return [] }
        // Keys are letters and digits only, so quoting makes each a plain term.
        let match = words.map { "\"\($0)\"" }.joined(separator: " OR ")
        var rows: [Int64] = []
        try query("SELECT rowid FROM terms WHERE terms MATCH ? ORDER BY bm25(terms) LIMIT ?", [.text(match), .int(depth)]) { row in
            rows.append(sqlite3_column_int64(row, 0))
        }
        return rows
    }

    /// Passage rows by cosine similarity to the question, compared against
    /// every stored vector (a few million multiplications for years of entries).
    func vectorRanking(_ question: String, depth: Int) throws -> [Int64] {
        guard let embedder else { return [] }
        let target = try embedder.vector(for: question)
        let scored = try loadVectors().map { ($0.row, dot(target, $0.vector)) }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.prefix(depth).map(\.0)
    }

    private func loadVectors() throws -> [(row: Int64, entry: String, vector: [Float])] {
        if let vectors { return vectors }
        var loaded: [(row: Int64, entry: String, vector: [Float])] = []
        try query("SELECT row, entry, vector FROM passages WHERE vector IS NOT NULL") { row in
            let bytes = Int(sqlite3_column_bytes(row, 2))
            guard let blob = sqlite3_column_blob(row, 2) else { return }
            let vector = [Float](UnsafeBufferPointer(start: blob.assumingMemoryBound(to: Float.self), count: bytes / MemoryLayout<Float>.size))
            loaded.append((sqlite3_column_int64(row, 0), text(row, 1), vector))
        }
        vectors = loaded
        return loaded
    }

    func passages(_ rows: [Int64]) throws -> [Int64: Passage] {
        guard !rows.isEmpty else { return [:] }
        var result: [Int64: Passage] = [:]
        let list = rows.map(String.init).joined(separator: ",")
        try query("""
            SELECT row, id, entry, location, length, context_location, context_length, audio_start, audio_end
            FROM passages WHERE row IN (\(list))
            """) { row in
            result[sqlite3_column_int64(row, 0)] = Passage(
                id: text(row, 1),
                entry: text(row, 2),
                range: QuoteRange(location: Int(sqlite3_column_int64(row, 3)), length: Int(sqlite3_column_int64(row, 4))),
                context: QuoteRange(location: Int(sqlite3_column_int64(row, 5)), length: Int(sqlite3_column_int64(row, 6))),
                audioStart: sqlite3_column_type(row, 7) == SQLITE_NULL ? nil : sqlite3_column_double(row, 7),
                audioEnd: sqlite3_column_type(row, 8) == SQLITE_NULL ? nil : sqlite3_column_double(row, 8)
            )
        }
        return result
    }

    // MARK: Inspection (tests and measurements)

    func allPassages(of entry: String) throws -> [Passage] {
        var rows: [Int64] = []
        try query("SELECT row FROM passages WHERE entry = ? ORDER BY location", [.text(entry)]) { rows.append(sqlite3_column_int64($0, 0)) }
        let found = try passages(rows)
        return rows.compactMap { found[$0] }
    }

    func count(_ table: String) throws -> Int {
        var count = 0
        try query("SELECT count(*) FROM \(table)") { count = Int(sqlite3_column_int64($0, 0)) }
        return count
    }

    func isEmbedded(_ entry: String) throws -> Bool {
        var embedded = false
        try query("SELECT embedded FROM entries WHERE id = ?", [.text(entry)]) { embedded = sqlite3_column_int($0, 0) != 0 }
        return embedded
    }

    /// Bytes on disk, including SQLite's companion files.
    var fileSize: Int {
        guard let url else { return 0 }
        return ["", "-journal", "-wal", "-shm"].reduce(0) { total, suffix in
            let size = (try? FileManager.default.attributesOfItem(atPath: url.path + suffix)[.size] as? Int) ?? 0
            return total + (size ?? 0)
        }
    }

    // MARK: SQLite

    enum Binding {
        case text(String), int(Int), double(Double), blob(Data), null
    }

    private static func data(_ vector: [Float]) -> Data {
        vector.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    private func meta(_ key: String) throws -> String? {
        var value: String?
        try query("SELECT value FROM meta WHERE key = ?", [.text(key)]) { value = text($0, 0) }
        return value
    }

    private func setMeta(_ key: String, _ value: String) throws {
        try run("INSERT OR REPLACE INTO meta(key, value) VALUES (?, ?)", [.text(key), .text(value)])
    }

    private func transaction(_ body: () throws -> Void) throws {
        try exec("BEGIN IMMEDIATE")
        do {
            try body()
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            vectors = nil
            throw error
        }
    }

    private func exec(_ sql: String) throws {
        var message: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &message) == SQLITE_OK else {
            let text = message.map { String(cString: $0) } ?? "unknown"
            sqlite3_free(message)
            throw IndexError.sqlite(text)
        }
    }

    private func run(_ sql: String, _ bindings: [Binding]) throws {
        try query(sql, bindings) { _ in }
    }

    private func query(_ sql: String, _ bindings: [Binding] = [], row: (OpaquePointer) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw IndexError.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, binding) in bindings.enumerated() {
            let index = Int32(offset + 1)
            switch binding {
            case .text(let value): sqlite3_bind_text(statement, index, value, -1, transient)
            case .int(let value): sqlite3_bind_int64(statement, index, Int64(value))
            case .double(let value): sqlite3_bind_double(statement, index, value)
            case .blob(let value): _ = value.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), transient) }
            case .null: sqlite3_bind_null(statement, index)
            }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: row(statement)
            case SQLITE_DONE: return
            default: throw IndexError.sqlite(String(cString: sqlite3_errmsg(db)))
            }
        }
    }
}

private func text(_ row: OpaquePointer, _ column: Int32) -> String {
    sqlite3_column_text(row, column).map { String(cString: $0) } ?? ""
}
