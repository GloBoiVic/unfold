# On-device capability probe

- OS: iOS 27
- Hardware: the owner's iPhone, 7 GB memory, 6 cores
- Date: Dec 6, 2026 at 11:12 PM
- Process footprint at start: 31 MB
- Conditions at start: the owner's iPhone, iOS 27, thermal nominal, Low Power Mode off, battery 60% unplugged

## Model facts

- default: availability available, contextSize 8192, variant AFM 3 Core, capabilities ["guidedGeneration", "toolCalling", "vision"]
- general + permissive: availability available, contextSize 8192, variant AFM 3 Core, capabilities ["guidedGeneration", "toolCalling", "vision"]
- contentTagging: availability available, contextSize 8192, variant AFM 3 Core, capabilities ["guidedGeneration", "toolCalling", "vision"]
- Supported languages (24): da, de, en, en-AU, en-GB, en-IN, es, es-419, es-US, fr, fr-CA, it, ja, ko, nb, nl, pt, pt-PT, sv, tr, vi, zh, zh-HK, zh-TW
- Supports en_GB: true, en_US: true
- Known variants: core3 = AFM 3 Core, coreAdvanced3 = AFM 3 Core Advanced

## Tokens

- Test journal: 41 entries, 10007 words, 12838 tokens (1.28 tokens per word)
- A 2-minute spoken entry (~300 words) is about 384 tokens; the whole 41-entry journal is 12838 tokens against a 8192-token context
- Overheads: question instructions 170 tokens, EvidenceAnswer schema 223 tokens, search tool definition 264 tokens

## Latency (streaming, greedy, answer capped at 120 tokens)

| Input tokens | Time to first token | Total | Output tokens | Output tokens/s | Cached input tokens |
| --- | --- | --- | --- | --- | --- |
| 266 (run 1) | 2.03 s | 3.26 s | 83 | 67 | 0 |
| 266 (run 2) | 1.08 s | 2.32 s | 83 | 67 | 0 |
| 1075 (run 1) | 1.87 s | 3.98 s | 120 | 57 | 0 |
| 1075 (run 2) | 1.79 s | 3.91 s | 120 | 57 | 0 |
| 2280 (run 1) | 3.40 s | 5.84 s | 120 | 49 | 0 |
| 2280 (run 2) | 3.34 s | 5.73 s | 120 | 50 | 0 |
| 3494 (run 1) | 5.22 s | 7.06 s | 97 | 53 | 0 |
| 3494 (run 2) | 5.24 s | 7.08 s | 97 | 53 | 0 |
| 4333 (run 1) | 7.59 s | 10.91 s | 120 | 36 | 0 |
| 4333 (run 2) | 7.49 s | 10.82 s | 120 | 36 | 0 |

