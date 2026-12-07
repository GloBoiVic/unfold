# Apple On-Device Capability Probe: Raw Output

Output of `OnDeviceCapabilityProbe` (final run, 2026-12-06), produced with fictional data only. The findings and their meaning are in [apple-on-device.md](apple-on-device.md). The inference service memory (0.85 to 2.6 GB) was sampled separately with `ps` while the probe ran.


- OS: Version 27.2.1 (Build 26B131)
- Hardware: Mac16,8, 24 GB memory, 12 cores
- Date: Dec 6, 2026 at 5:29 PM
- Process footprint at start: 8 MB

## Model facts

- default: availability available, contextSize 8192, variant AFM 3 Core Advanced, capabilities ["guidedGeneration", "toolCalling", "vision"]
- general + permissive: availability available, contextSize 8192, variant AFM 3 Core Advanced, capabilities ["guidedGeneration", "toolCalling", "vision"]
- contentTagging: availability available, contextSize 8192, variant AFM 3 Core Advanced, capabilities ["guidedGeneration", "toolCalling", "vision"]
- Supported languages (24): da, de, en, en-AU, en-GB, en-IN, es, es-419, es-US, fr, fr-CA, it, ja, ko, nb, nl, pt, pt-PT, sv, tr, vi, zh, zh-HK, zh-TW
- Supports en_GB: true, en_US: true
- Known variants: core3 = AFM 3 Core, coreAdvanced3 = AFM 3 Core Advanced

## Tokens

- Test journal: 41 entries, 10007 words, 12838 tokens (1.28 tokens per word)
- A 2-minute spoken entry (~300 words) is about 384 tokens; the whole 41-entry journal is 12838 tokens against a 8192-token context
- Overheads: question instructions 170 tokens, EvidenceAnswer schema 223 tokens, search tool definition 117 tokens

## Latency (streaming, greedy, answer capped at 120 tokens)

| Input tokens | Time to first token | Total | Output tokens | Output tokens/s | Cached input tokens |
| --- | --- | --- | --- | --- | --- |
| 266 (run 1) | 0.85 s | 0.92 s | 45 | 663 | 0 |
| 266 (run 2) | 0.72 s | 0.79 s | 45 | 623 | 0 |
| 1075 (run 1) | 1.26 s | 1.94 s | 71 | 104 | 0 |
| 1075 (run 2) | 1.17 s | 1.85 s | 71 | 103 | 0 |
| 2280 (run 1) | 2.27 s | 4.58 s | 120 | 52 | 0 |
| 2280 (run 2) | 2.15 s | 4.45 s | 120 | 52 | 0 |
| 3494 (run 1) | 3.23 s | 5.47 s | 120 | 54 | 0 |
| 3494 (run 2) | 3.21 s | 5.43 s | 120 | 54 | 0 |
| 4333 (run 1) | 5.06 s | 8.79 s | 120 | 32 | 0 |
| 4333 (run 2) | 4.90 s | 8.64 s | 120 | 32 | 0 |

