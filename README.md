# Koppsa

A free, open-source colour and design-token app for macOS.

Koppsa builds a palette from a single colour, a photo, a few words or the built-in library, and lets you shape it tone by tone with perceptual lightness, chroma and hue, with contrast checked as you go. It keeps your palettes, with their history, in your own library. Systemize turns a palette into a token system (ramps, semantic tokens, light and dark modes) that moves text and UI tokens along their ramps until they meet their contrast targets. Export writes the tokens as CSS, Tailwind, design tokens JSON or Markdown. Wallpapers turns a palette into desktop pictures in eleven forms, exported as PNG, HEIC or JPEG or set as the desktop.

Website: https://koppsa.com

## Requirements

macOS 14 or later. Building needs Xcode 16 or later and XcodeGen.

## Building from source

The Xcode project is generated from `project.yml`:

```sh
brew install xcodegen
xcodegen generate
```

Then open `Koppsa.xcodeproj` in Xcode and run the Koppsa scheme, or build from the command line:

```sh
xcodebuild build -project Koppsa.xcodeproj -scheme Koppsa -configuration Debug -destination 'platform=macOS'
```

## Running the tests

The app tests:

```sh
xcodebuild test -project Koppsa.xcodeproj -scheme Koppsa -destination 'platform=macOS'
```

Each package's tests, from its folder:

```sh
for p in KoppsaColor KoppsaEngine KoppsaLibrary KoppsaStore KoppsaTokens KoppsaTopic KoppsaWallpaper; do
  (cd "Packages/$p" && swift test)
done
```

The speed benchmarks run only when `KOPPSA_SPEED=1` is set, in release, for example:

```sh
cd Packages/KoppsaEngine && KOPPSA_SPEED=1 swift test -c release --no-parallel --filter ExtractionBenchmark
```

## Project layout

- `App`: the macOS app target (SwiftUI); its tests are in `AppTests`.
- `Packages/KoppsaColor`: colour spaces, conversion, gamut mapping and contrast.
- `Packages/KoppsaEngine`: palettes, extraction from images, harmonies, shuffles, dials and history.
- `Packages/KoppsaLibrary`: the built-in palette library: loading, search, collections and validation.
- `Packages/KoppsaStore`: saved palettes and wallpapers on disk, Recently deleted and history files.
- `Packages/KoppsaTokens`: the token system (ramps, semantic tokens, modes, contrast) and its exporters.
- `Packages/KoppsaTopic`: words to colour: the vocabulary, the keyword interpreter and mood targets.
- `Packages/KoppsaWallpaper`: wallpaper recipes and the Metal renderer.

## Licence

Koppsa is licensed under the GNU General Public License, version 3 or (at your option) any later version. See `LICENSE`.

The palette library in the `library` folder is licensed under Creative Commons Attribution 4.0 International (CC BY 4.0). See `library/LICENSE`.

Made by Vissor, https://vissor.de
