# KoppsaTopic

Mood vocabulary and topic engine (docs/03-mood-topic-engine.md).

## Running tests

Debug suite:

```bash
swift test
```

Release timing and coverage run:

```bash
swift test -c release --no-parallel --filter "Performance|Coverage"
```

Timing tests are only meaningful when run serially.
