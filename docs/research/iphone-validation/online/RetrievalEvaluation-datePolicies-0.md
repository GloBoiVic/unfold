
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
