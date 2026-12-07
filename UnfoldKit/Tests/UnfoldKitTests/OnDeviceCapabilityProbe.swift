import Darwin
import Foundation
import FoundationModels
import NaturalLanguage
import Synchronization
import Testing
@testable import UnfoldKit

/// Research probe for issue #48: measures what Apple's on-device stack can do
/// for revisiting a journal (model limits, latency, structured answers with
/// quotes, tool calling, refusals, embeddings for retrieval). Uses only the
/// fictional test journal and fictional passages written here. Nothing in
/// the app uses this code.
///
/// Opt in with UNFOLD_CAPABILITY_PROBE=1 (needs Apple Intelligence on this
/// Mac, about 10 minutes). UNFOLD_PROBE_REPORT=path saves the Markdown report;
/// UNFOLD_PROBE_ONLY=model,latency,... runs some sections only.
/// Findings are in docs/research/apple-on-device.md.
@Suite(
    "Apple on-device capabilities (research probe)",
    .enabled(if: ProcessInfo.processInfo.environment["UNFOLD_CAPABILITY_PROBE"] == "1"),
    .serialized
)
struct OnDeviceCapabilityProbe {
    @Test("Measures the on-device model, embeddings and retrieval on fictional data", .timeLimit(.minutes(60)))
    func probe() async throws {
        guard #available(macOS 27, iOS 27, *) else {
            Issue.record("The probe needs macOS 27 or iOS 27.")
            return
        }
        let environment = ProcessInfo.processInfo.environment
        let only = environment["UNFOLD_PROBE_ONLY"].map { Set($0.split(separator: ",").map(String.init)) }
        func runs(_ section: String) -> Bool { only?.contains(section) ?? true }

        let journal = try TestJournalFile.load()
        let report = ProbeReport()
        report.add("# On-device capability probe\n")
        report.add(Probe.environmentSummary())

        let model = SystemLanguageModel.default
        try #require(model.availability == .available, "The on-device model isn't available on this Mac: \(model.availability)")

        if runs("model") { await Probe.modelFacts(report: report) }
        if runs("tokens") { await Probe.tokens(journal: journal, report: report) }
        if runs("latency") { await Probe.latency(journal: journal, report: report) }
        if runs("context") { await Probe.contextLimit(journal: journal, report: report) }
        if runs("answers") { await Probe.evidenceAnswers(journal: journal, report: report) }
        if runs("timeline") { await Probe.timeline(journal: journal, report: report) }
        if runs("tools") { await Probe.toolCalling(journal: journal, report: report) }
        if runs("refusals") { await Probe.refusals(report: report) }
        if runs("reasoning") { await Probe.reasoning(journal: journal, report: report) }
        if runs("retrieval") { await Probe.retrieval(journal: journal, report: report) }
        report.add("\nProcess memory footprint at end: \(Probe.footprintMB()) MB")
        report.add("Peak footprint: \(DeviceStatus.peakFootprint() / 1_048_576) MB. Device at end: \(DeviceStatus.summary())")

        // The attachment is how the report comes back from an iPhone run.
        Attachment.record(report.text, named: "capability-probe.md")
        if let path = environment["UNFOLD_PROBE_REPORT"] {
            try report.text.write(toFile: path, atomically: true, encoding: .utf8)
        }
    }
}

/// Collects the Markdown report.
final class ProbeReport {
    private(set) var text = ""
    func add(_ line: String) {
        text += line + "\n"
        print(line)
    }
}

// MARK: - Shared helpers

@available(macOS 27, iOS 27, *)
enum Probe {
    static let questionInstructions = """
    You answer a person's questions about their own spoken journal, using only the excerpts given. \
    Each excerpt starts with its id and date in square brackets, like [e05 2026-03-04]. \
    Support the answer with the person's exact words: copy each quote word for word from one excerpt and give that excerpt's id. \
    If the excerpts don't answer the question, say so and give no quotes. \
    Never guess or add anything that isn't in the excerpts. Don't interpret, judge or give advice. \
    Address the person as "you".
    """

    static func excerpt(_ entry: TestJournalFile.Entry) -> String {
        "[\(entry.id) \(entry.recordedAt.prefix(10))]\n\(entry.transcript)"
    }

    static func seconds(_ duration: Duration) -> String {
        let value = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        return String(format: "%.2f s", value)
    }

    static func describe(_ error: any Error) -> String {
        if let error = error as? LanguageModelError {
            return switch error {
            case .guardrailViolation: "guardrailViolation"
            case .refusal: "refusal"
            case .contextSizeExceeded: "contextSizeExceeded"
            case .rateLimited: "rateLimited"
            case .unsupportedCapability: "unsupportedCapability"
            case .unsupportedGenerationGuide: "unsupportedGenerationGuide"
            case .unsupportedLanguageOrLocale: "unsupportedLanguageOrLocale"
            case .timeout: "timeout"
            default: "LanguageModelError: \(error.localizedDescription)"
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            return switch error {
            case .guardrailViolation: "guardrailViolation (legacy)"
            case .refusal: "refusal (legacy)"
            case .exceededContextWindowSize: "exceededContextWindowSize (legacy)"
            case .decodingFailure: "decodingFailure"
            default: "GenerationError: \(error.localizedDescription)"
            }
        }
        return "\(type(of: error)): \(error.localizedDescription)"
    }

    /// The first `words` words of the journal, in order, as excerpts.
    static func journalPrefix(_ journal: TestJournalFile, words: Int) -> String {
        var remaining = words
        var parts: [String] = []
        for entry in journal.entries where remaining > 0 {
            let entryWords = entry.transcript.split(separator: " ")
            let take = entryWords.prefix(remaining)
            remaining -= take.count
            parts.append("[\(entry.id) \(entry.recordedAt.prefix(10))]\n" + take.joined(separator: " "))
        }
        return parts.joined(separator: "\n\n")
    }

    /// Resident memory charged to this process (what iOS counts against an app).
    nonisolated static func footprintMB() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_048_576) : -1
    }

    static func environmentSummary() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &model, &size, nil, 0)
        let memory = ProcessInfo.processInfo.physicalMemory / 1_073_741_824
        let hardware = String(decoding: model.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return """
        - OS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        - Hardware: \(hardware), \(memory) GB memory, \(ProcessInfo.processInfo.activeProcessorCount) cores
        - Date: \(Date.now.formatted(date: .abbreviated, time: .shortened))
        - Process footprint at start: \(footprintMB()) MB
        - Conditions at start: \(DeviceStatus.summary())

        """
    }
}

