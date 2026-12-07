# Private Journal Search: What Works On-Device

Research for issue #50, part of #47. It asks which search, built only from Apple's on-device tools, best finds the right moments in years of voice notes, and what it costs. It uses the benchmark from #49 (`evaluation.md`) and builds on the findings about Apple's on-device stack from #48. Measured on 2026-12-06 on the development Mac with fictional data only. Nothing in the app changed.

## Conclusions

1. **Leading candidate: keyword search over short passages, then a second look by Apple's on-device word-meaning model at search time.** Unfold would split each transcript into passages of about 40 words, keep a keyword index of them (SQLite full-text search, built into iOS), move matches from a period the question names ("spring 2023") up, and re-rank the top 30 keyword matches with Apple's contextual embedding (Natural Language). Only the keyword index is stored. The embedding runs only while searching and nothing it computes is kept. It is the leading candidate, not approved for production (#59).
2. **It's a large improvement but doesn't meet every target.** It finds a right entry on the first screen far more often than the keyword baseline and meets the contradiction target. It falls about two questions short on Recall@5 and one short on Precision@R and time coverage, and misses Recall@10 and the decoy target. Table below.
3. **The usual "semantic search" doesn't work well here.** Storing one embedding vector per passage and comparing it with the question (the common approach) did worse than keywords alone. Combining it with keywords also did worse than the recommendation (Recall@5 0.69). It would also take about 126 MB and five minutes of embedding for five years of entries. What works is comparing the question word by word with each passage's words in context (called late interaction). That's too big to store for every passage, so the recommendation does it only for the top 30 passages at search time.
4. **It's small, and fast enough on the iPhone.** For a fictional five-year journal (3,650 entries, 940,000 words) on the owner's iPhone: a 12 MB index built in 9.5 seconds, a search in about 0.8 s (1.2 s at p95), and a third of a second or less to add, update or delete an entry. That's about two and a half times the Mac's search time (0.34 s), almost all of it the embedding. Re-ranking 50 passages instead of 30 took 1.4 s, so 30 stays the recommendation, and Unfold should show keyword results at once and reorder them when re-ranking finishes. The phone was also running the #48 probe during these timings, so they're upper bounds. The embedding doesn't need Apple Intelligence, so search works with it off. Without the embedding's assets (for example a first use in Airplane Mode before iOS has downloaded them), search falls back to keywords and dates in about 5 ms on the iPhone, with Recall@5 dropping from 0.75 to 0.63. *Measured on Mac and iPhone; first use offline unmeasured.*
5. **Search can't prove a memory is missing.** The re-ranking scores of missing-answer questions overlap with those of answerable ones, so no cut-off separates them, and no search can show that something was never said. Unfold should only ever say what it didn't find in what it searched ("Not found in the 6 passages searched, all time"), never "not in your journal". The research docs and mockups now say it that way.
6. **Some things it won't find.** It finds entries linked only by meaning (Connect questions) about one time in five; Connect is deferred (#59). If a question shares no words with the entry, the keyword step never passes that entry to the re-ranker. Real transcripts with recognition errors will make this worse than on this clean benchmark.
7. **Privacy holds.** Results appear only in Unfold's own screens, behind its lock when the lock is on: no Spotlight, no system search, no network. On the iPhone, an index file in Caches got the same Data Protection class Unfold sets for its recordings (readable after the first unlock). Deleting or re-transcribing an entry scrubs the old words from the index file, even when the app is killed partway through, which the tests check byte for byte, on the Mac and on the iPhone's SQLite. An entry the person deletes never comes back. Nothing built on a passage can show words that are no longer in the transcript. You chose to keep the index in Caches, outside iPhone backups (#59).
8. **Dates help, and are shown, never used to hide.** On 53 questions written alongside the date reader (a regression check, not an independent accuracy measure), it got the intended period exactly 41 times and was wrong once. Dates only reorder results, and the period is returned so the screen can show it. A date about an event recorded later can lower the right entry, but never removes it from the ranked list. It can fall below the first screen: when ten or more entries from the named period match, they fill a page of ten (tested). On the benchmark's 15 dated questions, that happened to none.
9. **One target probably measures the wrong thing.** Four of the six decoy failures come from missing-answer questions. There, any related entry on the first screen counts as a failure because nothing outranks it, so any search that shows results fails them. On answerable questions the decoy rate is 0.13, within the target. The targets are unchanged; proposals are in `evaluation.md` under Proposed Metric Revisions (Not Adopted).

### Scores Against the Targets

Benchmark journal version 1, answer key version 1, 40-word passages, release build on the Mac. With 43 questions, one question is about two points of a score: treat differences of a few points as noise (`evaluation.md`).

| Measure | Target | Keyword baseline (#49) | **Recommended** (re-rank 30) | Re-rank 50 | Met by recommended |
| --- | --- | --- | --- | --- | --- |
| Recall@5 | ≥ 0.80 | 0.62 | **0.75** | 0.78 | No, about two questions short |
| Recall@10 | ≥ 0.90 | 0.74 | **0.84** | 0.84 | No |
| Precision@R | ≥ 0.60 | 0.45 | **0.58** | 0.56 | No, one question short |
| Time coverage (Trace) | ≥ 0.80 | 0.83 | **0.78** | 0.78 | No, one period short |
| Contradiction coverage | ≥ 0.80 | 1.00 | **1.00** | 1.00 | Yes |
| Decoy rate | ≤ 0.20 | 0.21 | **0.32** | 0.32 | No (0.13 on answerable questions) |

Recall@5 by mode for the recommendation: Ask 0.86, Trace 0.73, Compare 0.70, Connect 0.21. A larger re-ranking pool (50 passages) gains one question of Recall@5 and loses one of Precision@R, at almost twice the slowest search time. Start with 30 and choose after the iPhone timing.

These scores are lower than in the first version of this report (Recall@5 0.78, Recall@10 0.87, Precision@R 0.59). That version put every entry from a named period ahead of all other matches, which can push the right entry out of the top 10 when the period is an event's date rather than a recording date (see Dates in Questions). The recommendation now only moves matches up.

## The Options Compared

Every option on the same benchmark, 40-word passages (full results for 20 and 60 words and whole entries are in [retrieval-eval-output.md](retrieval-eval-output.md)). Dates use the recommended policy. Search times are medians from the final run; the same searches ran up to 25% faster in an earlier run on the same Mac.

| Option | What's stored | Recall@5 | Recall@10 | Precision@R | Time cov. | Decoy rate | Connect R@5 | Search (Mac, median) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Keyword baseline (#49): whole entries, no stemming | – | 0.62 | 0.74 | 0.45 | 0.83 | 0.21 | 0.08 | 0.02 ms (debug build) |
| Keyword: SQLite full-text search, passages, stemming | keyword index | 0.61 | 0.72 | 0.50 | 0.73 | 0.37 | 0.08 | 0.1 ms |
| Keyword + dates | keyword index | 0.63 | 0.75 | 0.51 | 0.73 | 0.37 | 0.08 | 0.8 ms |
| Stored vectors alone | vectors | 0.37 | 0.58 | 0.26 | 0.58 | 0.26 | 0.00 | 12 ms |
| Keyword + stored vectors + dates (classic hybrid) | both | 0.69 | 0.80 | 0.45 | 0.66 | 0.32 | 0.21 | 11 ms |
| Keyword + re-rank 30 (no dates) | keyword index | 0.72 | 0.81 | 0.56 | 0.78 | 0.32 | 0.21 | 234 ms |
| **Keyword + re-rank 30 + dates (recommended)** | keyword index | **0.75** | **0.84** | **0.58** | **0.78** | **0.32** | **0.21** | **251 ms** (p95 310) |
| Keyword + re-rank 50 + dates | keyword index | 0.78 | 0.84 | 0.56 | 0.78 | 0.32 | 0.21 | 227 ms (p95 453) |
| Keyword + stored vectors + re-rank 30 + dates | both | 0.77 | 0.83 | 0.51 | 0.86 | 0.32 | 0.29 | 558 ms |
| Keyword + late interaction on every passage + dates (upper bound) | – | 0.82 | 0.87 | 0.58 | 0.83 | 0.32 | 0.21 | 2,812 ms |

What the table shows:

- **Re-ranking is the real gain.** It finds "underwater at work" for "drowning at work" and "started there" for "start working at Halberd", both missed by keywords. It also cuts the decoy rate on answerable questions from 0.27 to 0.13.
- **Dates add a little, safely.** Reading "spring 2023" or "in 2022" from the question and moving matches recorded then up adds two to three points of Recall@5, with no model. Pulling in every entry from the period would add six, at the cost described under Dates in Questions.
- **Stored vectors don't pay for themselves.** Averaging an entry's word vectors into one blurs it; the questions all end up looking alike. Adding stored vectors to the recommendation gives about the same Recall@5 and lower precision, at six times the index size.
- **Re-ranking everything is only somewhat better** (0.82 Recall@5) and more than ten times slower. It's here to show what the candidate step loses: about two or three questions.
- **Passage size matters little.** 20, 40 and 60 words and whole entries all land within a few points (Recall@5 0.73 to 0.76 for the recommendation; see the output file). 40 words was the best balance: the embedding model reads at most 256 tokens (about 200 spoken words, a minute or so of speech), so whole entries would be cut off once recordings get longer, and shorter passages make the shown quote less useful. 20-word passages happened to meet the decoy target (0.16), within the noise of one or two questions.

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
| Interrupted at any point (below) | The next open and sync leave no old text and no deleted entry | Yes, byte for byte |
| Index file unreadable | It's deleted and rebuilt from the journal | Yes |
| Passage size or embedding model changes | Everything that depends on it is rebuilt | Yes |
| Embedding fails or is unavailable | Entries stay findable by keyword; vectors are filled in later (only relevant to the stored-vector options) | Yes |

**Recording can't be affected.** The test `indexFailureNeverTouchesRecording` records and transcribes an entry, then makes the index fail every way the prototype can (an unopenable file, an embedder that always throws). It then records and transcribes a second entry and checks that both audio files and the first entry's transcript, timings and status are unchanged. Reading the journal for the index leaves the database with no unsaved changes. In the app, sync would run after transcription finishes, never inside the recording or transcription path, and its errors would only mean slightly stale search results.

**Deleting really deletes.** SQLite's full-text index deletes lazily: without extra work, a deleted entry's indexed words stayed in the file (the test fails without the fix). The prototype turns on `secure_delete`, which overwrites deleted data with zeros, and merges the full-text index after every delete. That takes 0.03 s even at five years. Re-transcription scrubs the replaced wording the same way (also tested). The file doesn't shrink after deletes (freed space is zeroed and reused). As a second layer, FTS5's own `secure-delete` option (SQLite 3.44 and later) removes a deleted entry's words from the full-text index as the rows are deleted, before the merge. The tests run with it on and off, so each layer is checked on its own. These byte checks passed on the Mac's SQLite 3.54 and on the iPhone's (also 3.54.0, with FTS5's `secure-delete` available).

### Interrupted Deletion and Re-transcription

A deletion has three steps: delete the rows (one transaction), merge the full-text index, and let `secure_delete` zero what the merge freed. The app can be killed between any two. `RetrievalSafetyTests` stops a deletion and a re-transcription at each point, copies every file exactly as a crash would leave it (SQLite's rollback journal included), opens that copy as the next launch would and syncs with the journal as it now is. Then it checks the files byte for byte for the old words, both as stored text and as indexed word stems.

| Interrupted | What's on disk | What the next launch does | Tested |
| --- | --- | --- | --- |
| Mid-transaction, rows half deleted (app killed) | The old database plus SQLite's rollback journal, which holds the original pages, old text included | SQLite rolls back on open and removes the journal; the sync deletes again and scrubs | Yes, delete and re-transcription |
| Rows deleted, merge not run | Stored text already zeroed; the indexed word stems still in the file; a "scrub pending" flag saved in the same transaction as the delete | Opening the index sees the flag and merges before anything else, even without a sync | Yes |
| During the merge | The merge is its own transaction, so a kill rolls back to the row above | As above | Covered by the row above |
| Entry deleted in the journal while no sync ran | The index still has it | Search can still return it, but `PassageResolver` reports it missing, so nothing is shown. The next sync deletes and scrubs | Yes |
| A stale copy of the journal, still holding an entry the person deleted, is synced later | – | `delete(entry:)`, which the app calls when the person deletes an entry, records the entry's ID (no text), and sync never adds it again | Yes |
| An entry is missing from one sync, for example a fetch that briefly came back short | – | Its rows are removed and scrubbed, but its ID isn't recorded as deleted, so the next sync that has it indexes it again. The journal is the record; only the person's delete is permanent | Yes |

If the rolled-back delete was the person's own, its record is rolled back too. A production version should therefore delete the entry from the journal before calling `delete(entry:)`, so the next sync, which no longer sees it, removes it.

### Which Files Hold the Words (Settled for Production, #66)

The brief requires that an entry's old words can't be recovered from the index's files. The index writes one file, `Index.sqlite`, plus SQLite's rollback journal (`Index.sqlite-journal`) while a transaction is open. Production pins the journal to `journal_mode = DELETE`, SQLite's default, and refuses to open the file in any other mode:

- **While a delete or re-transcription is being written,** the journal holds the original pages, old words included. That is what lets SQLite undo a half-written change.
- **At commit,** SQLite deletes the journal, so after the change no file of the index holds the old words: the stored text is zeroed by `secure_delete`, the indexed words are removed by FTS5's `secure-delete` and the merge, and no companion file is left (tested byte for byte, delete and re-transcription, FTS5 `secure-delete` on and off).
- **After a crash mid-transaction,** the journal is left with the old pages. The next time the index is opened, before anything else, SQLite plays it back and deletes it (tested, opening alone with no sync). The change was undone with it, so the old words are in the main file again until the sync that follows deletes and scrubs them; the person's delete is saved in Unfold's journal before the index is told, so that sync no longer finds the entry and removes it (tested).
- **Not WAL.** A write-ahead log keeps old pages after commit until a checkpoint, and its shared-memory file is another copy; it isn't used.
- **Not `MEMORY` or `OFF`.** Keeping the journal in memory, or not at all, removes that file but means a crash mid-transaction can corrupt the index, leaving pages half old and half new. Detecting that reliably would need a full integrity check of the full-text index at every launch. It wouldn't remove old words any sooner than the rollback above: in both cases they're gone after the next launch's sync.
- **Temporary files** (sorts, temporary tables, statement journals) stay in memory (`temp_store = MEMORY`).
- **When the index fails** (for example a full disk), every error deletes the index's files before anything else, including after repeated failures, when search shows as unavailable. A removal that couldn't be written therefore leaves no words behind (tested). If even the files can't be deleted, the next error or the next launch tries again.
- **`secure_delete` is read back** when the index opens, the same way as the journal mode; a SQLite that ignored it would be refused.

This is a claim about the index's files, not about the flash storage underneath: deleting a file or zeroing a page doesn't erase the blocks they used. On the iPhone, Data Protection gives each file its own key and discards it when the file is deleted (Apple's platform security documentation; not tested here), and the whole disk is encrypted.

### Stale Passage References

#51 and #52 will keep references to passages (quotes, citations, threads). After a re-transcription a stored range can point at different words, and after a deletion at nothing. The prototype makes that impossible to show by construction:

- Search results and citations carry an entry, a range and fingerprints (SHA-256) of the transcript and of its word timings, never text of their own. A citation also keeps a fingerprint of the quoted words, not the words.
- `PassageResolver` is the only way to get words to show. It checks the reference against the entry as it is now and returns the words, the context around them and the audio times only if every fingerprint still matches. Otherwise it returns **stale** (re-transcribed, retimed, or a quote whose words aren't the ones it was made from) or **missing** (deleted, or an ID that doesn't point at real text).

A fingerprint isn't encryption: someone holding a citation could test guesses of a short quote against it. Stored citations therefore need the journal's protection too.

Tested: a current passage resolves to its words, context and audio times. After re-transcription it's stale, even where the words at its range happen to be unchanged. With the same words but new timings it's stale (the play position would be wrong). A deleted entry, a forged ID or a mismatched quote gives nothing. A citation holds none of its quote's words. Search results found before a re-transcription is indexed resolve as stale, and as current after the sync.

## Dates in Questions

`DateScope` reads periods from a question without any model: years, seasons, months, parts of a year ("early 2024"), ranges ("between March and June 2023", "from 2022 to 2024"), open ranges ("since March 2025", "before 2023"), and periods relative to today ("last summer", "two years ago", "this year", "last week"). A month without a year counts only after "in" or "during" ("in May"), so "May I see…" isn't a date; the most recent May is assumed and the period is labeled as inferred.

**Accuracy on a labeled set.** `DateScopeTests` holds 53 questions, each with the period a person most plausibly means and a fixed "today" (6 December 2026). The groups are absolute, ranges, year boundaries, relative, ambiguous, and not-a-date or unsupported. The test records what the parser does today, misses included, so any change in behavior shows up. The questions were written alongside the parser, so the figures below are a regression snapshot, not an independent measure of accuracy: questions written by someone else would likely score lower.

| Outcome | Questions |
| --- | --- |
| Exactly the intended period | 41 |
| Wider than intended (a day read as its month; "Sept 2023" read as 2023) | 2 |
| Wrong ("pay the 2000 pounds back" read as the year 2000) | 1 |
| Missed (unsupported, below) | 4 |
| Correctly no period | 5 |

Precision of the parsed period: 0.93 exact, 0.98 containing the intended period. Recall: 0.91 of questions that mean a period get it, exactly or wider.

**Unsupported, by design:** spelled-out years ("twenty twenty-three"), decades ("the 2020s"), vague spans ("recently", "a couple of years ago"), seasons with no year and no "this" or "last" ("in the summer", which is often generic), periods defined by events ("the year Nan died"), and four-letter month abbreviations ("Sept"). A specific day is widened to its month.

**Boost, never hide.** Dates only reorder. Entries from the named period that match the question come first and are marked (`EntryHit.inNamedPeriod`). Then come the other matches, then entries from the period that don't match. `namedPeriods(in:)` returns the period with the words it was read from, so the screen can say "Showing spring 2023 first" and let the person change it. A period with no recordings ("summer 2019" in a journal that starts in 2022) is reported as not applied and changes nothing, because it's about an event. The tests check that every entry found without dates is still there with them. What can happen is that the matches from the period fill the first page: with ten or more of them, a match from outside the period moves to the second page of results. It stays in the ranked list (tested at the default page of 10).

**When the period is an event date, not a recording date.** 15 dated questions on the benchmark journal include 4 about events recorded at a different time. For each, the harness compares the answering entry's rank with dates off and under three policies (full table in the output file):

| Policy | Better | Worse | Pushed below the top 10 | Benchmark Recall@5 / @10 |
| --- | --- | --- | --- | --- |
| Dates off | – | – | – | 0.72 / 0.81 |
| Period first: every entry from the period, then other matches | 7 | 2 | 1 | 0.78 / 0.87 |
| **Matches first (recommended)**: period matches, other matches, then the rest of the period | 7 | 2 | 0 | 0.75 / 0.84 |
| Boost only: period matches, then other matches | 6 | 2 | 0 | 0.75 / 0.84 |

The two that get worse are both about a row with Nell at Nan's funeral in February 2023, recorded in 2026. Asked "Did Nell and I fall out in 2023?", the 2023 entries go first and push the right one from rank 1 to rank 3. Under "period first" it drops out of the top 10 entirely, which is why it isn't recommended even though it scores best on the benchmark. Showing the period on screen is what lets the person notice and widen it.

## Costs on the Mac

MacBook Pro (M4 Pro, 24 GB), macOS 27.2, release build, final run. Times varied by up to 25% between runs on the same Mac; the earlier run was faster throughout. The iPhone's numbers are in [On the iPhone](#on-the-iphone-6-december-2026); search there took about two and a half times as long.

| | Benchmark (116 entries, 7,633 words) | Five years (3,650 entries, 940,639 words) |
| --- | --- | --- |
| Index build | 94 ms | 5.6 s (3.4 s if kept only in memory) |
| Index size | 216 KB | 12 MB (2.5 times the text); 14.3 MB after updates and deletes |
| Search, recommended | 251 ms median, 310 ms p95 | 341 ms median, 360 ms p95 |
| Search, keyword + dates only | 0.8 ms | 3.3 ms median, 6.6 ms p95 |
| Add, re-index or delete one entry | – | 0.03 to 0.17 s |
| Check for changes when nothing changed | – | 0.14 s |
| Memory | Loading the embedding model added 3 to 13 MB (three runs); searching added under 1 MB | same |
| Stored vectors, for comparison | 1.3 MB, 3.6 s to build | about 126 MB and 5 minutes (10 ms per passage), extrapolated from one year |

Search time is almost all embedding: about 10 ms per passage, so re-ranking 30 passages costs about a third of a second whatever the journal's size. On the iPhone it's about 18 to 20 ms per passage, so 0.8 s; Unfold can show keyword results at once and reorder them when re-ranking finishes, or re-rank fewer passages.

## Privacy, Offline and Backups

**Exposure outside Unfold.** The index is a file inside Unfold's container. Nothing goes to Core Spotlight, system search, Siri suggestions, Shortcuts, widgets or notifications, and search results would only appear in Unfold's own screens, behind its lock when the lock is on. The lock is optional and covers the screens, not the file. When the Face ID lock is on, Unfold's lock cover already hides the app switcher snapshot. #48 found Core Spotlight would show journal text in system search without Face ID, so it was not used or tested.

**Offline.** Everything runs on the device: SQLite and Natural Language are part of iOS, and the prototype has no network code (`scripts/check-privacy.sh` passes unchanged). One caveat: `NLContextualEmbedding` needs model assets that iOS downloads. They were already on this Mac. If they're missing (a new iPhone, first use in Airplane Mode), the prototype's embedder reports itself unavailable and search falls back to keywords and dates. Unfold already asks iOS to download Apple's speech model in the same way (`AssetInventory`). You allowed Apple-managed downloads of these assets, disclosed to the person, with keyword and date search as the fallback (#59). The prototype doesn't request them.

**What the index contains.** The keyword index holds each passage's text and its stemmed words, so it's as sensitive as the transcripts themselves. A text-free variant is possible (FTS5 can index without storing text, with the passages read from the journal instead), but its indexed words still reveal most of what was said. Treat the index exactly like the journal.

**File protection.** On the iPhone, the file would get the same protection as the journal (readable after the first unlock; on the iPhone, a test index in the host app's Caches got exactly this class by default), so the index can be updated after a transcription finishes while the phone is locked. Stricter protection (`complete`) would allow updates only while the phone is unlocked.

**Backups (reported, not changed).** Where the file lives decides whether backups include it:

| Location | In iPhone backups? | Consequence |
| --- | --- | --- |
| Application Support, next to the journal | Yes (iCloud or computer, like the journal, decision of 2026-10-18) | A second copy of the journal's words in the backup. Restores with the journal, so no rebuild. |
| Caches | No | iOS may delete it when storage is low; Unfold rebuilds it (about 6 seconds for five years on the Mac). |
| Memory only | No, nothing on disk | Built again on the first search after each launch (3.4 s for five years on the Mac). |

**Decided (#59): Caches, outside iPhone backups.** The index adds nothing a backup needs, since it's rebuilt from the journal in seconds, and keeping it out avoids a second copy of the journal's text in backups. If iOS clears Caches, Unfold rebuilds the index. On the iPhone, setting the backup exclusion on a file in Caches stuck; Caches isn't backed up either way.

## What Fails

From the per-question results (in the output file):

- **Meaning-only links.** Connect questions ("What else relates to my worries about money?") reach 0.21. The overdraft entry says "rent", "salary" and "banking app", not "money" or "worries". Without a shared word the keyword step never passes it to the re-ranker.
- **Questions that need understanding.** "Is Second Grain still open?" ranks Sam's prank email ("tell everyone Second Grain is closed for good") above the entry about the waiting list. "Did I ever run a marathon?" ranks a race decoy above the answer. Search matches words and meaning, not facts. The answer layer has to read the passages.
- **Trace across many years.** "How did my view of leaving a steady job change over the years?" finds two of five yearly periods in the top 10. Nothing in search spreads results across time; #51 (Thought Threads) should do that deliberately, by date.
- **An empty result means no word matched, nothing more.** Search returned nothing only for the blood-test question, which shares no word with the journal (1 of 7 missing-answer questions). That doesn't show the journal never mentions it, so the screen says "No matches for … in [scope]" and suggests other words.
- **Clean text.** The benchmark has no recognition errors. On real transcripts, a misheard name or word breaks the keyword step for that passage.

## About the Targets

The targets are unchanged. Proposals, with scores under the current and proposed definitions, are in `evaluation.md` under Proposed Metric Revisions (Not Adopted), for you to accept or reject. In short:

- **Decoy rate** counts a missing-answer question as failed whenever any decoy is on the first screen, because there's no evidence for it to rank below. Four of the 19 decoy questions are missing-answer questions, so a search that shows results fails at least 4 of 19 (0.21), already over the target. Scored on answerable questions only, the recommendation and the baseline both get 0.13.
- **Time coverage** is propped up by two Trace questions that repeat their own key word. Without them, the recommendation covers 0.63 of periods and the keyword baseline 0.72. On the harder Trace questions the recommendation is weaker than the baseline: it ranks the most similar passages first, and nothing spreads them across years. That's work for #51.
- **Contradiction coverage** can't separate systems on this benchmark: every pair shares its key word.
- **Passage@5** (proposed, no target): the share of needed evidence where the quote shown for a first-screen entry is the right one. The recommendation scores 0.57.

## On the iPhone (6 December 2026)

Measured on the owner's iPhone (iOS 27) with the validation host app, fictional data only, network on, not charging. Reports: [iphone-validation/online/](iphone-validation/online/); session notes, battery and heat: [iphone-validation/notes.md](iphone-validation/notes.md). Swift Testing ran these tests at the same time as #48's probe, which kept the language model busy, so the timings are upper bounds.

| Five-year fictional journal (3,650 entries) | Mac (M4 Pro) | iPhone |
| --- | --- | --- |
| Search, recommended (re-rank 30) | 341 ms median, 360 ms p95 | 798 ms median, 1,180 ms p95 |
| Search, re-rank 50 | 566 ms median, 589 ms p95 | 1,372 ms median, 2,155 ms p95 |
| Search, keyword + dates only (fallback) | 3.3 ms median, 6.6 ms p95 | 5.1 ms median, 9.2 ms p95 |
| Index build | 5.6 s (3.4 s in memory only) | 9.5 s (6.4 s in memory only) |
| Index size | 12 MB; 14.3 MB after updates | 11.7 MB; 14.3 MB after updates |
| Sync with nothing changed | 0.14 s | 0.25 s |
| Re-index, delete, add one entry | 0.17 s, 0.03 s, 0.14 s | 0.31 s, 0.01 s, 0.25 s |
| Embedding one passage | about 10 ms | 17.7 to 19.5 ms |
| Stored vectors, for comparison | about 126 MB and 5 minutes | about 126 MB and 9 minutes |

Also measured on the iPhone:

- **Relevance is the same.** The date-policy test re-ranks with the contextual embedding on the benchmark, and its scores on the phone matched the Mac's exactly (recommended: Recall@5 0.75, Recall@10 0.84, Precision@R 0.58, time coverage 0.78, decoy rate 0.32). The full benchmark test failed at its start (below), so the other variants weren't re-run on the phone.
- **Memory:** the test process peaked at 75 MB across the whole run, probe included. Loading the contextual embedding model added nothing measurable in one test and about 5 MB in the probe.
- **Embedding assets:** already on the phone. The model loaded in 49 ms. Once, at the very start of the run, the check for the assets said they were missing (the benchmark test stopped there), although later checks in the same run found them. The simulator showed the same thing. A production version should check again later rather than trust one early answer.
- **The scrub:** all byte-for-byte deletion, interruption and stale-reference tests passed on iOS's SQLite 3.54.0, with FTS5's `secure-delete` available.
- **The index file in Caches:** Data Protection "complete until first user authentication", and the backup exclusion stuck.
- **Battery and heat:** over the whole 19-minute run (probe and retrieval together), the battery fell from 60% to 55% and the thermal state went from nominal to "fair". The phone felt warm, with no warning.

### Still Needs the iPhone

1. **First use in Airplane Mode.** Couldn't run: iOS won't launch a development build that `xcodebuild` has just reinstalled while offline ([iphone-validation.md](iphone-validation.md#the-session-6-december-2026) suggests another way). The assets were already on the phone, so the missing-assets case can't be reproduced on it anyway.
2. **Timings with nothing else running.** Run the retrieval tests on their own.
3. **The rest of the benchmark on the phone.** Only the date-policy variants were re-run there. Relevance is deterministic, and these matched the Mac exactly.
4. **Battery over a long indexing run on its own.** This run used 5% in 19 minutes of mixed model and indexing work.
5. **Real speech:** with the owner's agreement and on fictional recordings only, how recognition errors affect the keyword step.

## How It Was Measured

- **Hardware:** MacBook Pro (Mac16,8, M4 Pro, 24 GB), macOS 27.2, Xcode 27.2. `NLContextualEmbedding` English model, revision 1, 512 dimensions, 256-token limit, assets already installed. SQLite 3.54 with FTS5.
- **Data:** the #49 benchmark (116 entries, 43 questions, versions 1 and 1), and a five-year synthetic journal of 3,650 entries of about 250 words, remixed from the benchmark's own sentences with a fixed seed (fictional, used only for size and speed).
- **Code.** The engine was written in the test target for this research and moved into the app's package for Explore search (#66), unchanged in behavior; the harness and tests now use that copy. In `UnfoldKit/Sources/UnfoldKit/Search/`:
  - `Passages.swift`: passage splitting.
  - `RetrievalIndex.swift`: the SQLite index, sync, deletion and search.
  - `Embedding.swift`: the contextual embedding and late interaction.
  - `DateScope.swift`: reading periods from a question.
  - `PassageResolver.swift`: fingerprints, citations and the check against the current transcript.

  In `UnfoldKit/Tests/UnfoldKitTests/Retrieval/`:
  - `RetrievalIndexTests.swift`, `RetrievalSafetyTests.swift` and `DateScopeTests.swift`: lifecycle, interruption, stale-reference and date tests. They run with every `./scripts/test.sh`, using a fake embedder.
  - `RetrievalEvaluation.swift`: the opt-in measurement harness.
- **Raw output** of the final run: [retrieval-eval-output.md](retrieval-eval-output.md). Relevance scores are deterministic; times varied by up to 25% between runs, memory by a few MB.

To reproduce (needs the embedding assets; about ten minutes):

```sh
cd UnfoldKit
UNFOLD_RETRIEVAL_EVAL=1 UNFOLD_RETRIEVAL_SCALE=1 UNFOLD_RETRIEVAL_REPORT=/tmp/retrieval.md \
  swift test -c release -Xswiftc -enable-testing --filter RetrievalEvaluation
# Without UNFOLD_RETRIEVAL_SCALE, the five-year journal is skipped (about eight minutes).
```

## For the Next Issues

- **#51 Thought Threads:** use this search to find candidate entries, then spread them across time by date in Unfold's code. Search alone covered 0.78 of Trace periods, and only 0.63 on the Trace questions that don't repeat their key word.
- **#52 Evidence-backed answers:** send the top two or three passages per entry (not one) from the top five entries. That's about 15 passages of 40 words, roughly 800 tokens, well inside the 4,096-token budget #48 set. Saying "not found in what was searched" must come from the answer layer; search can't provide it, and nothing can say "not in your journal".
- **Both:** keep references as `IndexedPassage` or `Citation` (ranges and fingerprints, no text) and get words and context only through `PassageResolver`, so a re-transcribed or deleted entry can never be quoted.
- **A production version** needs, beyond this prototype: a place to call `sync` after transcription and `delete(entry:)` when the person deletes an entry, the Caches location (#59) with its backup exclusion checked on the iPhone, handling of other languages (the contextual model covers about 20 Latin-script languages, so check each language and fall back to keywords), and the privacy and security review this change requires. The rollback journal mode is settled under Which Files Hold the Words (#66). Whether stored fingerprints need a per-device key matters once citations are stored (#51, #52); search stores none.