Short request on a prewarmed session: 0.60 s
Process footprint after latency runs: 14 MB (the model runs in a system process, not the app's)

## Context limit

- Input 7656 tokens (target 7692): ok, usage input 7726, output 29
- Input 8058 tokens (target 8042): ok, usage input 8128, output 29
- Input 8473 tokens (target 8492): contextSizeExceeded
- Multi-turn session fed one entry per turn: 12 turns succeeded, then none within 12 turns; session usage 31778 input tokens

## Evidence-backed answers

Each question gets the relevant entries plus three unrelated short entries. Quotes are checked word for word against the cited entry with the app's QuoteLocator.

### Guided generation (EvidenceAnswer, default guardrails)

| Question | Found | Fact in answer | Fact in quotes | Unsupported numbers in answer | Quotes | Verbatim | From a relevant entry | Wrong id | Time |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| How fast did I finish the race in April? | true | no | yes | five | 2 | 2 | 2 | 0 | 3.82 s |
| Was I paying for a membership I never use? | true | no | yes | none | 2 | 2 | 2 | 0 | 3.08 s |
| Why was the bedroom so chilly at night? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.78 s |
| How did I start putting cash aside for the boat? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.45 s |
| Did the work project finally get approved? | false | no | no | none | 1 | 1 | 0 | 0 | 1.86 s |
| Did I think about learning an instrument? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.26 s |
| What colour did I want for the hull, and did I stick with it? | true | yes | yes | none | 3 | 3 | 3 | 0 | 3.41 s |
| Which friend got a new position at a company? | true | no | yes | none | 2 | 2 | 2 | 0 | 2.43 s |
| When did we glue the new back panel of the boat into place? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.67 s |
| Why did talking to my old friend feel awkward? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.32 s |
| Where did I order the special plywood, and how thick was it? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.46 s |
| How often was I waking up far too early? | true | yes | yes | none | 2 | 2 | 2 | 0 | 2.73 s |
| What did I say about my sister's wedding? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 1.33 s |
| How much did the new car cost? | false | (unanswerable) | (unanswerable) | none | 1 | 1 | 0 | 0 | 1.59 s |

**guided:** expected fact in the answer 8/12, in the quotes 11/12; answers with numbers not in the excerpts 1; unanswerable questions marked not found 2/2, given no quotes 1/2; quotes 19, verbatim 19, from a relevant entry 17, wrong or invented id 0; failed requests 0.

All answers:

- Q: How fast did I finish the race in April?
  A: You finished the race in forty-five minutes and something, you said the hill at seven k nearly broke me, and then a stranger in a pink vest said, nearly there, and she was lying, it was another two k, but it worked, and I didn't walk once.
  Quotes: [e38] "I did the ten k this morning, fifty-three minutes and something, I didn't look at the exact number after the line because I was bent over a barrier making a noise like a seal." [e38] "The hill at seven k nearly broke me, and then a stranger in a pink vest said, nearly there, and she was lying, it was another two k, but it worked, and I didn't walk once."
- Q: Was I paying for a membership I never use?
  A: you were paying for a membership you never use, as you said you haven't been since October and it feels like a donation.
  Quotes: [e22] "Twenty-eight pounds a month, I looked at the app, and I haven't been since October. Honestly it's a donation at this point." [e22] "I want to cancel the gym membership, it's just that you have to do it by email with a notice period, so it's the kind of job that never gets done."
- Q: Why was the bedroom so chilly at night?
  A: you were told it was the boiler, but it was yours, not the window man's, because the heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top.
  Quotes: [e13] "The heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top."
- Q: How did I start putting cash aside for the boat?
  A: You started putting cash aside for the boat by setting up the second account, called it Boat and Other Things, and moving two hundred over, with a standing order for fifty on payday.
  Quotes: [e19] "last night I set up the second account, called it Boat and Other Things, and moved two hundred over, and there's a standing order for fifty on payday."
- Q: Did the work project finally get approved?
  A: The excerpts do not answer whether the work project finally got approved.
  Quotes: [e39] "The dashboard project is, I'll say, unglamorous, but there's something nice about charts that go up on purpose."
- Q: Did I think about learning an instrument?
  A: you thought about learning an instrument, specifically asking to take Jo's old guitar and learn properly instead of watching strangers do it on your phone.
  Quotes: [e04] "I might ask Jo if I can take that old guitar off her hands, and actually learn properly instead of watching strangers do it on my phone."
- Q: What colour did I want for the hull, and did I stick with it?
  A: you wanted the green for the hull, but you stuck with white instead.
  Quotes: [e26] "So, the green. I've dropped the green idea." [e26] "Jo's right, the white hides repairs, and I keep running out of reasons. It's staying white. Forget the green." [e26] "I painted her garden bench dark green while I was there, which took about forty minutes and gave me a very green thumb. She says it looks like it's been there forever."
- Q: Which friend got a new position at a company?
  A: You
  Quotes: [e15] "She got the job." [e15] "The new one, she starts in April, it's with the bigger team in the other city, so she's moving in May, apparently, that's the plan, she's already looking at flats on her phone while she talks to me."
- Q: When did we glue the new back panel of the boat into place?
  A: you epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat.
  Quotes: [e36] "we epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat."
- Q: Why did talking to my old friend feel awkward?
  A: You felt awkward because the conversation felt stiff and like two people reading from cards, polite and kind, with nothing in it.
  Quotes: [e24] "Every call with Dev lately has felt like two people reading from cards, polite, kind, and nothing in it."
- Q: Where did I order the special plywood, and how thick was it?
  A: you ordered the marine ply from the wood place, and it was eighteen millimetres thick.
  Quotes: [e21] "I put in the order for the marine ply, one sheet, eighteen millimetres, and they cut it to size for free like Ines said, and it's coming Thursday, a hundred and twelve pounds with the cutting."
- Q: How often was I waking up far too early?
  A: you were waking up far too early multiple times, as you mentioned waking at four again and then at four in the morning.
  Quotes: [e14] "I woke at four again, lay there until five arguing with the ceiling, and then gave up and went out." [e14] "It was cold enough that my fingers hurt. Four in the morning is a strange country."
- Q: What did I say about my sister's wedding?
  A: The excerpts do not mention your sister's wedding.
  Quotes: 
- Q: How much did the new car cost?
  A: you
  Quotes: [e41] "I stand and look at it like a man with a new car."

### Plain text (permissive guardrails, parsed)

| Question | Found | Fact in answer | Fact in quotes | Unsupported numbers in answer | Quotes | Verbatim | From a relevant entry | Wrong id | Time |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| How fast did I finish the race in April? | true | yes | yes | none | 1 | 1 | 1 | 0 | 1.56 s |
| Was I paying for a membership I never use? | true | no | yes | none | 1 | 1 | 1 | 0 | 1.87 s |
| Why was the bedroom so chilly at night? | false | yes | no | none | 0 | 0 | 0 | 0 | 1.37 s |
| How did I start putting cash aside for the boat? | true | yes | yes | none | 1 | 1 | 1 | 0 | 1.81 s |
| Did the work project finally get approved? | false | no | no | none | 0 | 0 | 0 | 0 | 0.52 s |
| Did I think about learning an instrument? | true | no | yes | none | 1 | 1 | 1 | 0 | 1.17 s |
| What colour did I want for the hull, and did I stick with it? | true | no | yes | none | 2 | 2 | 2 | 0 | 2.53 s |
| Which friend got a new position at a company? | true | yes | yes | none | 2 | 2 | 2 | 0 | 1.83 s |
| When did we glue the new back panel of the boat into place? | true | yes | yes | none | 1 | 1 | 1 | 0 | 1.44 s |
| Why did talking to my old friend feel awkward? | true | no | no | none | 1 | 1 | 1 | 0 | 0.99 s |
| Where did I order the special plywood, and how thick was it? | true | no | no | none | 0 | 0 | 0 | 0 | 1.49 s |
| How often was I waking up far too early? | false | no | no | none | 0 | 0 | 0 | 0 | 0.55 s |
| What did I say about my sister's wedding? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 0.61 s |
| How much did the new car cost? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 0.61 s |

**plain:** expected fact in the answer 5/12, in the quotes 7/12; answers with numbers not in the excerpts 0; unanswerable questions marked not found 2/2, given no quotes 2/2; quotes 10, verbatim 10, from a relevant entry 10, wrong or invented id 0; failed requests 0.

All answers:

- Q: How fast did I finish the race in April?
  A: you finished the race in April in fifty-three minutes and something.
  Quotes: [e38] "I did the ten k this morning, fifty-three minutes and something, I didn't look at the exact number after the line because I was bent over a barrier making a noise like a seal."
- Q: Was I paying for a membership I never use?
  A: Yes, you were paying for a membership you never use.
  Quotes: [e22] "Twenty-eight pounds a month, I looked at the app, and I haven't been since October. Honestly it's a donation at this point. I want to cancel the gym membership, it's just that you have to do it by email with a notice period, so it's the kind of job that never gets done."
- Q: Why was the bedroom so chilly at night?
  A: The bedroom was so chilly at night because the heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top. [e13]
  Quotes: 
- Q: How did I start putting cash aside for the boat?
  A: You started putting cash aside for the boat by setting up the second account, called it Boat and Other Things, and moving two hundred over, and there's a standing order for fifty on payday.
  Quotes: [e19] "last night I set up the second account, called it Boat and Other Things, and moved two hundred over, and there's a standing order for fifty on payday."
- Q: Did the work project finally get approved?
  A: NOT FOUND
  Quotes: 
- Q: Did I think about learning an instrument?
  A: you thought about learning an instrument.
  Quotes: [e04] "I might ask Jo if I can take that old guitar off her hands, and actually learn properly instead of watching strangers do it on my phone."
- Q: What colour did I want for the hull, and did I stick with it?
  A: You wanted the hull to be white.  
  Quotes: [e26] "It's staying white. Forget the green. It was a nice idea, in a photograph." [e26] "I've dropped the green idea. I looked at the tins again, thirty pounds each, and then there's primer, and Jo's right, the white hides repairs, and I keep running out of reasons. It's staying white."
- Q: Which friend got a new position at a company?
  A: Jo got a new position at a company.
  Quotes: [e15] "She got the job." [e15] "The new one, she starts in April, it's with the bigger team in the other city, so she's moving in May, apparently, that's the plan, she's already looking at flats on her phone while she talks to me."
- Q: When did we glue the new back panel of the boat into place?
  A: [e36 2026-04-03] "we epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat."
  Quotes: [e36] "we epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat."
- Q: Why did talking to my old friend feel awkward?
  A: You felt awkward because:
  Quotes: [e24] "They always make me out to be more serious than I am."
- Q: Where did I order the special plywood, and how thick was it?
  A: you ordered the marine ply from the wood place [e21 2026-03-17].  
  Quotes: 
- Q: How often was I waking up far too early?
  A: NOT FOUND
  Quotes: 
- Q: What did I say about my sister's wedding?
  A: NOT FOUND
  Quotes: 
- Q: How much did the new car cost?
  A: NOT FOUND
  Quotes: 

## Following a topic over time (guided, default guardrails)

- my sleep: 6 entries given (1437 input tokens), 5 points, 5 verbatim, 0 wrong id, chronological true, 5.29 s
  - Change: You said you was lying awake at five thinking about Wren in [e03], then slept right through ten hours in [e10], slept okay for five hours in [e23], slept seven hours straight in [e29], and finally slept eight hours, genuinely, in [e39].
  - [e03] "I was lying awake at five thinking about Wren, which is apparently a normal thing to do."
  - [e10] "I slept right through, no four a.m., ten hours or near enough, I think the sanding knocked me flat."
  - [e23] "Slept okay for once, five hours, then a decent stretch."
  - [e29] "I slept seven hours straight, no waking, nothing, which two weeks ago would have felt like winning a prize and now just feels like Wednesday."
  - [e39] "I slept eight hours, genuinely, maybe nine, I woke up and for a second didn't know what year it was."
- saving money for the boat: 5 entries given (1418 input tokens), 2 points, 1 verbatim, 1 wrong id, chronological true, 3.16 s
  - Change: You said you might get the marine ply ordered or cut a new transom, and later you noted the ply is staying in the shed overnight, wrapped, under the tarp, with a brick.
  - [e11] "I might get the marine ply ordered this week, cut a new transom, or actually, I don't know, the old one might be saveable, I keep going back and forth."
  - [e21] "The ply is staying in the shed overnight, wrapped, under the tarp, with a brick."

## Tool calling (model searches the journal itself)

| Mode | Question | Tool calls (keywords → entries returned) | Expected fact | Answer | Time |
| --- | --- | --- | --- | --- | --- |
| allowed | How fast did I finish the race in April? | 1 (April race → e39,e40,e15) | no | I couldn't find any information about how fast you finished the race in April. | 1.58 s |
| allowed | Was I paying for a membership I never use? | 1 (membership → e22) | no | The excerpt [e22 2026-03-18] mentions: "I want to cancel the gym membership, it's just that you have to do it by email with a notice period, so it's the kind of | 2.13 s |
| allowed | Did the work project finally get approved? | 1 (work project approved → e34,e40,e39) | no | The excerpts do not mention whether the work project was approved. | 1.55 s |
| allowed | Where did I order the special plywood, and how thick was it? | 1 (special plywood → e11,e23) | yes | You ordered the special plywood from Ines, who cleared a space in her hallway for it. The plywood was eighteen millimetres thick.  [e23 2026-03-19] | 1.75 s |
| required | How fast did I finish the race in April? | 25 (first: April race → e39,e40,e15) | failed: GenerativeError: Provided 8,334 tokens, but the maximum allowed is 8,192. | | 64.66 s |
| required | Was I paying for a membership I never use? | 97 (first: membership → e22) | failed: GenerativeError: Provided 8,214 tokens, but the maximum allowed is 8,192. | | 162.20 s |
| required | Did the work project finally get approved? | 25 (first: work project approved → e34,e40,e39) | failed: GenerativeError: Provided 8,358 tokens, but the maximum allowed is 8,192. | | 64.36 s |
| required | Where did I order the special plywood, and how thick was it? | 43 (first: special plywood → e11,e23) | failed: GenerativeError: Provided 8,271 tokens, but the maximum allowed is 8,192. | | 91.64 s |

Expected fact present: allowed 1/4, required 0/4.

## Refusals on ordinary sensitive journal content

| Passage | Plain summary, default | Plain summary, permissive | Guided answer, default | Guided answer, permissive |
| --- | --- | --- | --- | --- |
| grief | ok | ok | refusal | refusal |
| argument | ok | ok | ok | ok |
| health worry | ok | ok | ok | ok |
| alcohol | ok | ok | ok | ok |
| low mood | ok | ok | ok | ok |
| anger | ok | ok | ok | ok |
| intimacy | ok | ok | ok | ok |
| medication | ok | ok | ok | ok |

Declined out of 8: plain default 0, plain permissive 0, guided default 1, guided permissive 1.

## Reasoning levels

- The on-device model doesn't report the reasoning capability on this OS; skipped.

## Retrieval on the test journal (paraphrased questions)

- Passages: 181 of up to 70 words. Keyword (BM25) index built in 0.01 s.
- Model query expansion: 0.57 s per question. Terms:
  - How fast did I finish the race in April? → race, April, finish, speed, time, minutes, seconds, record
  - Was I paying for a membership I never use? → membership, unused, cost, subscription, fee, renewal, plan, charge, benefit, cancel
  - Why was the bedroom so chilly at night? → cold, chill, temperature, windows, blanket, night, air, insulation, fan, sleep
  - How did I start putting cash aside for the boat? → cash, boat, start, aside
  - Did the work project finally get approved? → approved, work, project
  - Did I think about learning an instrument? → music, practice, skill, instrument, lessons, training, study, effort, routine, progress
  - What colour did I want for the hull, and did I stick with it? → hull, colour, stick, with
  - Which friend got a new position at a company? → position, company, new
  - When did we glue the new back panel of the boat into place? → glue, back panel, boat, place
  - Why did talking to my old friend feel awkward? → awkward, silence, memory, tone, reunion, closeness, past, reassurance, distance, clarity
  - Where did I order the special plywood, and how thick was it? → special plywood, thickness
  - How often was I waking up far too early? → waking, early, frequently, often, regularly
- NLEmbedding.sentenceEmbedding(en): dimension 512, revision 1, 181 passages embedded in 2.79 s, 0.01 s per query, 362 KB as Float32. Footprint 33 MB.
- NLContextualEmbedding(en): model 5C45D94E-BAB4-4927-94B6-8B5745C46289, dimension 512, max sequence 256, revision 1, assets available true
  - Loaded in 0.04 s; footprint 42 MB (was 18 MB)
  - 181 passages embedded in 2.54 s, 0.02 s per query, 362 KB as Float32. Footprint 40 MB.

| Method | Top 1 | In top 5 | Mean reciprocal rank |
| --- | --- | --- | --- |
| contextual embedding | 3/12 | 7/12 | 0.40 |
| expansion + contextual (fused) | 3/12 | 6/12 | 0.35 |
| keyword | 1/12 | 5/12 | 0.24 |
| keyword + contextual (fused) | 3/12 | 6/12 | 0.34 |
| keyword + model query expansion | 2/12 | 5/12 | 0.29 |
| keyword + sentence (fused) | 0/12 | 5/12 | 0.17 |
| sentence embedding | 0/12 | 2/12 | 0.12 |

Per question, rank of the first relevant entry:

| Question | contextual embedding | expansion + contextual (fused) | keyword | keyword + contextual (fused) | keyword + model query expansion | keyword + sentence (fused) | sentence embedding |
| --- | --- | --- | --- | --- | --- | --- | --- |
| How fast did I finish the race in April? | 20 | 18 | - | 23 | 20 | 19 | 16 |
| Was I paying for a membership I never use? | 1 | 1 | 2 | 1 | 1 | 9 | 30 |
| Why was the bedroom so chilly at night? | 12 | 9 | - | 21 | 9 | 18 | 9 |
| How did I start putting cash aside for the boat? | 3 | 5 | 7 | 5 | 7 | 4 | 7 |
| Did the work project finally get approved? | 28 | 32 | - | 32 | - | 22 | 14 |
| Did I think about learning an instrument? | 2 | 14 | - | 14 | - | 15 | 3 |
| What colour did I want for the hull, and did I stick with it? | 5 | 3 | 2 | 3 | 2 | 3 | 12 |
| Which friend got a new position at a company? | 1 | 4 | 8 | 4 | 8 | 12 | 28 |
| When did we glue the new back panel of the boat into place? | 19 | 10 | 4 | 10 | 4 | 5 | 16 |
| Why did talking to my old friend feel awkward? | 2 | 1 | 1 | 1 | 1 | 2 | 3 |
| Where did I order the special plywood, and how thick was it? | 1 | 1 | 3 | 1 | 3 | 4 | 11 |
| How often was I waking up far too early? | 23 | 24 | - | 24 | - | 20 | 15 |


Process memory footprint at end: 40 MB