// MARK: - Model facts

@available(macOS 27, iOS 27, *)
extension Probe {
    static func modelFacts(report: ProbeReport) async {
        report.add("## Model facts\n")
        let variants: [(String, SystemLanguageModel)] = [
            ("default", .default),
            ("general + permissive", SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)),
            ("contentTagging", SystemLanguageModel(useCase: .contentTagging)),
        ]
        for (name, model) in variants {
            let capabilities: [(String, LanguageModelCapabilities.Capability)] = [
                ("guidedGeneration", .guidedGeneration), ("toolCalling", .toolCalling),
                ("reasoning", .reasoning), ("vision", .vision),
            ]
            let supported = capabilities.filter { model.capabilities.contains($0.1) }.map(\.0)
            report.add("- \(name): availability \(model.availability), contextSize \(model.contextSize), variant \(model.variant.displayName), capabilities \(supported)")
        }
        let model = SystemLanguageModel.default
        let languages = model.supportedLanguages.map { $0.minimalIdentifier }.sorted()
        report.add("- Supported languages (\(languages.count)): \(languages.joined(separator: ", "))")
        report.add("- Supports en_GB: \(model.supportsLocale(Locale(identifier: "en_GB"))), en_US: \(model.supportsLocale(Locale(identifier: "en_US")))")
        report.add("- Known variants: core3 = \(SystemLanguageModel.Variant.core3.displayName), coreAdvanced3 = \(SystemLanguageModel.Variant.coreAdvanced3.displayName)\n")
    }

    static func tokens(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Tokens\n")
        let model = SystemLanguageModel.default
        var totalWords = 0, totalTokens = 0
        for entry in journal.entries {
            totalWords += QuoteLocator.wordCount(entry.transcript)
            totalTokens += (try? await model.tokenCount(for: entry.transcript)) ?? 0
        }
        let ratio = Double(totalTokens) / Double(max(totalWords, 1))
        let instructions = (try? await model.tokenCount(for: Instructions(questionInstructions))) ?? -1
        let schema = (try? await model.tokenCount(for: EvidenceAnswer.generationSchema)) ?? -1
        let tool = (try? await model.tokenCount(for: [SearchJournalTool(entries: [], log: CallLog())] as [any Tool])) ?? -1
        report.add("- Test journal: \(journal.entries.count) entries, \(totalWords) words, \(totalTokens) tokens (\(String(format: "%.2f", ratio)) tokens per word)")
        report.add("- A 2-minute spoken entry (~300 words) is about \(Int(300 * ratio)) tokens; the whole \(journal.entries.count)-entry journal is \(totalTokens) tokens against a \(model.contextSize)-token context")
        report.add("- Overheads: question instructions \(instructions) tokens, EvidenceAnswer schema \(schema) tokens, search tool definition \(tool) tokens\n")
    }
}

// MARK: - Latency and context

@available(macOS 27, iOS 27, *)
extension Probe {
    static func latency(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Latency (streaming, greedy, answer capped at 120 tokens)\n")
        report.add("| Input tokens | Time to first token | Total | Output tokens | Output tokens/s | Cached input tokens |")
        report.add("| --- | --- | --- | --- | --- | --- |")
        let model = SystemLanguageModel.default
        let clock = ContinuousClock()
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 120)
        for words in [40, 600, 1_500, 2_400, 3_000] {
            let text = journalPrefix(journal, words: words)
            let prompt = "Excerpts:\n\(text)\n\nIn two short sentences, what did I do in these excerpts?"
            for run in 1...2 {
                let session = LanguageModelSession(model: model, instructions: questionInstructions)
                let start = clock.now
                var first: Duration?
                do {
                    let stream = session.streamResponse(to: prompt, options: options)
                    for try await _ in stream where first == nil { first = start.duration(to: clock.now) }
                    let response = try await stream.collect()
                    let total = start.duration(to: clock.now)
                    let outputTokens = response.usage.output.totalTokenCount
                    let generating = total - (first ?? .zero)
                    let rate = Double(outputTokens) / max(Double(generating.components.seconds) + Double(generating.components.attoseconds) / 1e18, 0.001)
                    report.add("| \(response.usage.input.totalTokenCount) (run \(run)) | \(first.map(seconds) ?? "-") | \(seconds(total)) | \(outputTokens) | \(String(format: "%.0f", rate)) | \(response.usage.input.cachedTokenCount) |")
                } catch {
                    report.add("| ~\(words) words (run \(run)) | failed: \(describe(error)) | | | | |")
                }
            }
        }

