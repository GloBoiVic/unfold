# Retrieval evaluation (#50)

Journal version 1, answer key version 1: 116 entries, 43 questions, 39607 bytes of transcript text.
Embedding: NLContextualEmbedding 5C45D94E-BAB4-4927-94B6-8B5745C46289-r1, 512 dimensions, reads up to 256 tokens.
Keyword: SQLite 3.54.0 FTS5, BM25, Porter stemming. Fusion: reciprocal rank, k = 60, up to 50 passages per ranking.
Targets (fixed in evaluation.md): Recall@5 ≥ 0.80, Recall@10 ≥ 0.90, Precision@R ≥ 0.60, time coverage ≥ 0.80, contradiction coverage ≥ 0.80, decoy rate ≤ 0.20.
Passage@5: share of needed evidence groups where the best passage of one of the top 5 entries overlaps the key's passage.
Decoys (answerable): decoy rate over answerable questions only; on missing-answer questions any decoy in the top 5 counts.

| Passage size | System | Recall@5 | Recall@10 | Precision@R | Time cov. | Contra. cov. | Decoy rate | Decoys (answerable) | Passage@5 | Connect R@5 | Abstained (missing / answerable) | Search median / p95 ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 20 words | Keyword | 0.67 | 0.76 | 0.44 | 0.73 | 1.00 | 0.26 | 0.20 | 0.39 | 0.08 | 1 / 0 | 0.117 / 0.170 |
| 20 words | Keyword + dates | 0.73 | 0.81 | 0.51 | 0.73 | 1.00 | 0.26 | 0.20 | 0.39 | 0.08 | 1 / 0 | 0.352 / 0.454 |
| 20 words | Keyword + re-rank 30 | 0.72 | 0.81 | 0.52 | 0.83 | 1.00 | 0.16 | 0.07 | 0.39 | 0.08 | 1 / 0 | 214.656 / 242.018 |
| 20 words | Keyword + re-rank 30 + dates | 0.79 | 0.85 | 0.54 | 0.83 | 1.00 | 0.16 | 0.07 | 0.40 | 0.08 | 1 / 0 | 214.035 / 242.916 |
| 20 words | Keyword + re-rank 50 + dates | 0.81 | 0.87 | 0.54 | 0.83 | 1.00 | 0.21 | 0.07 | 0.39 | 0.08 | 1 / 0 | 211.881 / 393.633 |
| 20 words | Vectors | 0.49 | 0.58 | 0.31 | 0.52 | 0.67 | 0.32 | 0.27 | 0.32 | 0.12 | 0 / 0 | 8.377 / 9.417 |
| 20 words | Keyword + vectors + dates | 0.63 | 0.81 | 0.43 | 0.82 | 1.00 | 0.37 | 0.20 | 0.36 | 0.00 | 0 / 0 | 8.679 / 10.225 |
| 20 words | Keyword + vectors + re-rank 30 + dates | 0.66 | 0.82 | 0.46 | 0.82 | 1.00 | 0.32 | 0.20 | 0.39 | 0.12 | 0 / 0 | 383.062 / 454.477 |
| 40 words | Keyword | 0.61 | 0.72 | 0.50 | 0.73 | 1.00 | 0.37 | 0.27 | 0.48 | 0.08 | 1 / 0 | 0.102 / 0.154 |
| 40 words | Keyword + dates | 0.66 | 0.78 | 0.52 | 0.73 | 1.00 | 0.37 | 0.27 | 0.48 | 0.08 | 1 / 0 | 0.337 / 0.415 |
| 40 words | Keyword + re-rank 30 | 0.72 | 0.81 | 0.56 | 0.78 | 1.00 | 0.32 | 0.13 | 0.57 | 0.21 | 1 / 0 | 237.407 / 293.046 |
| 40 words | Keyword + re-rank 30 + dates | 0.78 | 0.87 | 0.59 | 0.78 | 1.00 | 0.32 | 0.13 | 0.57 | 0.21 | 1 / 0 | 236.378 / 293.226 |
| 40 words | Keyword + re-rank 50 + dates | 0.81 | 0.87 | 0.57 | 0.78 | 1.00 | 0.32 | 0.13 | 0.60 | 0.21 | 1 / 0 | 234.870 / 475.031 |
| 40 words | Keyword + late interaction on all + dates | 0.83 | 0.88 | 0.59 | 0.83 | 1.00 | 0.32 | 0.13 | 0.64 | 0.21 | 0 / 0 | 2487.425 / 2549.343 |
| 40 words | Vectors | 0.37 | 0.58 | 0.26 | 0.58 | 0.33 | 0.26 | 0.33 | 0.32 | 0.00 | 0 / 0 | 7.351 / 7.952 |
| 40 words | Keyword + vectors + dates | 0.71 | 0.82 | 0.45 | 0.66 | 1.00 | 0.32 | 0.20 | 0.58 | 0.21 | 0 / 0 | 7.650 / 8.662 |
| 40 words | Keyword + vectors + re-rank 30 + dates | 0.78 | 0.85 | 0.51 | 0.86 | 1.00 | 0.32 | 0.20 | 0.59 | 0.29 | 0 / 0 | 438.753 / 538.926 |
| 60 words | Keyword | 0.62 | 0.73 | 0.45 | 0.74 | 1.00 | 0.26 | 0.20 | 0.56 | 0.08 | 1 / 0 | 0.104 / 0.154 |
| 60 words | Keyword + dates | 0.69 | 0.77 | 0.50 | 0.74 | 1.00 | 0.26 | 0.20 | 0.58 | 0.08 | 1 / 0 | 0.336 / 0.434 |
| 60 words | Keyword + re-rank 30 | 0.70 | 0.79 | 0.56 | 0.83 | 1.00 | 0.37 | 0.27 | 0.65 | 0.08 | 1 / 0 | 260.322 / 346.552 |
| 60 words | Keyword + re-rank 30 + dates | 0.76 | 0.86 | 0.60 | 0.83 | 1.00 | 0.37 | 0.27 | 0.65 | 0.08 | 1 / 0 | 265.115 / 344.958 |
| 60 words | Keyword + re-rank 50 + dates | 0.76 | 0.86 | 0.60 | 0.83 | 1.00 | 0.37 | 0.27 | 0.66 | 0.08 | 1 / 0 | 264.532 / 537.657 |
| 60 words | Vectors | 0.40 | 0.55 | 0.21 | 0.48 | 1.00 | 0.21 | 0.20 | 0.37 | 0.21 | 0 / 0 | 7.618 / 8.328 |
| 60 words | Keyword + vectors + dates | 0.68 | 0.83 | 0.47 | 0.82 | 1.00 | 0.32 | 0.27 | 0.59 | 0.21 | 0 / 0 | 8.085 / 8.485 |
| 60 words | Keyword + vectors + re-rank 30 + dates | 0.74 | 0.85 | 0.51 | 0.82 | 1.00 | 0.42 | 0.27 | 0.68 | 0.29 | 0 / 0 | 501.944 / 611.483 |
| whole entry | Keyword | 0.61 | 0.73 | 0.48 | 0.83 | 1.00 | 0.32 | 0.20 | 0.61 | 0.08 | 1 / 0 | 0.104 / 0.160 |
| whole entry | Keyword + dates | 0.67 | 0.79 | 0.49 | 0.83 | 1.00 | 0.32 | 0.20 | 0.65 | 0.08 | 1 / 0 | 0.344 / 0.404 |
| whole entry | Keyword + re-rank 30 | 0.72 | 0.78 | 0.55 | 0.83 | 1.00 | 0.32 | 0.13 | 0.72 | 0.08 | 1 / 0 | 285.847 / 396.905 |
| whole entry | Keyword + re-rank 30 + dates | 0.78 | 0.85 | 0.57 | 0.83 | 1.00 | 0.32 | 0.13 | 0.76 | 0.08 | 1 / 0 | 286.981 / 393.973 |
| whole entry | Keyword + re-rank 50 + dates | 0.78 | 0.85 | 0.57 | 0.83 | 1.00 | 0.32 | 0.13 | 0.76 | 0.08 | 1 / 0 | 291.876 / 644.146 |
| whole entry | Vectors | 0.38 | 0.58 | 0.26 | 0.48 | 1.00 | 0.21 | 0.27 | 0.38 | 0.08 | 0 / 0 | 7.181 / 7.881 |
| whole entry | Keyword + vectors + dates | 0.69 | 0.82 | 0.47 | 0.82 | 1.00 | 0.32 | 0.27 | 0.67 | 0.21 | 0 / 0 | 8.086 / 8.991 |
| whole entry | Keyword + vectors + re-rank 30 + dates | 0.76 | 0.85 | 0.55 | 0.82 | 1.00 | 0.37 | 0.27 | 0.74 | 0.29 | 0 / 0 | 548.701 / 649.638 |

