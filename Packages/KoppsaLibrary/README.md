# KoppsaLibrary

The palette library (doc 04): the palette file schema, validation, derived data, the `library.bin` codec and
`LibraryService`, which the app uses to read the bundled library.

## Running tests

Debug suite:

```bash
swift test
```

Release timing run (500 synthetic palettes: build under 2 s, first load under 50 ms):

```bash
swift test -c release --no-parallel --filter Performance
```

Timing tests are only meaningful when run serially.