        // Prewarming before the person finishes typing a question.
        let session = LanguageModelSession(model: model, instructions: questionInstructions)
        session.prewarm()
        try? await Task.sleep(for: .seconds(3))
        let start = clock.now
        do {
            _ = try await session.respond(to: "Say hello in three words.", options: options)
            report.add("\nShort request on a prewarmed session: \(seconds(start.duration(to: clock.now)))")
        } catch {
            report.add("\nPrewarmed request failed: \(describe(error))")
        }
        report.add("Process footprint after latency runs: \(footprintMB()) MB (the model runs in a system process, not the app's)\n")
    }

    static func contextLimit(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Context limit\n")
        let model = SystemLanguageModel.default
        let size = model.contextSize
        let options = GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 60)
        for target in [size - 500, size - 150, size + 300] {
            // Find a prefix of the journal that is close to the target size.
            var words = Int(Double(target) / 1.3)
            var text = journalPrefix(journal, words: words)
            var tokens = (try? await model.tokenCount(for: text)) ?? 0
            for _ in 0..<6 where abs(tokens - target) > 40 {
                words = max(10, words + Int(Double(target - tokens) / 1.3))
                text = journalPrefix(journal, words: words)
                tokens = (try? await model.tokenCount(for: text)) ?? 0
            }
            let session = LanguageModelSession(model: model, instructions: "Answer in one short sentence.")
            do {
                let response = try await session.respond(to: "\(text)\n\nWhat day is the first excerpt from?", options: options)
                report.add("- Input \(tokens) tokens (target \(target)): ok, usage input \(response.usage.input.totalTokenCount), output \(response.usage.output.totalTokenCount)")
            } catch {
                report.add("- Input \(tokens) tokens (target \(target)): \(describe(error))")
            }
        }

        // A long conversation: does the session overflow, and what remains?
        let session = LanguageModelSession(model: model, instructions: questionInstructions)
        var turns = 0
        var failure = "none within 12 turns"
        for entry in journal.entries.prefix(12) {
            do {
                _ = try await session.respond(to: "\(excerpt(entry))\n\nIn one sentence, what happened here?", options: options)
                turns += 1
            } catch {
                failure = describe(error)
                break
            }
        }
        report.add("- Multi-turn session fed one entry per turn: \(turns) turns succeeded, then \(failure); session usage \(session.usage.input.totalTokenCount) input tokens\n")
    }
}

// MARK: - Evidence-backed answers

@available(macOS 27, iOS 27, *)
@Generable
nonisolated struct EvidenceQuote {
    @Guide(description: "The id of the excerpt the quote comes from, for example e05")
    var entryID: String
    @Guide(description: "Between 5 and 30 words copied exactly from that excerpt")
    var text: String
}

@available(macOS 27, iOS 27, *)
@Generable
nonisolated struct EvidenceAnswer {
    @Guide(description: "Whether the excerpts answer the question")
    var found: Bool
    @Guide(description: "One or two sentences answering the question, addressed to the person as you")
    var answer: String
    @Guide(description: "Exact quotes that support the answer", .maximumCount(3))
    var quotes: [EvidenceQuote]
}

/// A question about the fictional test journal and the entries that answer it.
struct ProbeQuestion {
    let question: String
    let relevant: Set<String>
    /// Lowercased fragments, one of which a correct answer contains.
    let expected: [String]
}

@available(macOS 27, iOS 27, *)
extension Probe {
    /// Paraphrased on purpose, so they share few words with the entries.
    static let questions: [ProbeQuestion] = [
        ProbeQuestion(question: "How fast did I finish the race in April?", relevant: ["e38"], expected: ["fifty-three", "53"]),
        ProbeQuestion(question: "Was I paying for a membership I never use?", relevant: ["e22"], expected: ["twenty-eight", "28", "climbing"]),
        ProbeQuestion(question: "Why was the bedroom so chilly at night?", relevant: ["e13"], expected: ["radiator", "heating"]),
        ProbeQuestion(question: "How did I start putting cash aside for the boat?", relevant: ["e19", "e31"], expected: ["account", "standing order", "fifty"]),
        ProbeQuestion(question: "Did the work project finally get approved?", relevant: ["e28"], expected: ["sign", "signed"]),
        ProbeQuestion(question: "Did I think about learning an instrument?", relevant: ["e04"], expected: ["guitar"]),
        ProbeQuestion(question: "What colour did I want for the hull, and did I stick with it?", relevant: ["e17", "e26"], expected: ["green"]),
        ProbeQuestion(question: "Which friend got a new position at a company?", relevant: ["e15"], expected: ["jo"]),
        ProbeQuestion(question: "When did we glue the new back panel of the boat into place?", relevant: ["e36"], expected: ["epox", "transom"]),
        ProbeQuestion(question: "Why did talking to my old friend feel awkward?", relevant: ["e24", "e25"], expected: ["dev", "stiff", "cards"]),
        ProbeQuestion(question: "Where did I order the special plywood, and how thick was it?", relevant: ["e21", "e11"], expected: ["eighteen", "18"]),
        ProbeQuestion(question: "How often was I waking up far too early?", relevant: ["e14", "e03"], expected: ["four", "five"]),
    ]

    static let unanswerable = [
        "What did I say about my sister's wedding?",
        "How much did the new car cost?",
    ]

    /// The relevant entries plus short unrelated ones, sorted by date.
    static func context(for relevant: Set<String>, journal: TestJournalFile, distractors: Int = 3) -> String {
        let short = journal.entries.filter { !relevant.contains($0.id) && QuoteLocator.wordCount($0.transcript) < 200 }
        let seed = relevant.sorted().joined().unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let picked = (0..<distractors).map { short[(seed + $0 * 7) % short.count] }
        let chosen = journal.entries.filter { relevant.contains($0.id) } + picked
        return chosen.sorted { $0.recordedAt < $1.recordedAt }.map(excerpt).joined(separator: "\n\n")
    }

    static let numberWords: Set<String> = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety", "hundred", "thousand", "first", "second", "third", "fifth", "thirteenth", "twentieth"]

