import SwiftData
import SwiftUI
import UnfoldKit

extension Theme {
    /// Behind words that match the search: a soft peach, with ink text in both modes.
    static let searchMark = Color(light: 0xFBDDD2, dark: 0x5C3B31)
}

/// Opens an entry at a passage found by search.
struct PassageDestination: Hashable {
    let entryID: UUID
    let start: TimeInterval?
    let range: QuoteRange
}

/// One search field over the whole journal. Results are the person's own
/// passages, each playable from its moment. Searches aren't saved, and
/// nothing here uses generative AI.
struct ExploreView: View {
    @Environment(ExploreSearch.self) private var search
    @Environment(Journal.self) private var journal
    @Environment(RecordingController.self) private var recording
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    // "transcribed" is EntryStatus.transcribed's stored value.
    @Query(filter: #Predicate<Entry> { $0.statusRaw == "transcribed" }, sort: \Entry.createdAt)
    private var transcribed: [Entry]

    /// The search field's text; the field itself belongs to the tab view.
    let query: String
    @State private var scope = SearchScope.allTime
    @State private var results: SearchResults?
    @State private var failed = false
    @State private var choosingScope = false
    @State private var player = PlayerController()
    @State private var playingID: UUID?
    /// Why the last play chip couldn't play (the recording couldn't be opened).
    @State private var playError: String?
    @State private var path: [PassageDestination] = []

    private var question: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The index may not hold every entry yet, so an empty result says so.
    private var isPreparing: Bool {
        switch search.indexState {
        case .notStarted, .preparing: true
        case .ready, .unavailable: false
        }
    }

    /// Search can run: there are entries and the index isn't broken.
    private var canSearch: Bool { !transcribed.isEmpty && search.indexState != .unavailable }

    private var preparedStep: Int {
        if case .preparing(let done, _) = search.indexState { done / 250 } else { -1 }
    }

    /// What a new search depends on; any change cancels the search in progress.
    private struct SearchKey: Equatable {
        let question: String
        let scope: SearchScope
        let indexReady: Bool
        /// While the index is being built, searches again as more entries become ready.
        let preparedStep: Int
        let meaningReady: Bool
        let entries: Int
    }

    var body: some View {
        NavigationStack(path: $path) {
            content
                .background(Theme.background)
                .navigationTitle("Explore")
                .navigationDestination(for: PassageDestination.self) { destination in
                    if let entry = transcribed.first(where: { $0.id == destination.entryID }) {
                        EntryDetailView(entry: entry, startAt: destination.start, highlight: destination.range)
                    }
                }
        }
        .task(id: SearchKey(question: question, scope: scope, indexReady: search.indexState == .ready, preparedStep: preparedStep,
                            meaningReady: search.meaning == .ready, entries: transcribed.count)) {
            await runSearch()
        }
        .task(id: canSearch) {
            // Ask iOS for Apple's language files when the person opens Explore with something to
            // search, not before, on a screen that says so. The journal's language is the one Unfold transcribes in.
            guard canSearch else { return }
            let locale = await SpeechAnalyzerTranscriber.supportedLocale() ?? .current
            await search.prepareMeaning(language: ExploreSearch.language(for: locale))
        }
        .sheet(isPresented: $choosingScope) {
            ScopeSheet(scope: $scope, dates: transcribed.map(\.createdAt))
        }
        .onChange(of: path) { player.stop() }
        .onChange(of: recording.isActive) { if recording.isActive { playingID = nil } }
        .onDisappear { player.stop() }
    }

    @ViewBuilder
    private var content: some View {
        if transcribed.isEmpty {
            ContentUnavailableView(
                "Nothing to search yet",
                systemImage: "magnifyingglass",
                description: Text("Once a recording is transcribed, you can search its words here.")
            )
        } else if search.indexState == .unavailable {
            ContentUnavailableView(
                "Search isn't available",
                systemImage: "exclamationmark.magnifyingglass",
                description: Text("Unfold couldn't prepare search on this iPhone. Your entries are safe, and search tries again the next time you open Unfold.")
            )
        } else if question.isEmpty {
            ScrollView {
                VStack(spacing: 20) {
                    preparingNote
                    EmptySearchView()
                    meaningNote
                }
                .padding(20)
            }
        } else {
            resultsList
        }
    }

    private var resultsList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                header
                preparingNote
                if let results, results.question == question, results.results.isEmpty {
                    NoResultsView(question: question, scope: scope, isPreparing: isPreparing) { scope = .allTime }
                } else if failed {
                    Label("Search didn't work this time. Try again.", systemImage: "exclamationmark.circle")
                        .font(.callout)
                        .foregroundStyle(Theme.attention)
                }
                if let playError {
                    Label(playError, systemImage: "speaker.slash")
                        .font(.callout)
                        .foregroundStyle(Theme.secondaryText)
                }
                ForEach(results?.results ?? []) { result in
                    ResultRow(
                        result: result,
                        isPlaying: playingID == result.entryID && player.isPlaying,
                        playTime: playingID == result.entryID ? player.currentTime : nil,
                        playDisabled: recording.isActive,
                        onPlay: { play(result) },
                        onOpen: { path.append(PassageDestination(entryID: result.entryID, start: result.audioStart, range: result.range)) }
                    )
                }
                meaningNote
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    /// The scope chip, the count, and the periods the question moved up.
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Side by side, or one above the other at the largest text sizes.
            let chips = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            chips {
                Button {
                    choosingScope = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                        Text(scope.title())
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.surface, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Searching \(scope.title())")
                .accessibilityHint("Choose which dates to search")

                if let results, results.question == question, !results.results.isEmpty {
                    Text(countLabel(results.results.count))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.surface, in: Capsule())
                }
            }
            if let periods = results?.namedPeriods, !periods.isEmpty, results?.question == question {
                Label("Showing \(ListFormatter.localizedString(byJoining: periods)) first", systemImage: "arrow.up")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityHint("Dates in your search move matches from then up. Nothing else is hidden.")
            }
        }
        .padding(.top, 4)
    }

    private func countLabel(_ count: Int) -> String {
        if count >= ExploreSearch.resultLimit { return "\(count) best passages" }
        return count == 1 ? "1 passage" : "\(count) passages"
    }

    @ViewBuilder
    private var preparingNote: some View {
        if case .preparing(let done, let total) = search.indexState {
            VStack(alignment: .leading, spacing: 8) {
                Label("Preparing search: \(done) of \(total) entries", systemImage: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("Search works on what's ready so far. This runs only while Unfold is open.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText)
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                    .tint(Theme.accent)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var meaningNote: some View {
        if let note = meaningText {
            Label(note, systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var meaningText: String? {
        switch search.meaning {
        case .notChecked, .ready: nil
        case .downloading: "Matching your words for now. iOS is downloading Apple's language files for searching by meaning."
        case .wordsOnly(.assetsUnavailable): "Matching your words only. iOS couldn't download Apple's language files for searching by meaning yet; Unfold asks again next time you open Explore."
        case .wordsOnly(.language): "Matching your words only. Searching by meaning isn't available in this language."
        case .wordsOnly(.failed): "Matching your words only. Searching by meaning couldn't start on this iPhone."
        }
    }

    // MARK: Searching

    /// Words and dates first, at once; then, once typing pauses, the same
    /// results reordered by meaning. A new keystroke cancels both.
    private func runSearch() async {
        let question = question
        guard !question.isEmpty else {
            results = nil
            failed = false
            return
        }
        do {
            let quick = try await search.search(question, scope: scope, reranked: false)
            results = quick
            failed = false
            guard search.meaning == .ready, !quick.results.isEmpty else { return }
            try await Task.sleep(for: .milliseconds(350))
            let reranked = try await search.search(question, scope: scope, reranked: true)
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { results = reranked }
        } catch is CancellationError {
            // A newer search replaced this one.
        } catch {
            // Don't leave an earlier question's passages under the failure message.
            results = nil
            failed = true
        }
    }

    // MARK: Playing

    private func play(_ result: SearchResult) {
        if playingID == result.entryID, player.loadError == nil {
            player.togglePlay()
            return
        }
        player.stop()
        playError = nil
        guard let entry = transcribed.first(where: { $0.id == result.entryID }) else { return }
        player.load(journal.audio.url(for: entry.audioFileName), createdAt: entry.createdAt)
        if let error = player.loadError {
            playingID = nil
            playError = error
            return
        }
        player.seek(to: result.audioStart ?? 0)
        player.play()
        playingID = result.entryID
    }
}

/// Before anything is typed: what search does and what stays private.
private struct EmptySearchView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
            Text("Search your entries")
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text("Type a word, a name or a place, or ask about a time, like “the garden last spring”.")
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Label {
                Text("Search runs on this iPhone, and searches aren't saved. To also search by meaning, iOS may download Apple's language files once, as it does for transcription. Unfold itself sends nothing.")
            } icon: {
                Image(systemName: "lock")
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondaryText)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}

/// Says what was searched, never that something isn't in the journal.
private struct NoResultsView: View {
    let question: String
    let scope: SearchScope
    let isPreparing: Bool
    let searchAllTime: () -> Void

    private var message: String {
        if isPreparing {
            return "Searched the entries prepared so far for “\(question)”. The rest are searched as soon as they're ready."
        }
        return scope.isAllTime
            ? "Searched all time for “\(question)”. You may have said it in other words."
            : "Searched \(scope.title()) for “\(question)”. You may have said it in other words, or at another time."
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 36))
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
            Text("No passages matched")
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.callout)
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            if !scope.isAllTime {
                Button("Search All Time", action: searchAllTime)
                    .buttonStyle(.bordered)
                    .tint(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

/// One passage: its date, a play control that starts at the passage, and
/// the words with the matching ones marked. Tapping opens the entry there.
private struct ResultRow: View {
    let result: SearchResult
    let isPlaying: Bool
    /// Where playback is, when this entry is the one loaded.
    let playTime: TimeInterval?
    let playDisabled: Bool
    let onPlay: () -> Void
    let onOpen: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var start: TimeInterval { result.audioStart ?? 0 }
    private var date: String { result.recordedAt.formatted(.dateTime.day().month(.abbreviated).year()) }
    private var time: String { result.recordedAt.formatted(.dateTime.hour().minute()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            let header = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            header {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(date)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text("\(time) · \(result.duration.clockString)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Button(action: onPlay) {
                    HStack(spacing: 4) {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.caption)
                        Text((playTime ?? start).clockString)
                            .font(.subheadline.monospacedDigit())
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.wash, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(playDisabled)
                .accessibilityLabel(playLabel)
            }
            Text(highlighted)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22))
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(result.recordedAt.formatted(date: .long, time: .shortened)). \(result.text)")
        .accessibilityHint("Opens the entry at this passage.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onOpen)
        .accessibilityAction(named: playLabel) { if !playDisabled { onPlay() } }
    }

    private var playLabel: String {
        isPlaying ? "Pause" : "Play from \(start.clockString)"
    }

    /// The passage with the words that match the question marked by color and weight.
    private var highlighted: AttributedString {
        let text = result.text
        var output = AttributedString(result.range.location > 0 ? "…" : "")
        var cursor = text.startIndex
        for range in result.matches.sorted(by: { $0.lowerBound < $1.lowerBound }) where range.lowerBound >= cursor {
            output += AttributedString(String(text[cursor..<range.lowerBound]))
            var match = AttributedString(String(text[range]))
            match.backgroundColor = Theme.searchMark
            match.inlinePresentationIntent = .stronglyEmphasized
            output += match
            cursor = range.upperBound
        }
        output += AttributedString(String(text[cursor...]))
        return output
    }
}

/// "Search in": a filter only the person sets.
private struct ScopeSheet: View {
    @Binding var scope: SearchScope
    let dates: [Date]
    @Environment(\.dismiss) private var dismiss
    @State private var from = Calendar.current.date(byAdding: .month, value: -3, to: .now) ?? .now
    @State private var to = Date.now

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(SearchScope.choices(for: dates), id: \.self) { choice in
                        Button {
                            scope = choice
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(choice.title())
                                        .foregroundStyle(Theme.ink)
                                    Text(subtitle(choice))
                                        .font(.footnote)
                                        .foregroundStyle(Theme.secondaryText)
                                }
                                Spacer()
                                if choice == scope {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(choice == scope ? .isSelected : [])
                        .listRowBackground(Theme.surface)
                    }
                } footer: {
                    Text("Only you set this. Dates you type in a search, like “last spring”, move matches from then up instead, and hide nothing.")
                }

                Section("Choose dates") {
                    DatePicker("From", selection: $from, displayedComponents: .date)
                        .listRowBackground(Theme.surface)
                    DatePicker("To", selection: $to, displayedComponents: .date)
                        .listRowBackground(Theme.surface)
                    Button("Search These Dates") {
                        scope = .dates(from: from, to: to)
                        dismiss()
                    }
                    .listRowBackground(Theme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Search in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if case .dates(let start, let end) = scope {
                from = start
                to = end
            }
        }
    }

    private func subtitle(_ choice: SearchScope) -> String {
        let count = choice.count(of: dates)
        let entries = count == 1 ? "1 entry" : "\(count) entries"
        guard choice.isAllTime, let first = dates.min(), let last = dates.max() else { return entries }
        let format = Date.FormatStyle.dateTime.month(.abbreviated).year()
        return "\(entries), \(first.formatted(format)) to \(last.formatted(format))"
    }
}