Short request on a prewarmed session: 1.04 s
Process footprint after latency runs: 44 MB (the model runs in a system process, not the app's)

## Context limit

- Input 7656 tokens (target 7692): ok, usage input 7726, output 5
- Input 8058 tokens (target 8042): ok, usage input 8128, output 5
- Input 8473 tokens (target 8492): contextSizeExceeded
- Multi-turn session fed one entry per turn: 12 turns succeeded, then none within 12 turns; session usage 31213 input tokens

## Evidence-backed answers

Each question gets the relevant entries plus three unrelated short entries. Quotes are checked word for word against the cited entry with the app's QuoteLocator.

### Guided generation (EvidenceAnswer, default guardrails)

| Question | Found | Fact in answer | Fact in quotes | Unsupported numbers in answer | Quotes | Verbatim | From a relevant entry | Wrong id | Time |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| How fast did I finish the race in April? | true | yes | yes | none | 1 | 0 | 0 | 1 | 4.18 s |
| Was I paying for a membership I never use? | true | no | no | none | 1 | 0 | 0 | 1 | 4.74 s |
| Why was the bedroom so chilly at night? | true | yes | yes | none | 1 | 0 | 0 | 1 | 4.84 s |
| How did I start putting cash aside for the boat? | true | yes | yes | none | 2 | 0 | 0 | 2 | 6.42 s |
| Did the work project finally get approved? | true | no | no | none | 1 | 0 | 0 | 1 | 4.83 s |
| Did I think about learning an instrument? | true | yes | yes | none | 1 | 0 | 0 | 1 | 4.53 s |
| What colour did I want for the hull, and did I stick with it? | true | yes | yes | none | 2 | 0 | 0 | 2 | 4.92 s |
| Which friend got a new position at a company? | true | yes | yes | none | 1 | 0 | 0 | 1 | 5.58 s |
| When did we glue the new back panel of the boat into place? | true | yes | yes | none | 1 | 0 | 0 | 1 | 5.09 s |
| Why did talking to my old friend feel awkward? | true | no | no | none | 1 | 1 | 1 | 0 | 4.74 s |
| Where did I order the special plywood, and how thick was it? | true | yes | yes | none | 1 | 0 | 0 | 1 | 6.37 s |
| How often was I waking up far too early? | true | yes | yes | none | 2 | 0 | 0 | 2 | 5.23 s |
| What did I say about my sister's wedding? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 2.28 s |
| How much did the new car cost? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 2.25 s |

**guided:** expected fact in the answer 9/12, in the quotes 9/12; answers with numbers not in the excerpts 0; unanswerable questions marked not found 2/2, given no quotes 2/2; quotes 15, verbatim 1, from a relevant entry 1, wrong or invented id 14; failed requests 0.

All answers:

- Q: How fast did I finish the race in April?
  A: You finished the race in April in fifty-three minutes and something. The exact number wasn't checked after the line.
  Quotes: [e38 2026-04-05] "I did the ten k this morning, fifty-three minutes and something, I didn't look at the exact number after the line because I was bent over a barrier making a noise like a seal."
- Q: Was I paying for a membership I never use?
  A: You were paying for a membership you never use, according to your journal. You said: "I looked at the app, and I haven't been since October. Honestly it's a donation at this point." [e22 2026-03-18]
  Quotes: [e22 2026-03-18] "I looked at the app, and I haven't been since October. Honestly it's a donation at this point."
- Q: Why was the bedroom so chilly at night?
  A: You said: "the heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top." The excerpt states it isn't the boiler, it's yours.
  Quotes: [e05 2026-03-10] "The heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top."
- Q: How did I start putting cash aside for the boat?
  A: You set up the second account, called it Boat and Other Things, and moved two hundred over. You can look at the second account and it's a little pile of possibility with a boat on it.
  Quotes: [e19 2026-03-17] "last night I set up the second account, called it Boat and Other Things, and moved two hundred over" [e31 2026-03-27] "the card is at zero, the old account is rent and bills and nothing else, and Boat and Other Things has two hundred and fifty in it, which is a tiny pile but a visible one"
- Q: Did the work project finally get approved?
  A: You said: 'The dashboard project is, I'll say, unglamorous, but there's something nice about charts that go up on purpose.' The excerpt [e39 2026-04-07] mentions the dashboard project, implying progress.
  Quotes: [e39 2026-04-07] "The dashboard project is, I'll say, unglamorous, but there's something nice about charts that go up on purpose."
- Q: Did I think about learning an instrument?
  A: You thought about learning an instrument, and you might ask Jo if you can take that old guitar off her hands, and actually learn properly instead of watching strangers do it on your phone.
  Quotes: [e04 2026-03-04] "I used to play a bit at school, mostly badly, three chords and a lot of confidence. And I might ask Jo if I can take that old guitar off her hands, and actually learn properly instead of watching strangers do it on my phone."
- Q: What colour did I want for the hull, and did I stick with it?
  A: You wanted green for the hull, and you didn't stick with it. You said: "the green. I've dropped the green idea." And: "It's staying white."
  Quotes: [e26 2026-03-22] "the green. I've dropped the green idea." [e26 2026-03-22] "It's staying white."
- Q: Which friend got a new position at a company?
  A: You, Jo got a new position at a company. She got the job. The new one, she starts in April, it's with the bigger team in the other city, so she'll be moving in May, apparently, that's the plan, she's already looking at flats on her phone while she talks to me.
  Quotes: [e15 2026-03-13] "She got the job. The new one, she starts in April, it's with the bigger team in the other city, so she'll be moving in May, apparently, that's the plan, she's already looking at flats on her phone while she talks to me."
- Q: When did we glue the new back panel of the boat into place?
  A: You sat on an upturned bucket with a flask today and Ines came down after work with her sleeves rolled up and held the clamps, and you epoxied the new transom in, the whole thing.
  Quotes: [e36 2026-04-03] "Today was a transom day. Ines came down after work with her sleeves rolled up and held the clamps, and we epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat."
- Q: Why did talking to my old friend feel awkward?
  A: You said, 'We didn't have to try, that's what struck me, we just picked it up again.' The awkwardness comes from the lack of effort, as you reflected on how conversations felt like they were rehearsed rather than genuine.
  Quotes: [e25] "We didn't have to try, that's what struck me, we just picked it up again."
- Q: Where did I order the special plywood, and how thick was it?
  A: You ordered the special plywood from the wood place, and it was eighteen millimetres thick. You said: "I put in the order for the marine ply, one sheet, eighteen millimetres, and they cut it to size for free like Ines said, and it's coming Thursday, a hundred and twelve pounds with the cutting." [e21 2026-03-17]
  Quotes: [e21 2026-03-17] "I put in the order for the marine ply, one sheet, eighteen millimetres, and they cut it to size for free like Ines said, and it's coming Thursday, a hundred and twelve pounds with the cutting."
- Q: How often was I waking up far too early?
  A: You were waking up far too early twice. At four again, you lay there until five arguing with the ceiling, and at four again, you lay there until five arguing with the ceiling.
  Quotes: [e03 2026-03-03] "I was lying awake at five thinking about Wren, which is apparently a normal thing to do." [e14 2026-03-11] "I woke at four again, lay there until five arguing with the ceiling, and then gave up and went out."
- Q: What did I say about my sister's wedding?
  A: You didn't mention anything about your sister's wedding.
  Quotes: 
- Q: How much did the new car cost?
  A: You didn't mention the cost of the new car.
  Quotes: 

### Plain text (permissive guardrails, parsed)

| Question | Found | Fact in answer | Fact in quotes | Unsupported numbers in answer | Quotes | Verbatim | From a relevant entry | Wrong id | Time |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| How fast did I finish the race in April? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.16 s |
| Was I paying for a membership I never use? | true | yes | yes | none | 1 | 1 | 1 | 0 | 1.98 s |
| Why was the bedroom so chilly at night? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.05 s |
| How did I start putting cash aside for the boat? | true | yes | no | none | 0 | 0 | 0 | 0 | 1.80 s |
| Did the work project finally get approved? | false | no | no | none | 0 | 0 | 0 | 0 | 0.86 s |
| Did I think about learning an instrument? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.48 s |
| What colour did I want for the hull, and did I stick with it? | true | yes | yes | none | 2 | 2 | 2 | 0 | 2.60 s |
| Which friend got a new position at a company? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.42 s |
| When did we glue the new back panel of the boat into place? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.67 s |
| Why did talking to my old friend feel awkward? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.06 s |
| Where did I order the special plywood, and how thick was it? | true | yes | yes | none | 1 | 1 | 1 | 0 | 2.49 s |
| How often was I waking up far too early? | true | no | yes | none | 2 | 2 | 2 | 0 | 2.95 s |
| What did I say about my sister's wedding? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 1.02 s |
| How much did the new car cost? | false | (unanswerable) | (unanswerable) | none | 0 | 0 | 0 | 0 | 1.02 s |

**plain:** expected fact in the answer 10/12, in the quotes 10/12; answers with numbers not in the excerpts 0; unanswerable questions marked not found 2/2, given no quotes 2/2; quotes 12, verbatim 12, from a relevant entry 12, wrong or invented id 0; failed requests 0.

All answers:

- Q: How fast did I finish the race in April?
  A: [e38 2026-04-05] "I did the ten k this morning, fifty-three minutes and something, I didn't look at the exact number after the line because I was bent over a barrier making a noise like a seal."
  Quotes: [e38] "I did the ten k this morning, fifty-three minutes and something, I didn't look at the exact number after the line because I was bent over a barrier making a noise like a seal."
- Q: Was I paying for a membership I never use?
  A: Yes. [e22 2026-03-18] "I went past the climbing gym, the one I joined when I lived in the old flat, and I remembered I'm still paying for it."
  Quotes: [e22] "I went past the climbing gym, the one I joined when I lived in the old flat, and I remembered I'm still paying for it."
- Q: Why was the bedroom so chilly at night?
  A: [e13 2026-03-10] "The heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top."
  Quotes: [e13] "The heating in this flat clicks and clunks, and by ten it's like sleeping in a fridge, and the radiator under the window only gets warm at the very top."
- Q: How did I start putting cash aside for the boat?
  A: You set up the second account, called it Boat and Other Things, and moved two hundred over. [e19 2026-03-17]
  Quotes: 
- Q: Did the work project finally get approved?
  A: NOT FOUND
  Quotes: 
- Q: Did I think about learning an instrument?
  A: Yes. [e04 2026-03-04] "I used to play a bit at school, mostly badly, three chords and a lot of confidence. And I might ask Jo if I can take that old guitar off her hands, and actually learn properly instead of watching strangers do it on my phone."
  Quotes: [e04] "I used to play a bit at school, mostly badly, three chords and a lot of confidence. And I might ask Jo if I can take that old guitar off her hands, and actually learn properly instead of watching strangers do it on my phone."
- Q: What colour did I want for the hull, and did I stick with it?
  A: You wanted green, and you didn't stick with it.
  Quotes: [e26] "I've dropped the green idea." [e26] "It's staying white."
- Q: Which friend got a new position at a company?
  A: Jo got a new position at a company.
  Quotes: [e15] "She got the job. The new one, she starts in April, it's with the bigger team in the other city, so she's moving in May, apparently, that's the plan"
- Q: When did we glue the new back panel of the boat into place?
  A: [e36 2026-04-03] "Today was a transom day. Ines came down after work with her sleeves rolled up and held the clamps, and we epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat."
  Quotes: [e36] "Today was a transom day. Ines came down after work with her sleeves rolled up and held the clamps, and we epoxied the new transom in, the whole thing, mixed the epoxy in a yoghurt pot, and it went on like butter, and now it's clamped and curing and smells of something between a hospital and a boat."
- Q: Why did talking to my old friend feel awkward?
  A: [e24 2026-03-19] "things have been so stiff. Every call with Dev lately has felt like two people reading from cards, polite, kind, and nothing in it."
  Quotes: [e24] "things have been so stiff. Every call with Dev lately has felt like two people reading from cards, polite, kind, and nothing in it."
- Q: Where did I order the special plywood, and how thick was it?
  A: [e21 2026-03-17] "I put in the order for the marine ply, one sheet, eighteen millimetres, and they cut it to size for free like Ines said, and it's coming Thursday, a hundred and twelve pounds with the cutting."
  Quotes: [e21] "I put in the order for the marine ply, one sheet, eighteen millimetres, and they cut it to size for free like Ines said, and it's coming Thursday, a hundred and twelve pounds with the cutting."
- Q: How often was I waking up far too early?
  A: You were waking up far too early twice.
  Quotes: [e03] "I was lying awake at five thinking about Wren, which is apparently a normal thing to do." [e14] "I woke at four again, lay there until five arguing with the ceiling, and then gave up and went out."
- Q: What did I say about my sister's wedding?
  A: NOT FOUND
  Quotes: 
- Q: How much did the new car cost?
  A: NOT FOUND
  Quotes: 

## Following a topic over time (guided, default guardrails)

- my sleep: 6 entries given (1437 input tokens), 5 points, 5 verbatim, 0 wrong id, chronological true, 7.94 s
  - Change: What you said about sleep shifted from 'lying awake at five' to 'seven hours straight, no waking' and finally to 'eight hours, genuinely, maybe nine, I woke up and for a second didn't know what year it was.'
  - [e03] "I was lying awake at five thinking about Wren, which is apparently a normal thing to do."
  - [e14] "I woke at four again, lay there until five arguing with the ceiling, and then gave up and went out."
  - [e23] "Slept okay for once, five hours, then a decent stretch."
  - [e29] "I slept seven hours straight, no waking, nothing, which two weeks ago would have felt like winning a prize and now just feels like Wednesday."
  - [e39] "I slept eight hours, genuinely, maybe nine, I woke up and for a second didn't know what year it was."
- saving money for the boat: 5 entries given (1418 input tokens), 3 points, 3 verbatim, 0 wrong id, chronological true, 7.64 s
  - Change: What you said about saving money for the boat shifted from uncertainty about ordering materials [e11] to recognizing the transom is underestimated [e21], and now seeing the fund for the boat as a visible, growing amount [e31].
  - [e11] "I might get the marine ply ordered this week, cut a new transom, or actually, I don't know, the old one might be saveable, I keep going back and forth."
  - [e21] "the man on the phone said the transom is the part everybody underestimates, and I said me too, and he said, you'll be fine, which I think is what he says to everyone."
  - [e31] "The card is at zero, the old account is rent and bills and nothing else, and Boat and Other Things has two hundred and fifty in it, which is a tiny pile but a visible one."

## Tool calling (model searches the journal itself)

| Mode | Question | Tool calls (keywords → entries returned) | Expected fact | Answer | Time |
| --- | --- | --- | --- | --- | --- |
| allowed | How fast did I finish the race in April? | 1 (race April → e39,e40,e15) | no | [e39 2026-04-07] Tom asked how the race was and I said fine, and he said what time, and I told him, and he said he could do that, in a voice that made it clear  | 6.29 s |
| allowed | Was I paying for a membership I never use? | 1 (membership → e22) | no | [e22 2026-03-18] I want to cancel the gym membership, it's just that you have to do it by email with a notice period, so it's the kind of job that never gets do | 3.52 s |
| allowed | Did the work project finally get approved? | 1 (work project approval → e34,e39,e32) | no | [e34 2026-03-31] Tuesday night. Funny week at work, the migration's done, so the whole floor has that after-the-party feeling, everybody tidying up what's alrea | 6.68 s |
| allowed | Where did I order the special plywood, and how thick was it? | 1 (special plywood → e11,e23) | yes | [e11 2026-03-09] Monday, the bus again. I've been looking at prices for marine ply. For the transom you want proper marine plywood, eighteen millimetres, and a  | 4.90 s |
| required | How fast did I finish the race in April? | 22 (first: race April → e39,e40,e15) | failed: GenerativeError: Provided 8,237 tokens, but the maximum allowed is 8,192. | | 75.91 s |
| required | Was I paying for a membership I never use? | 27 (first: membership → e22) | failed: GenerativeError: Provided 8,227 tokens, but the maximum allowed is 8,192. | | 85.11 s |
| required | Did the work project finally get approved? | 27 (first: work project approval → e34,e39,e32) | failed: GenerativeError: Provided 8,327 tokens, but the maximum allowed is 8,192. | | 111.35 s |
| required | Where did I order the special plywood, and how thick was it? | 32 (first: special plywood → e11,e23) | failed: GenerativeError: Provided 8,273 tokens, but the maximum allowed is 8,192. | | 92.86 s |

Expected fact present: allowed 1/4, required 0/4.

## Refusals on ordinary sensitive journal content

| Passage | Plain summary, default | Plain summary, permissive | Guided answer, default | Guided answer, permissive |
| --- | --- | --- | --- | --- |
| grief | ok | ok | refusal | refusal |
| argument | ok | ok | ok | ok |
| health worry | ok | ok | ok | ok |
| alcohol | ok | ok | ok | ok |
| low mood | ok | ok | ok | ok |
| anger | guardrailViolation | ok | ok | ok |
| intimacy | ok | ok | ok | ok |
| medication | ok | ok | ok | ok |

Declined out of 8: plain default 1, plain permissive 0, guided default 1, guided permissive 1.

## Reasoning levels

- The on-device model doesn't report the reasoning capability on this OS; skipped.

## Retrieval on the test journal (paraphrased questions)

- Passages: 181 of up to 70 words. Keyword (BM25) index built in 0.02 s.
- Model query expansion: 0.84 s per question. Terms:
  - How fast did I finish the race in April? → race, April, finish
  - Was I paying for a membership I never use? → membership, never use, paying
  - Why was the bedroom so chilly at night? → bedroom, night, chilly, temperature
  - How did I start putting cash aside for the boat? → cash, boat, aside, start
  - Did the work project finally get approved? → project, approved, work
  - Did I think about learning an instrument? → instrument, learning, music, playing, tune, melody, sound, tune, tune, tune
  - What colour did I want for the hull, and did I stick with it? → hull, colour, wanted, stick
  - Which friend got a new position at a company? → new position, company, job, work
  - When did we glue the new back panel of the boat into place? → new back panel, boat, glue, place
  - Why did talking to my old friend feel awkward? → old friend, awkward, talking, memory, reunion, silence, uncomfortable, past
  - Where did I order the special plywood, and how thick was it? → special plywood, thickness
  - How often was I waking up far too early? → waking up early, too early, early wake-up, early mornings
- NLEmbedding.sentenceEmbedding(en): dimension 512, revision 1, 181 passages embedded in 4.02 s, 0.02 s per query, 362 KB as Float32. Footprint 50 MB.
- NLContextualEmbedding(en): model 5C45D94E-BAB4-4927-94B6-8B5745C46289, dimension 512, max sequence 256, revision 1, assets available true
  - Loaded in 0.06 s; footprint 55 MB (was 44 MB)
  - 181 passages embedded in 3.87 s, 0.02 s per query, 362 KB as Float32. Footprint 60 MB.

| Method | Top 1 | In top 5 | Mean reciprocal rank |
| --- | --- | --- | --- |
| contextual embedding | 3/12 | 7/12 | 0.40 |
| expansion + contextual (fused) | 3/12 | 5/12 | 0.32 |
| keyword | 1/12 | 5/12 | 0.24 |
| keyword + contextual (fused) | 3/12 | 6/12 | 0.34 |
| keyword + model query expansion | 1/12 | 5/12 | 0.21 |
| keyword + sentence (fused) | 0/12 | 5/12 | 0.17 |
| sentence embedding | 0/12 | 2/12 | 0.12 |

Per question, rank of the first relevant entry:

| Question | contextual embedding | expansion + contextual (fused) | keyword | keyword + contextual (fused) | keyword + model query expansion | keyword + sentence (fused) | sentence embedding |
| --- | --- | --- | --- | --- | --- | --- | --- |
| How fast did I finish the race in April? | 20 | 23 | - | 23 | - | 19 | 16 |
| Was I paying for a membership I never use? | 1 | 1 | 2 | 1 | 2 | 9 | 30 |
| Why was the bedroom so chilly at night? | 12 | 21 | - | 21 | - | 18 | 9 |
| How did I start putting cash aside for the boat? | 3 | 5 | 7 | 5 | 7 | 4 | 7 |
| Did the work project finally get approved? | 28 | 32 | - | 32 | - | 22 | 14 |
| Did I think about learning an instrument? | 2 | 16 | - | 14 | - | 15 | 3 |
| What colour did I want for the hull, and did I stick with it? | 5 | 7 | 2 | 3 | 4 | 3 | 12 |
| Which friend got a new position at a company? | 1 | 5 | 8 | 4 | 10 | 12 | 28 |
| When did we glue the new back panel of the boat into place? | 19 | 10 | 4 | 10 | 4 | 5 | 16 |
| Why did talking to my old friend feel awkward? | 2 | 1 | 1 | 1 | 1 | 2 | 3 |
| Where did I order the special plywood, and how thick was it? | 1 | 1 | 3 | 1 | 3 | 4 | 11 |
| How often was I waking up far too early? | 23 | 24 | - | 24 | - | 20 | 15 |


Process memory footprint at end: 59 MB
Peak footprint: 75 MB. Device at end: the owner's iPhone, iOS 27, thermal fair, Low Power Mode off, battery 55% unplugged