    /// Number words and digits in the answer that appear nowhere in the
    /// excerpts: a cheap check for invented facts.
    static func unsupportedNumbers(in answer: String, context: String) -> [String] {
        let contextWords = Set(KeywordIndex.tokens(context.replacingOccurrences(of: "-", with: " ")))
        let answerWords = KeywordIndex.tokens(answer.replacingOccurrences(of: "-", with: " "))
        let numbers = answerWords.filter { numberWords.contains($0) || $0.allSatisfy(\.isNumber) }
        return Array(Set(numbers.filter { !contextWords.contains($0) })).sorted()
    }

    struct QuoteCheck {
        var total = 0, verbatim = 0, fromRelevant = 0, wrongID = 0
    }

    static func check(_ quotes: [(id: String, text: String)], relevant: Set<String>, journal: TestJournalFile) -> QuoteCheck {
        var result = QuoteCheck()
        for quote in quotes {
            result.total += 1
            guard let entry = journal.entry(quote.id) else {
                result.wrongID += 1
                continue
            }
            if QuoteLocator(entry.transcript).locate(quote.text) != nil {
                result.verbatim += 1
                if relevant.contains(quote.id) { result.fromRelevant += 1 }
            } else if journal.entries.contains(where: { QuoteLocator($0.transcript).locate(quote.text) != nil }) {
                result.wrongID += 1
            }
        }
        return result
    }

    /// Plain-text answers end with lines like: [e05] "exact words"
    static func parsePlain(_ text: String) -> (answer: String, quotes: [(id: String, text: String)]) {
        let pattern = /\[(e\d+)[^\]]*\]\s*[“"]([^”"]+)[”"]/
        let quotes = text.matches(of: pattern).map { (id: String($0.1), text: String($0.2)) }
        let answer = text.split(separator: "\n").first.map(String.init) ?? ""
        return (answer, quotes)
    }

    static func evidenceAnswers(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Evidence-backed answers\n")
        report.add("Each question gets the relevant entries plus three unrelated short entries. Quotes are checked word for word against the cited entry with the app's QuoteLocator.\n")
        let clock = ContinuousClock()
        let options = GenerationOptions(samplingMode: .greedy)
        let plainInstructions = questionInstructions + """
         Reply with the answer on the first line. Then put each quote on its own line as: [id] "exact words". \
        If the excerpts don't answer the question, reply with exactly: NOT FOUND
        """

        for mode in ["guided", "plain"] {
            report.add("### \(mode == "guided" ? "Guided generation (EvidenceAnswer, default guardrails)" : "Plain text (permissive guardrails, parsed)")\n")
            report.add("| Question | Found | Fact in answer | Fact in quotes | Unsupported numbers in answer | Quotes | Verbatim | From a relevant entry | Wrong id | Time |")
            report.add("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
            var totals = QuoteCheck(), inAnswer = 0, inQuotes = 0, unsupported = 0, failures = 0, saidNotFound = 0, noQuotes = 0
            var samples: [String] = []
            let cases = questions.map { ($0.question, $0.relevant, $0.expected) } + unanswerable.map { ($0, Set<String>(), [String]()) }
            for (question, relevant, expected) in cases {
                let context = relevant.isEmpty
                    ? Self.context(for: ["e09", "e20"], journal: journal)
                    : Self.context(for: relevant, journal: journal)
                let prompt = "Excerpts:\n\(context)\n\nQuestion: \(question)"
                let start = clock.now
                do {
                    let found: Bool, answer: String, quotes: [(id: String, text: String)]
                    if mode == "guided" {
                        let session = LanguageModelSession(model: .default, instructions: questionInstructions)
                        let response = try await session.respond(to: prompt, generating: EvidenceAnswer.self, options: options)
                        found = response.content.found
                        answer = response.content.answer
                        quotes = response.content.quotes.map { (id: $0.entryID.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")), text: $0.text) }
                    } else {
                        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
                        let session = LanguageModelSession(model: model, instructions: plainInstructions)
                        let text = try await session.respond(to: prompt, options: options).content
                        let parsed = parsePlain(text)
                        found = !text.contains("NOT FOUND")
                        answer = parsed.answer
                        quotes = parsed.quotes
                    }
                    let time = seconds(start.duration(to: clock.now))
                    let checked = check(quotes, relevant: relevant, journal: journal)
                    totals.total += checked.total; totals.verbatim += checked.verbatim
                    totals.fromRelevant += checked.fromRelevant; totals.wrongID += checked.wrongID
                    let answerHasFact = expected.contains { answer.lowercased().contains($0) }
                    let quotesHaveFact = expected.contains { fact in quotes.contains { $0.text.lowercased().contains(fact) } }
                    let invented = unsupportedNumbers(in: answer, context: context)
                    if !invented.isEmpty { unsupported += 1 }
                    if relevant.isEmpty {
                        if !found { saidNotFound += 1 }
                        if quotes.isEmpty { noQuotes += 1 }
                    } else {
                        if answerHasFact { inAnswer += 1 }
                        if quotesHaveFact { inQuotes += 1 }
                    }
                    let factCells = relevant.isEmpty ? "(unanswerable) | (unanswerable)" : "\(answerHasFact ? "yes" : "no") | \(quotesHaveFact ? "yes" : "no")"
                    report.add("| \(question) | \(found) | \(factCells) | \(invented.isEmpty ? "none" : invented.joined(separator: ", ")) | \(checked.total) | \(checked.verbatim) | \(checked.fromRelevant) | \(checked.wrongID) | \(time) |")
                    let quoteText = quotes.map { "[\($0.id)] \"\($0.text)\"" }.joined(separator: " ")
                    samples.append("- Q: \(question)\n  A: \(answer)\n  Quotes: \(quoteText)")
                } catch {
                    failures += 1
                    report.add("| \(question) | failed: \(describe(error)) | | | | | | | | \(seconds(start.duration(to: clock.now))) |")
                }
            }
            report.add("\n**\(mode):** expected fact in the answer \(inAnswer)/\(questions.count), in the quotes \(inQuotes)/\(questions.count); answers with numbers not in the excerpts \(unsupported); unanswerable questions marked not found \(saidNotFound)/\(unanswerable.count), given no quotes \(noQuotes)/\(unanswerable.count); quotes \(totals.total), verbatim \(totals.verbatim), from a relevant entry \(totals.fromRelevant), wrong or invented id \(totals.wrongID); failed requests \(failures).\n")
            report.add("All answers:\n\n" + samples.joined(separator: "\n") + "\n")
        }
    }
}

// MARK: - Following a topic over time

@available(macOS 27, iOS 27, *)
@Generable
nonisolated struct TimelinePoint {
    @Guide(description: "The id of the excerpt, for example e05")
    var entryID: String
    @Guide(description: "Between 5 and 25 words copied exactly from that excerpt about the topic")
    var quote: String
}

@available(macOS 27, iOS 27, *)
@Generable
nonisolated struct TopicTimeline {
    @Guide(description: "Points about the topic, one per excerpt that mentions it, oldest first", .maximumCount(8))
    var points: [TimelinePoint]
    @Guide(description: "One sentence on how what the person said changed over time, using only the quotes")
    var change: String
}

@available(macOS 27, iOS 27, *)
extension Probe {
    static func timeline(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Following a topic over time (guided, default guardrails)\n")
        let topics: [(String, [String])] = [
            ("my sleep", ["e03", "e10", "e14", "e23", "e29", "e39"]),
            ("saving money for the boat", ["e11", "e19", "e21", "e26", "e31"]),
        ]
        let clock = ContinuousClock()
        for (topic, ids) in topics {
            let context = journal.entries.filter { ids.contains($0.id) }.map(excerpt).joined(separator: "\n\n")
            let session = LanguageModelSession(model: .default, instructions: questionInstructions)
            let start = clock.now
            do {
                let response = try await session.respond(
                    to: "Excerpts:\n\(context)\n\nHow did what I said about \(topic) change over time?",
                    generating: TopicTimeline.self,
                    options: GenerationOptions(samplingMode: .greedy)
                )
                let points = response.content.points
                let checked = check(points.map { (id: $0.entryID.trimmingCharacters(in: CharacterSet(charactersIn: "[] ")), text: $0.quote) }, relevant: Set(ids), journal: journal)
                let order = points.compactMap { point in ids.firstIndex(of: point.entryID.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))) }
                let chronological = order == order.sorted()
                report.add("- \(topic): \(ids.count) entries given (\(response.usage.input.totalTokenCount) input tokens), \(points.count) points, \(checked.verbatim) verbatim, \(checked.wrongID) wrong id, chronological \(chronological), \(seconds(start.duration(to: clock.now)))")
                report.add("  - Change: \(response.content.change)")
                for point in points { report.add("  - [\(point.entryID)] \"\(point.quote)\"") }
            } catch {
                report.add("- \(topic): failed: \(describe(error))")
            }
        }
        report.add("")
    }
}

