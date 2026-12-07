# Retrieval evaluation (#50)

Journal version 1, answer key version 1: 116 entries, 43 questions, 39607 bytes of transcript text.
Embedding: NLContextualEmbedding 5C45D94E-BAB4-4927-94B6-8B5745C46289-r1, 512 dimensions, reads up to 256 tokens.
Keyword: SQLite 3.54.0 FTS5, BM25, Porter stemming. Fusion: reciprocal rank, k = 60, up to 50 passages per ranking.
Targets (fixed in evaluation.md): Recall@5 ≥ 0.80, Recall@10 ≥ 0.90, Precision@R ≥ 0.60, time coverage ≥ 0.80, contradiction coverage ≥ 0.80, decoy rate ≤ 0.20.
Passage@5: share of needed evidence groups where the best passage of one of the top 5 entries overlaps the key's passage.
Decoys (answerable): decoy rate over answerable questions only; on missing-answer questions any decoy in the top 5 counts.

| Passage size | System | Recall@5 | Recall@10 | Precision@R | Time cov. | Contra. cov. | Decoy rate | Decoys (answerable) | Passage@5 | Connect R@5 | Abstained (missing / answerable) | Search median / p95 ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 20 words | Keyword | 0.67 | 0.76 | 0.44 | 0.73 | 1.00 | 0.26 | 0.20 | 0.39 | 0.08 | 1 / 0 | 0.137 / 0.206 |
| 20 words | Keyword + dates | 0.70 | 0.78 | 0.50 | 0.73 | 1.00 | 0.26 | 0.20 | 0.39 | 0.08 | 1 / 0 | 0.881 / 1.106 |
| 20 words | Keyword + re-rank 30 | 0.72 | 0.81 | 0.52 | 0.83 | 1.00 | 0.16 | 0.07 | 0.39 | 0.08 | 1 / 0 | 273.013 / 311.413 |
| 20 words | Keyword + re-rank 30 + dates | 0.76 | 0.82 | 0.54 | 0.83 | 1.00 | 0.16 | 0.07 | 0.40 | 0.08 | 1 / 0 | 272.623 / 308.980 |
| 20 words | Keyword + re-rank 50 + dates | 0.79 | 0.85 | 0.54 | 0.83 | 1.00 | 0.21 | 0.07 | 0.39 | 0.08 | 1 / 0 | 270.390 / 478.959 |
| 20 words | Vectors | 0.49 | 0.58 | 0.31 | 0.52 | 0.67 | 0.32 | 0.27 | 0.32 | 0.12 | 0 / 0 | 7.163 / 7.875 |
| 20 words | Keyword + vectors + dates | 0.62 | 0.79 | 0.43 | 0.82 | 1.00 | 0.37 | 0.20 | 0.36 | 0.00 | 0 / 0 | 8.008 / 8.918 |
| 20 words | Keyword + vectors + re-rank 30 + dates | 0.65 | 0.81 | 0.45 | 0.82 | 1.00 | 0.32 | 0.20 | 0.39 | 0.12 | 0 / 0 | 385.365 / 443.137 |
| 40 words | Keyword | 0.61 | 0.72 | 0.50 | 0.73 | 1.00 | 0.37 | 0.27 | 0.48 | 0.08 | 1 / 0 | 0.114 / 0.171 |
| 40 words | Keyword + dates | 0.63 | 0.75 | 0.51 | 0.73 | 1.00 | 0.37 | 0.27 | 0.48 | 0.08 | 1 / 0 | 0.802 / 0.896 |
| 40 words | Keyword + re-rank 30 | 0.72 | 0.81 | 0.56 | 0.78 | 1.00 | 0.32 | 0.13 | 0.57 | 0.21 | 1 / 0 | 234.393 / 287.209 |
| 40 words | Keyword + re-rank 30 + dates | 0.75 | 0.84 | 0.58 | 0.78 | 1.00 | 0.32 | 0.13 | 0.57 | 0.21 | 1 / 0 | 251.427 / 310.050 |
| 40 words | Keyword + re-rank 50 + dates | 0.78 | 0.84 | 0.56 | 0.78 | 1.00 | 0.32 | 0.13 | 0.60 | 0.21 | 1 / 0 | 226.832 / 453.154 |
| 40 words | Keyword + late interaction on all + dates | 0.82 | 0.87 | 0.58 | 0.83 | 1.00 | 0.32 | 0.13 | 0.63 | 0.21 | 0 / 0 | 2811.531 / 3418.449 |
| 40 words | Vectors | 0.37 | 0.58 | 0.26 | 0.58 | 0.33 | 0.26 | 0.33 | 0.32 | 0.00 | 0 / 0 | 11.744 / 13.923 |
| 40 words | Keyword + vectors + dates | 0.69 | 0.80 | 0.45 | 0.66 | 1.00 | 0.32 | 0.20 | 0.58 | 0.21 | 0 / 0 | 10.656 / 11.429 |
| 40 words | Keyword + vectors + re-rank 30 + dates | 0.77 | 0.83 | 0.51 | 0.86 | 1.00 | 0.32 | 0.20 | 0.59 | 0.29 | 0 / 0 | 558.077 / 678.559 |
| 60 words | Keyword | 0.62 | 0.73 | 0.45 | 0.74 | 1.00 | 0.26 | 0.20 | 0.56 | 0.08 | 1 / 0 | 0.119 / 0.171 |
| 60 words | Keyword + dates | 0.66 | 0.75 | 0.49 | 0.74 | 1.00 | 0.26 | 0.20 | 0.58 | 0.08 | 1 / 0 | 0.853 / 1.070 |
| 60 words | Keyword + re-rank 30 | 0.70 | 0.79 | 0.56 | 0.83 | 1.00 | 0.37 | 0.27 | 0.65 | 0.08 | 1 / 0 | 331.186 / 474.446 |
| 60 words | Keyword + re-rank 30 + dates | 0.73 | 0.83 | 0.59 | 0.83 | 1.00 | 0.37 | 0.27 | 0.65 | 0.08 | 1 / 0 | 314.677 / 473.282 |
| 60 words | Keyword + re-rank 50 + dates | 0.73 | 0.83 | 0.59 | 0.83 | 1.00 | 0.37 | 0.27 | 0.66 | 0.08 | 1 / 0 | 314.793 / 664.341 |
| 60 words | Vectors | 0.40 | 0.55 | 0.21 | 0.48 | 1.00 | 0.21 | 0.20 | 0.37 | 0.21 | 0 / 0 | 9.577 / 10.337 |
| 60 words | Keyword + vectors + dates | 0.67 | 0.81 | 0.47 | 0.82 | 1.00 | 0.32 | 0.27 | 0.59 | 0.21 | 0 / 0 | 10.408 / 11.326 |
| 60 words | Keyword + vectors + re-rank 30 + dates | 0.73 | 0.84 | 0.50 | 0.82 | 1.00 | 0.42 | 0.27 | 0.68 | 0.29 | 0 / 0 | 636.077 / 746.477 |
| whole entry | Keyword | 0.61 | 0.73 | 0.48 | 0.83 | 1.00 | 0.32 | 0.20 | 0.61 | 0.08 | 1 / 0 | 0.120 / 0.173 |
| whole entry | Keyword + dates | 0.65 | 0.76 | 0.49 | 0.83 | 1.00 | 0.32 | 0.20 | 0.65 | 0.08 | 1 / 0 | 0.869 / 0.994 |
| whole entry | Keyword + re-rank 30 | 0.72 | 0.78 | 0.55 | 0.83 | 1.00 | 0.32 | 0.13 | 0.72 | 0.08 | 1 / 0 | 347.193 / 536.230 |
| whole entry | Keyword + re-rank 30 + dates | 0.76 | 0.82 | 0.56 | 0.83 | 1.00 | 0.32 | 0.13 | 0.76 | 0.08 | 1 / 0 | 379.056 / 552.186 |
| whole entry | Keyword + re-rank 50 + dates | 0.76 | 0.82 | 0.56 | 0.83 | 1.00 | 0.32 | 0.13 | 0.76 | 0.08 | 1 / 0 | 393.190 / 767.749 |
| whole entry | Vectors | 0.38 | 0.58 | 0.26 | 0.48 | 1.00 | 0.21 | 0.27 | 0.38 | 0.08 | 0 / 0 | 12.233 / 15.664 |
| whole entry | Keyword + vectors + dates | 0.67 | 0.81 | 0.47 | 0.82 | 1.00 | 0.32 | 0.27 | 0.67 | 0.21 | 0 / 0 | 12.053 / 16.546 |
| whole entry | Keyword + vectors + re-rank 30 + dates | 0.74 | 0.84 | 0.55 | 0.82 | 1.00 | 0.37 | 0.27 | 0.74 | 0.29 | 0 / 0 | 671.309 / 810.411 |