| Passage size | Index | Passages | Build | File size | Memory change (build + all searches) |
| --- | --- | --- | --- | --- | --- |
| 20 words | keyword only | 528 | 76.440 ms | 216 KB (5.6x text) | -3439 KB |
| 20 words | keyword + stored vectors | 528 | 4221.422 ms | 2308 KB (59.7x text) | 720 KB |
| 40 words | keyword only | 275 | 77.562 ms | 188 KB (4.9x text) | -1344 KB |
| 40 words | keyword + stored vectors | 275 | 2492.169 ms | 1264 KB (32.7x text) | -64 KB |
| 60 words | keyword only | 188 | 78.352 ms | 172 KB (4.4x text) | 80 KB |
| 60 words | keyword + stored vectors | 188 | 2015.676 ms | 908 KB (23.5x text) | 0 KB |
| whole entry | keyword only | 116 | 73.821 ms | 160 KB (4.1x text) | 848 KB |
| whole entry | keyword + stored vectors | 116 | 1471.158 ms | 620 KB (16.0x text) | 48 KB |

# Keyword + re-rank 30 + dates, 40 words passages

Journal version 1, answer key version 1: 116 entries, 43 questions.

| Measure | Score |
| --- | --- |
| Recall@5 | 0.78 |
| Recall@10 | 0.87 |
| Precision@R | 0.59 |
| Time coverage (Trace) | 0.78 |
| Contradiction coverage | 1.00 |
| Decoy rate | 0.32 |
| Abstained on missing-answer questions | 1 of 7 |
| Abstained on answerable questions | 0 of 36 |