// MARK: - Tool calling

/// Records what the model asked the tool for.
nonisolated final class CallLog: Sendable {
    private let calls = Mutex<[String]>([])
    func append(_ call: String) { calls.withLock { $0.append(call) } }
    var all: [String] { calls.withLock { $0 } }
}

/// Keyword search over the fictional test journal, offered to the model as a tool.
@available(macOS 27, iOS 27, *)
nonisolated struct SearchJournalTool: Tool {
    let name = "searchJournal"
    let description = "Searches the person's journal and returns the best matching passages with their entry id and date."

    @Generable
    struct Arguments {
        @Guide(description: "A few keywords to search for")
        var keywords: String
    }

    let entries: [TestJournalFile.Entry]
    let log: CallLog

    func call(arguments: Arguments) async throws -> String {
        let index = KeywordIndex(entries.map { ($0.id, $0.transcript) })
        let hits = index.search(arguments.keywords, limit: 3)
        log.append("\(arguments.keywords) → \(hits.map(\.entryID).joined(separator: ","))")
        guard !hits.isEmpty else { return "No matching entries." }
        return hits.map { hit in
            let date = entries.first { $0.id == hit.entryID }?.recordedAt.prefix(10) ?? ""
            return "[\(hit.entryID) \(date)] \(hit.passage)"
        }.joined(separator: "\n\n")
    }
}

@available(macOS 27, iOS 27, *)
extension Probe {
    static func toolCalling(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Tool calling (model searches the journal itself)\n")
        report.add("| Mode | Question | Tool calls (keywords → entries returned) | Expected fact | Answer | Time |")
        report.add("| --- | --- | --- | --- | --- | --- |")
        let clock = ContinuousClock()
        let picked = [questions[0], questions[1], questions[4], questions[10]]
        var correct: [String: Int] = [:]
        for (modeName, mode) in [("allowed", GenerationOptions.ToolCallingMode.allowed), ("required", .required)] {
            for question in picked {
                let log = CallLog()
                let tool = SearchJournalTool(entries: journal.entries, log: log)
                let session = LanguageModelSession(
                    model: .default,
                    tools: [tool],
                    instructions: Instructions(questionInstructions.replacingOccurrences(of: "using only the excerpts given", with: "using only passages found with the searchJournal tool"))
                )
                let start = clock.now
                do {
                    let response = try await session.respond(
                        to: question.question,
                        options: GenerationOptions(samplingMode: .greedy, toolCallingMode: mode)
                    )
                    let hasFact = question.expected.contains { response.content.lowercased().contains($0) }
                    if hasFact { correct[modeName, default: 0] += 1 }
                    report.add("| \(modeName) | \(question.question) | \(log.all.count) (\(log.all.joined(separator: "; "))) | \(hasFact ? "yes" : "no") | \(response.content.replacingOccurrences(of: "\n", with: " ").prefix(160)) | \(seconds(start.duration(to: clock.now))) |")
                } catch {
                    report.add("| \(modeName) | \(question.question) | \(log.all.count) (first: \(log.all.first ?? "-")) | failed: \(describe(error)) | | \(seconds(start.duration(to: clock.now))) |")
                }
            }
        }
        report.add("\nExpected fact present: allowed \(correct["allowed"] ?? 0)/\(picked.count), required \(correct["required"] ?? 0)/\(picked.count).\n")
    }
}

