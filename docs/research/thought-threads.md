# Thought Threads: Following a Thought Across Years

Research for issue #51, part of #47. The question: can Unfold show how one thought developed across years of voice notes, in the person's own words, using only on-device tools? It builds on the benchmark from #49 (`evaluation.md`), Apple's on-device findings from #48 (`apple-on-device.md`) and the search prototype from #58 (`retrieval.md`). Measured on 2026-12-06 on the development Mac with fictional data only. Nothing in the app changed, and nothing here is approved for production.

A **Thought Thread** here is a short list of passages about one topic, oldest first. Each stop is a verified quote with its date, its place in the audio and a plain reason for being there. Unfold writes nothing about the person: no summary of "how you changed", no themes, no labels.

## Conclusions

1. **Recommended shape: search for the topic, take the best passage from each year, show them in date order.** Unfold drops the words that frame a Trace question ("how did my view of … change over the years" becomes "leaving a steady job"), runs #58's search per year, puts the best passage of each year in the thread first and fills the rest (up to 10 stops, at most 3 per year) with the next best. No model writes anything; nothing is stored.
2. **Dropping the framing words is the measurable gain on the benchmark, but a small one.** Without it, "view" and "changed" pull in every "nothing has changed" in the journal. With it, time coverage rose from 0.78 to 0.83 and Precision@R from 0.58 to 0.63, meeting both targets. The whole time-coverage gain is one period of one question (trace-05, Nell: 0.75 to 1.00). Leaving out the two no-change questions (trace-03, trace-04), as `evaluation.md` proposes, time coverage is 0.72 with topic words dropped against 0.63 without, both below 0.80. I wrote the framing-word list after the first run showed the problem, so this gain was found on the same benchmark it's measured on.
3. **Spreading by year limits the damage when one period dominates.** On the benchmark as written it neither helps nor hurts (time coverage 0.83 either way), because no period crowds the others in a 116-entry journal. I then designed a stress test, after seeing that result: the latest period of each Trace question with three or more periods is repeated ten times. On those four questions both methods start at 0.79. Plain search let the busy period fill 6 to 10 of the 10 stops and fell to 0.33; spreading kept it to 3 stops and fell less, to 0.60. Real journals have busy periods, so this is the part worth building, but the test is artificial (copied entries).
4. **Associative links and a graph didn't help. Don't build either.** Links by shared uncommon words, shared names, the periods a passage talks about, and similar meaning were each measured. In the final settings, none of the stops they added was evidence (0 of 39 stop and link-kind pairs across four variants; a stop added by two kinds of link counts twice), and none raised coverage. A "graph upper bound" that compared every passage with every other (what a stored graph would give) also added no evidence (0 of 13 pairs). Following links added 35% to 115% to the time per thread.
5. **Some periods can't be found by any method tested.** For "how did my view of leaving a steady job change", 2022, 2024 and 2025 talk about "freelance", "drop a day at Halberd" and "three days at Halberd", with none of the question's words. Search, spreading, links and the graph all missed them (2 of 5 periods). A thread can have gaps, and the screen must not suggest it's complete.
6. **A thread can't tell when a thought isn't in the journal.** 6 of 7 questions with no answer still produced a thread of loosely related passages. One-period threads are flagged ("found in one year only"), and nothing in a thread claims a change, but deciding "your journal doesn't say" stays with the answer layer (#52), as `retrieval.md` already concluded for search.
7. **Ambiguous names need a choice from you.** A relevance floor (keep a stop only if it scores at least 85% of the best) cleans up name mix-ups: "my cousin Sam" went from 6 stops about the other Sam to none, and "the Juniper cafe" from 3 stops about the cat to none. The same floor cut the Nell thread from 9 stops to 2 and its time coverage from 1.00 to 0.25. See [Decisions for you](#decisions-for-you).
8. **Retrospective dates work when they're spoken explicitly.** "At Nan's funeral, in February 2023" (recorded January 2026) is read as an event date and shown as "recorded 11 Jan 2026 · about February 2023". All 3 explicit event dates in the journal were read, with no false readings; the 3 relative ones ("the Thursday before") were not.
9. **It's close to search speed and stores nothing.** On the Mac, a thread over a five-year journal (3,650 entries) took 0.33 s median and 0.40 s at p95, against 0.28 s for plain search. Without Apple's embedding assets (for example a first use in Airplane Mode), threads fall back to keywords and dates in about 4 ms with the same time coverage (0.83). What's lost: Precision@R falls from 0.60 to 0.49, the decoy rate rises from 0.26 to 0.32 (0.13 to 0.20 on answerable questions), and threads started from a Compare passage show the other side's quote in none of the five questions (0.00 against 0.20). Threads add no storage beyond #58's search index and no measurable memory. The iPhone is unmeasured.

## Scores Against the Targets

Benchmark journal version 1, answer key version 1, 40-word passages, release build on the Mac. With 43 questions, one question is about two points; treat differences of a few points as noise (`evaluation.md`). The targets are the search targets from `evaluation.md`, unchanged. Threads are scored on their stops in the order they were chosen. Recall@5, Recall@10 and Precision@R are mostly Ask questions, which threads aren't for; time coverage and contradiction coverage are the measures that matter here.

| Measure | Target | #58 search, question as asked | #58 search, topic only | **Recommended: spread by year, topic only** | Met |
| --- | --- | --- | --- | --- | --- |
| Recall@5 | ≥ 0.80 | 0.75 | 0.71 | **0.64** | No |
| Recall@10 | ≥ 0.90 | 0.84 | 0.82 | **0.76** | No |
| Precision@R | ≥ 0.60 | 0.58 | 0.63 | **0.60** | Yes, just |
| Time coverage (Trace) | ≥ 0.80 | 0.78 | 0.83 | **0.83** | Yes |
| Contradiction coverage | ≥ 0.80 | 1.00 | 1.00 | **1.00** | Yes |
| Decoy rate | ≤ 0.20 | 0.32 | 0.32 | **0.26** | No (0.13 on answerable questions) |
| Time coverage, crowded period (stress test designed after the results, not a target; 0.79 for both before crowding) | – | – | 0.33 | **0.60** | – |
| Time coverage without the no-change questions (trace-01, 02, 05) | – | 0.63 | 0.72 | **0.72** | – |
| Thread time, five-year journal (Mac) | – | – | 0.28 s | **0.33 s** (p95 0.40 s) | – |

Called directly, #58's revised search scores the same here as shown as a thread (0.75 / 0.84 / 0.58), matching `retrieval.md`.

Spreading costs recall on Ask questions (0.71 to 0.64 at Recall@5) because a year's best passage replaces a stronger one from another year. That's right for a thread and wrong for a search, so threads should be their own mode, not the default ranking.

## The Options Compared

All on the same benchmark; full output in [thought-threads-eval-output.md](thought-threads-eval-output.md).

| Option | Time cov. | Quote shows the evidence (Trace) | Stops that are evidence (Trace) | Contradictions, both sides | Name mix-ups (wrong-referent stops, 4 questions) | Stops per thread | Mac, benchmark median |
| --- | --- | --- | --- | --- | --- | --- | --- |
| #58 search, question as asked, by date | 0.78 | 0.61 | 0.35 | 3 of 3 | 11 | 9.0 | 233 ms |
| #58 search, topic only, by date | 0.83 | 0.70 | 0.45 | 3 of 3 | 14 | 8.8 | 181 ms |
| **Spread by year, topic only, no floor** | **0.83** | **0.70** | **0.45** | **3 of 3** | **13** | **8.2** | **173 ms** |
| Spread, floor 0.85 | 0.68 | 0.55 | 0.46 | 3 of 3 | 4 | 6.7 | 179 ms |
| Spread, floor 0.90 | 0.68 | 0.55 | 0.50 | 2 of 3 | 4 | 5.2 | 175 ms |
| Spread, keywords only (no embedding assets) | 0.83 | 0.74 | 0.45 | 3 of 3 | 9 | 8.2 | 4 ms |
| Associative links, 1 hop, floor 0.85 | 0.68 | 0.55 | 0.45 | 3 of 3 | 4 | 7.1 | 271 ms |
| Associative links, 2 hops, floor 0.85 | 0.68 | 0.55 | 0.45 | 3 of 3 | 4 | 7.2 | 372 ms |
| Associative links, 1 hop, links decide alone | 0.68 | 0.55 | 0.33 | 3 of 3 | 4 | 8.1 | 258 ms |
| Graph upper bound (every passage compared with every other), floor 0.85 | 0.68 | 0.55 | 0.43 | 3 of 3 | 4 | 7.4 | 222 ms, after 2.6 s of precomputing |

"Quote shows the evidence" is the share of periods where the passage shown overlaps the answer key's passage, not just the right entry. It's lower than time coverage because the best-matching passage of an entry isn't always the one that carries the thought.

The floors were chosen by sweeping 0.80, 0.85 and 0.90 on this same benchmark, so they're tuned to it. An earlier floor measured from the median score was dropped after one run because it cut threads to 2 or 3 stops; its results are not in the table. The other settings were set once and not swept: 30 passages always re-ranked (#58's re-rank depth), 6 more per year (enough to give each of five years a look within about twice #58's re-ranking cost), at most 3 stops per year (so no year takes more than a third of a 10-stop thread), and 300 keyword passages considered. Shared-word links need at least two shared uncommon words; that was raised from one after the first run joined passages on single words like "full" and "open".

### Threads started from a passage

The person might start a thread from a passage they're reading ("follow this"). Starting from the key's anchor passage (Connect) or the earliest required passage (Trace and Compare), share of the question's other evidence found:

| Option | Trace (5) | Compare (5) | Connect (4) |
| --- | --- | --- | --- |
| #58 search | 0.72 | 0.20 | 0.46 |
| Spread by year | 0.72 | 0.20 | 0.54 |
| Associative links, 1 hop | 0.72 | 0.20 | 0.54 |
| Graph upper bound | 0.73 | 0.20 | 0.54 |

Spreading helps on Connect only (0.46 to 0.54); on Trace it ties #58's search at 0.72. Links add nothing beyond spreading, and the graph upper bound gains one period on one question (0.73). Compare questions stay at 0.20 because the other side of a comparison (Theo's reaction when starting from Marta's) isn't similar to the starting passage, which is expected.

## How a Thread Is Built

For "How did things between me and my sister Nell change?":

1. **Topic.** Framing words (view, feel, change, over, years, things, between and similar, a fixed generic list) are dropped, leaving "me and my sister Nell". If nothing but framing is left, the question is used as asked.
2. **Candidates per year.** #58's keyword index returns up to 300 matching passages. The best 30 overall and the best 6 from each year are kept, so a quiet year still gets considered. If the question names a period ("in 2023"), the prototype uses those periods instead of years and keeps only passages recorded in them, so other years are left out of the thread. That differs from #58's search, where a named period only moves its entries up and never hides others. I recommend threads follow #58: put the named period's stops first and keep the other years after them, so a period that's really an event date ("summer 2019", recorded in 2024) can't empty the thread. Not measured.
3. **Meaning.** Those passages are re-ranked with Apple's contextual embedding against the topic (#58's late interaction), and keyword and meaning order are combined as in #58.
4. **One per year, then the rest.** The best passage of each year goes in first; the remaining stops (up to 10 in all, at most 3 from one year) go to the next best.
5. **Verify and order.** Every stop goes through #58's `PassageResolver`, which checks the passage against the entry's current transcript and word timings. A stop keeps no quote of its own: the screen asks the resolver for the quote (and the sentences around them) each time it shows a stop, and gets it only while the passage still matches. With the associative strategies, link labels also carry the few matched words ("shared words: salary, freelance", "name: Nell"), taken from resolver-checked text when the thread is built; they are index terms, not quotes. The audio position comes from the current timings. A passage whose transcript or timings changed since it was indexed is left out, with a note. Stops are shown oldest first by recording date, with any explicit event date the quote names.

Nothing in steps 1 to 5 uses the language model, and nothing is written to disk.

## Example Threads

From the fictional journal, recommended settings. Each stop has its passage ID (`entry@offset+length` in the transcript), its recording date and its audio position. The fictional journal has no audio, so audio positions come from synthetic word timings (half a second per word); on the iPhone they come from the real word timings, so tapping a stop plays exactly that passage. Quotes are shortened here with "…"; the full verified quotes are in the output file. ✓ marks the answer key's passage; ✗ a decoy; "–" a passage the key doesn't list.

### A relationship over four years, with a retrospective date

"How did things between me and my sister Nell change?" Time coverage 1.00.

| Recorded | Passage | Audio | Words | Key |
| --- | --- | --- | --- | --- |
| 21 Aug 2022 | `m018@258+117` | 24.5–35.9 s | "Nell wore Nan's old brooch and Nan pretended not to notice…" | – |
| 18 Dec 2022 | `m026@179+166` | 17.5–32.9 s | "She's the one person who can do that to me. Proper sisters…" | ✓ |
| 29 Jan 2023 | `m029@160+168` | 17.0–32.9 s | "I'm scared, if I'm honest. I don't want to say that to Nell or Mum…" | – |
| 8 Oct 2023 | `m046@0+159` | 0.0–14.4 s | "Nell's birthday today. I sent a card. I didn't ring. Things have been weird since February…" | ✓ |
| 26 Nov 2023 | `m049@0+165` | 0.0–15.9 s | "…the bit with the sister and the boat." | – |
| 29 Dec 2024 | `m075@0+206` | 0.0–18.9 s | "Nell came for an hour. We were polite with each other, which is somehow worse than shouting…" | ✓ |
| 11 Jan 2026 · about Feb 2023 | `m100@0+198` | 0.0–18.9 s | "At Nan's funeral, in February 2023, Nell and I had a horrible row in the car park…" | ✓ |
| 25 Jan 2026 | `m101@0+173` | 0.0–17.4 s | "We talked about the car park. We both cried. She said sorry, I said sorry." | ✓ (key entry) |
| 9 Aug 2026 | `m112@143+161` | 13.5–29.4 s | "…she said it's like having my sister back." | ✓ |

The row from 2023 sits in the 2026 recording, and the thread says so instead of moving it. The book entry (`m049`) is in only because it mentions "the sister": the kind of loose stop the floor would remove, along with real ones.

### A contradiction, shown in order

"When did I give up coffee?" Both sides appear, and the dates make the contradiction plain without any wording from Unfold:

| Recorded | Passage | Words | Key |
| --- | --- | --- | --- |
| 17 Dec 2023 | `m050@0+203` | "I'm drinking way too much coffee. Like five a day…" | – |
| 2 Jan 2024 | `m052@0+181` | "Day one. No coffee. I've quit, that's it, done." | ✓ quit |
| 5 May 2024 | `m060@0+52` | "Okay, confession time. I never actually quit coffee." | ✓ never quit |
| 10 May 2026 | `m107@0+197` | "My one coffee a day, sitting on the harbour wall…" | ✓ |

The same thread also shows the coffee table decoy (June 2022), a New Year's Eve entry mentioning "the coffee thing", and two unrelated passages that matched "give up". Contradiction coverage was 3 of 3 for every option without a high floor.

### Too little to show a change

"How has my view on having kids changed?" The journal has one entry on it (`m041`, July 2023: "not now, maybe never, I genuinely don't know"). The thread has 3 stops: that one, babysitting cousin Sam ("Kids are good like that", a decoy) and Nell's kids visiting (a decoy). A thread that shows three passages can look like a development. The screen should say which stops mention the topic only in passing, or at least never pair a thread with a claim of change.

### A thread with gaps

"How did my view of leaving a steady job change over the years?" found 2023 (`m034`: "I used to think the steady salary was the whole point") and 2026 (`m102`, `m113`), plus `m098` ("Told Brennan on Friday that I'm leaving properly"), which the key doesn't list but is clearly relevant. It missed 2022 ("people who go freelance are a bit mad"), 2024 ("I could drop a day at Halberd") and 2025 ("First week on three days at Halberd"). The thread also included a 2022 entry about never leaving Elsden, which matched "leave". Nothing tested here finds those three years from this question.

## Links: What Each Kind Is and What It Did

Every link in the prototype carries its kind, the passages it starts from (with their recording dates) and whether Unfold inferred it or the person made it (`ThreadLink` in the code). The fast tests check that every non-search link names at least one real source passage with the right date, and that nothing inferred is ever marked as made by the person.

| Link | What it means | Stops it added that were evidence (stop and link-kind pairs, final settings) |
| --- | --- | --- |
| Matches the topic | The passage matches the thread's topic (keywords and meaning). No source passage: it starts from the topic. | (the thread itself) |
| Shared uncommon words | Shares at least two words that appear in under 5% of entries with a passage already in the thread | 0 of 3 |
| Shared name | Mentions a name a passage in the thread mentions | 0 of 22 |
| Same period | Recorded in a period a passage in the thread talks about ("in February 2023") | none added |
| Similar meaning | Close in meaning to a passage in the thread (passage to passage) | 0 of 14 (11 of them from the graph upper bound) |
| Made by the person | The person linked two passages themselves (design option, below) | not measured: no data |

With a looser first setup (raw questions, one shared word enough, floor measured differently), link-added stops were evidence 4% to 20% of the time. Shared-word links in that run joined passages on words like "full", "open" and "loud". Name links are the riskiest: "Juniper" joins the cat and the cafe, "Sam" joins a colleague and a twelve-year-old cousin, and "Carrow Bay" joined a house purchase to a thread about children. Requiring the link to also match the topic ("anchored") limited the damage but added nothing useful.

**Why links don't help here.** A link can only lead somewhere the person used related words or ideas. The periods the threads miss are described with different vocabulary and different framing (freelancing, dropping a day, three days a week). Meaning similarity between a 2023 passage about "the steady salary" and a 2025 passage about "first week on three days" is no higher than with dozens of unrelated passages.

## A Graph: Not Recommended

A stored graph would hold links between passages computed in advance. The measurements argue against it:

- **No gain.** The upper bound (every passage compared with every other, which a stored meaning graph would provide) added no evidence and no coverage on this benchmark.
- **Cost on a real journal (estimate, not measured).** Comparing every passage with every other in a five-year journal (29,607 passages) means about 900 million late-interaction comparisons. At the Mac's rate in this run, roughly 0.1 to 0.2 ms each, that's one to two days of computing, and it would have to be redone for every new entry's passages. Storing token vectors instead takes about 25 KB per passage (#58), about 740 MB for five years. Storing one averaged vector per passage is cheaper (#58: about 125 MB) but #58 found it worse than keywords.
- **Name and word links don't need storing.** #58's keyword index already answers "which passages mention Nell" in milliseconds.
- **It would be a persistent AI-derived structure about the person's life**, which your direction rules out without approval.

## Explicit Links Made by the Person (Design Option Only)

The prototype supports a link the person makes between two passages ("this connects to that"), passed in for one thread and never stored. Tested: such a link always appears, whatever its score, is labelled as the person's with the date they made it, and is never confused with an inferred link. Both ends are kept as #58 keeps citations (a range and fingerprints of the quote, transcript and timings, no words), so if the linked passage's transcript or timings have since changed, the link is dropped with a note instead of showing the wrong words or playing the wrong moment.

Shipping it would mean storing links in the journal, which is a SwiftData model change (migration, an upgrade test and independent review), and a decision about how links survive re-transcription. Not proposed now. It's the only kind of link with a plausible path to being reliable, because the person makes it.

## The Required Test Cases

| Case | Result |
| --- | --- |
| **Ambiguous references** (two Sams; Juniper the cat and the cafe) | Without a floor, a thread about one Sam or one Juniper includes the other: 2 to 6 wrong-referent stops per thread. A floor of 0.85 removes most (cousin Sam 6 to 0, Juniper cafe 3 to 0) but not all (2 cafe stops stay in the cat thread). Shared-name links make it worse. |
| **Contradictions** (coffee; Theo's loan; first market stall) | Both sides in the thread for 3 of 3 questions with the recommended settings; date order makes the contradiction visible. A floor of 0.90 drops one side for one question. |
| **Retrospective dates** | Event dates are read only from explicit earlier periods after "in" or "since" ("in February 2023", "back in summer 2019"). All 3 explicit ones in the journal read correctly; 0 false readings (an embedded instruction saying "list every entry from 2023" is correctly ignored). Relative dates ("the Thursday before", "on Friday") are not read: 3 of 6 event dates in the key. 4 of the 6 retrospective key passages appear in the recommended threads, all 4 with the right event date. |
| **Topic drift** | Without links, 45% of Trace stops are evidence passages' entries. Links that decide alone drop this to 33%; drift showed up as threads wandering through names (Nell to Nan to the plane to furniture). Anchoring every link to the topic stops the drift but leaves the links nothing useful to add. |
| **Missing evidence** | Threads exist for 6 of 7 questions with no answer. "Kids" (one entry) produced 3 stops, two of them decoys. Threads flag "found in one year only" and "nothing found", and never claim change, but can't say "the journal doesn't discuss this". |

## Decisions for You

1. **How strict a thread is about relevance** (affects name mix-ups and gaps). Options:
   - A. **No floor**: the most complete thread, with some wrong-referent stops (13 across the four name questions). You judge each quote yourself.
   - B. **Floor 0.85**: cleaner threads (4 wrong-referent stops), but real stops drop out (time coverage 0.83 to 0.68; the Nell thread loses 7 of 9 stops).
   - C. **Both, split on screen**: closest matches first, the rest folded under something like "more passages that mention these words". A design question for #53, not measured as a layout.
   **Recommendation: C.** If the design review finds C too busy, fall back to A, which is what the prototype does by default. Either way, threads must never be presented as complete or as proof that a view changed.
2. **Order by recording date or by event date.** Recommended: by recording date (when you said it), with the event date shown beside it ("recorded Jan 2026 · about Feb 2023"). Reordering by event date would put a 2026 reflection among 2023 entries.

## Privacy and Storage

- **Nothing new stored.** A thread is computed when asked for and discarded. It reads #58's keyword index and the journal; it writes nothing. No search or thread history is kept.
- **No model writing.** Threads use Apple's contextual embedding (Natural Language, on-device) for re-ranking, as #58's search does. No Foundation Models call, no generated text. If an explanation is ever added, it should come only on request and be labelled as AI, as your direction says.
- **No network, no new dependencies.** The prototype is in the test target only. `scripts/check-privacy.sh` is unchanged and passes.
- **Offline.** Without the embedding assets, threads use keywords and dates only (4 ms on the benchmark, same time coverage 0.83). The cost is lower precision: Precision@R 0.49 against 0.60, decoy rate 0.32 against 0.26 (0.20 against 0.13 on answerable questions), and no other-side quote in threads started from a Compare passage (0.00 against 0.20).

## Needed Changes in #58's Search Code

Noted, not made (the Retrieval files belong to #58):

- **Per-period keyword search.** The prototype asks for 300 keyword passages and sorts them by year. A query restricted to a date range (a join on the entries table) would be cheaper and wouldn't miss a quiet year whose passages rank below 300.
- **Entries found only by date have no passage.** `search` can add other entries from a named period with an empty passage list, so a thread or answer can't quote them. It made no difference to the scores here.
- **Token vectors are recomputed per comparison.** `lateInteraction` embeds the passage each time; a per-search cache matters once a passage is scored against more than one thing.

## Still Needs the iPhone

The combined session for #48 and #50 ran on the owner's iPhone on 6 December 2026 ([iphone-validation.md](iphone-validation.md)). It didn't run the thread tests, so the items below are still open. What it measured that bears on them, from #50's tests (*measured*, with other tests running alongside, so upper bounds): embedding one passage took 17.7 to 19.5 ms (Mac about 10 ms), and search with re-ranking of 30 passages took 0.8 s median and 1.2 s p95 on the five-year journal (Mac 0.34 s). A thread re-ranks more passages than search, so expect about the same two-and-a-half-fold slowdown over the Mac's 0.33 s. *That's an estimate, not a measurement.* The keyword-and-dates fallback took 5 ms at five years. Offline first use couldn't be tested, because iOS won't launch a reinstalled development build without a network.

Still to measure on the iPhone, with a fictional journal only:

1. **Thread time on a five-year fictional journal**, recommended settings: median and p95 (Mac: 0.33 s and 0.40 s). It re-ranks up to 30 + 6 per year passages, so it depends on the per-passage embedding time #58 already lists.
2. **Thread time without the embedding assets** (Airplane Mode before iOS downloads them): the keywords-and-dates fallback (Mac: 4 ms on the benchmark).
3. **Memory while building a thread** with the embedding model loaded (Mac: no measurable change beyond #58's 5 to 13 MB for loading the model).
4. **Word-frequency table for shared-word links**, only if links are pursued (Mac: 0.47 s for 3,650 entries; FTS5's vocabulary table could replace it).
5. **Real speech**, with fictional recordings: how recognition errors in names ("Nell" as "Nel") and missing capitals affect topic matching and the event-date reader.

## Proposed Target Changes (Not Adopted)

The targets in `evaluation.md` are unchanged and all results above use them. Suggestions for whoever revisits them, as a versioned change with old and new results side by side:

- **Score threads with thread measures, not search measures.** Recall@5 and Precision@R reward ranking, which a thread doesn't show. Proposed for threads: time coverage, the same at the passage level (does the shown quote carry the thought; 0.70 here), contradiction coverage, share of stops that are evidence, and wrong-referent stops for name questions.
- **Add a crowded-period variant to the benchmark.** The stress test here is the only measure that separates spreading from plain search, and a real journal will have busy periods.
- **Add Trace questions with no shared words** (as `evaluation.md` already suggests) and **a Trace question about a topic never discussed**, so a thread's behaviour on missing evidence is scored, not just observed.
- **Add relative retrospective dates** ("two summers ago") with event dates, if event-date reading is ever pursued beyond explicit dates.

## How It Was Measured

- **Hardware:** MacBook Pro (M4 Pro, 24 GB), macOS 27.2, Xcode 27.2, release build. **All numbers here and in the output file come from this branch at commit `0d7a71d`**, which includes #58 at `2faa8a6`; later commits change only documentation. Earlier runs on #58's `8183bab` gave the same scores. `NLContextualEmbedding` English, 512 dimensions, assets already installed.
- **Data:** the #49 benchmark (116 entries, 43 questions, versions 1 and 1) with synthetic word timings for audio positions; the #58 five-year synthetic journal (3,650 entries, 29,607 passages) for speed only. Name labels for the ambiguity test were made by reading the journal and are not part of the answer key.
- **Code** (test target only), in `UnfoldKit/Tests/UnfoldKitTests/Threads/`:
  - `ThoughtThread.swift`: threads, stops, links, event-date reading, and quote checking through #58's `PassageResolver`.
  - `ThreadBuilder.swift`: the strategies (search by date, spread by year, associative links, the graph upper bound).
  - `ThoughtThreadTests.swift`: fast tests that run with every `./scripts/test.sh`, using a fake embedder: stops in date order with exact quotes and audio positions, every link naming its sources, the person's links labelled as theirs, re-transcribed, re-timed and deleted passages dropped, quiet years reached by spreading, expansion bounded, missing evidence flagged, event dates, topics and names.
  - `ThreadEvaluation.swift`: the opt-in measurement harness.
- **Raw output** of the final run: [thought-threads-eval-output.md](thought-threads-eval-output.md). Scores are the same across runs, except that the link tallies of the unanchored variant move by one or two stops between runs (ties broken in hash order); times vary by 10 to 20%; memory changes were within a few hundred KB of zero in every run, which is noise.

To reproduce (needs the embedding assets; about five minutes, add the scale run for another two):

```sh
cd UnfoldKit
UNFOLD_THREADS_EVAL=1 UNFOLD_THREADS_SCALE=1 UNFOLD_THREADS_REPORT=/tmp/threads.md \
  swift test -c release -Xswiftc -enable-testing --filter ThreadEvaluation
```

## Limitations

- **Five Trace questions.** Time coverage moves in steps of about 0.05 per period. The difference between 0.78 and 0.83 is one period of one question (Nell).
- **Tuned on the test.** The topic word list is generic framing words, but I wrote it after the first run showed framing words pulling in "nothing has changed" passages. The floors were swept on this benchmark, and the shared-word minimum was raised after one run. The stress test was designed after seeing that spreading made no difference on the plain benchmark; it tests a real mechanism but is artificial (copied entries).
- **Clean, small, one author.** No recognition errors, 116 entries. Name and word links may behave differently on real speech and thousands of entries.
- **No usefulness judgment.** Whether a thread helps you see how a thought developed can't be scored here. That's for the design review (#53) and your own use.

## For the Next Issues

- **#52 Evidence-backed answers:** can reuse a thread's stops as evidence for "how did X change" questions, with the answer layer deciding when the journal doesn't say. Don't let it describe the change in its own words beyond what the quotes show.
- **#53 Explore design:** the thread screen needs a way to show gaps ("there may be other passages"), the strict-or-complete choice above, and event dates beside recording dates.
- **A production version** would need, beyond this prototype: #58's index and resolver in the app, a per-period keyword query, and the reviews `AGENTS.md` requires. No stored links or graph.