Recall@5 by mode: ask 0.89, trace 0.73, compare 0.80, connect 0.21.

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
| ask-17 | 1.00 | 1.00 |  | m032 m036 m033 m034 m035 |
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
| cmp-04 | 1.00 | 1.00 |  | m003 m002 m017 m001 m018 |
| cmp-05 | 0.50 | 0.50 |  | m030 m018 m004 m039 m033 |
| con-01 | 0.33 | 0.33 |  | m004 m043 m073 m033 m114 |
| con-02 | 0.00 | 0.00 |  | m076 m001 m071 |
| con-03 | 0.50 | 1.00 |  | m018 m051 m095 m100 m031 |
| con-04 | 0.00 | 0.00 |  | m106 m093 m109 m036 m016 |

## Five-year synthetic journal

3650 entries (two a day for five years), 940639 words, 4768 KB of text. Sentences are remixed from the benchmark journal, so relevance isn't scored here. 40-word passages.

- Loading the embedding model added 5 MB to the app's memory.
- Keyword index: 29607 passages, built in 4.54 s, 11212 KB on disk (2.4x the text).
- The same index kept in memory only (rebuilt at each launch, nothing stored): 2.72 s.
- Keyword + re-rank 30 + dates: 274.261 ms median, 296.476 ms p95 over 43 searches; memory changed 944 KB.
- Keyword + re-rank 50 + dates: 455.871 ms median, 485.469 ms p95 over 43 searches; memory changed 16 KB.
- Keyword + dates alone (the fallback without the embedding model): 3.320 ms median, 7.024 ms p95.
- Sync with nothing changed (fingerprints every transcript): 0.07 s (3650 unchanged).
- One re-transcribed entry re-indexed: 0.10 s (1 updated).
- Deleting one entry, including the merge that removes its words from the file: 0.03 s.
- Adding one new entry: 0.07 s.
- Index file after these changes: 13896 KB.
- Stored vectors, for comparison (first year, 730 entries, 5918 passages): embedded and indexed in 54.85 s (9.268 ms per passage), 25788 KB on disk. Five years would take about 274.23 s and 125 MB.
