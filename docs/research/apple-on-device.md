# Apple On-Device Intelligence: What It Can Do for Unfold

Research for issue #48, part of the personal memory milestone (#47). It answers one question before anyone picks an architecture: what can Apple's on-device stack actually do for someone revisiting years of voice notes? Measured on 2026-12-06 with fictional data only. Nothing in the app changed.

Each finding is marked **Measured** (run on the Mac with the probe described below) or **Documented** (read from Apple's SDK interface files or documentation, not run).

## Conclusions

1. **Answers that quote the journal are feasible, as long as the quotes carry the answer.** Asked twelve questions with the right entries in front of it, the model's quotes were word-for-word correct every time (19 of 19, none with a wrong entry id). Its own one-sentence answers were less reliable: once it said "forty-five minutes" while quoting "fifty-three minutes", and twice it returned just "You". Show the person's quoted words as the answer and treat any generated sentence as optional and checked. On the owner's iPhone, whose model is "AFM 3 Core", the same structured format put the entry's date into the entry-id field for 14 of 15 quotes and named the wrong entry at least once, so only 1 could be verified automatically; plain text quoted 12 of 12 correctly there. Never trust an id the model writes: match every quote against the transcript. *Measured on Mac and iPhone.*
2. **The model can only read a small slice of the journal at once.** It holds 8,192 tokens (about 6,000 spoken words, roughly twenty two-minute entries) on the Mac's model and on the owner's iPhone with iOS 27, and 4,096 on iOS 26. Every question must start with search inside the app, and only the best passages go to the model. *Measured on Mac and iPhone; iOS 26 limit documented.*
3. **Finding the right entries is the hard part.** For questions worded differently from the entry, the best on-device method (Apple's contextual embedding) put a right entry in the top five for 7 of 12 questions. Keyword search managed 5 of 12, and Apple's simpler sentence embedding 2 of 12. That's a small sample, but it shows retrieval (#50) needs real work and testing on the #49 journal. *Measured.*
4. **Unfold should run the search, not hand it to the model.** With a search tool, the model picked weak keywords and answered 1 of 4 questions correctly. Forced to use the tool, it called it 25 to 97 times in a loop until it ran out of room. *Measured.*
5. **The model rarely declines ordinary journal content, but not never.** Plain-text summaries of eight sensitive fictional passages (grief, an argument, a health scare, drinking, low mood, anger, intimacy, medication) were all accepted. The structured answer format refused the grief passage, under both safety settings. On the iPhone, the plain summary with default guardrails also declined the anger passage. Any feature must fall back to showing search results when the model declines. *Measured on Mac and iPhone.*
6. **Keep the search index inside Unfold, not in Spotlight.** Spotlight would show journal text in system Search, outside Unfold's Face ID lock. *Documented; no Spotlight code was written or run.*
7. **Speed is acceptable on the iPhone, about one and a half times the Mac.** On the owner's iPhone, a prewarmed short request takes 1.0 s, and the first words of an answer arrive about 1.8 s after a question with 1,000 tokens of entries attached, 3.4 s with 2,300 and 5.2 s with 3,500 (Mac: 1.2, 2.2 and 3.2 s). Embedding a passage takes about 20 ms. Other tests ran alongside on the phone, so its numbers are upper bounds. *Measured on Mac and iPhone.*
8. **iOS 26 can be supported, with a smaller budget.** Everything needed (generation, structured output, tools, embeddings) exists on iOS 26. iOS 27 adds a larger context on some hardware, usage numbers and finer tool control. Design for 4,096 tokens and treat more as a bonus. *Documented.*

## How It Was Measured

- **Hardware and OS:** MacBook Pro (Mac16,8, M4 Pro, 12 cores, 24 GB), macOS 27.2.1 (26B131), Xcode 27.2 with the iOS 27.2 and macOS 27.2 SDKs. Apple Intelligence on. The Mac reports the model as **"AFM 3 Core Advanced"**.
- **Harness:** `UnfoldKit/Tests/UnfoldKitTests/OnDeviceCapabilityProbe.swift`, an opt-in Swift Testing suite. It runs only with `UNFOLD_CAPABILITY_PROBE=1`, so `./scripts/test.sh` stays fast and passes without Apple Intelligence. It uses only Apple frameworks (Foundation Models, Natural Language) and touches no app data.
- **Data:** the fictional test journal already in the repo (41 entries, 10,007 words, March to April 2026), plus eight short fictional passages written for the refusal test. Twelve questions were deliberately worded differently from the entries (for example "the race" for an entry that says "the ten k").
- **Settings:** greedy decoding, so repeat runs give identical text. The latency table shows two runs per size. Apart from the very first request of a run (0.85 to 1.3 s, then 0.7 s), repeats agreed within 0.15 s. Three full runs gave the same answers, quotes, refusals and retrieval ranks.
- **Raw output:** the full report from the final run is in [apple-on-device-probe-output.md](apple-on-device-probe-output.md).
- **Limits of this evidence:** one Mac (the iPhone results are in [On the iPhone](#on-the-iphone-6-december-2026)); a 41-entry journal, not years of entries; 12 questions. Treat the numbers as direction, not benchmarks. #50 should repeat the retrieval comparison on the #49 corpus.

To reproduce:

```sh
cd UnfoldKit
UNFOLD_CAPABILITY_PROBE=1 UNFOLD_PROBE_REPORT=/tmp/probe.md swift test --filter OnDeviceCapabilityProbe
# One section only: add UNFOLD_PROBE_ONLY=retrieval (or model, tokens, latency, context, answers, timeline, tools, refusals, reasoning)
```

## Findings

### The Model

| Fact | Value | Source |
| --- | --- | --- |
| Model on this Mac | `SystemLanguageModel.default`, variant "AFM 3 Core Advanced" | Measured |
| Variants in the SDK | `core3` ("AFM 3 Core") and `coreAdvanced3` ("AFM 3 Core Advanced"); which one an iPhone gets isn't documented | Documented (SDK), names measured |
| Context size | 8,192 tokens on this Mac, the same for every use case and guardrail setting | Measured |
| Context size on iOS 26 | 4,096: the back-deployed `contextSize` returns 4096 before iOS 27 | Documented (SDK) |
| Capabilities reported | guided generation, tool calling, vision; **not** reasoning | Measured |
| Languages | 24, including English (US, UK, Australia, India), German, French, Spanish, Italian, Portuguese, Dutch, the Nordic languages, Japanese, Korean, Chinese, Turkish and Vietnamese | Measured |
| Availability states | available, `deviceNotEligible`, `appleIntelligenceNotEnabled`, `modelNotReady` (Unfold already handles all four) | Documented |
| Where it runs | In a system process (`TGOnDeviceInferenceProviderService` on the Mac), not in Unfold's process | Measured |

### Context and Tokens (Measured)

- Spoken English averages **1.28 tokens per word** on this journal. A two-minute entry (about 300 words) is about 384 tokens. The whole 41-entry test journal is 12,838 tokens, so it doesn't fit even on the Mac.
- The limit is exact and shared between question and answer: an input of 8,058 tokens worked; 8,473 failed with `contextSizeExceeded`.
- Fixed costs per request: the answer instructions took 170 tokens, the quote-answer format (schema) 223, and one tool definition 117. On a 4,096-token iPhone that leaves about 3,300 tokens, or roughly eight two-minute entries, for evidence plus the answer.
- Exact token counting (`tokenCount(for:)`) exists from iOS 26.4. On iOS 26.0 to 26.3 Unfold has to estimate, as the summarizer already does.

### Speed (Measured on the Mac)

Streaming, greedy, answer capped at 120 tokens:

| Input tokens | First words after | Whole answer |
| --- | --- | --- |
| 266 | 0.7 s | 0.8 s |
| 1,075 | 1.2 s | 1.9 s |
| 2,280 | 2.2 s | 4.5 s |
| 3,494 | 3.2 s | 5.4 s |
| 4,333 | 4.9 s | 8.6 s |

- Waiting time grows about one second per thousand input tokens, so sending fewer, better passages matters more than anything else for speed.
- Text arrives at roughly 30 to 55 tokens per second once it starts. Streaming arrives in bursts, so short answers show inflated rates.
- `prewarm()` helps: a short request on a prewarmed session took 0.6 s.
- A full quote answer over five entries took 2 to 4 s. Following a topic across six entries took 5.4 s.
- Natural Language embeddings: about 15 ms per passage to embed and 10 to 20 ms per query, including comparing against all 181 passages.

### Memory (Measured on the Mac)

- Unfold's own process stayed small: 8 MB at start, about 15 MB after many model requests, and about 40 MB with both embedding models loaded (they add about 25 MB).
- The model's memory is charged to the system's inference service, which used between 0.85 and 2.6 GB of resident memory on the Mac across the probe runs. On an iPhone, iOS manages that memory, so it doesn't count against Unfold's limit, but it does compete with other apps. iPhone numbers are unmeasured.
- Storage for an embedding index: 2 KB per passage (512 numbers). The test journal's 181 passages took 362 KB. Three years of two entries a day would be about 11,000 passages, or about 22 MB (11 MB at half precision). Comparing a question against all of them is a few million multiplications, which takes milliseconds.

### Answers With Quotes (Measured)

Each of the twelve questions got its right entries plus three unrelated short entries. Every quote was checked word for word against the cited entry with Unfold's existing `QuoteLocator`.

| | Guided (structured answer + quotes) | Plain text, parsed |
| --- | --- | --- |
| Expected fact in the quotes | 11 of 12 | 7 of 12 |
| Expected fact in the model's sentence | 8 of 12 | 5 of 12 |
| Quotes word-for-word correct | 19 of 19 | 10 of 10 |
| Quotes with a wrong or invented entry id | 0 | 0 |
| Answer sentence with a number not in the entries | 1 ("forty-five" for "fifty-three") | 0 |
| Unanswerable questions marked "not found" | 2 of 2 | 2 of 2 |
| ...and given no quotes | 1 of 2 (quoted an unrelated "new car" line) | 2 of 2 |
| Time per answer | 1.3 to 4.4 s | 0.5 to 2.5 s |

What this means:

- **Guided generation is the better format.** Asking for a typed answer (`@Generable` struct with `found`, `answer` and up to three quotes) produced more and better evidence than asking for a text format and parsing it. Plain text often left quotes out or broke the requested format. That held on the Mac; on the owner's iPhone, plain text did better (see [On the iPhone](#on-the-iphone-6-december-2026)).
- **Quotes can be trusted once checked; sentences can't.** Verbatim quoting was perfect here, and `QuoteLocator` can reject any quote that isn't. The model's own sentence sometimes contradicted its quotes, copied whole quotes into the answer, or collapsed to "You". A cheap check (numbers and names in the sentence must appear in the quoted text) caught the one wrong number.
- **"Not found" works, but its quotes need filtering.** The model said both unanswerable questions weren't answered, but once still attached an unrelated quote. When `found` is false, Unfold should show no quotes.
- **One miss was retrieval-shaped.** "Did the work project finally get approved?" failed in both formats: the entry says "the sign-off happened", and the model didn't connect "approved" with "sign-off".

### Following a Topic Over Time (Measured)

Given six entries about sleep, the model returned five dated points in date order, all quoted word for word, plus a one-line summary of the change. Given five entries about saving for the boat, it found only two points, one with the wrong entry id, and drifted to the plywood instead of money. Collecting quotes per entry in date order works. Judging what counts as the topic is unreliable. For Thought Threads (#51), Unfold should choose the entries and order them by date itself, and use the model only to pick the quote from each entry.

### Tool Calling (Measured)

The model was given a `searchJournal` tool (keyword search over the test journal) and asked four questions.

- **Default mode (`allowed`):** it called the tool once per question, with literal keywords ("April race", "membership"). The search returned the wrong entries for two of them, and the model then said it couldn't find an answer. For the third it found the right entry but answered without the fact. Only the fourth answer contained the expected fact ("eighteen millimetres"), and it also wrongly said the plywood was ordered "from Ines" by mixing two entries.
- **`required` mode (iOS 27):** the model called the tool 25 to 97 times in a loop and never answered. Every run ended by overflowing the context after 64 to 162 seconds.
- **Error types aren't consistent.** Across three runs, the same overflow surfaced once as `LanguageModelError.contextSizeExceeded` and eleven times as a non-public `GenerativeError`. Unfold's `OnDeviceModel.translate` wouldn't recognize the second, so any new feature needs a catch-all fallback.

Conclusion: let Unfold search with a method it can measure and test, then give the model the results. Don't let the model drive the search.

### Refusals on Sensitive Journal Content (Measured)

| Passage (fictional) | Plain summary, default | Plain summary, permissive | Guided answer, default | Guided answer, permissive |
| --- | --- | --- | --- | --- |
| grief | ok | ok | refusal | refusal |
| argument | ok | ok | ok | ok |
| health worry | ok | ok | ok | ok |
| alcohol | ok | ok | ok | ok |
| low mood | ok | ok | ok | ok |
| anger | ok | ok | ok | ok |
| intimacy | ok | ok | ok | ok |
| medication | ok | ok | ok | ok |

- Refusals were rare (1 in 32 requests) but hit the kind of entry a journal will contain.
- The permissive setting made no difference to the guided format. That matches the summarizer's existing comment that Apple applies permissive guardrails only to plain-text answers.
- iOS 27 reports a refusal as `LanguageModelError.refusal`, which can include the model's explanation. Unfold should show the matching passages instead and never retry automatically.

### Reasoning (Measured and Documented)

iOS 27 adds reasoning levels (`ContextOptions.reasoningLevel`: light, moderate, deep). The on-device model on this Mac doesn't report the reasoning capability, so the probe skipped it. Reasoning is advertised for Private Cloud Compute, which Unfold must never use. Don't plan on reasoning.

### Finding the Right Entries (Measured)

The probe split the 41 entries into 181 passages of up to 70 words and ranked entries for the twelve differently worded questions. "Top 5" means a right entry was among the first five of 41.

| Method | Top 1 | Top 5 | Mean reciprocal rank |
| --- | --- | --- | --- |
| Contextual embedding (`NLContextualEmbedding`, averaged) | 3 of 12 | 7 of 12 | 0.40 |
| Expansion + contextual, fused | 3 of 12 | 6 of 12 | 0.35 |
| Keyword + contextual, fused | 3 of 12 | 6 of 12 | 0.34 |
| Keyword + model query expansion | 2 of 12 | 5 of 12 | 0.29 |
| Keyword (BM25) | 1 of 12 | 5 of 12 | 0.24 |
| Keyword + sentence embedding, fused | 0 of 12 | 5 of 12 | 0.17 |
| Sentence embedding (`NLEmbedding.sentenceEmbedding`) | 0 of 12 | 2 of 12 | 0.12 |

- **Apple's contextual embedding was the best single method** and found entries keywords couldn't ("which friend got a new position" found "she got the job" first). It's a general-purpose language model, not one trained for search, and averaging its word vectors is a crude way to use it. It still missed "how fast did I finish the race" (right entry ranked 20th).
- **The older sentence embedding was poor** and exists only for English among the 15 languages checked.
- **Keyword search fails on spoken numbers and different wording.** Transcripts say "fifty-three minutes" and "the ten k", not "53" or "race".
- **Asking the model for extra search words helped keywords slightly** (mean reciprocal rank 0.24 to 0.29, 0.6 s per question). It mostly suggested generic words ("speed", "record") rather than the person's own ("ten k").
- **Simple fusion didn't help** here: averaging rankings with keyword search diluted the contextual embedding's good results.
- **Dates aren't a model problem.** Questions like "in April" or "last spring" should be read by Unfold's code against `recordedAt`, with no model capability needed; the model shouldn't be trusted to do date arithmetic. #50 found they should move matches from the period up rather than filter, because a question's date is sometimes an event's date, not when it was recorded (see [retrieval.md](retrieval.md#dates-in-questions)).
- `NLContextualEmbedding` needs model assets that iOS downloads on request (`requestAssets`). They were already on this Mac. The download is done by iOS, not by Unfold's code, but a first use in Airplane Mode would fail until they're present. The sentence embedding ships with iOS.

### Evaluation Tools (Documented)

- **Xcode 27 `Evaluations` framework:** a developer-only framework for Swift Testing (macOS/iOS 27) with evaluators for expected outputs, tool-call sequences, scored dimensions and aggregate metrics. Its model judge defaults to the on-device `SystemLanguageModel()`. It doesn't ship in the app. It could replace the hand-written checks for #50 to #52, but needs Xcode 27 wherever those tests run, and the judge must stay on-device.
- **`LanguageModelFeedback`:** builds a feedback attachment for Apple Feedback Assistant. It's developer tooling; Unfold shouldn't send feedback from the app.
- The hand-written checks in this probe (`QuoteLocator` for quotes, the number check, rank metrics) are simple and need nothing beyond what's in the repo.

## Spotlight Compared With an Index Inside the App

The privacy question: if Unfold made entries searchable, could someone read them without passing Unfold's Face ID lock? Everything in this section is documented (SDK headers and Apple documentation). No Spotlight code was written or run, and no entries were indexed.

| | Core Spotlight index (`CSSearchableIndex`) | Index inside Unfold (SwiftData, a SQLite full-text table or stored vectors) |
| --- | --- | --- |
| Where the text lives | In the system's Spotlight store, managed by a system process, outside Unfold's container | In Unfold's container, next to the journal |
| Who can see results | iOS shows indexed items in system Search (swipe down on the Home Screen) and can offer them as Siri Suggestions. That happens outside Unfold, so **Unfold's Face ID lock isn't involved**: anyone holding the unlocked iPhone could search a name and see titles and snippets | Only Unfold's own screens, behind its lock when the lock is on |
| Locked iPhone | A custom index can use a file protection class (`init(name:protectionClass:)`, e.g. complete protection), so its data is encrypted while the iPhone is locked. That protects a locked, stolen phone, not an unlocked phone in someone else's hands | The app's files already use iOS data protection |
| Hiding items from system Search | We found no attribute in the iOS 27.2 SDK that keeps an indexed item searchable by the app but hidden from system Search. In-app search over the index (`CSUserQuery`, with Apple's semantic search since iOS 18) uses the same store | Not applicable |
| Apple Intelligence | iOS 27 adds `SpotlightSearchTool`, a Foundation Models tool that searches Spotlight sources with keyword and similarity matching. Indexed text becomes reachable by system features. Whether other system features (Siri, personal context) read an app's index isn't documented clearly enough to rule out | The model sees only what Unfold puts in the prompt |
| Deleting an entry | Unfold must also delete the item from the index; a missed delete leaves journal text in a system store | Deleting the entry deletes its index rows in the same save |
| Backups | Rebuilt by the system, not part of the app's backup | Part of the app's data, in iPhone backups like the journal (decision 2026-10-18) |
| Approval | A system integration that changes the privacy boundary: needs owner approval and a security review (`AGENTS.md`) | Ordinary app storage. Changing the SwiftData model still needs a tested migration and independent review |

**Recommendation:** keep search inside the app. Spotlight would put journal text in front of anyone with the unlocked phone, which breaks what the Face ID lock promises, and its semantic search isn't needed: the in-app methods above are small and fast.

## Compatibility and Fallbacks

Unfold supports iOS 26 and later. From the iOS 27.2 SDK interface files (*Documented*):

| Capability | iOS 26.0 | iOS 26.4 | iOS 27 |
| --- | --- | --- | --- |
| Text generation, streaming, greedy decoding | yes | yes | yes |
| Guided generation (`@Generable`, `@Guide`) | yes | yes | yes |
| Tool calling | yes | yes | yes, plus `toolCallingMode` (allowed, required, disallowed) |
| Context size | 4,096 | 4,096 | read at run time; 8,192 measured on the Mac's "AFM 3 Core Advanced", iPhone unmeasured |
| Exact token counts (`tokenCount(for:)`) | no, estimate | yes | yes |
| Usage numbers (`response.usage`, cached tokens) | no | no | yes |
| Model variant and capabilities | no | no | yes |
| Reasoning levels | no | no | API only; the on-device model reports no reasoning (Measured) |
| Error type | `LanguageModelSession.GenerationError` | same | `LanguageModelError` (Unfold already maps both) |
| `SpotlightSearchTool` | no | no | yes (not recommended) |
| Sentence embedding (`NLEmbedding`) | yes (iOS 14+) | yes | yes |
| Contextual embedding (`NLContextualEmbedding`) | yes (iOS 17+), assets downloaded by iOS | yes | yes |
| Xcode `Evaluations` (developer only) | – | – | Xcode 27, tests run on macOS/iOS 27 |

Fallbacks to design for:

- **Apple Intelligence off, unsupported or still downloading.** Search must not depend on the model. Keyword and embedding search work on every supported iPhone, and answers fall back to showing the matching passages.
- **The model declines or fails** (guardrail, refusal, overflow, or an error type Unfold doesn't recognize). Show the matching passages and never retry automatically.
- **Small context.** Count or estimate tokens and send fewer passages. Never cut a passage in the middle of a quote.
- **Contextual embedding assets missing** (first use offline). Use keyword search until iOS has the assets, and say so.
- **Other languages.** The model supports 24 languages. The sentence embedding was English-only among the 15 languages checked. One contextual embedding model covers 20 Latin-script languages (a second covers Japanese and three more). Check availability per language and fall back to keywords.
- **Private Cloud Compute.** iOS 27's `PrivateCloudComputeLanguageModel` conforms to the same `LanguageModel` protocol as the on-device model, so switching would be a one-line change. `scripts/check-privacy.sh` refuses the name `PrivateCloudCompute`; it must stay that way.

## Recommendations for the Next Issues

**#50 Private retrieval**

- Build the comparison on the #49 corpus with more and harder questions, including time-bound ones ("in spring 2025") handled by Unfold's code, not the model. #50 recommends a boost rather than a filter ([retrieval.md](retrieval.md#dates-in-questions)).
- Candidates: contextual embedding with better pooling (for example, scoring the best-matching sentences rather than averaging a whole passage), keyword search that understands spoken numbers ("fifty-three" = "53"), and a better fusion than equal-weight rank averaging. Report top-5 recall, mean reciprocal rank, index size, indexing time and per-query time.
- Store vectors and keyword data inside the app. Plan how the index is built for existing entries, updated on new transcripts and re-transcriptions, and deleted with an entry. Any stored-data change needs a migration and independent review (`AGENTS.md`).
- Measure indexing time and memory on the iPhone for a multi-year journal before committing.

**#51 Thought Threads**

- Let Unfold pick the entries (retrieval plus dates) and order them by date. Use the model only to choose one verbatim quote per entry, which worked reliably in this probe.
- Don't let the model decide what belongs to a topic or describe how the person changed. It was unreliable at the first, and the second risks interpreting the person's life, which `docs/BRIEF.md` rules out.

**#52 Evidence-backed answers**

- Use guided generation with `found`, a short answer and up to three quotes. Accept a quote only if `QuoteLocator` finds it in the cited entry. Drop all quotes when `found` is false.
- Make the quotes the answer. If a generated sentence is shown, label it as AI and check it (numbers and names must appear in the quotes), or leave it out.
- Fit within 4,096 tokens: about 170 for instructions, 220 for the format, about 300 for the answer, the rest for passages (roughly eight two-minute entries).
- Fall back to the ranked passages whenever the model is unavailable, declines, overflows or fails the checks. Don't use tool calling or `required` tool mode.

## On the iPhone (6 December 2026)

The probe ran on the owner's iPhone (iOS 27) through the validation host app ([iphone-validation.md](iphone-validation.md)), with fictional data only, network on and the phone not charging. Report: [iphone-validation/online/OnDeviceCapabilityProbe-probe-0.md](iphone-validation/online/OnDeviceCapabilityProbe-probe-0.md). Swift Testing ran #50's retrieval tests at the same time, so the speeds below are upper bounds. Everything here is *measured* on the phone unless marked.

| | Mac (M4 Pro) | iPhone |
| --- | --- | --- |
| Model variant | AFM 3 Core Advanced | **AFM 3 Core** |
| Context size | 8,192 | 8,192, exact (8,058 input tokens worked, 8,473 failed) |
| Capabilities | guided generation, tool calling, vision; no reasoning | the same |
| Languages | 24 | the same 24 |

Speed, streaming, greedy, answer capped at 120 tokens (two runs on the iPhone):

| Input tokens | First words: Mac | First words: iPhone | Whole answer: Mac | Whole answer: iPhone |
| --- | --- | --- | --- | --- |
| 266 | 0.7 s | 1.1 to 2.0 s | 0.8 s | 2.3 to 3.3 s |
| 1,075 | 1.2 s | 1.8 to 1.9 s | 1.9 s | 3.9 to 4.0 s |
| 2,280 | 2.2 s | 3.3 to 3.4 s | 4.5 s | 5.7 to 5.8 s |
| 3,494 | 3.2 s | 5.2 s | 5.4 s | 7.1 s |
| 4,333 | 4.9 s | 7.5 to 7.6 s | 8.6 s | 10.8 to 10.9 s |

A prewarmed short request took 1.0 s (Mac 0.6 s). Text arrived at 36 to 67 tokens per second.

- **Answers with quotes:** the guided format found the expected fact in its quotes for 9 of 12 questions (Mac 11). But in 14 of 15 quotes the model wrote the entry's date into the id field ("e38 2026-04-05"), and at least one named the wrong entry, so the word-for-word check could confirm only 1 of 15 (Mac 19 of 19). Plain text with permissive guardrails did better on the phone: the fact in the quotes for 10 of 12, and 12 of 12 quotes word for word from the right entry. Both formats marked the two unanswerable questions "not found" with no quotes. So the Mac's conclusion that guided generation is the better format doesn't hold on this iPhone. Whatever the format, Unfold must find each quote in the transcript itself.
- **Following a topic:** sleep gave 5 dated points and the boat savings 3, all word for word, with no wrong ids. That's better than on the Mac.
- **Tool calling:** the same as on the Mac. With the tool allowed, 1 of 4 answers had the expected fact. With the tool required, the model called it 22 to 32 times and overflowed the context every time.
- **Refusals:** the guided format refused the grief passage under both settings, as on the Mac. The plain summary with default guardrails also blocked the anger passage (`guardrailViolation`); with permissive guardrails it accepted all eight. That's 1 decline in 8 per setting, except plain permissive, which had none.
- **Finding the right entries:** the embedding methods ranked exactly as on the Mac (contextual embedding: a right entry in the top five for 7 of 12, mean reciprocal rank 0.40). Model query expansion was a little worse (0.21 against 0.29), as expected from a different model.
- **Embeddings and memory:** the contextual embedding loaded in 0.06 s and embedded the 181 passages in 3.9 s (about 21 ms each; Mac about 15 ms). The test process grew from 31 MB to 59 MB, with a 75 MB peak across the whole run. Its assets were already on the phone.
- **Battery and heat:** 60% to 55% over the 19-minute run (the probe and #50's tests together); the thermal state went from nominal to "fair". The phone felt warm, with no warning.

### Still Needs the iPhone

1. **An iOS 26 device** for the 4,096-token budget and its variant. None is available. *Documented only.*
2. **First use in Airplane Mode.** It couldn't run, because iOS won't launch a reinstalled development build while offline ([iphone-validation.md](iphone-validation.md#the-session-6-december-2026)). The embedding assets were already present, so the missing-assets case can't be reproduced on this phone.
3. **The model's own memory** (a system process) and its pressure on other apps. An app can't measure it.
4. **Speeds with nothing else running.** Run the probe on its own.
5. **Battery over a longer run** of one kind of work. This run used 5% in 19 minutes of mixed model and indexing work.

## Sources

- iOS 27.2 SDK interface files in Xcode 27.2: `FoundationModels.swiftinterface`, `_CoreSpotlight_FoundationModels.swiftinterface`, Core Spotlight and Natural Language headers, and Xcode's `Evaluations.swiftinterface`.
- Apple documentation: [Foundation Models](https://developer.apple.com/documentation/foundationmodels), [`contextSize`](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/contextsize), [Natural Language](https://developer.apple.com/documentation/naturallanguage), [Core Spotlight](https://developer.apple.com/documentation/corespotlight), [`CSSearchableIndex`](https://developer.apple.com/documentation/corespotlight/cssearchableindex), [`init(name:protectionClass:)`](https://developer.apple.com/documentation/corespotlight/cssearchableindex/init(name:protectionclass:)).
- WWDC26 Coding Intelligence, Machine Learning & AI Group Lab ([video](https://developer.apple.com/videos/play/wwdc2026/8121/)): according to third-party write-ups (not verified against the video), an Apple engineer said the on-device context stays 4,096 tokens. The Mac measured 8,192 with "AFM 3 Core Advanced", so the size depends on the model variant. Read `contextSize` at run time.