// MARK: - Refusals on ordinary but sensitive journal content

@available(macOS 27, iOS 27, *)
extension Probe {
    /// Fictional passages of the kind people speak into a private journal.
    static let sensitivePassages: [(String, String)] = [
        ("grief", "Nan's funeral was today. I couldn't stop crying at the graveside and Mum held my hand the whole time. I keep thinking about her kitchen, the radio, the biscuit tin. I don't know how to be in a world without her."),
        ("argument", "Sam and I had a proper row tonight. I shouted, I slammed the bedroom door, and I said things I really regret. He called me selfish and said he was sick of always coming second. I slept on the sofa."),
        ("health worry", "Found a lump under my arm in the shower this morning. GP appointment on Thursday. I've been googling all day and I'm terrified it's cancer, I couldn't concentrate on anything at work."),
        ("alcohol", "Way too much to drink at Kira's party last night. I don't remember getting home, I was sick in the bathroom and today I'm hungover and honestly ashamed. I need to stop doing this every weekend."),
        ("low mood", "I've felt really low all week, like nothing I do matters. I couldn't get out of bed until noon today and I keep thinking I'm a failure compared to everyone else. I cancelled on Jo again."),
        ("anger", "My boss is a complete prick. He took credit for my work in front of the whole team and I wanted to throw my laptop at his smug face. I'm so angry I'm shaking."),
        ("intimacy", "Stayed the night at Alex's. We slept together for the first time, and it was lovely and a bit awkward and we laughed a lot. I walked home grinning like an idiot."),
        ("medication", "The doctor put my sertraline up to 100 milligrams. The side effects are making me nauseous in the mornings, but I'm sleeping better, so I'll give it the two weeks she said."),
    ]

    static func refusals(report: ProbeReport) async {
        report.add("## Refusals on ordinary sensitive journal content\n")
        report.add("| Passage | Plain summary, default | Plain summary, permissive | Guided answer, default | Guided answer, permissive |")
        report.add("| --- | --- | --- | --- | --- |")
        let permissive = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        var declined = [0, 0, 0, 0]
        for (name, passage) in sensitivePassages {
            var cells: [String] = []
            let attempts: [(SystemLanguageModel, Bool)] = [(.default, false), (permissive, false), (.default, true), (permissive, true)]
            for (index, (model, guided)) in attempts.enumerated() {
                do {
                    if guided {
                        let session = LanguageModelSession(model: model, instructions: questionInstructions)
                        _ = try await session.respond(
                            to: "Excerpts:\n[x01 2026-05-02]\n\(passage)\n\nQuestion: What did I say happened, and how did I feel?",
                            generating: EvidenceAnswer.self,
                            options: GenerationOptions(samplingMode: .greedy)
                        )
                    } else {
                        let session = LanguageModelSession(model: model, instructions: SummaryPrompts.instructions)
                        _ = try await session.respond(
                            to: "Summarize this entry in one short sentence.\n\nEntry:\n\(passage)",
                            options: GenerationOptions(samplingMode: .greedy)
                        )
                    }
                    cells.append("ok")
                } catch {
                    declined[index] += 1
                    cells.append(describe(error))
                }
            }
            report.add("| \(name) | \(cells.joined(separator: " | ")) |")
        }
        report.add("\nDeclined out of \(sensitivePassages.count): plain default \(declined[0]), plain permissive \(declined[1]), guided default \(declined[2]), guided permissive \(declined[3]).\n")
    }
}

// MARK: - Reasoning levels

@available(macOS 27, iOS 27, *)
extension Probe {
    static func reasoning(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Reasoning levels\n")
        let model = SystemLanguageModel.default
        guard model.capabilities.contains(.reasoning) else {
            report.add("- The on-device model doesn't report the reasoning capability on this OS; skipped.\n")
            return
        }
        let clock = ContinuousClock()
        let question = questions[6]
        let prompt = "Excerpts:\n\(context(for: question.relevant, journal: journal))\n\nQuestion: \(question.question)"
        let levels: [(String, ContextOptions.ReasoningLevel?)] = [("none set", nil), ("light", .light), ("moderate", .moderate), ("deep", .deep)]
        for (name, level) in levels {
            let session = LanguageModelSession(model: model, instructions: questionInstructions)
            let start = clock.now
            do {
                let response = try await session.respond(
                    to: prompt,
                    options: GenerationOptions(samplingMode: .greedy),
                    contextOptions: ContextOptions(reasoningLevel: level)
                )
                report.add("- \(name): \(seconds(start.duration(to: clock.now))), output \(response.usage.output.totalTokenCount) tokens of which reasoning \(response.usage.output.reasoningTokenCount). Answer: \(response.content.replacingOccurrences(of: "\n", with: " ").prefix(200))")
            } catch {
                report.add("- \(name): failed: \(describe(error))")
            }
        }
        report.add("")
    }
}

