# Private Journal Search: What Works On-Device

Research for issue #50, part of #47. It asks which search, built only from Apple's on-device tools, best finds the right moments in years of voice notes, and what it costs. It uses the benchmark from #49 (`evaluation.md`) and builds on the findings about Apple's on-device stack from #48. Measured on 2026-12-06 on the development Mac with fictional data only. Nothing in the app changed.

## Conclusions

1. **Recommended: keyword search over short passages, then a second look by Apple's on-device word-meaning model at search time.** Unfold would split each transcript into passages of about 40 words, keep a keyword index of them (SQLite full-text search, built into iOS), move entries from a period the question names ("spring 2023") to the top, and re-rank the top 30 keyword matches with Apple's contextual embedding (Natural Language). Only the keyword index is stored. The embedding runs only while searching and nothing it computes is kept.
2. **It's a large improvement but doesn't meet every target.** It finds a right entry on the first screen far more often than the keyword baseline and meets the contradiction target. It falls one question short of three more targets (Recall@5, Precision@R and time coverage) and doesn't meet Recall@10 or the decoy target. Table below.
3. **The usual "semantic search" doesn't work well here.** Storing one embedding vector per passage and comparing it with the question (the common approach) did worse than keywords alone. Combining it with keywords also did worse than the recommendation (Recall@5 0.71). It would also take about 125 MB and four and a half minutes of embedding for five years of entries. What works is comparing the question word by word with each passage's words in context (called late interaction). That's too big to store for every passage, so the recommendation does it only for the top 30 passages at search time.
4. **It's small and fast on the Mac.** For a fictional five-year journal (3,650 entries, 940,000 words): an 11 MB index built in 4.5 seconds, a search in about 0.3 seconds, and about a tenth of a second or less to add, update or delete an entry. The embedding doesn't need Apple Intelligence, so search works with it off. Without the embedding's assets (for example a first use in Airplane Mode before iOS has downloaded them), search falls back to keywords and dates in 3 ms, with Recall@5 dropping from 0.78 to 0.66. The iPhone is unmeasured.
5. **Search can't tell when the answer isn't there.** The re-ranking scores of missing-answer questions overlap with those of answerable ones, so no cut-off separates them. Saying "your journal doesn't say" stays with the answer layer (#52), as `evaluation.md` already expects.
6. **Some things it won't find.** It finds entries linked only by meaning (Connect questions) about one time in five. If a question shares no words with the entry, the keyword step never passes that entry to the re-ranker. Real transcripts with recognition errors will make this worse than on this clean benchmark.
7. **Privacy holds, with one decision for you.** The index stays inside Unfold, behind Face ID: no Spotlight, no system search, no network. Deleting an entry scrubs its words from the index file, which the tests check byte for byte. Where the index file lives decides whether it's in iPhone backups (see Backups below). That decision is yours.
8. **One target probably measures the wrong thing.** Four of the six decoy failures come from missing-answer questions. There, any related entry on the first screen counts as a failure because nothing outranks it, so any search that shows results fails them. On answerable questions the decoy rate is 0.13, within the target. Details are under About the Targets; the target is unchanged.

### Scores Against the Targets

Benchmark journal version 1, answer key version 1, 40-word passages, release build on the Mac. With 43 questions, one question is about two points of a score: treat differences of a few points as noise (`evaluation.md`).

| Measure | Target | Keyword baseline (#49) | **Recommended** (re-rank 30) | Re-rank 50 | Met by recommended |
| --- | --- | --- | --- | --- | --- |
| Recall@5 | ≥ 0.80 | 0.62 | **0.78** | 0.81 | No, one question short |
| Recall@10 | ≥ 0.90 | 0.74 | **0.87** | 0.87 | No |
| Precision@R | ≥ 0.60 | 0.45 | **0.59** | 0.57 | No, one question short |
| Time coverage (Trace) | ≥ 0.80 | 0.83 | **0.78** | 0.78 | No, one period short |
| Contradiction coverage | ≥ 0.80 | 1.00 | **1.00** | 1.00 | Yes |
| Decoy rate | ≤ 0.20 | 0.21 | **0.32** | 0.32 | No (0.13 on answerable questions) |

Recall@5 by mode for the recommendation: Ask 0.89, Trace 0.73, Compare 0.80, Connect 0.21. A larger re-ranking pool (50 passages) gains one question of Recall@5 and loses one of Precision@R, at almost twice the search time. Start with 30 and choose after the iPhone timing.

## The Options Compared

Every option on the same benchmark, 40-word passages (full results for 20 and 60 words and whole entries are in [retrieval-eval-output.md](retrieval-eval-output.md)):

| Option | What's stored | Recall@5 | Recall@10 | Precision@R | Time cov. | Decoy rate | Connect R@5 | Search (Mac, median) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Keyword baseline (#49): whole entries, no stemming | – | 0.62 | 0.74 | 0.45 | 0.83 | 0.21 | 0.08 | 0.02 ms (debug build) |
| Keyword: SQLite full-text search, passages, stemming | keyword index | 0.61 | 0.72 | 0.50 | 0.73 | 0.37 | 0.08 | 0.1 ms |
| Keyword + dates | keyword index | 0.66 | 0.78 | 0.52 | 0.73 | 0.37 | 0.08 | 0.3 ms |
| Stored vectors alone | vectors | 0.37 | 0.58 | 0.26 | 0.58 | 0.26 | 0.00 | 7 ms |
| Keyword + stored vectors + dates (classic hybrid) | both | 0.71 | 0.82 | 0.45 | 0.66 | 0.32 | 0.21 | 7 ms |
| Keyword + re-rank 30 (no dates) | keyword index | 0.72 | 0.81 | 0.56 | 0.78 | 0.32 | 0.21 | 237 ms |
| **Keyword + re-rank 30 + dates (recommended)** | keyword index | **0.78** | **0.87** | **0.59** | **0.78** | **0.32** | **0.21** | **236 ms** |
| Keyword + re-rank 50 + dates | keyword index | 0.81 | 0.87 | 0.57 | 0.78 | 0.32 | 0.21 | 235 ms (p95 475) |
| Keyword + stored vectors + re-rank 30 + dates | both | 0.78 | 0.85 | 0.51 | 0.86 | 0.32 | 0.29 | 439 ms |
| Keyword + late interaction on every passage + dates (upper bound) | – | 0.83 | 0.88 | 0.59 | 0.83 | 0.32 | 0.21 | 2,487 ms |

What the table shows:

- **Dates are the cheapest gain.** Reading "spring 2023" or "in 2022" from the question and putting entries recorded then first adds about five points of Recall@5 to every option, with no model. A period with no recordings ("summer 2019", when the journal starts in 2022) is ignored, because it's about an event, not a recording date.
- **Re-ranking is the real gain.** It finds "underwater at work" for "drowning at work" and "started there" for "start working at Halberd", both missed by keywords. It also cuts the decoy rate on answerable questions from 0.27 to 0.13.
- **Stored vectors don't pay for themselves.** Averaging an entry's word vectors into one blurs it; the questions all end up looking alike. Adding stored vectors to the recommendation gives no better Recall@5 and lower precision, at nearly seven times the index size.
- **Re-ranking everything is only slightly better** (0.83 Recall@5) and ten times slower. It's here to show what the candidate step loses: about two questions.
- **Passage size matters little.** 20, 40 and 60 words and whole entries all land within a few points (see the output file). 40 words was the best balance: the embedding model reads at most 256 tokens (about 200 spoken words, a minute or so of speech), so whole entries would be cut off once recordings get longer, and shorter passages make the shown quote less useful.

Also tried during exploration and not taken further (not in the harness): centering the vectors (better for vectors alone, still far below keywords), expanding the question with Apple's static word embedding (its nearest words to "drowning" are "suffocation" and "hypothermia", which add noise), and Apple's sentence embedding (#48 already found it weak and English-only).

## How the Recommended Search Works

For the question "When did I feel like I was drowning at work?":

1. **Keywords.** SQLite's full-text search (FTS5, built into iOS, so no new dependency) ranks passages by BM25 over the question's words, after dropping common words and reducing words to their stem ("started" matches "start"). "Drowning" appears nowhere, but "work" brings in dozens of passages, including "I'm just underwater at work".
2. **Dates.** The question names no period, so nothing moves.
3. **Re-rank.** The top 30 keyword passages go to Apple's contextual embedding (`NLContextualEmbedding`, on-device, 512 numbers per word piece). Each content word of the question ("feel", "drowning", "work") finds its closest word in each passage, and the passage scores the average. "Drowning" sits close to "underwater" in context, so the right passage rises.
4. **Combine.** The keyword and re-ranked orders are merged by reciprocal rank fusion (each list contributes 1/(60 + rank)), and an entry takes the place of its best passage. The result on the benchmark: the right entry at rank 2 (the keyword baseline didn't find it at all).

If the embedding isn't available, steps 3 and 4 are skipped and the person still gets keyword and date results.

## Passages

Each passage is a run of whole sentences of up to 40 words (a sentence with no punctuation is cut into 40-word runs), never rewritten. A passage stores:

| Field | Example | Why |
| --- | --- | --- |
| ID | `m032@0+157` | Entry plus range. The same transcript always gives the same IDs, so a rebuild reproduces them; a re-transcription gives new ones, so a stale ID can't point at the wrong words. |
| Range | UTF-16 offset and length | The same convention as quotes and word timings, so it can be highlighted directly. The words themselves stay in the transcript. |
| Context | the passage plus one sentence either side | To show the passage in its surroundings. |
| Audio start and end | first and last word timing inside the passage | To play the moment. Empty for entries transcribed before word timings existed. |

Tested (`RetrievalIndexTests`): passages are real text, cover every word of every benchmark entry once and in order, and never overlap; IDs are stable; audio times come from the right words.

On the benchmark, the best passage of a first-screen entry contains the key's evidence for 57% of needed evidence groups (Passage@5 in the output). The right entry is found more often than the right passage. #52 should give the model the top two or three passages of each entry, not one.

## Keeping the Index in Step With the Journal

The index is derived data. It never writes to the journal, and the journal never waits for it. One function, `sync`, compares the journal's transcribed entries with the index by a fingerprint of each transcript and its timings, and:

| Event | What happens | Tested |
| --- | --- | --- |
| New entry transcribed | Its passages are added | Yes |
| Re-transcription (new words or new timings) | The entry's passages are replaced in one transaction; old wording stops matching | Yes |
| Entry deleted | Its passages are removed, and its words are scrubbed from the file (below) | Yes, byte for byte |
| Nothing changed | Nothing is written; running sync twice changes nothing | Yes |
| Interrupted mid-sync | Each entry is its own transaction, so the next sync finishes the job | By design (idempotent) |
| Index file unreadable | It's deleted and rebuilt from the journal | Yes |
| Passage size or embedding model changes | Everything that depends on it is rebuilt | Yes |
| Embedding fails or is unavailable | Entries stay findable by keyword; vectors are filled in later (only relevant to the stored-vector options) | Yes |

**Recording can't be affected.** The test `indexFailureNeverTouchesRecording` records and transcribes an entry, then makes the index fail every way the prototype can (an unopenable file, an embedder that always throws). It then records and transcribes a second entry and checks that both audio files and the first entry's transcript, timings and status are unchanged. Reading the journal for the index leaves the database with no unsaved changes. In the app, sync would run after transcription finishes, never inside the recording or transcription path, and its errors would only mean slightly stale search results.

**Deleting really deletes.** SQLite's full-text index deletes lazily: without extra work, a deleted entry's indexed words stayed in the file (the test fails without the fix). The prototype turns on `secure_delete`, which overwrites deleted data with zeros, and merges the full-text index after every delete. That takes 0.03 s even at five years. Re-transcription scrubs the replaced wording the same way (also tested). The file doesn't shrink after deletes (freed space is zeroed and reused).

## Costs on the Mac

MacBook Pro (M4 Pro, 24 GB), macOS 27.2, release build. **None of this predicts the iPhone**: the embedding model may run several times slower there.

| | Benchmark (116 entries, 7,633 words) | Five years (3,650 entries, 940,639 words) |
| --- | --- | --- |
| Index build | 78 ms | 4.5 s (2.7 s if kept only in memory) |
| Index size | 188 KB | 11 MB (2.4 times the text); 13.6 MB after updates and deletes |
| Search, recommended | 236 ms median, 293 ms p95 | 274 ms median, 296 ms p95 |
| Search, keyword + dates only | 0.3 ms | 3.3 ms median, 7 ms p95 |
| Add, re-index or delete one entry | – | 0.03 to 0.10 s |
| Check for changes when nothing changed | – | 0.07 s |
| Memory | Loading the embedding model added 5 to 13 MB (two runs); searching added under 1 MB | same |
| Stored vectors, for comparison | 1.2 MB, 2.5 s to build | about 125 MB and 4.6 minutes (9 ms per passage), extrapolated from one year |

Search time is almost all embedding: about 9 ms per passage, so re-ranking 30 passages costs about 0.27 s whatever the journal's size. If the iPhone is much slower, Unfold can show keyword results at once and reorder them when re-ranking finishes, or re-rank fewer passages.

## Privacy, Offline and Backups

**Exposure outside Face ID.** The index is a file inside Unfold's container. Nothing goes to Core Spotlight, system search, Siri suggestions, Shortcuts, widgets or notifications, and search results would only appear in Unfold's own screens, behind its lock. When the Face ID lock is on, Unfold's lock cover already hides the app switcher snapshot. #48 found Core Spotlight would show journal text in system search without Face ID, so it was not used or tested.

**Offline.** Everything runs on the device: SQLite and Natural Language are part of iOS, and the prototype has no network code (`scripts/check-privacy.sh` passes unchanged). One caveat: `NLContextualEmbedding` needs model assets that iOS downloads. They were already on this Mac. If they're missing (a new iPhone, first use in Airplane Mode), the prototype's embedder reports itself unavailable and search falls back to keywords and dates. Unfold already asks iOS to download Apple's speech model in the same way (`AssetInventory`). Whether to ask iOS for the embedding assets (`requestAssets`) is a decision for a production design, not made here.

**What the index contains.** The keyword index holds each passage's text and its stemmed words, so it's as sensitive as the transcripts themselves. A text-free variant is possible (FTS5 can index without storing text, with the passages read from the journal instead), but its indexed words still reveal most of what was said. Treat the index exactly like the journal.

**File protection.** On the iPhone, the file would get the same protection as the journal (readable after the first unlock), so the index can be updated after a transcription finishes while the phone is locked. Stricter protection (`complete`) would allow updates only while the phone is unlocked.

**Backups (reported, not changed).** Where the file lives decides whether backups include it:

| Location | In iPhone backups? | Consequence |
| --- | --- | --- |
| Application Support, next to the journal | Yes (iCloud or computer, like the journal, decision of 2026-10-18) | A second copy of the journal's words in the backup. Restores with the journal, so no rebuild. |
| Caches | No | iOS may delete it when storage is low; Unfold rebuilds it (about 4.5 seconds for five years on the Mac). |
| Memory only | No, nothing on disk | Built again on the first search after each launch (2.7 s for five years on the Mac). |

My recommendation is Caches. The index adds nothing a backup needs, since it's rebuilt from the journal in seconds. Keeping it out of backups avoids a second copy of the journal's text there. Memory-only is the most private but pays the rebuild on every launch. **This is your decision** (`AGENTS.md`: what's included in iPhone backups needs approval).

## What Fails

From the per-question results (in the output file):

- **Meaning-only links.** Connect questions ("What else relates to my worries about money?") reach 0.21. The overdraft entry says "rent", "salary" and "banking app", not "money" or "worries". Without a shared word the keyword step never passes it to the re-ranker.
- **Questions that need understanding.** "Is Second Grain still open?" ranks Sam's prank email ("tell everyone Second Grain is closed for good") above the entry about the waiting list. "Did I ever run a marathon?" ranks a race decoy above the answer. Search matches words and meaning, not facts. The answer layer has to read the passages.
- **Trace across many years.** "How did my view of leaving a steady job change over the years?" finds two of five yearly periods in the top 10. Nothing in search spreads results across time; #51 (Thought Threads) should do that deliberately, by date.
- **Search never abstains, except when no word matches.** It abstained only on the blood-test question, which shares no word with the journal (1 of 7 missing-answer questions).
- **Clean text.** The benchmark has no recognition errors. On real transcripts, a misheard name or word breaks the keyword step for that passage.

## About the Targets

The targets are unchanged. Two observations for whoever revisits them, as `evaluation.md` asks:

- **Decoy rate mixes two things.** For a missing-answer question, `RetrievalScores.decoyFirst` counts a failure whenever a decoy is in the top 5, because there's no evidence for it to rank below. Four of the 19 decoy questions are missing-answer questions, so a search that always shows something fails at least those four: 4 of 19 is 0.21, already above the 0.20 target. That makes the target nearly unreachable without search-level abstention, which `evaluation.md` says has no target and belongs to the answer layer. Suggestion: score decoys on answerable questions only for search (the recommendation scores 0.13), and count decoys shown for missing-answer questions in the answer targets.
- **Time coverage is fragile.** As `evaluation.md` notes, two Trace questions repeat their own key word. The recommendation drops below the target by one period (0.78) because of the steady-job question, not because it's weaker than the baseline overall.

## Still Needs the iPhone

For one combined session with #48's open items, on the owner's iPhone 15 Pro Max (iOS 27.3), with a fictional journal only and a build installed only when the owner asks:

1. **Embedding speed:** time per passage for `NLContextualEmbedding`, and the resulting search time with re-ranking of 30 and 50 passages (Mac: 9 ms per passage, 0.27 s per search).
2. **Index build for a five-year fictional journal:** time, peak memory, and battery and heat during the build (Mac: 4.5 s).
3. **Memory while searching:** with the embedding model loaded (Mac: +5 to 13 MB).
4. **Airplane Mode first use:** whether the embedding assets are already on the iPhone. With them missing, does search fall back cleanly, and does `requestAssets` need the network?
5. **The index file's protection class and backup inclusion** in the chosen location, checked on the device.
6. **Real speech:** with the owner's agreement and on fictional recordings only, how recognition errors affect the keyword step.

## How It Was Measured

- **Hardware:** MacBook Pro (Mac16,8, M4 Pro, 24 GB), macOS 27.2, Xcode 27.2. `NLContextualEmbedding` English model, revision 1, 512 dimensions, 256-token limit, assets already installed. SQLite 3.54 with FTS5.
- **Data:** the #49 benchmark (116 entries, 43 questions, versions 1 and 1), and a five-year synthetic journal of 3,650 entries of about 250 words, remixed from the benchmark's own sentences with a fixed seed (fictional, used only for size and speed).
- **Code** (test target only, not used by the app), in `UnfoldKit/Tests/UnfoldKitTests/Retrieval/`:
  - `Passages.swift`: passage splitting.
  - `RetrievalIndex.swift`: the SQLite index, sync, deletion and search.
  - `Embedding.swift`: the contextual embedding and late interaction.
  - `DateScope.swift`: reading periods from a question.
  - `RetrievalIndexTests.swift`: the lifecycle tests, which run with every `./scripts/test.sh` using a fake embedder.
  - `RetrievalEvaluation.swift`: the opt-in measurement harness.
- **Raw output** of the final run: [retrieval-eval-output.md](retrieval-eval-output.md). Relevance scores are deterministic; times and memory vary by a few percent between runs.

To reproduce (needs the embedding assets; about seven minutes):

```sh
cd UnfoldKit
UNFOLD_RETRIEVAL_EVAL=1 UNFOLD_RETRIEVAL_SCALE=1 UNFOLD_RETRIEVAL_REPORT=/tmp/retrieval.md \
  swift test -c release -Xswiftc -enable-testing --filter RetrievalEvaluation
# Without UNFOLD_RETRIEVAL_SCALE, only the benchmark runs (about five minutes).
```

## For the Next Issues

- **#51 Thought Threads:** use this search to find candidate entries, then spread them across time by date in Unfold's code. Search alone covered 0.78 of Trace periods.
- **#52 Evidence-backed answers:** send the top two or three passages per entry (not one) from the top five entries. That's about 15 passages of 40 words, roughly 800 tokens, well inside the 4,096-token budget #48 set. Abstention must come from the answer layer; search can't provide it.
- **A production version** needs, beyond this prototype: a decision on the index location (Backups above), a place to call `sync` after transcription and deletion, handling of other languages (the contextual model covers about 20 Latin-script languages, so check each language and fall back to keywords), relative dates ("last spring"), and the privacy and security review this change requires.
