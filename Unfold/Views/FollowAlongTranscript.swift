import SwiftUI
import UIKit
import UnfoldKit

extension Theme {
    /// Behind the word being spoken: sand, apart from the other washes in
    /// both modes. Its text is always deep ink: about 9:1 in light, 6.7:1 in dark.
    static let playbackMark = Color(light: 0xF2D16B, dark: 0xCDB66E)
    static let onPlaybackMark = Color(light: 0x15303A, dark: 0x15303A)
}

/// The transcript of an entry with word timings. During playback the word
/// being spoken is softly marked and kept in view; tapping a word plays from there.
/// Entries without timings show the plain transcript.
struct FollowAlongTranscript: View {
    let transcript: String
    let timeline: WordTimeline
    let player: PlayerController
    let disabled: Bool
    /// A passage to mark and bring into view, when opened from search.
    var highlight: QuoteRange?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Nothing is marked until playback has started.
        let started = player.isPlaying || player.currentTime > 0
        TranscriptTextView(
            transcript: transcript,
            timeline: timeline,
            markedWord: started ? timeline.wordIndex(at: player.currentTime) : nil,
            highlight: highlight,
            isPlaying: player.isPlaying,
            reduceMotion: reduceMotion,
            onSeek: { time in
                guard !disabled else { return }
                player.seek(to: time)
            }
        )
    }
}

/// A UITextView, because SwiftUI's Text can't say where a word is on screen,
/// which keeping it in view and tapping a word both need.
private struct TranscriptTextView: UIViewRepresentable {
    let transcript: String
    let timeline: WordTimeline
    let markedWord: Int?
    let highlight: QuoteRange?
    let isPlaying: Bool
    let reduceMotion: Bool
    let onSeek: (TimeInterval) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.dataDetectorTypes = []
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let coordinator = context.coordinator
        coordinator.timeline = timeline
        coordinator.onSeek = onSeek

        let category = UIContentSizeCategory(context.environment.dynamicTypeSize)
        let content = Coordinator.Content(transcript: transcript, category: category, highlight: highlight)
        if coordinator.content != content {
            coordinator.content = content
            coordinator.base = Self.attributed(transcript, category: category, highlight: highlight)
            view.attributedText = coordinator.base
            coordinator.marked = nil
        }
        // Not during playback: switching back from Summary rebuilds this view,
        // and then the page follows the word being spoken instead.
        if let highlight, !coordinator.revealed, !isPlaying {
            coordinator.revealed = true
            // After SwiftUI has laid the page out, so the passage's position is known.
            Task { @MainActor [weak view] in
                try? await Task.sleep(for: .milliseconds(150))
                if let view { coordinator.reveal(highlight, in: view, animated: !reduceMotion) }
            }
        }