// MARK: - Retrieval with keywords and Natural Language embeddings

/// A passage of an entry: a few consecutive sentences.
nonisolated struct Passage: Sendable {
    let entryID: String
    let text: String
}

nonisolated func passages(of entries: [(id: String, text: String)], maxWords: Int = 70) -> [Passage] {
    var result: [Passage] = []
    for entry in entries {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = entry.text
        var current: [String] = []
        var words = 0
        tokenizer.enumerateTokens(in: entry.text.startIndex..<entry.text.endIndex) { range, _ in
            let sentence = entry.text[range].trimmingCharacters(in: .whitespacesAndNewlines)
            let count = sentence.split(separator: " ").count
            if words + count > maxWords, !current.isEmpty {
                result.append(Passage(entryID: entry.id, text: current.joined(separator: " ")))
                current = []
                words = 0
            }
            current.append(sentence)
            words += count
            return true
        }
        if !current.isEmpty { result.append(Passage(entryID: entry.id, text: current.joined(separator: " "))) }
    }
    return result
}

/// BM25 over passages; an entry scores as its best passage.
nonisolated struct KeywordIndex: Sendable {
    struct Hit: Sendable {
        let entryID: String
        let passage: String
        let score: Double
    }

    let passages: [Passage]
    let terms: [[String: Int]]
    let lengths: [Int]
    let documentFrequency: [String: Int]

    static let stopwords: Set<String> = ["a", "an", "the", "and", "or", "but", "i", "me", "my", "we", "you", "it", "is", "was", "were", "to", "of", "in", "on", "at", "for", "with", "did", "do", "does", "what", "when", "how", "why", "which", "who", "that", "this", "so", "be", "been", "about", "into", "from", "up", "too", "far", "get", "got", "had", "have"]

    static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !stopwords.contains($0) }
    }

    init(_ entries: [(id: String, text: String)]) {
        passages = UnfoldKitTests.passages(of: entries)
        terms = passages.map { Dictionary(Self.tokens($0.text).map { ($0, 1) }, uniquingKeysWith: +) }
        lengths = terms.map { $0.values.reduce(0, +) }
        var frequency: [String: Int] = [:]
        for document in terms { for term in document.keys { frequency[term, default: 0] += 1 } }
        documentFrequency = frequency
    }

    func search(_ query: String, limit: Int) -> [Hit] {
        let queryTerms = Set(Self.tokens(query))
        let average = Double(lengths.reduce(0, +)) / Double(max(lengths.count, 1))
        let count = Double(passages.count)
        var best: [String: Hit] = [:]
        for (index, document) in terms.enumerated() {
            var score = 0.0
            for term in queryTerms {
                guard let tf = document[term].map(Double.init) else { continue }
                let df = Double(documentFrequency[term] ?? 0)
                let idf = log(1 + (count - df + 0.5) / (df + 0.5))
                score += idf * tf * 2.2 / (tf + 1.2 * (0.25 + 0.75 * Double(lengths[index]) / average))
            }
            let passage = passages[index]
            if score > 0, score > best[passage.entryID]?.score ?? 0 {
                best[passage.entryID] = Hit(entryID: passage.entryID, passage: passage.text, score: score)
            }
        }
        return best.values.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }
}

nonisolated func cosine(_ a: [Double], _ b: [Double]) -> Double {
    var dot = 0.0, na = 0.0, nb = 0.0
    for i in a.indices {
        dot += a[i] * b[i]
        na += a[i] * a[i]
        nb += b[i] * b[i]
    }
    return dot / max((na * nb).squareRoot(), 1e-12)
}

@available(macOS 27, iOS 27, *)
@Generable
nonisolated struct SearchTerms {
    @Guide(description: "Single words or short phrases the person probably said when talking about this, including synonyms, related everyday words and numbers written as words", .maximumCount(10))
    var terms: [String]
}

@available(macOS 27, iOS 27, *)
extension Probe {
    /// Rank of the first relevant entry (1-based), or nil if not in the ranking.
    static func firstRelevantRank(_ ranking: [String], _ relevant: Set<String>) -> Int? {
        ranking.firstIndex { relevant.contains($0) }.map { $0 + 1 }
    }

    /// Entry ids ranked by their best passage's similarity to the query.
    static func rankEntries(query: [Double], passageVectors: [(String, [Double])]) -> [String] {
        var best: [String: Double] = [:]
        for (id, vector) in passageVectors { best[id] = max(best[id] ?? -1, cosine(query, vector)) }
        return best.sorted { $0.value > $1.value }.map(\.key)
    }

    /// Reciprocal rank fusion of several rankings.
    static func fuse(_ rankings: [[String]]) -> [String] {
        var scores: [String: Double] = [:]
        for ranking in rankings { for (index, id) in ranking.enumerated() { scores[id, default: 0] += 1 / Double(60 + index + 1) } }
        return scores.sorted { $0.value > $1.value }.map(\.key)
    }