| Passage size | Index | Passages | Build | File size | Memory change (build + all searches) |
| --- | --- | --- | --- | --- | --- |
| 20 words | keyword only | 528 | 111.085 ms | 244 KB (6.3x text) | -3487 KB |
| 20 words | keyword + stored vectors | 528 | 4069.546 ms | 2340 KB (60.5x text) | 1248 KB |
| 40 words | keyword only | 275 | 93.727 ms | 216 KB (5.6x text) | -1392 KB |
| 40 words | keyword + stored vectors | 275 | 3614.247 ms | 1296 KB (33.5x text) | 208 KB |
| 60 words | keyword only | 188 | 111.721 ms | 200 KB (5.2x text) | -464 KB |
| 60 words | keyword + stored vectors | 188 | 2767.910 ms | 940 KB (24.3x text) | 48 KB |
| whole entry | keyword only | 116 | 165.205 ms | 188 KB (4.9x text) | 784 KB |
| whole entry | keyword + stored vectors | 116 | 1844.236 ms | 652 KB (16.9x text) | -464 KB |

# Keyword + re-rank 30 + dates, 40 words passages

Journal version 1, answer key version 1: 116 entries, 43 questions.

| Measure | Score |
| --- | --- |
| Recall@5 | 0.75 |
| Recall@10 | 0.84 |
| Precision@R | 0.58 |
| Time coverage (Trace) | 0.78 |
| Contradiction coverage | 1.00 |
| Decoy rate | 0.32 |
| Abstained on missing-answer questions | 1 of 7 |
| Abstained on answerable questions | 0 of 36 |

