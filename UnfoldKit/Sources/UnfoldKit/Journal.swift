import Foundation
import Observation
import SwiftData

/// The journal's single source of truth: creates entries, runs transcription,
/// summaries and organizing in the background, and recovers work that was interrupted.
///
/// Order of safety: audio is written to disk first, the entry is saved
/// before any processing starts, and every processing step can be re-run.
@Observable
public final class Journal {
    public let container: ModelContainer
    public var context: ModelContext { container.mainContext }
    public let audio: AudioStore
    private let transcriber: any Transcribing
    private let extractor: any PassageExtracting
    private let summarizer: any Summarizing

    /// Recordings shorter than this are treated as accidental taps.
    public static let minimumDuration: TimeInterval = 1
    /// Automatic attempts before an entry waits for a manual Retry.
    public static let maxAutomaticAttempts = 3

    public private(set) var isProcessing = false
    /// Hooks for the app to keep running briefly in the background while work is in progress.
    public var onProcessingStarted: (() -> Void)?
    public var onProcessingFinished: (() -> Void)?

    /// Theme names offered to the model so it reuses them.
    static let existingThemeLimit = 30

    public init(
        container: ModelContainer, audio: AudioStore, transcriber: any Transcribing,
        extractor: any PassageExtracting, summarizer: any Summarizing
    ) {
        self.container = container
        self.audio = audio
        self.transcriber = transcriber
        self.extractor = extractor
        self.summarizer = summarizer
    }

    // MARK: Recording lifecycle

    /// Creates the entry before recording starts, so a crash mid-recording
    /// still leaves a record that recovery can find.
    public func beginEntry(at date: Date = .now) throws -> Entry {
        let entry = Entry(createdAt: date, audioFileName: audio.newFileName(), status: .recording)
        context.insert(entry)
        try context.save()
        return entry
    }

    /// Marks a finished recording as saved. Returns false if it was too short
    /// to keep and was removed.
    @discardableResult
    public func finishEntry(_ entry: Entry, duration: TimeInterval) throws -> Bool {
        guard duration >= Self.minimumDuration, audio.fileExists(entry.audioFileName) else {
            try delete(entry)
            return false
        }
        entry.duration = duration
        entry.status = .saved
        try context.save()
        return true
    }

    /// Removes an entry and its audio.
    public func delete(_ entry: Entry) throws {
        audio.delete(entry.audioFileName)
        context.delete(entry)
        try context.save()
    }

    /// Manual retry after automatic attempts ran out.
    public func retry(_ entry: Entry) async {
        guard entry.status == .failed else { return }
        entry.transcriptionAttempts = 0
        entry.failureReason = nil
        entry.status = .saved
        try? context.save()
        await processPending()
    }

    /// Manual retry of organizing after automatic attempts ran out.
    public func retryAnalysis(_ entry: Entry) async {
        guard entry.analysisStatus == .failed else { return }
        entry.analysisAttempts = 0
        entry.analysisFailureReason = nil
        entry.analysisStatus = .pending
        try? context.save()
        await processPending()
    }

    /// Manual retry of the summary after automatic attempts ran out.
    public func retrySummary(_ entry: Entry) async {
        guard entry.summaryStatus == .failed else { return }
        entry.summaryAttempts = 0
        entry.summaryFailureReason = nil
        entry.summaryStatus = .pending
        try? context.save()
        await processPending()
    }

    /// Re-runs the speech model on a transcribed entry's saved audio to add
    /// word timings. The transcript is replaced only when the new one is ready.
    /// Also the manual retry when an earlier re-transcription failed.
    public func retranscribe(_ entry: Entry) async {
        guard entry.status == .transcribed, entry.retranscription != .running else { return }
        entry.retranscription = .requested
        entry.retranscriptionAttempts = 0
        entry.retranscriptionFailureReason = nil
        try? context.save()
        await processPending()
    }

