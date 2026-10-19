import SwiftUI
import UnfoldKit

/// What the on-device model found in an entry: its state, then the labeled
/// passages grouped by kind, each with its exact quote. No scores, moods or advice.
struct OrganizedSection: View {
    let entry: Entry
    @Environment(Journal.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch entry.analysisStatus {
            case .pending, .analyzing:
                if entry.passages.isEmpty && entry.themes.isEmpty {
                    AnalysisStatusLabel(status: entry.analysisStatus)
                } else {
                    // Being organized again after an update; show the earlier results meanwhile.
                    AnalysisStatusLabel(status: entry.analysisStatus)
                    passages
                }
            case .waitingForModel:
                VStack(alignment: .leading, spacing: 6) {
                    AnalysisStatusLabel(status: entry.analysisStatus)
                    if let reason = entry.analysisFailureReason {
                        Text(reason).font(.callout).foregroundStyle(Theme.secondaryText)
                    }
                }
            case .failed:
                VStack(alignment: .leading, spacing: 12) {
                    AnalysisStatusLabel(status: entry.analysisStatus)
                    if let reason = entry.analysisFailureReason {
                        Text(reason).font(.callout)
                    }
                    Button("Retry Organizing") {
                        Task { await journal.retryAnalysis(entry) }
                    }
                    .buttonStyle(.bordered)
                }
            case .analyzed:
                if entry.passages.isEmpty {
                    Text("Nothing in this entry was labeled.")
                        .font(.callout)
                        .foregroundStyle(Theme.secondaryText)
                }
                passages
                if entry.declinedSectionCount > 0 {
                    Label("Apple's on-device model declined part of this entry, so it may be only partly organized.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var passages: some View {
        ForEach(PassageKind.allCases, id: \.self) { kind in
            let group = entry.passages.filter { $0.kind == kind }
            if !group.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(kind.heading)
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(Theme.secondaryText)
                    ForEach(group) { passage in
                        Text("\u{201C}\(passage.quote)\u{201D}")
                            .font(.system(.callout, design: .serif))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 12)
                            .overlay(alignment: .leading) {
                                Capsule().fill(Theme.highlight).frame(width: 3)
                            }
                    }
                }
            }
        }
    }
}

struct AnalysisStatusLabel: View {
    let status: AnalysisStatus

    var body: some View {
        HStack(spacing: 4) {
            if status.isWorking {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: status.symbol)
            }
            Text(status.label)
        }
        .font(.caption)
        .foregroundStyle(status == .failed ? Theme.recording : Theme.secondaryText)
    }
}

/// Small rounded labels for an entry's themes.
struct ThemeChips: View {
    let themes: [EntryTheme]
    var limit: Int = .max
    var compact = false

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(Array(themes.prefix(limit).enumerated()), id: \.offset) { _, theme in
                Text(theme.name)
                    .font(compact ? .caption2 : .caption)
                    .padding(.horizontal, compact ? 7 : 10)
                    .padding(.vertical, compact ? 3 : 5)
                    .background(Theme.chip, in: Capsule())
                    .foregroundStyle(.primary.opacity(0.8))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Themes: " + themes.prefix(limit).map(\.name).joined(separator: ", "))
    }
}

/// The transcript with labeled quotes softly highlighted.
func highlightedTranscript(_ transcript: String, passages: [Passage]) -> AttributedString {
    var text = AttributedString(transcript)
    for passage in passages {
        guard let range = passage.range.range(in: transcript),
              let lower = AttributedString.Index(range.lowerBound, within: text),
              let upper = AttributedString.Index(range.upperBound, within: text)
        else { continue }
        text[lower..<upper].backgroundColor = Theme.highlight.opacity(0.35)
    }
    return text
}

/// Lays children out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