Recall@5 by mode: ask 0.86, trace 0.73, compare 0.70, connect 0.21.

| Question | Recall@5 | Recall@10 | Decoy first | Top 5 |
| --- | --- | --- | --- | --- |
| ask-01 | 1.00 | 1.00 |  | m049 m012 m078 m043 m037 |
| ask-02 | 1.00 | 1.00 |  | m038 m079 m055 m098 m031 |
| ask-03 | 1.00 | 1.00 |  | m093 m092 m039 m059 m111 |
| ask-04 | 1.00 | 1.00 |  | m002 m032 m113 m077 m084 |
| ask-05 | 1.00 | 1.00 |  | m036 m071 m002 m006 m045 |
| ask-06 | 0.00 | 1.00 |  | m065 m062 m083 m059 m048 |
| ask-07 | 1.00 | 1.00 |  | m067 m035 m004 m007 |
| ask-08 | 1.00 | 1.00 |  | m003 m017 m102 m055 m083 |
| ask-09 | 0.00 | 1.00 |  | m112 m101 m026 m013 m018 |
| ask-10 | 1.00 | 1.00 |  | m088 m016 m099 m051 m055 |
| ask-11 | 1.00 | 1.00 |  | m078 m081 m079 m080 m042 |
| ask-12 | 1.00 | 1.00 |  | m012 m096 m088 m019 m011 |
| ask-13 | 1.00 | 1.00 |  | m003 m102 m091 m018 m007 |
| ask-14 | 1.00 | 1.00 | yes | m063 m105 m016 m061 m072 |
| ask-15 | 1.00 | 1.00 |  | m095 m071 m059 m086 m083 |
| ask-16 | 1.00 | 1.00 | yes | m106 m093 m109 m043 m098 |
| ask-17 | 0.50 | 0.50 |  | m032 m036 m080 m095 m100 |
| ask-18 | 0.50 | 0.50 |  | m070 m039 m109 m028 m074 |
| ask-19 | 1.00 | 1.00 |  | m067 m074 m058 m079 m012 |
| ask-20 | 1.00 | 1.00 |  | m107 m060 m052 m054 m089 |
| ask-21 | 1.00 | 1.00 |  | m076 m038 m072 m001 m078 |
| ask-22 | 1.00 | 1.00 |  | m057 m007 m094 m092 m013 |
| abs-01 | - | - |  |  |
| abs-02 | - | - | yes | m010 m040 m032 m019 m043 |
| abs-03 | - | - |  | m065 m057 m013 m033 m040 |
| abs-04 | - | - |  | m083 m099 m062 m093 m059 |
| abs-05 | - | - | yes | m038 m079 m091 m076 m041 |
| abs-06 | - | - | yes | m032 m102 m035 m025 m007 |
| abs-07 | - | - | yes | m011 m105 m092 m029 m085 |
| trace-01 | 0.40 | 0.40 |  | m034 m027 m113 m104 m053 |
| trace-02 | 0.50 | 0.75 |  | m116 m058 m053 m073 m027 |
| trace-03 | 1.00 | 1.00 |  | m053 m002 m105 m027 m077 |
| trace-04 | 1.00 | 1.00 |  | m053 m041 m085 m027 m021 |
| trace-05 | 0.75 | 0.75 |  | m112 m026 m046 m049 m053 |
| cmp-01 | 1.00 | 1.00 |  | m078 m079 m007 m081 m042 |
| cmp-02 | 0.50 | 1.00 |  | m091 m017 m087 m003 m083 |
| cmp-03 | 1.00 | 1.00 |  | m105 m061 m053 m077 m110 |
| cmp-04 | 0.50 | 0.50 |  | m003 m002 m017 m077 m023 |
| cmp-05 | 0.50 | 0.50 |  | m030 m018 m004 m039 m033 |
| con-01 | 0.33 | 0.33 |  | m004 m043 m073 m033 m114 |
| con-02 | 0.00 | 0.00 |  | m076 m001 m071 |
| con-03 | 0.50 | 1.00 |  | m018 m051 m095 m100 m031 |
| con-04 | 0.00 | 0.00 |  | m106 m093 m109 m036 m016 |