        if isPlaying && !coordinator.wasPlaying { coordinator.followOnNextMark = true }
        coordinator.wasPlaying = isPlaying
        let range = markedWord.flatMap { timeline.words.indices.contains($0) ? timeline.words[$0].range : nil }
        coordinator.mark(range, in: view, animated: !reduceMotion)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let height = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: ceil(height))
    }

    /// Same look as the plain transcript: body text in ink, with the passage
    /// found by search on a soft wash.
    static func attributed(_ transcript: String, category: UIContentSizeCategory, highlight: QuoteRange?) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        let text = NSMutableAttributedString(string: transcript, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category)),
            .foregroundColor: UIColor(Theme.ink),
            .paragraphStyle: paragraph,
        ])
        if let highlight, highlight.location >= 0, highlight.end <= text.length {
            text.addAttribute(.backgroundColor, value: UIColor(Theme.searchMark), range: NSRange(highlight))
        }
        return text
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        struct Content: Equatable {
            var transcript: String
            var category: UIContentSizeCategory
            var highlight: QuoteRange?
        }

        var content: Content?
        var base = NSAttributedString()
        var timeline = WordTimeline([])
        var onSeek: ((TimeInterval) -> Void)?
        var marked: QuoteRange?
        var wasPlaying = false
        /// Set when playback starts, so the mark is brought into view even if
        /// the reader had scrolled elsewhere while paused.
        var followOnNextMark = false
        /// The search passage has been brought into view once.
        var revealed = false
        private let markAttributes: [NSAttributedString.Key: Any] = [
            .backgroundColor: UIColor(Theme.playbackMark),
            .foregroundColor: UIColor(Theme.onPlaybackMark),
        ]

        /// Moves the mark. The page scrolls only while the reader is following:
        /// when the previous word was on screen, or playback just started.
        func mark(_ range: QuoteRange?, in view: UITextView, animated: Bool) {
            guard range != marked else {
                if let range, followOnNextMark { keepInView(range, in: view, animated: animated) }
                return
            }
            let wasFollowing = marked.map { isOnScreen($0, in: view) } ?? false
            let storage = view.textStorage
            storage.beginEditing()
            if let old = marked {
                // Put back the text color the mark covered.
                for key in markAttributes.keys {
                    storage.removeAttribute(key, range: NSRange(old))
                    base.enumerateAttribute(key, in: NSRange(old)) { value, subrange, _ in
                        if let value { storage.addAttribute(key, value: value, range: subrange) }
                    }
                }
            }
            if let range { storage.addAttributes(markAttributes, range: NSRange(range)) }
            storage.endEditing()
            marked = range

            guard let range, wasFollowing || followOnNextMark else { return }
            keepInView(range, in: view, animated: animated)
        }

        /// Scrolls the page so the passage sits about a third of the way down.
        func reveal(_ range: QuoteRange, in view: UITextView, animated: Bool) {
            keepInView(range, in: view, animated: animated)
        }

        private func keepInView(_ range: QuoteRange, in view: UITextView, animated: Bool) {
            followOnNextMark = false
            guard let scrollView = enclosingScrollView(of: view), !scrollView.isTracking, !scrollView.isDecelerating,
                  let rect = rect(of: range, in: view) else { return }
            let word = view.convert(rect, to: scrollView)
            let inset = scrollView.adjustedContentInset
            let visible = scrollView.bounds.inset(by: inset)
            guard !visible.insetBy(dx: 0, dy: min(60, visible.height / 6)).contains(word) else { return }
            // Put the word about a third of the way down, where the eye rests.
            let lowest = -inset.top
            let highest = max(lowest, scrollView.contentSize.height + inset.bottom - scrollView.bounds.height)
            let y = min(max(word.minY - visible.height * 0.3 - inset.top, lowest), highest)
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: animated)
        }

        private func isOnScreen(_ range: QuoteRange, in view: UITextView) -> Bool {
            guard let scrollView = enclosingScrollView(of: view), let rect = rect(of: range, in: view) else { return false }
            return scrollView.bounds.inset(by: scrollView.adjustedContentInset).intersects(view.convert(rect, to: scrollView))
        }

        private func rect(of range: QuoteRange, in view: UITextView) -> CGRect? {
            guard let start = view.position(from: view.beginningOfDocument, offset: range.location),
                  let end = view.position(from: start, offset: range.length),
                  let textRange = view.textRange(from: start, to: end) else { return nil }
            let rect = view.firstRect(for: textRange)
            return rect.isNull || rect.isInfinite ? nil : rect
        }

        /// The page's scroll view. The text view is one too, so start above it.
        private func enclosingScrollView(of view: UIView) -> UIScrollView? {
            var current = view.superview
            while let candidate = current {
                if let scrollView = candidate as? UIScrollView { return scrollView }
                current = candidate.superview
            }
            return nil
        }

        // Checked at touch-down: a tap that clears a selection shouldn't also jump the audio.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            (gestureRecognizer.view as? UITextView)?.selectedRange.length == 0
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? UITextView else { return }
            let point = gesture.location(in: view)
            guard let position = view.closestPosition(to: point),
                  let index = timeline.wordIndex(atOffset: view.offset(from: view.beginningOfDocument, to: position)),
                  let rect = rect(of: timeline.words[index].range, in: view),
                  rect.insetBy(dx: -6, dy: -4).contains(point) else { return }
            onSeek?(timeline.words[index].start)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

private extension NSRange {
    init(_ range: QuoteRange) {
        self.init(location: range.location, length: range.length)
    }
}