    /// Whether any entry is waiting for the on-device model to become available.
    public var hasEntriesWaitingForModel: Bool {
        let waiting = AnalysisStatus.waitingForModel.rawValue
        let waitingSummary = SummaryStatus.waitingForModel.rawValue
        let count = try? context.fetchCount(FetchDescriptor<Entry>(predicate: #Predicate {
            $0.analysisStatusRaw == waiting || $0.summaryStatusRaw == waitingSummary
        }))
        return (count ?? 0) > 0
    }

    // MARK: Recovery

    /// Run once at launch, before any new recording starts. Puts every entry
    /// left mid-way by a crash or force-quit back into a state that can continue.
    public func recoverInterruptedWork() throws {
        for entry in try entries(withStatus: .recording) {
            if let duration = audio.playableDuration(of: entry.audioFileName),
               duration >= Self.minimumDuration {
                entry.duration = duration
                entry.status = .saved
            } else {
                entry.status = .interrupted
                entry.failureReason = "The app closed while recording and this audio couldn't be recovered."
            }
        }
        for entry in try entries(withStatus: .transcribing) {
            // Count the interrupted attempt so a file that crashes the
            // transcriber can't loop forever.
            entry.transcriptionAttempts += 1
            if entry.transcriptionAttempts >= Self.maxAutomaticAttempts {
                entry.status = .failed
                entry.failureReason = "Transcription was interrupted several times. Tap Retry to try again."
            } else {
                entry.status = .saved
            }
        }
        let running = RetranscriptionStatus.running.rawValue
        for entry in try context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.retranscriptionRaw == running })) {
            entry.retranscriptionAttempts += 1
            if entry.retranscriptionAttempts >= Self.maxAutomaticAttempts {
                entry.retranscription = .failed
                entry.retranscriptionFailureReason = "Re-transcribing was interrupted several times."
            } else {
                entry.retranscription = .requested
            }
        }
        for entry in try entries(withAnalysisStatus: .analyzing) {
            entry.analysisAttempts += 1
            if entry.analysisAttempts >= Self.maxAutomaticAttempts {
                entry.analysisStatus = .failed
                entry.analysisFailureReason = "Organizing was interrupted several times. Tap Retry to try again."
            } else {
                entry.analysisStatus = .pending
            }
        }
        // Prompts or rules changed since these were organized: organize them
        // again. Old results stay visible until the new ones replace them.
        let current = extractor.analysisVersion
        let analyzed = AnalysisStatus.analyzed.rawValue
        let outdated = try context.fetch(FetchDescriptor<Entry>(
            predicate: #Predicate { $0.analysisStatusRaw == analyzed && $0.analysisVersion < current }
        ))
        for entry in outdated {
            entry.analysisAttempts = 0
            entry.analysisStatus = .pending
        }
        let summarizing = SummaryStatus.summarizing.rawValue
        for entry in try context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.summaryStatusRaw == summarizing })) {
            entry.summaryAttempts += 1
            if entry.summaryAttempts >= Self.maxAutomaticAttempts {
                entry.summaryStatus = .failed
                entry.summaryFailureReason = "Summarizing was interrupted several times. Tap Retry to try again."
            } else {
                entry.summaryStatus = .pending
            }
        }
        // Same for summaries; the old one stays visible until replaced.
        let currentSummary = summarizer.summaryVersion
        let summarized = SummaryStatus.summarized.rawValue
        let outdatedSummaries = try context.fetch(FetchDescriptor<Entry>(
            predicate: #Predicate { $0.summaryStatusRaw == summarized && $0.summaryVersion < currentSummary }
        ))
        for entry in outdatedSummaries {
            entry.summaryAttempts = 0
            entry.summaryStatus = .pending
        }
        try context.save()

        let referenced = Set(try context.fetch(FetchDescriptor<Entry>()).map(\.audioFileName))
        audio.removeOrphans(keeping: referenced)
    }

    // MARK: Processing

    /// Transcribes, then re-transcribes on request, then summarizes, then
    /// organizes every waiting entry, oldest first. Transcription goes first so
    /// a new recording isn't stuck behind a backlog, and summaries before
    /// organizing because one is a single quick request. Safe to call often;
    /// only one pass runs at a time.
    public func processPending() async {
        guard !isProcessing else { return }
        isProcessing = true
        onProcessingStarted?()
        defer {
            isProcessing = false
            onProcessingFinished?()
        }

        var transcribedThisPass = Set<UUID>()
        var summarizedThisPass = Set<UUID>()
        var analyzedThisPass = Set<UUID>()
        // Each model step stops for this pass when the model is unavailable or
        // busy, without holding up the other: neither depends on the other.
        var summariesPaused = false
        var analysisPaused = false
        while true {
            if let entry = nextWaitingEntry(excluding: transcribedThisPass) {
                transcribedThisPass.insert(entry.id)
                await transcribe(entry)
            } else if let entry = nextEntryToRetranscribe(excluding: transcribedThisPass) {
                transcribedThisPass.insert(entry.id)
                await retranscribeNow(entry)
            } else if !summariesPaused, let entry = nextEntryToSummarize(excluding: summarizedThisPass) {
                summarizedThisPass.insert(entry.id)
                summariesPaused = !(await summarize(entry))
            } else if !analysisPaused, let entry = nextEntryToAnalyze(excluding: analyzedThisPass) {
                analyzedThisPass.insert(entry.id)
                analysisPaused = !(await analyze(entry))
            } else {
                break
            }
        }
    }

    private func transcribe(_ entry: Entry) async {
        entry.status = .transcribing
        try? context.save()
        do {
            let result = try await transcriber.transcribe(fileURL: audio.url(for: entry.audioFileName))
            entry.replaceTranscript(with: result)
            entry.failureReason = nil
            entry.status = .transcribed
        } catch {
            entry.transcriptionAttempts += 1
            entry.failureReason = error.localizedDescription
            entry.status = .failed
        }
        try? context.save()
    }

    /// The entry stays transcribed throughout, so its current text and
    /// organizing stay visible. Text, timings and the reset of organizing
    /// are saved together, so a crash leaves either the old or the new transcript.
    private func retranscribeNow(_ entry: Entry) async {
        entry.retranscription = .running
        try? context.save()
        do {
            let result = try await transcriber.transcribe(fileURL: audio.url(for: entry.audioFileName))
            guard !entry.isDeleted, entry.modelContext != nil else { return }
            entry.replaceTranscript(with: result)
            entry.retranscription = nil
            entry.retranscriptionAttempts = 0
            entry.retranscriptionFailureReason = nil
        } catch {
            guard !entry.isDeleted, entry.modelContext != nil else { return }
            entry.retranscriptionAttempts += 1
            entry.retranscriptionFailureReason = error.localizedDescription
            entry.retranscription = .failed
        }
        try? context.save()
    }

    /// Summarizes one entry. Returns false when summaries should stop for this
    /// pass because the model is unavailable or busy; the entry then waits,
    /// without using up an attempt.
    private func summarize(_ entry: Entry) async -> Bool {
        if case .unavailable(let reason) = summarizer.availability() {
            markSummariesWaitingForModel(reason)
            return false
        }
        guard let transcript = entry.transcript else { return true }

        entry.summaryStatus = .summarizing
        try? context.save()
        do {
            let result = try await EntrySummarizer(summarizer: summarizer).summarize(transcript)
            // The entry may have been deleted or re-transcribed meanwhile.
            guard !entry.isDeleted, entry.modelContext != nil, entry.transcript == transcript else { return true }
            entry.summary = result.text
            entry.summaryIsPartial = result.isPartial
            entry.summaryStats = result.stats
            entry.summaryVersion = summarizer.summaryVersion
            entry.summaryFailureReason = nil
            entry.summaryStatus = .summarized
            try? context.save()
            return true
        } catch {
            guard !entry.isDeleted, entry.modelContext != nil else { return true }
            var keepGoing = true
            switch error {
            case ExtractionError.modelUnavailable(let reason):
                entry.summaryStatus = .waitingForModel
                entry.summaryFailureReason = reason
                keepGoing = false
            case ExtractionError.busy:
                entry.summaryStatus = .pending
                keepGoing = false
            case ExtractionError.declined, SummaryError.nothingFaithful:
                // The model answers the same way each time, so don't retry by itself.
                entry.summaryAttempts = Self.maxAutomaticAttempts
                entry.summaryFailureReason = error is SummaryError
                    ? error.localizedDescription
                    : "Apple's on-device model declined to summarize this entry. Your transcript is unchanged."
                entry.summaryStatus = .failed
            default:
                entry.summaryAttempts += 1
                entry.summaryFailureReason = error.localizedDescription
                entry.summaryStatus = .failed
            }
            try? context.save()
            return keepGoing
        }
    }

    private func markSummariesWaitingForModel(_ reason: String) {
        var excluded = Set<UUID>()
        while let entry = nextEntryToSummarize(excluding: excluded) {
            excluded.insert(entry.id)
            entry.summaryStatus = .waitingForModel
            entry.summaryFailureReason = reason
        }
        try? context.save()
    }

    /// Organizes one entry. Returns false when organizing should stop for this
    /// pass because the model is unavailable or busy; the entry then waits,
    /// without using up an attempt.
    private func analyze(_ entry: Entry) async -> Bool {
        if case .unavailable(let reason) = extractor.availability() {
            markWaitingForModel(reason)
            return false
        }
        guard let transcript = entry.transcript else { return true }

        entry.analysisStatus = .analyzing
        try? context.save()
        let analyzer = EntryAnalyzer(extractor: extractor)
        do {
            let result = try await analyzer.analyze(transcript, existingThemes: existingThemeNames(excluding: entry.id))
            // The entry may have been deleted or re-transcribed meanwhile.
            guard !entry.isDeleted, entry.modelContext != nil, entry.transcript == transcript else { return true }
            entry.passages = result.passages
            entry.themes = result.themes
            entry.declinedSectionCount = result.declinedSections
            entry.analysisVersion = extractor.analysisVersion
            entry.analyzedAt = .now
            entry.analysisFailureReason = nil
            entry.analysisStatus = .analyzed
            try? context.save()
            return true
        } catch let error as ExtractionError {
            guard !entry.isDeleted, entry.modelContext != nil else { return true }
            switch error {
            case .modelUnavailable(let reason):
                entry.analysisStatus = .waitingForModel
                entry.analysisFailureReason = reason
            case .busy:
                entry.analysisStatus = .pending
            case .declined, .sectionTooLong:
                // The analyzer handles these per section; reaching here is unexpected.
                recordAnalysisFailure(entry, error)
            }
            try? context.save()
            return error != .busy && !(error.isModelUnavailable)
        } catch {
            guard !entry.isDeleted, entry.modelContext != nil else { return true }
            recordAnalysisFailure(entry, error)
            try? context.save()
            return true
        }
    }

    private func recordAnalysisFailure(_ entry: Entry, _ error: any Error) {
        entry.analysisAttempts += 1
        entry.analysisFailureReason = error.localizedDescription
        entry.analysisStatus = .failed
    }

    private func markWaitingForModel(_ reason: String) {
        var excluded = Set<UUID>()
        while let entry = nextEntryToAnalyze(excluding: excluded) {
            excluded.insert(entry.id)
            entry.analysisStatus = .waitingForModel
            entry.analysisFailureReason = reason
        }
        try? context.save()
    }

    /// The most recently recorded entries with a summary, newest first, for
    /// the on-device check. Only their counts are shown, never their text.
    public func recentSummaryStats(limit: Int = 5) -> [(date: Date, stats: SummaryStats)] {
        let summarized = SummaryStatus.summarized.rawValue
        var descriptor = FetchDescriptor<Entry>(
            predicate: #Predicate { $0.summaryStatusRaw == summarized },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = limit * 2
        let entries = (try? context.fetch(descriptor)) ?? []
        return entries.compactMap { entry in entry.summaryStats.map { (entry.createdAt, $0) } }.prefix(limit).map(\.self)
    }

    /// Themes used so far, most frequent first, so new entries reuse names.
    func existingThemeNames(excluding id: UUID) -> [String] {
        let analyzed = AnalysisStatus.analyzed.rawValue
        let entries = (try? context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.analysisStatusRaw == analyzed }))) ?? []
        var counts: [String: Int] = [:]
        for entry in entries where entry.id != id {
            for theme in entry.themes { counts[theme.name, default: 0] += 1 }
        }
        return counts
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(Self.existingThemeLimit)
            .map(\.key)
    }

    private func nextEntryToAnalyze(excluding tried: Set<UUID>) -> Entry? {
        let transcribed = EntryStatus.transcribed.rawValue
        let pending = AnalysisStatus.pending.rawValue
        let waiting = AnalysisStatus.waitingForModel.rawValue
        let failed = AnalysisStatus.failed.rawValue
        let limit = Self.maxAutomaticAttempts
        let descriptor = FetchDescriptor<Entry>(
            predicate: #Predicate {
                $0.statusRaw == transcribed && (
                    $0.analysisStatusRaw == pending || $0.analysisStatusRaw == waiting
                        || ($0.analysisStatusRaw == failed && $0.analysisAttempts < limit)
                )
            },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        return candidates.first { !tried.contains($0.id) }
    }

    private func nextEntryToSummarize(excluding tried: Set<UUID>) -> Entry? {
        let transcribed = EntryStatus.transcribed.rawValue
        let pending = SummaryStatus.pending.rawValue
        let waiting = SummaryStatus.waitingForModel.rawValue
        let failed = SummaryStatus.failed.rawValue
        let limit = Self.maxAutomaticAttempts
        let descriptor = FetchDescriptor<Entry>(
            predicate: #Predicate {
                $0.statusRaw == transcribed && (
                    $0.summaryStatusRaw == pending || $0.summaryStatusRaw == waiting
                        || ($0.summaryStatusRaw == failed && $0.summaryAttempts < limit)
                )
            },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        return candidates.first { !tried.contains($0.id) }
    }

    private func nextEntryToRetranscribe(excluding tried: Set<UUID>) -> Entry? {
        let transcribed = EntryStatus.transcribed.rawValue
        let requested = RetranscriptionStatus.requested.rawValue
        let failed = RetranscriptionStatus.failed.rawValue
        let limit = Self.maxAutomaticAttempts
        let descriptor = FetchDescriptor<Entry>(
            predicate: #Predicate {
                $0.statusRaw == transcribed && (
                    $0.retranscriptionRaw == requested
                        || ($0.retranscriptionRaw == failed && $0.retranscriptionAttempts < limit)
                )
            },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        return candidates.first { !tried.contains($0.id) }
    }

    private func nextWaitingEntry(excluding tried: Set<UUID>) -> Entry? {
        let saved = EntryStatus.saved.rawValue
        let failed = EntryStatus.failed.rawValue
        let limit = Self.maxAutomaticAttempts
        let descriptor = FetchDescriptor<Entry>(
            predicate: #Predicate {
                $0.statusRaw == saved || ($0.statusRaw == failed && $0.transcriptionAttempts < limit)
            },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let candidates = (try? context.fetch(descriptor)) ?? []
        return candidates.first { !tried.contains($0.id) }
    }

    private func entries(withStatus status: EntryStatus) throws -> [Entry] {
        let raw = status.rawValue
        return try context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.statusRaw == raw }))
    }

    private func entries(withAnalysisStatus status: AnalysisStatus) throws -> [Entry] {
        let raw = status.rawValue
        return try context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.analysisStatusRaw == raw }))
    }
}
