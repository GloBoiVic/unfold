
## First use on this device

- Device: the owner's iPhone, iOS 27, thermal nominal, Low Power Mode off, battery 60% unplugged.
- Contextual embedding (English): model 5C45D94E-BAB4-4927-94B6-8B5745C46289, assets present true.
- SQLite 3.54.0; FTS5 secure-delete on.
- Keyword + dates without the model: Recall@5 0.63, 1.313 ms per search.
- Assets were already on this device, so the case of assets missing while offline can't be reproduced here.
- Model loaded in 48.611 ms; one passage embedded in 19.502 ms (512 dimensions); one re-ranked search in 790.013 ms, 10 results.
- Index file in Caches: protection NSFileProtectionCompleteUntilFirstUserAuthentication, excluded from backup after setting it: true. On iOS, Caches is never backed up, whatever this flag says.