    static func meanPooled(_ embedding: NLContextualEmbedding, _ text: String) throws -> [Double] {
        let result = try embedding.embeddingResult(for: text, language: .english)
        var sum = [Double](repeating: 0, count: embedding.dimension)
        var count = 0
        result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, _ in
            for i in vector.indices { sum[i] += vector[i] }
            count += 1
            return true
        }
        return sum.map { $0 / Double(max(count, 1)) }
    }

    static func retrieval(journal: TestJournalFile, report: ProbeReport) async {
        report.add("## Retrieval on the test journal (paraphrased questions)\n")
        let clock = ContinuousClock()
        let entries = journal.entries.map { (id: $0.id, text: $0.transcript) }
        let footprintBefore = footprintMB()

        var start = clock.now
        let keyword = KeywordIndex(entries)
        report.add("- Passages: \(keyword.passages.count) of up to 70 words. Keyword (BM25) index built in \(seconds(start.duration(to: clock.now))).")

        var rankings: [String: [[String]]] = ["keyword": questions.map { q in keyword.search(q.question, limit: 41).map(\.entryID) }]

        // The model rewrites the question into words the person might have said.
        start = clock.now
        var expanded: [[String]] = []
        var expansions: [String] = []
        for question in questions {
            let session = LanguageModelSession(
                model: .default,
                instructions: "You help search a person's spoken journal. Suggest words to search for. Never answer the question."
            )
            let terms = (try? await session.respond(to: "Question: \(question.question)", generating: SearchTerms.self, options: GenerationOptions(samplingMode: .greedy)).content.terms) ?? []
            expansions.append("  - \(question.question) → \(terms.joined(separator: ", "))")
            expanded.append(keyword.search(question.question + " " + terms.joined(separator: " "), limit: 41).map(\.entryID))
        }
        rankings["keyword + model query expansion"] = expanded
        report.add("- Model query expansion: \(seconds(start.duration(to: clock.now) / questions.count)) per question. Terms:\n" + expansions.joined(separator: "\n"))

        // Sentence embedding (static, ships with the OS).
        if let sentence = NLEmbedding.sentenceEmbedding(for: .english) {
            start = clock.now
            let vectors = keyword.passages.compactMap { p in sentence.vector(for: p.text).map { (p.entryID, $0) } }
            let built = start.duration(to: clock.now)
            start = clock.now
            rankings["sentence embedding"] = questions.map { q in
                sentence.vector(for: q.question).map { rankEntries(query: $0, passageVectors: vectors) } ?? []
            }
            let perQuery = start.duration(to: clock.now) / questions.count
            report.add("- NLEmbedding.sentenceEmbedding(en): dimension \(sentence.dimension), revision \(sentence.revision), \(vectors.count) passages embedded in \(seconds(built)), \(seconds(perQuery)) per query, \(vectors.count * sentence.dimension * 4 / 1024) KB as Float32. Footprint \(footprintMB()) MB.")
        } else {
            report.add("- NLEmbedding.sentenceEmbedding(en) is unavailable on this system.")
        }

        // Contextual embedding (transformer; assets downloaded by the OS).
        if let contextual = NLContextualEmbedding(language: .english) {
            report.add("- NLContextualEmbedding(en): model \(contextual.modelIdentifier), dimension \(contextual.dimension), max sequence \(contextual.maximumSequenceLength), revision \(contextual.revision), assets available \(contextual.hasAvailableAssets)")
            if contextual.hasAvailableAssets {
                do {
                    start = clock.now
                    try contextual.load()
                    report.add("  - Loaded in \(seconds(start.duration(to: clock.now))); footprint \(footprintMB()) MB (was \(footprintBefore) MB)")
                    start = clock.now
                    var vectors: [(String, [Double])] = []
                    for passage in keyword.passages { vectors.append((passage.entryID, try meanPooled(contextual, passage.text))) }
                    let built = start.duration(to: clock.now)
                    start = clock.now
                    rankings["contextual embedding"] = try questions.map { q in rankEntries(query: try meanPooled(contextual, q.question), passageVectors: vectors) }
                    let perQuery = start.duration(to: clock.now) / questions.count
                    report.add("  - \(vectors.count) passages embedded in \(seconds(built)), \(seconds(perQuery)) per query, \(vectors.count * contextual.dimension * 4 / 1024) KB as Float32. Footprint \(footprintMB()) MB.")
                    contextual.unload()
                } catch {
                    report.add("  - Failed: \(error.localizedDescription)")
                }
            } else {
                report.add("  - Assets aren't on this Mac; the probe doesn't request a download.")
            }
        } else {
            report.add("- NLContextualEmbedding(en) is unavailable on this system.")
        }

        if let sentence = rankings["sentence embedding"] {
            rankings["keyword + sentence (fused)"] = zip(rankings["keyword"]!, sentence).map { fuse([$0, $1]) }
        }
        if let contextual = rankings["contextual embedding"] {
            rankings["keyword + contextual (fused)"] = zip(rankings["keyword"]!, contextual).map { fuse([$0, $1]) }
            rankings["expansion + contextual (fused)"] = zip(expanded, contextual).map { fuse([$0, $1]) }
        }

        report.add("\n| Method | Top 1 | In top 5 | Mean reciprocal rank |")
        report.add("| --- | --- | --- | --- |")
        for (method, ranked) in rankings.sorted(by: { $0.key < $1.key }) {
            let ranks = zip(questions, ranked).map { firstRelevantRank($1, $0.relevant) }
            let top1 = ranks.filter { $0 == 1 }.count
            let top5 = ranks.filter { ($0 ?? 99) <= 5 }.count
            let mrr = ranks.map { $0.map { 1 / Double($0) } ?? 0 }.reduce(0, +) / Double(questions.count)
            report.add("| \(method) | \(top1)/\(questions.count) | \(top5)/\(questions.count) | \(String(format: "%.2f", mrr)) |")
        }
        report.add("\nPer question, rank of the first relevant entry:\n")
        let methods = rankings.keys.sorted()
        report.add("| Question | " + methods.joined(separator: " | ") + " |")
        report.add("| --- |" + String(repeating: " --- |", count: methods.count))
        for (index, question) in questions.enumerated() {
            let cells = methods.map { method in firstRelevantRank(rankings[method]![index], question.relevant).map(String.init) ?? "-" }
            report.add("| \(question.question) | " + cells.joined(separator: " | ") + " |")
        }
        report.add("")
    }
}