## Date policies

Keyword + re-rank 30, 40-word passages; today fixed at 6 December 2026.

| Policy | Recall@5 | Recall@10 | Precision@R | Time cov. | Decoy rate |
| --- | --- | --- | --- | --- | --- |
| Dates off | 0.72 | 0.81 | 0.56 | 0.78 | 0.32 |
| periodFirst | 0.78 | 0.87 | 0.59 | 0.78 | 0.32 |
| matchesFirst | 0.75 | 0.84 | 0.58 | 0.78 | 0.32 |
| boostOnly | 0.75 | 0.84 | 0.58 | 0.78 | 0.32 |

Rank of the answering entry in the top 10 (– means not in the top 10):

| Question | Kind | Period read | Dates off | periodFirst | matchesFirst | boostOnly |
| --- | --- | --- | --- | --- | --- | --- |
| What was going on at work in spring 2023? | recording | spring 2023 | 10 | 1 | 1 | 1 |
| What did I say about Halberd in 2022? | recording | 2022 | 9 | 1 | 1 | 1 |
| How did I describe Halberd in 2025? | recording | 2025 | – | 6 | 6 | 6 |
| What was I worried about in November 2022? | recording | november 2022 | – | 1 | 2 | – |
| What happened with the workshop in August 2025? | recording | august 2025 | 5 | 1 | 1 | 1 |
| Did I think freelancing was a good idea in January 2022? | recording | january 2022 | 2 | 2 | 2 | 2 |
| What did I say about the waiting list this year? | recording, relative | this year | 2 | 2 | 2 | 2 |
| How did I feel about going into Elsden last month? | recording, relative | last month | 1 | 1 | 1 | 1 |
| What did I say about running two years ago? | recording, relative | two years ago | 10 | 4 | 4 | 4 |
| How did I feel the week Nan died in February 2023? | event, recorded in period | february 2023 | 2 | 1 | 1 | 1 |
| When did I tell Brennan I was leaving, in December 2025? | event, recorded in period | december 2025 | 1 | 1 | 1 | 1 |
| What did Nell and I row about at Nan's funeral in February 2023? | event, recorded 2026 | february 2023 | 1 | 3 | 3 | 3 |
| Did Nell and I fall out in 2023? | event, recorded 2026 | 2023 | 1 | – | 3 | 3 |
| What happened to my wrist in summer 2019? | event, no recordings then | none applied | 1 | 1 | 1 | 1 |
| What was my first day at Halberd like in January 2018? | event, no recordings then | none applied | 1 | 1 | 1 | 1 |

- periodFirst: 7 better, 2 worse, 1 pushed out of the top 10, of 15 questions.
- matchesFirst: 7 better, 2 worse, 0 pushed out of the top 10, of 15 questions.
- boostOnly: 6 better, 2 worse, 0 pushed out of the top 10, of 15 questions.

## Current and proposed measures

| System | Decoy rate (current) | Decoy rate, answerable only (proposed) | Time coverage (current) | Time coverage without trace-03 and trace-04 | Passage@5 |
| --- | --- | --- | --- | --- | --- |
| Keyword baseline (#49) | 0.21 | 0.13 | 0.83 | 0.72 | – |
| Recommended | 0.32 | 0.13 | 0.78 | 0.63 | 0.57 |

## Five-year synthetic journal

3650 entries (two a day for five years), 940639 words, 4768 KB of text. Sentences are remixed from the benchmark journal, so relevance isn't scored here. 40-word passages.

- Loading the embedding model added 3 MB to the app's memory.
- Keyword index: 29607 passages, built in 5.61 s, 11960 KB on disk (2.5x the text).
- The same index kept in memory only (rebuilt at each launch, nothing stored): 3.35 s.
- Keyword + re-rank 30 + dates: 340.748 ms median, 360.154 ms p95 over 43 searches; memory changed 896 KB.
- Keyword + re-rank 50 + dates: 565.601 ms median, 588.713 ms p95 over 43 searches; memory changed 0 KB.
- Keyword + dates alone (the fallback without the embedding model): 3.261 ms median, 6.554 ms p95.
- Sync with nothing changed (fingerprints every transcript): 0.14 s (3650 unchanged).
- One re-transcribed entry re-indexed: 0.17 s (1 updated).
- Deleting one entry, including the merge that removes its words from the file: 0.03 s.
- Adding one new entry: 0.14 s.
- Index file after these changes: 14640 KB.
- Stored vectors, for comparison (first year, 730 entries, 5918 passages): embedded and indexed in 59.48 s (10.051 ms per passage), 25944 KB on disk. Five years would take about 297.42 s and 126 MB.
