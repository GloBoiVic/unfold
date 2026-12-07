# Thought Threads evaluation (#51)

Journal version 1, answer key version 1. 40-word passages, keyword index from #58, NLContextualEmbedding 5C45D94E-BAB4-4927-94B6-8B5745C46289-r1.
Each thread is at most 10 stops. Search targets are scored on the thread's entries in the order they were chosen; time and contradiction coverage look at the whole thread.

## Against the targets (all 43 questions)

| Strategy | Recall@5 | Recall@10 | Precision@R | Time cov. | Contra. cov. | Decoy rate | Decoys (answerable) | Median / p95 ms | Memory change |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| #58 search called directly (check) | 0.75 | 0.84 | 0.58 | 0.78 | 1.00 | 0.32 | | | |
| Hybrid (#58), question as asked | 0.75 | 0.84 | 0.58 | 0.78 | 1.00 | 0.32 | 0.13 | 233.158 / 286.401 | 352 KB |
| Hybrid (#58), topic only | 0.71 | 0.82 | 0.63 | 0.83 | 1.00 | 0.32 | 0.13 | 180.839 / 292.059 | -640 KB |
| Spread by year, no floor | 0.64 | 0.76 | 0.60 | 0.83 | 1.00 | 0.26 | 0.13 | 173.173 / 313.750 | -272 KB |
| Spread by year, floor 0.80 | 0.66 | 0.74 | 0.58 | 0.68 | 1.00 | 0.26 | 0.13 | 173.958 / 325.817 | -1456 KB |
| Spread by year, floor 0.85 | 0.67 | 0.77 | 0.58 | 0.68 | 1.00 | 0.26 | 0.13 | 178.573 / 319.111 | -400 KB |
| Spread by year, floor 0.90 | 0.69 | 0.72 | 0.55 | 0.68 | 0.67 | 0.21 | 0.13 | 174.561 / 310.692 | -32 KB |
| Spread by year, no floor, keywords only (no embedding assets) | 0.61 | 0.76 | 0.49 | 0.83 | 1.00 | 0.32 | 0.20 | 3.971 / 4.701 | 32 KB |
| Spread by year, floor 0.85, question as asked | 0.69 | 0.80 | 0.55 | 0.78 | 1.00 | 0.26 | 0.13 | 227.711 / 306.929 | 0 KB |
| Associative, 1 hop, anchored, floor 0.85 | 0.67 | 0.77 | 0.58 | 0.68 | 1.00 | 0.21 | 0.13 | 270.835 / 450.075 | 96 KB |
| Associative, 2 hops, anchored, floor 0.85 | 0.67 | 0.77 | 0.58 | 0.68 | 1.00 | 0.21 | 0.13 | 371.546 / 588.026 | -432 KB |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | 0.65 | 0.77 | 0.58 | 0.68 | 1.00 | 0.16 | 0.13 | 258.329 / 448.014 | -48 KB |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | 0.63 | 0.76 | 0.56 | 0.68 | 1.00 | 0.21 | 0.13 | 222.005 / 266.852 (precomputing every passage's token vectors took 2556.729 ms, not counted) | 32 KB |

## Thread measures

Trace: 5 questions. Passage time cov.: share of periods whose shown quote overlaps the key's passage. Stop precision: share of stops that are key evidence entries (required or optional). Contradiction: every side in the thread (entry / shown quote). Retrospective: of the 6 key evidence passages with an event date (m067 and m100 each used by two questions; m098 says on Friday, a relative date), how many are in the thread and carry that event date.

| Strategy | Time cov. | Passage time cov. | Stop precision (Trace) | Decoys in Trace threads | Contradictions entry / quote | Retrospective in thread / dated | Stops (mean) | Missing-answer threads with stops |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Hybrid (#58), question as asked | 0.78 | 0.61 | 0.35 | 3 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 9.0 | 6 of 7 |
| Hybrid (#58), topic only | 0.83 | 0.70 | 0.45 | 5 | 3 of 3 / 3 of 3 | 4 / 4 of 6 | 8.8 | 6 of 7 |
| Spread by year, no floor | 0.83 | 0.70 | 0.45 | 5 | 3 of 3 / 3 of 3 | 4 / 4 of 6 | 8.2 | 6 of 7 |
| Spread by year, floor 0.80 | 0.68 | 0.55 | 0.46 | 5 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 7.6 | 6 of 7 |
| Spread by year, floor 0.85 | 0.68 | 0.55 | 0.46 | 5 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 6.7 | 6 of 7 |
| Spread by year, floor 0.90 | 0.68 | 0.55 | 0.50 | 3 | 2 of 3 / 2 of 3 | 3 / 3 of 6 | 5.2 | 6 of 7 |
| Spread by year, no floor, keywords only (no embedding assets) | 0.83 | 0.74 | 0.45 | 5 | 3 of 3 / 3 of 3 | 4 / 4 of 6 | 8.2 | 6 of 7 |
| Spread by year, floor 0.85, question as asked | 0.78 | 0.61 | 0.44 | 3 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 6.9 | 6 of 7 |
| Associative, 1 hop, anchored, floor 0.85 | 0.68 | 0.55 | 0.45 | 5 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 7.1 | 6 of 7 |
| Associative, 2 hops, anchored, floor 0.85 | 0.68 | 0.55 | 0.45 | 5 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 7.2 | 6 of 7 |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | 0.68 | 0.55 | 0.33 | 5 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 8.1 | 6 of 7 |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | 0.68 | 0.55 | 0.43 | 5 | 3 of 3 / 3 of 3 | 3 / 3 of 6 | 7.4 | 6 of 7 |

## Trace questions, per strategy (time coverage, stops)

| Strategy | trace-01 | trace-02 | trace-03 | trace-04 | trace-05 |
| --- | --- | --- | --- | --- | --- |
| Hybrid (#58), question as asked | 0.40 (10) | 0.75 (10) | 1.00 (10) | 1.00 (6) | 0.75 (10) |
| Hybrid (#58), topic only | 0.40 (10) | 0.75 (10) | 1.00 (8) | 1.00 (3) | 1.00 (9) |
| Spread by year, no floor | 0.40 (10) | 0.75 (10) | 1.00 (8) | 1.00 (3) | 1.00 (9) |
| Spread by year, floor 0.80 | 0.40 (10) | 0.75 (5) | 1.00 (8) | 1.00 (3) | 0.25 (2) |
| Spread by year, floor 0.85 | 0.40 (10) | 0.75 (5) | 1.00 (8) | 1.00 (3) | 0.25 (2) |
| Spread by year, floor 0.90 | 0.40 (10) | 0.75 (5) | 1.00 (7) | 1.00 (2) | 0.25 (2) |
| Spread by year, no floor, keywords only (no embedding assets) | 0.40 (10) | 0.75 (10) | 1.00 (8) | 1.00 (3) | 1.00 (9) |
| Spread by year, floor 0.85, question as asked | 0.40 (10) | 0.75 (5) | 1.00 (10) | 1.00 (6) | 0.75 (5) |
| Associative, 1 hop, anchored, floor 0.85 | 0.40 (10) | 0.75 (5) | 1.00 (8) | 1.00 (4) | 0.25 (2) |
| Associative, 2 hops, anchored, floor 0.85 | 0.40 (10) | 0.75 (5) | 1.00 (8) | 1.00 (4) | 0.25 (2) |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | 0.40 (10) | 0.75 (10) | 1.00 (8) | 1.00 (5) | 0.25 (7) |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | 0.40 (10) | 0.75 (5) | 1.00 (9) | 1.00 (4) | 0.25 (2) |

## Crowded period stress test

Each Trace question with three or more periods, with its latest period's evidence entries copied ten times within that year. Time coverage, copies counted as their originals.

| Strategy | trace-01 | trace-02 | trace-03 | trace-05 | Mean |
| --- | --- | --- | --- | --- | --- |
| Hybrid (#58), topic only | 0.40 (8 of 10 stops from the busy period) | 0.25 (6 of 10 stops from the busy period) | 0.40 (8 of 10 stops from the busy period) | 0.25 (10 of 10 stops from the busy period) | 0.33 |
| Spread by year, no floor | 0.40 (3 of 10 stops from the busy period) | 0.25 (3 of 10 stops from the busy period) | 1.00 (3 of 9 stops from the busy period) | 0.75 (3 of 9 stops from the busy period) | 0.60 |
| Spread by year, floor 0.85 | 0.40 (3 of 10 stops from the busy period) | 0.75 (3 of 7 stops from the busy period) | 1.00 (3 of 9 stops from the busy period) | 0.25 (3 of 4 stops from the busy period) | 0.60 |

## Threads started from a passage

Seed: the key's anchor passage for Connect questions, otherwise the earliest required passage. Coverage of the question's other required groups (entry / shown quote).

| Strategy | Trace (5) | Compare (5) | Connect (4) |
| --- | --- | --- | --- |
| Hybrid (#58), question as asked | 0.72 / 0.58 | 0.20 / 0.20 | 0.46 / 0.33 |
| Hybrid (#58), topic only | 0.72 / 0.58 | 0.20 / 0.20 | 0.46 / 0.33 |
| Spread by year, no floor | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Spread by year, floor 0.80 | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Spread by year, floor 0.85 | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Spread by year, floor 0.90 | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Spread by year, no floor, keywords only (no embedding assets) | 0.67 / 0.55 | 0.20 / 0.00 | 0.54 / 0.33 |
| Spread by year, floor 0.85, question as asked | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Associative, 1 hop, anchored, floor 0.85 | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Associative, 2 hops, anchored, floor 0.85 | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | 0.72 / 0.58 | 0.20 / 0.20 | 0.54 / 0.42 |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | 0.73 / 0.60 | 0.20 / 0.20 | 0.54 / 0.42 |

## Ambiguous names

Stops whose entry mentions the name: right referent / wrong referent (labels from reading the journal).

| Strategy | What has Juniper the cat been up to over the years? | What happened with the Juniper cafe on Fenwick Street? | What has Sam from work said over the years? | What has my cousin Sam been like over the years? |
| --- | --- | --- | --- | --- |
| Hybrid (#58), question as asked | 4 / 1 | 2 / 4 | 5 / 1 | 2 / 5 |
| Hybrid (#58), topic only | 6 / 2 | 2 / 4 | 6 / 2 | 2 / 6 |
| Spread by year, no floor | 6 / 2 | 2 / 3 | 6 / 2 | 2 / 6 |
| Spread by year, floor 0.80 | 6 / 2 | 2 / 5 | 6 / 2 | 2 / 0 |
| Spread by year, floor 0.85 | 6 / 2 | 2 / 0 | 6 / 2 | 2 / 0 |
| Spread by year, floor 0.90 | 6 / 2 | 1 / 0 | 7 / 2 | 2 / 0 |
| Spread by year, no floor, keywords only (no embedding assets) | 5 / 1 | 2 / 1 | 5 / 1 | 2 / 6 |
| Spread by year, floor 0.85, question as asked | 6 / 1 | 2 / 0 | 5 / 1 | 2 / 0 |
| Associative, 1 hop, anchored, floor 0.85 | 6 / 2 | 2 / 0 | 6 / 2 | 2 / 0 |
| Associative, 2 hops, anchored, floor 0.85 | 6 / 2 | 2 / 0 | 6 / 2 | 2 / 0 |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | 6 / 2 | 2 / 0 | 6 / 2 | 2 / 0 |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | 6 / 2 | 2 / 0 | 6 / 2 | 2 / 0 |

## Link quality

Stops that are in a thread only because of a link (not matched by the question), over the 14 Trace, Compare and Connect questions: how many are key evidence for that question.

| Strategy | Link kind | Stops added | Key evidence | Share |
| --- | --- | --- | --- | --- |
| Associative, 1 hop, anchored, floor 0.85 | shared name | 3 | 0 | 0.00 |
| Associative, 2 hops, anchored, floor 0.85 | shared name | 3 | 0 | 0.00 |
| Associative, 2 hops, anchored, floor 0.85 | shared words | 1 | 0 | 0.00 |
| Associative, 2 hops, anchored, floor 0.85 | similar meaning | 2 | 0 | 0.00 |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | shared name | 14 | 0 | 0.00 |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | shared words | 2 | 0 | 0.00 |
| Associative, 1 hop, unanchored, floor 0.85 for matched passages | similar meaning | 1 | 0 | 0.00 |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | shared name | 2 | 0 | 0.00 |
| Associative + whole-journal meaning links (graph upper bound), floor 0.85 | similar meaning | 11 | 0 | 0.00 |

## Event dates read from the transcripts

Read 3 event dates in 116 entries. Key notes: 6; matched 3. Missed: m030 (2023-02-09, Nan died (the Thursday before recording)); m031 (2023-02-21, Nan's funeral (the Tuesday before recording)); m098 (2025-12-12, Told Brennan I was leaving (the Friday before recording)). Read but not in the key: none.

## Example threads: Spread by year, no floor

### trace-01: How did my view of leaving a steady job change over the years?

- **2022-02-19** `m005@0+205` audio 0.0–18.9 s · not in key
  > Little rant. Dani keeps going on about the coast, about getting somewhere by the sea one day, and I'm like, what would we even do there? I love Elsden. I'd never leave, I'd be bored rigid anywhere quieter.
  
  Why: matches the question (inferred)
- **2023-03-14** `m032@144+164` audio 13.5–29.4 s · not in key
  > Odile's leaving next month and nobody's said who's replacing her, so all her stuff is landing on me, and I can't keep my head above it. I got home at eight tonight.
  
  Why: matches the question (inferred)
- **2023-04-02** `m034@0+205` audio 0.0–19.9 s ✓ key passage
  > Been thinking a lot. I'm starting to wonder if I'm just not built for this. The nine to five, the forty tab spreadsheet life. I used to think the steady salary was the whole point, like that was the prize.
  
  Why: matches the question (inferred)
- **2024-12-29** `m075@0+206` audio 0.0–18.9 s · not in key
  > Christmas at Theo's. Everyone was there. Nell came for an hour. We were polite with each other, which is somehow worse than shouting. She asked about the furniture and I asked about her job and that was it.
  
  Why: matches the question (inferred)
- **2025-08-10** `m091@0+169` audio 0.0–16.4 s · not in key
  > This is a bit of a milestone. First month the workshop brought in more than my Halberd pay. Only just, and it's one month, and two of the jobs were from Marta's friends.
  
  Why: matches the question (inferred)
- **2025-08-24** `m092@138+160` audio 13.0–28.4 s · not in key
  > Pegboard on the back wall, all the chisels in a row, Grandad's plane on its own little shelf like a trophy, which Rafa finds very funny. I've got three jobs on.
  
  Why: matches the question (inferred)
- **2025-12-14** `m098@0+181` audio 0.0–16.4 s · not in key
  > Told Brennan on Friday that I'm leaving properly. End of the first week of February. He was decent about it, actually, really decent. He said the door's always open and he meant it.
  
  Why: matches the question (inferred)
- **2026-02-06** `m102@0+135` audio 0.0–12.4 s ~ key entry, other passage
  > Last day at Halberd. Leaving drinks at the Anchor. Sam made a speech that was mostly about my monitor and how she's finally getting it.
  
  Why: matches the question (inferred)
- **2026-03-01** `m104@204+80` audio 17.0–25.9 s · not in key
  > I made a list of the jobs for March and it's a full list. That's a nice feeling.
  
  Why: matches the question (inferred)
- **2026-09-06** `m113@174+148` audio 16.5–30.9 s ~ key entry, other passage
  > Both of those things are true at the same time. I thought leaving would feel like a clean line and it doesn't, it's more like a smudge. That's fine.
  
  Why: matches the question (inferred)

### trace-05: How did things between me and my sister Nell change?

- **2022-08-21** `m018@258+117` audio 24.5–35.9 s · not in key
  > Nell wore Nan's old brooch and Nan pretended not to notice and then held her hand for ages. Nice day. Nice, nice day.
  
  Why: matches the question (inferred)
- **2022-12-18** `m026@179+166` audio 17.5–32.9 s ✓ key passage
  > She's the one person who can do that to me. Proper sisters. Nan's not been well though. She's been really tired, Nell says. We're going to see her together next week.
  
  Why: matches the question (inferred)
- **2023-01-29** `m029@160+168` audio 17.0–32.9 s · not in key
  > She called the nurse sweetheart about forty times. I'm scared, if I'm honest. I don't want to say that to Nell or Mum because they're scared too. So I'm saying it here.
  
  Why: matches the question (inferred)
- **2023-10-08** `m046@0+159` audio 0.0–14.4 s ✓ key passage
  > Nell's birthday today. I sent a card. I didn't ring. Things have been weird since February and I don't know how to start that conversation, so I just, haven't.
  
  Why: matches the question (inferred)
- **2023-11-26** `m049@0+165` audio 0.0–15.9 s · not in key
  > Finally finished the book Marta gave me months ago, the orchard one. It was lovely. Slow, and then the ending wrecked me a bit, the bit with the sister and the boat.
  
  Why: matches the question (inferred)
- **2024-12-29** `m075@0+206` audio 0.0–18.9 s ✓ key passage
  > Christmas at Theo's. Everyone was there. Nell came for an hour. We were polite with each other, which is somehow worse than shouting. She asked about the furniture and I asked about her job and that was it.
  
  Why: matches the question (inferred)
- **2026-01-11 · about 2023-02** `m100@0+198` audio 0.0–18.9 s ✓ key passage
  > I've never actually talked about this on here. At Nan's funeral, in February 2023, Nell and I had a horrible row in the car park, about who'd done more for Nan at the end, who'd visited, who hadn't.
  
  Why: matches the question (inferred)
- **2026-01-25** `m101@0+173` audio 0.0–17.4 s ~ key entry, other passage
  > Met Nell for a walk on the front this afternoon. We walked all the way to the lighthouse and back. We talked about the car park. We both cried. She said sorry, I said sorry.
  
  Why: matches the question (inferred)
- **2026-08-09** `m112@143+161` audio 13.5–29.4 s ✓ key passage
  > Nell and I sat on the wall afterwards and she said it's like having my sister back. I said I know. That's all. That was the whole conversation and it was enough.
  
  Why: matches the question (inferred)

### ask-20: When did I give up coffee?

- **2022-06-05** `m013@605+210` audio 59.5–77.9 s ✗ decoy
  > I don't know what that last bit means. Anyway. Hollis bought a spokeshave he'll never use. I bought nothing, but I keep thinking about the coffee table. I've got that chair at Dani's mum's that's falling apart.
  
  Why: matches the question (inferred)
- **2023-12-17** `m050@0+203` audio 0.0–19.4 s · not in key
  > I'm drinking way too much coffee. Like five a day. My hands were actually shaking in the Friday meeting. That can't be good. I'll do something about it in the new year, that's a new year thing, isn't it.
  
  Why: matches the question (inferred)
- **2023-12-31** `m051@177+179` audio 16.0–33.9 s · not in key
  > I'm on my own tonight by choice, with a glass of wine and the fireworks starting. I don't have a resolution, apart from the coffee thing. I just want next year to be a bit kinder.
  
  Why: matches the question (inferred)
- **2024-01-02** `m052@0+181` audio 0.0–17.9 s ✓ key passage
  > Okay. Day one. No coffee. I've quit, that's it, done. I'm saying it on here so it's official and I can't wriggle out of it. I've got a headache already and it's nine in the morning.
  
  Why: matches the question (inferred)
- **2024-02-11** `m054@0+208` audio 0.0–19.4 s · not in key
  > Okay, so, thinking out loud. If the furniture side grew a bit, I could drop a day at Halberd. Just one. Brennan, the new manager, would probably say no, but he's fair, I'll give him that. Fair but exhausting.
  
  Why: matches the question (inferred)
- **2024-05-05** `m060@0+52` audio 0.0–3.9 s ✓ key passage
  > Okay, confession time. I never actually quit coffee.
  
  Why: matches the question (inferred)
- **2025-07-06** `m089@0+173` audio 0.0–15.4 s · not in key
  > Rafa's mum came to stay. She brought about nine tubs of food and rearranged my spice shelf. She's lovely. She asked when we're getting married every two hours, give or take.
  
  Why: matches the question (inferred)
- **2026-05-10** `m107@0+197` audio 0.0–18.9 s ✓ key passage
  > My one coffee a day, sitting on the harbour wall before I open up the shed. Best part of the morning, honestly. The gulls are screaming, the fishing boats are coming in. I'm not giving this one up.
  
  Why: matches the question (inferred)

### trace-04: How has my view on having kids changed?

- **2022-10-15** `m021@196+146` audio 19.5–34.4 s ✗ decoy
  > He also asked why Dani wasn't here and I said she lives somewhere else now and he said okay and went back to the airport. Kids are good like that.
  
  Why: matches the question (inferred)
- **2023-07-16** `m041@0+194` audio 0.0–18.9 s ✓ key passage
  > Theo asked me at dinner if I want kids. Like, ever. Out of nowhere, with a mouthful of pasta. And I said not now, maybe never, I genuinely don't know. Which is the honest answer. He just nodded.
  
  Why: matches the question (inferred)
- **2026-08-09** `m112@0+142` audio 0.0–13.4 s ✗ decoy
  > Nell and the kids came down for the weekend. We went crabbing off the harbour wall and her youngest caught eleven crabs and named all of them.
  
  Why: matches the question (inferred)

### Ambiguity: What has Juniper the cat been up to over the years?

- **2022-05-14** `m011@185+163` audio 16.5–32.4 s
  > Dani wanted to call her Biscuit but I won, she's Juniper. She's currently asleep in the bath for some reason. I'm so happy. I didn't know I wanted a cat this much.
  
  Why: matches the question (inferred)
- **2022-05-29** `m012@0+221` audio 0.0–19.9 s
  > Met Marta at the Juniper for brunch. The cafe on Fenwick Street, I mean, not the cat, ha, I realise that's going to get confusing on here. Anyway. Marta's loving the studio, she's got clay under her nails permanently now.
  
  Why: matches the question (inferred)
- **2022-07-24** `m016@185+89` audio 18.5–26.4 s
  > Juniper sat on the remote twice. I don't regret anything. Well, I regret the second naan.
  
  Why: matches the question (inferred)
- **2023-09-17** `m045@0+186` audio 0.0–17.9 s
  > Sanding day. Juniper has decided that the dust sheet on the balcony is her bed now and she's covered in sawdust, she looks like a little floured bun. I've had the radio on for six hours.
  
  Why: matches the question (inferred)
- **2023-12-31** `m051@0+176` audio 0.0–15.9 s
  > Last one of the year. It was a hard year, honestly. Nan. Work. The stairwell thing. But also the drawers, and the workbench I built on the balcony, and Juniper, always Juniper.
  
  Why: matches the question (inferred)
- **2024-02-25** `m055@411+173` audio 41.0–57.4 s
  > rain on the window. Then I spent the evening making a little side table out of the flooring offcuts, which is wonky, but it's mine. Juniper has already claimed it as a step.
  
  Why: matches the question (inferred)
- **2025-06-29** `m088@0+123` audio 0.0–10.9 s
  > Took Juniper to the vet this morning. She's hurt her paw jumping off the shed roof, the idiot, she misjudged it completely.
  
  Why: matches the question (inferred)
- **2025-10-26** `m096@0+164` audio 0.0–16.4 s
  > Went back to Elsden for the day to see Marta. We had lunch at the Juniper, the cafe, and they're closing down at Christmas, the rent's gone up again. End of an era.
  
  Why: matches the question (inferred)
- **2025-12-28** `m099@0+89` audio 0.0–8.4 s
  > Quiet Christmas this year, just us and Juniper and Rafa's mum on the phone for two hours.
  
  Why: matches the question (inferred)
- **2026-10-25** `m115@144+172` audio 14.5–30.4 s
  > The fire's on, Juniper's on the rug, the shed light is still on across the yard because I forgot to switch it off. Rafa's reading. I'm just sitting here. Nothing to report.
  
  Why: matches the question (inferred)

### Started from a passage (con-01 anchor, m004@175+213)

- **2022-01-09** `m001@193+213` audio 17.0–36.4 s · not in key
  > People keep asking if I'm going to do something bigger this year and honestly people who go freelance are a bit mad. I like knowing the money lands on the twenty-eighth, every month, no drama, no chasing invoices.
  
  Why: matches the question (inferred)
- **2022-02-06** `m004@175+213` audio 18.0–37.9 s ✓ key passage
  > And while she was stitching it she said, the way she always does, a thing that's been mended is stronger at the break. She says it about everything. Teapots, fences, people. I used to roll my eyes. I didn't today.
  
  Why: matches the question (inferred)
- **2022-03-08** `m007@0+164` audio 0.0–15.9 s · not in key
  > Quick one on my lunch break. Marta handed in her notice today. She's going full time with the ceramics, she's got a studio share and a stall at the market lined up.
  
  Why: matches the question (inferred)
- **2023-07-02** `m040@14+231` audio 1.0–20.9 s · not in key
  > So I've been reading about old finishes, and there's this thing called japanning, which is basically a black lacquer that people in England used to do on furniture to copy the lacquer work from Asia, back in the seventeen hundreds.
  
  Why: matches the question (inferred)
- **2023-08-27** `m043@0+202` audio 0.0–18.9 s ✓ key passage
  > Marta's back from Kyoto, ugh. She brought me this tiny ceramic cup, grey with a little crack mended in gold, she says that's a whole tradition over there. I'm so jealous. Japan is still top of the list.
  
  Why: matches the question (inferred)
- **2023-12-17** `m050@0+203` audio 0.0–19.4 s · not in key
  > I'm drinking way too much coffee. Like five a day. My hands were actually shaking in the Friday meeting. That can't be good. I'll do something about it in the new year, that's a new year thing, isn't it.
  
  Why: matches the question (inferred)
- **2024-11-24** `m073@187+189` audio 17.5–34.4 s ✓ key passage
  > The cane goes in wet and it shrinks as it dries and goes tight as a drum. There's something about that. Things getting stronger as they settle. Anyway. They're delivered. My thumbs are raw.
  
  Why: matches the question (inferred)
- **2025-01-12** `m076@0+190` audio 0.0–18.4 s · not in key
  > Theo was going on about money at lunch, about how people his age are all in debt to their parents, and I said, a bit smugly, well, nobody's ever lent me money, I've always sorted myself out.
  
  Why: matches the question (inferred)
- **2025-05-04** `m085@242+96` audio 24.0–31.4 s · not in key
  > We put an offer in. Not saying anything else. Fingers crossed. Toes crossed. Everything crossed.
  
  Why: matches the question (inferred)
- **2026-10-04** `m114@0+186` audio 0.0–18.9 s · not in key
  > Used Grandad's plane on a walnut top for Rafa's mum today. I always think of Nan when I use it, the way she handed it over in that box without saying anything about it. I think she knew.
  
  Why: matches the question (inferred)

## Example threads: Spread by year, floor 0.85

### trace-01: How did my view of leaving a steady job change over the years?

- **2022-02-19** `m005@0+205` audio 0.0–18.9 s · not in key
  > Little rant. Dani keeps going on about the coast, about getting somewhere by the sea one day, and I'm like, what would we even do there? I love Elsden. I'd never leave, I'd be bored rigid anywhere quieter.
  
  Why: matches the question (inferred)
- **2023-03-14** `m032@144+164` audio 13.5–29.4 s · not in key
  > Odile's leaving next month and nobody's said who's replacing her, so all her stuff is landing on me, and I can't keep my head above it. I got home at eight tonight.
  
  Why: matches the question (inferred)
- **2023-04-02** `m034@0+205` audio 0.0–19.9 s ✓ key passage
  > Been thinking a lot. I'm starting to wonder if I'm just not built for this. The nine to five, the forty tab spreadsheet life. I used to think the steady salary was the whole point, like that was the prize.
  
  Why: matches the question (inferred)
- **2024-12-29** `m075@0+206` audio 0.0–18.9 s · not in key
  > Christmas at Theo's. Everyone was there. Nell came for an hour. We were polite with each other, which is somehow worse than shouting. She asked about the furniture and I asked about her job and that was it.
  
  Why: matches the question (inferred)
- **2025-08-10** `m091@0+169` audio 0.0–16.4 s · not in key
  > This is a bit of a milestone. First month the workshop brought in more than my Halberd pay. Only just, and it's one month, and two of the jobs were from Marta's friends.
  
  Why: matches the question (inferred)
- **2025-08-24** `m092@138+160` audio 13.0–28.4 s · not in key
  > Pegboard on the back wall, all the chisels in a row, Grandad's plane on its own little shelf like a trophy, which Rafa finds very funny. I've got three jobs on.
  
  Why: matches the question (inferred)
- **2025-12-14** `m098@0+181` audio 0.0–16.4 s · not in key
  > Told Brennan on Friday that I'm leaving properly. End of the first week of February. He was decent about it, actually, really decent. He said the door's always open and he meant it.
  
  Why: matches the question (inferred)
- **2026-02-06** `m102@0+135` audio 0.0–12.4 s ~ key entry, other passage
  > Last day at Halberd. Leaving drinks at the Anchor. Sam made a speech that was mostly about my monitor and how she's finally getting it.
  
  Why: matches the question (inferred)
- **2026-03-01** `m104@204+80` audio 17.0–25.9 s · not in key
  > I made a list of the jobs for March and it's a full list. That's a nice feeling.
  
  Why: matches the question (inferred)
- **2026-09-06** `m113@174+148` audio 16.5–30.9 s ~ key entry, other passage
  > Both of those things are true at the same time. I thought leaving would feel like a clean line and it doesn't, it's more like a smudge. That's fine.
  
  Why: matches the question (inferred)

### trace-05: How did things between me and my sister Nell change?

- **2023-11-26** `m049@0+165` audio 0.0–15.9 s · not in key
  > Finally finished the book Marta gave me months ago, the orchard one. It was lovely. Slow, and then the ending wrecked me a bit, the bit with the sister and the boat.
  
  Why: matches the question (inferred)
- **2026-08-09** `m112@143+161` audio 13.5–29.4 s ✓ key passage
  > Nell and I sat on the wall afterwards and she said it's like having my sister back. I said I know. That's all. That was the whole conversation and it was enough.
  
  Why: matches the question (inferred)

### ask-20: When did I give up coffee?

- **2022-06-05** `m013@605+210` audio 59.5–77.9 s ✗ decoy
  > I don't know what that last bit means. Anyway. Hollis bought a spokeshave he'll never use. I bought nothing, but I keep thinking about the coffee table. I've got that chair at Dani's mum's that's falling apart.
  
  Why: matches the question (inferred)
- **2023-12-17** `m050@0+203` audio 0.0–19.4 s · not in key
  > I'm drinking way too much coffee. Like five a day. My hands were actually shaking in the Friday meeting. That can't be good. I'll do something about it in the new year, that's a new year thing, isn't it.
  
  Why: matches the question (inferred)
- **2023-12-31** `m051@177+179` audio 16.0–33.9 s · not in key
  > I'm on my own tonight by choice, with a glass of wine and the fireworks starting. I don't have a resolution, apart from the coffee thing. I just want next year to be a bit kinder.
  
  Why: matches the question (inferred)
- **2024-01-02** `m052@0+181` audio 0.0–17.9 s ✓ key passage
  > Okay. Day one. No coffee. I've quit, that's it, done. I'm saying it on here so it's official and I can't wriggle out of it. I've got a headache already and it's nine in the morning.
  
  Why: matches the question (inferred)
- **2024-02-11** `m054@0+208` audio 0.0–19.4 s · not in key
  > Okay, so, thinking out loud. If the furniture side grew a bit, I could drop a day at Halberd. Just one. Brennan, the new manager, would probably say no, but he's fair, I'll give him that. Fair but exhausting.
  
  Why: matches the question (inferred)
- **2024-05-05** `m060@0+52` audio 0.0–3.9 s ✓ key passage
  > Okay, confession time. I never actually quit coffee.
  
  Why: matches the question (inferred)
- **2025-07-06** `m089@0+173` audio 0.0–15.4 s · not in key
  > Rafa's mum came to stay. She brought about nine tubs of food and rearranged my spice shelf. She's lovely. She asked when we're getting married every two hours, give or take.
  
  Why: matches the question (inferred)
- **2026-05-10** `m107@0+197` audio 0.0–18.9 s ✓ key passage
  > My one coffee a day, sitting on the harbour wall before I open up the shed. Best part of the morning, honestly. The gulls are screaming, the fishing boats are coming in. I'm not giving this one up.
  
  Why: matches the question (inferred)

### trace-04: How has my view on having kids changed?

- **2022-10-15** `m021@196+146` audio 19.5–34.4 s ✗ decoy
  > He also asked why Dani wasn't here and I said she lives somewhere else now and he said okay and went back to the airport. Kids are good like that.
  
  Why: matches the question (inferred)
- **2023-07-16** `m041@0+194` audio 0.0–18.9 s ✓ key passage
  > Theo asked me at dinner if I want kids. Like, ever. Out of nowhere, with a mouthful of pasta. And I said not now, maybe never, I genuinely don't know. Which is the honest answer. He just nodded.
  
  Why: matches the question (inferred)
- **2026-08-09** `m112@0+142` audio 0.0–13.4 s ✗ decoy
  > Nell and the kids came down for the weekend. We went crabbing off the harbour wall and her youngest caught eleven crabs and named all of them.
  
  Why: matches the question (inferred)

### Ambiguity: What has Juniper the cat been up to over the years?

- **2022-05-14** `m011@185+163` audio 16.5–32.4 s
  > Dani wanted to call her Biscuit but I won, she's Juniper. She's currently asleep in the bath for some reason. I'm so happy. I didn't know I wanted a cat this much.
  
  Why: matches the question (inferred)
- **2022-05-29** `m012@0+221` audio 0.0–19.9 s
  > Met Marta at the Juniper for brunch. The cafe on Fenwick Street, I mean, not the cat, ha, I realise that's going to get confusing on here. Anyway. Marta's loving the studio, she's got clay under her nails permanently now.
  
  Why: matches the question (inferred)
- **2022-07-24** `m016@185+89` audio 18.5–26.4 s
  > Juniper sat on the remote twice. I don't regret anything. Well, I regret the second naan.
  
  Why: matches the question (inferred)
- **2023-09-17** `m045@0+186` audio 0.0–17.9 s
  > Sanding day. Juniper has decided that the dust sheet on the balcony is her bed now and she's covered in sawdust, she looks like a little floured bun. I've had the radio on for six hours.
  
  Why: matches the question (inferred)
- **2023-12-31** `m051@0+176` audio 0.0–15.9 s
  > Last one of the year. It was a hard year, honestly. Nan. Work. The stairwell thing. But also the drawers, and the workbench I built on the balcony, and Juniper, always Juniper.
  
  Why: matches the question (inferred)
- **2024-02-25** `m055@411+173` audio 41.0–57.4 s
  > rain on the window. Then I spent the evening making a little side table out of the flooring offcuts, which is wonky, but it's mine. Juniper has already claimed it as a step.
  
  Why: matches the question (inferred)
- **2025-06-29** `m088@0+123` audio 0.0–10.9 s
  > Took Juniper to the vet this morning. She's hurt her paw jumping off the shed roof, the idiot, she misjudged it completely.
  
  Why: matches the question (inferred)
- **2025-10-26** `m096@0+164` audio 0.0–16.4 s
  > Went back to Elsden for the day to see Marta. We had lunch at the Juniper, the cafe, and they're closing down at Christmas, the rent's gone up again. End of an era.
  
  Why: matches the question (inferred)
- **2025-12-28** `m099@0+89` audio 0.0–8.4 s
  > Quiet Christmas this year, just us and Juniper and Rafa's mum on the phone for two hours.
  
  Why: matches the question (inferred)
- **2026-10-25** `m115@144+172` audio 14.5–30.4 s
  > The fire's on, Juniper's on the rug, the shed light is still on across the yard because I forgot to switch it off. Rafa's reading. I'm just sitting here. Nothing to report.
  
  Why: matches the question (inferred)

### Started from a passage (con-01 anchor, m004@175+213)

- **2022-01-09** `m001@193+213` audio 17.0–36.4 s · not in key
  > People keep asking if I'm going to do something bigger this year and honestly people who go freelance are a bit mad. I like knowing the money lands on the twenty-eighth, every month, no drama, no chasing invoices.
  
  Why: matches the question (inferred)
- **2022-02-06** `m004@175+213` audio 18.0–37.9 s ✓ key passage
  > And while she was stitching it she said, the way she always does, a thing that's been mended is stronger at the break. She says it about everything. Teapots, fences, people. I used to roll my eyes. I didn't today.
  
  Why: matches the question (inferred)
- **2022-03-08** `m007@0+164` audio 0.0–15.9 s · not in key
  > Quick one on my lunch break. Marta handed in her notice today. She's going full time with the ceramics, she's got a studio share and a stall at the market lined up.
  
  Why: matches the question (inferred)
- **2023-07-02** `m040@14+231` audio 1.0–20.9 s · not in key
  > So I've been reading about old finishes, and there's this thing called japanning, which is basically a black lacquer that people in England used to do on furniture to copy the lacquer work from Asia, back in the seventeen hundreds.
  
  Why: matches the question (inferred)
- **2023-08-27** `m043@0+202` audio 0.0–18.9 s ✓ key passage
  > Marta's back from Kyoto, ugh. She brought me this tiny ceramic cup, grey with a little crack mended in gold, she says that's a whole tradition over there. I'm so jealous. Japan is still top of the list.
  
  Why: matches the question (inferred)
- **2023-12-17** `m050@0+203` audio 0.0–19.4 s · not in key
  > I'm drinking way too much coffee. Like five a day. My hands were actually shaking in the Friday meeting. That can't be good. I'll do something about it in the new year, that's a new year thing, isn't it.
  
  Why: matches the question (inferred)
- **2024-11-24** `m073@187+189` audio 17.5–34.4 s ✓ key passage
  > The cane goes in wet and it shrinks as it dries and goes tight as a drum. There's something about that. Things getting stronger as they settle. Anyway. They're delivered. My thumbs are raw.
  
  Why: matches the question (inferred)
- **2025-01-12** `m076@0+190` audio 0.0–18.4 s · not in key
  > Theo was going on about money at lunch, about how people his age are all in debt to their parents, and I said, a bit smugly, well, nobody's ever lent me money, I've always sorted myself out.
  
  Why: matches the question (inferred)
- **2025-05-04** `m085@242+96` audio 24.0–31.4 s · not in key
  > We put an offer in. Not saying anything else. Fingers crossed. Toes crossed. Everything crossed.
  
  Why: matches the question (inferred)
- **2026-10-04** `m114@0+186` audio 0.0–18.9 s · not in key
  > Used Grandad's plane on a walnut top for Rafa's mum today. I always think of Nan when I use it, the way she handed it over in that box without saying anything about it. I think she knew.
  
  Why: matches the question (inferred)

## Example threads: Associative, 1 hop, anchored, floor 0.85

### trace-01: How did my view of leaving a steady job change over the years?

- **2022-02-19** `m005@0+205` audio 0.0–18.9 s · not in key
  > Little rant. Dani keeps going on about the coast, about getting somewhere by the sea one day, and I'm like, what would we even do there? I love Elsden. I'd never leave, I'd be bored rigid anywhere quieter.
  
  Why: matches the question (inferred); similar meaning to m102@0+135 (2026-02-06), 0.74 (inferred)
- **2023-03-14** `m032@144+164` audio 13.5–29.4 s · not in key
  > Odile's leaving next month and nobody's said who's replacing her, so all her stuff is landing on me, and I can't keep my head above it. I got home at eight tonight.
  
  Why: matches the question (inferred); similar meaning to m098@0+181 (2025-12-14), 0.72 (inferred)
- **2023-04-02** `m034@0+205` audio 0.0–19.9 s ✓ key passage
  > Been thinking a lot. I'm starting to wonder if I'm just not built for this. The nine to five, the forty tab spreadsheet life. I used to think the steady salary was the whole point, like that was the prize.
  
  Why: matches the question (inferred); similar meaning to m104@204+80 (2026-03-01), 0.73 (inferred)
- **2024-12-29** `m075@0+206` audio 0.0–18.9 s · not in key
  > Christmas at Theo's. Everyone was there. Nell came for an hour. We were polite with each other, which is somehow worse than shouting. She asked about the furniture and I asked about her job and that was it.
  
  Why: matches the question (inferred)
- **2025-08-10** `m091@0+169` audio 0.0–16.4 s · not in key
  > This is a bit of a milestone. First month the workshop brought in more than my Halberd pay. Only just, and it's one month, and two of the jobs were from Marta's friends.
  
  Why: matches the question (inferred); similar meaning to m034@0+205 (2023-04-02), 0.71 (inferred); name "Halberd" also in m102@0+135 (2026-02-06) (inferred); similar meaning to m102@0+135 (2026-02-06), 0.77 (inferred); similar meaning to m104@204+80 (2026-03-01), 0.76 (inferred)
- **2025-08-24** `m092@138+160` audio 13.0–28.4 s · not in key
  > Pegboard on the back wall, all the chisels in a row, Grandad's plane on its own little shelf like a trophy, which Rafa finds very funny. I've got three jobs on.
  
  Why: matches the question (inferred); similar meaning to m034@0+205 (2023-04-02), 0.70 (inferred); similar meaning to m102@0+135 (2026-02-06), 0.72 (inferred); similar meaning to m104@204+80 (2026-03-01), 0.74 (inferred)
- **2025-12-14** `m098@0+181` audio 0.0–16.4 s · not in key
  > Told Brennan on Friday that I'm leaving properly. End of the first week of February. He was decent about it, actually, really decent. He said the door's always open and he meant it.
  
  Why: matches the question (inferred); similar meaning to m102@0+135 (2026-02-06), 0.72 (inferred)
- **2026-02-06** `m102@0+135` audio 0.0–12.4 s ~ key entry, other passage
  > Last day at Halberd. Leaving drinks at the Anchor. Sam made a speech that was mostly about my monitor and how she's finally getting it.
  
  Why: matches the question (inferred); similar meaning to m098@0+181 (2025-12-14), 0.71 (inferred)
- **2026-03-01** `m104@204+80` audio 17.0–25.9 s · not in key
  > I made a list of the jobs for March and it's a full list. That's a nice feeling.
  
  Why: matches the question (inferred); similar meaning to m034@0+205 (2023-04-02), 0.69 (inferred)
- **2026-09-06** `m113@174+148` audio 16.5–30.9 s ~ key entry, other passage
  > Both of those things are true at the same time. I thought leaving would feel like a clean line and it doesn't, it's more like a smudge. That's fine.
  
  Why: matches the question (inferred); similar meaning to m034@0+205 (2023-04-02), 0.71 (inferred); similar meaning to m104@204+80 (2026-03-01), 0.74 (inferred)

### trace-05: How did things between me and my sister Nell change?

- **2023-11-26** `m049@0+165` audio 0.0–15.9 s · not in key
  > Finally finished the book Marta gave me months ago, the orchard one. It was lovely. Slow, and then the ending wrecked me a bit, the bit with the sister and the boat.
  
  Why: matches the question (inferred); similar meaning to m112@143+161 (2026-08-09), 0.73 (inferred)
- **2026-08-09** `m112@143+161` audio 13.5–29.4 s ✓ key passage
  > Nell and I sat on the wall afterwards and she said it's like having my sister back. I said I know. That's all. That was the whole conversation and it was enough.
  
  Why: matches the question (inferred); similar meaning to m026@179+166 (2022-12-18), 0.72 (inferred); similar meaning to m049@0+165 (2023-11-26), 0.71 (inferred); similar meaning to m101@0+173 (2026-01-25), 0.77 (inferred)

### ask-20: When did I give up coffee?

- **2022-06-05** `m013@605+210` audio 59.5–77.9 s ✗ decoy
  > I don't know what that last bit means. Anyway. Hollis bought a spokeshave he'll never use. I bought nothing, but I keep thinking about the coffee table. I've got that chair at Dani's mum's that's falling apart.
  
  Why: matches the question (inferred); similar meaning to m060@0+52 (2024-05-05), 0.79 (inferred); similar meaning to m089@0+173 (2025-07-06), 0.72 (inferred); similar meaning to m054@0+208 (2024-02-11), 0.70 (inferred)
- **2023-12-17** `m050@0+203` audio 0.0–19.4 s · not in key
  > I'm drinking way too much coffee. Like five a day. My hands were actually shaking in the Friday meeting. That can't be good. I'll do something about it in the new year, that's a new year thing, isn't it.
  
  Why: matches the question (inferred); similar meaning to m060@0+52 (2024-05-05), 0.77 (inferred); similar meaning to m054@0+208 (2024-02-11), 0.70 (inferred)
- **2023-12-31** `m051@177+179` audio 16.0–33.9 s · not in key
  > I'm on my own tonight by choice, with a glass of wine and the fireworks starting. I don't have a resolution, apart from the coffee thing. I just want next year to be a bit kinder.
  
  Why: matches the question (inferred); similar meaning to m089@0+173 (2025-07-06), 0.70 (inferred)
- **2024-01-02** `m052@0+181` audio 0.0–17.9 s ✓ key passage
  > Okay. Day one. No coffee. I've quit, that's it, done. I'm saying it on here so it's official and I can't wriggle out of it. I've got a headache already and it's nine in the morning.
  
  Why: matches the question (inferred); similar meaning to m107@0+197 (2026-05-10), 0.73 (inferred); similar meaning to m060@0+52 (2024-05-05), 0.87 (inferred); similar meaning to m054@0+208 (2024-02-11), 0.71 (inferred)
- **2024-02-11** `m054@0+208` audio 0.0–19.4 s · not in key
  > Okay, so, thinking out loud. If the furniture side grew a bit, I could drop a day at Halberd. Just one. Brennan, the new manager, would probably say no, but he's fair, I'll give him that. Fair but exhausting.
  
  Why: matches the question (inferred); similar meaning to m107@0+197 (2026-05-10), 0.74 (inferred); similar meaning to m060@0+52 (2024-05-05), 0.80 (inferred)
- **2024-05-05** `m060@0+52` audio 0.0–3.9 s ✓ key passage
  > Okay, confession time. I never actually quit coffee.
  
  Why: matches the question (inferred)
- **2025-07-06** `m089@0+173` audio 0.0–15.4 s · not in key
  > Rafa's mum came to stay. She brought about nine tubs of food and rearranged my spice shelf. She's lovely. She asked when we're getting married every two hours, give or take.
  
  Why: matches the question (inferred)
- **2025-08-10** `m091@0+169` audio 0.0–16.4 s · not in key
  > This is a bit of a milestone. First month the workshop brought in more than my Halberd pay. Only just, and it's one month, and two of the jobs were from Marta's friends.
  
  Why: name "Halberd" also in m054@0+208 (2024-02-11) (inferred)
- **2026-02-06** `m102@0+135` audio 0.0–12.4 s · not in key
  > Last day at Halberd. Leaving drinks at the Anchor. Sam made a speech that was mostly about my monitor and how she's finally getting it.
  
  Why: name "Halberd" also in m054@0+208 (2024-02-11) (inferred)
- **2026-05-10** `m107@0+197` audio 0.0–18.9 s ✓ key passage
  > My one coffee a day, sitting on the harbour wall before I open up the shed. Best part of the morning, honestly. The gulls are screaming, the fishing boats are coming in. I'm not giving this one up.
  
  Why: matches the question (inferred); similar meaning to m054@0+208 (2024-02-11), 0.71 (inferred)

### trace-04: How has my view on having kids changed?

- **2022-05-14** `m011@185+163` audio 16.5–32.4 s · not in key
  > Dani wanted to call her Biscuit but I won, she's Juniper. She's currently asleep in the bath for some reason. I'm so happy. I didn't know I wanted a cat this much.
  
  Why: name "Dani" also in m021@196+146 (2022-10-15) (inferred)
- **2022-10-15** `m021@196+146` audio 19.5–34.4 s ✗ decoy
  > He also asked why Dani wasn't here and I said she lives somewhere else now and he said okay and went back to the airport. Kids are good like that.
  
  Why: matches the question (inferred); similar meaning to m041@0+194 (2023-07-16), 0.70 (inferred); similar meaning to m112@0+142 (2026-08-09), 0.68 (inferred)
- **2023-07-16** `m041@0+194` audio 0.0–18.9 s ✓ key passage
  > Theo asked me at dinner if I want kids. Like, ever. Out of nowhere, with a mouthful of pasta. And I said not now, maybe never, I genuinely don't know. Which is the honest answer. He just nodded.
  
  Why: matches the question (inferred); similar meaning to m112@0+142 (2026-08-09), 0.68 (inferred); similar meaning to m021@196+146 (2022-10-15), 0.77 (inferred)
- **2026-08-09** `m112@0+142` audio 0.0–13.4 s ✗ decoy
  > Nell and the kids came down for the weekend. We went crabbing off the harbour wall and her youngest caught eleven crabs and named all of them.
  
  Why: matches the question (inferred); similar meaning to m041@0+194 (2023-07-16), 0.67 (inferred); similar meaning to m021@196+146 (2022-10-15), 0.74 (inferred)

### Ambiguity: What has Juniper the cat been up to over the years?

- **2022-05-14** `m011@185+163` audio 16.5–32.4 s
  > Dani wanted to call her Biscuit but I won, she's Juniper. She's currently asleep in the bath for some reason. I'm so happy. I didn't know I wanted a cat this much.
  
  Why: matches the question (inferred)
- **2022-05-29** `m012@0+221` audio 0.0–19.9 s
  > Met Marta at the Juniper for brunch. The cafe on Fenwick Street, I mean, not the cat, ha, I realise that's going to get confusing on here. Anyway. Marta's loving the studio, she's got clay under her nails permanently now.
  
  Why: matches the question (inferred); similar meaning to m011@185+163 (2022-05-14), 0.78 (inferred); similar meaning to m088@0+123 (2025-06-29), 0.78 (inferred)
- **2022-07-24** `m016@185+89` audio 18.5–26.4 s
  > Juniper sat on the remote twice. I don't regret anything. Well, I regret the second naan.
  
  Why: matches the question (inferred)
- **2023-09-17** `m045@0+186` audio 0.0–17.9 s
  > Sanding day. Juniper has decided that the dust sheet on the balcony is her bed now and she's covered in sawdust, she looks like a little floured bun. I've had the radio on for six hours.
  
  Why: matches the question (inferred); similar meaning to m011@185+163 (2022-05-14), 0.78 (inferred); similar meaning to m012@0+221 (2022-05-29), 0.73 (inferred); similar meaning to m099@0+89 (2025-12-28), 0.81 (inferred)
- **2023-12-31** `m051@0+176` audio 0.0–15.9 s
  > Last one of the year. It was a hard year, honestly. Nan. Work. The stairwell thing. But also the drawers, and the workbench I built on the balcony, and Juniper, always Juniper.
  
  Why: matches the question (inferred)
- **2024-02-25** `m055@411+173` audio 41.0–57.4 s
  > rain on the window. Then I spent the evening making a little side table out of the flooring offcuts, which is wonky, but it's mine. Juniper has already claimed it as a step.
  
  Why: matches the question (inferred); similar meaning to m088@0+123 (2025-06-29), 0.78 (inferred)
- **2025-06-29** `m088@0+123` audio 0.0–10.9 s
  > Took Juniper to the vet this morning. She's hurt her paw jumping off the shed roof, the idiot, she misjudged it completely.
  
  Why: matches the question (inferred)
- **2025-10-26** `m096@0+164` audio 0.0–16.4 s
  > Went back to Elsden for the day to see Marta. We had lunch at the Juniper, the cafe, and they're closing down at Christmas, the rent's gone up again. End of an era.
  
  Why: matches the question (inferred); similar meaning to m012@0+221 (2022-05-29), 0.74 (inferred); similar meaning to m099@0+89 (2025-12-28), 0.81 (inferred)
- **2025-12-28** `m099@0+89` audio 0.0–8.4 s
  > Quiet Christmas this year, just us and Juniper and Rafa's mum on the phone for two hours.
  
  Why: matches the question (inferred)
- **2026-10-25** `m115@144+172` audio 14.5–30.4 s
  > The fire's on, Juniper's on the rug, the shed light is still on across the yard because I forgot to switch it off. Rafa's reading. I'm just sitting here. Nothing to report.
  
  Why: matches the question (inferred); similar meaning to m088@0+123 (2025-06-29), 0.78 (inferred); similar meaning to m099@0+89 (2025-12-28), 0.81 (inferred)

### Started from a passage (con-01 anchor, m004@175+213)

- **2022-01-09** `m001@193+213` audio 17.0–36.4 s · not in key
  > People keep asking if I'm going to do something bigger this year and honestly people who go freelance are a bit mad. I like knowing the money lands on the twenty-eighth, every month, no drama, no chasing invoices.
  
  Why: matches the question (inferred); similar meaning to m004@175+213 (2022-02-06), 0.71 (inferred); similar meaning to m040@14+231 (2023-07-02), 0.68 (inferred)
- **2022-02-06** `m004@175+213` audio 18.0–37.9 s ✓ key passage
  > And while she was stitching it she said, the way she always does, a thing that's been mended is stronger at the break. She says it about everything. Teapots, fences, people. I used to roll my eyes. I didn't today.
  
  Why: matches the question (inferred)
- **2022-03-08** `m007@0+164` audio 0.0–15.9 s · not in key
  > Quick one on my lunch break. Marta handed in her notice today. She's going full time with the ceramics, she's got a studio share and a stall at the market lined up.
  
  Why: matches the question (inferred); similar meaning to m114@0+186 (2026-10-04), 0.75 (inferred)
- **2023-07-02** `m040@14+231` audio 1.0–20.9 s · not in key
  > So I've been reading about old finishes, and there's this thing called japanning, which is basically a black lacquer that people in England used to do on furniture to copy the lacquer work from Asia, back in the seventeen hundreds.
  
  Why: matches the question (inferred)
- **2023-08-27** `m043@0+202` audio 0.0–18.9 s ✓ key passage
  > Marta's back from Kyoto, ugh. She brought me this tiny ceramic cup, grey with a little crack mended in gold, she says that's a whole tradition over there. I'm so jealous. Japan is still top of the list.
  
  Why: matches the question (inferred); similar meaning to m004@175+213 (2022-02-06), 0.72 (inferred); similar meaning to m073@187+189 (2024-11-24), 0.70 (inferred); similar meaning to m114@0+186 (2026-10-04), 0.75 (inferred); similar meaning to m040@14+231 (2023-07-02), 0.68 (inferred)
- **2023-12-17** `m050@0+203` audio 0.0–19.4 s · not in key
  > I'm drinking way too much coffee. Like five a day. My hands were actually shaking in the Friday meeting. That can't be good. I'll do something about it in the new year, that's a new year thing, isn't it.
  
  Why: matches the question (inferred)
- **2024-11-10** `m072@0+209` audio 0.0–19.9 s · not in key
  > Rafa did his half marathon this morning! Two hours and four minutes. He was gutted it wasn't under two, and I said that's mad, you just ran thirteen miles. I was at the finish with the bacon roll, as promised.
  
  Why: matches the question (inferred); similar meaning to m004@175+213 (2022-02-06), 0.71 (inferred); similar meaning to m114@0+186 (2026-10-04), 0.74 (inferred); similar meaning to m043@0+202 (2023-08-27), 0.71 (inferred)
- **2024-11-24** `m073@187+189` audio 17.5–34.4 s ✓ key passage
  > The cane goes in wet and it shrinks as it dries and goes tight as a drum. There's something about that. Things getting stronger as they settle. Anyway. They're delivered. My thumbs are raw.
  
  Why: matches the question (inferred); similar meaning to m004@175+213 (2022-02-06), 0.72 (inferred)
- **2025-01-12** `m076@0+190` audio 0.0–18.4 s · not in key
  > Theo was going on about money at lunch, about how people his age are all in debt to their parents, and I said, a bit smugly, well, nobody's ever lent me money, I've always sorted myself out.
  
  Why: matches the question (inferred)
- **2026-10-04** `m114@0+186` audio 0.0–18.9 s · not in key
  > Used Grandad's plane on a walnut top for Rafa's mum today. I always think of Nan when I use it, the way she handed it over in that box without saying anything about it. I think she knew.
  
  Why: matches the question (inferred); similar meaning to m043@0+202 (2023-08-27), 0.71 (inferred)

Thread builder set-up (word frequencies for 3650 entries): 466.183 ms.

## Five-year synthetic journal

3650 entries, 29607 passages. Sentences remixed from the benchmark, so only speed and memory are meaningful. 43 threads per strategy.

| Strategy | Median / p95 ms | Memory change |
| --- | --- | --- |
| Hybrid (#58), topic only | 282.776 / 305.749 | -288 KB |
| Spread by year, no floor | 328.532 / 403.224 | -128 KB |
| Spread by year, floor 0.85 | 326.111 / 414.534 | 0 KB |
| Associative, 1 hop, anchored, floor 0.85 | 440.003 / 627.474 | 64 KB |
| Associative, 2 hops, anchored, floor 0.85 | 516.936 / 730.549 | 0 KB |
