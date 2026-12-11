# KoppsaStore

The designer's palettes on disk (doc 08, 5): palette documents, Recently deleted, origin thumbnails and user collections,
under `Application Support/Koppsa/`. Tests always use a temporary root, never the real folder.

## Running tests

Debug suite:

```bash
swift test
```

Release timing run, each slowest of 5: list() over 500 palettes under 50 ms; save of a document with an 8-tone token
system under 10 ms; state(at:) 49 records after a snapshot with token rebuilds under 50 ms; loadHistory for 5,000
records under 150 ms; appendHistory of one record (no fold) under 5 ms; the folding append (the 5,501st record, which
folds back to 5,000) under 50 ms:

```bash
swift test -c release --no-parallel --filter Performance
```

Timing tests are only meaningful when run serially.
