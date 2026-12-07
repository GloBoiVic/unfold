
## Five-year synthetic journal

3650 entries (two a day for five years), 940639 words, 4768 KB of text. Sentences are remixed from the benchmark journal, so relevance isn't scored here. 40-word passages.

- Device: the owner's iPhone, iOS 27, thermal nominal, Low Power Mode off, battery 60% unplugged.
- Loading the embedding model added 0 MB to the app's memory.
- Keyword index: 29607 passages, built in 9.54 s, 11960 KB on disk (2.5x the text).
- The same index kept in memory only (rebuilt at each launch, nothing stored): 6.42 s.
- Keyword + re-rank 30 + dates: 797.872 ms median, 1180.101 ms p95 over 43 searches; memory changed -79 KB.
- Keyword + re-rank 50 + dates: 1371.545 ms median, 2155.068 ms p95 over 43 searches; memory changed -32 KB.
- Keyword + dates alone (the fallback without the embedding model): 5.089 ms median, 9.197 ms p95.
- Sync with nothing changed (fingerprints every transcript): 0.25 s (3650 unchanged).
- One re-transcribed entry re-indexed: 0.31 s (1 updated).
- Deleting one entry, including the merge that removes its words from the file: 0.01 s.
- Adding one new entry: 0.25 s.
- Index file after these changes: 14640 KB.
- Stored vectors, for comparison (first year, 730 entries, 5918 passages): embedded and indexed in 104.85 s (17.717 ms per passage), 25944 KB on disk. Five years would take about 524.24 s and 126 MB.
- Peak memory footprint of the test process during the whole run: 75 MB.
- Device after the run: the owner's iPhone, iOS 27, thermal nominal, Low Power Mode off, battery 60% unplugged.
