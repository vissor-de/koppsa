# KoppsaTokens

The token system (doc 05): ramps built from a palette, ramp naming, the default semantic tokens and editing.

## Running tests

Debug suite:

```bash
swift test
```

Release timing run (8-tone palette: full token build, slowest of 5, under 10 ms):

```bash
swift test -c release --no-parallel --filter Performance
```

Timing tests are only meaningful when run serially.
