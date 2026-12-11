# Wallpapers K0: desktop picture check and renderer decision

Phase K, step K0 (doc 09; doc 10, sections 7 and 8; doc 08, section 18). Measured on 9 Dec 2026 on a MacBook Pro,
Apple M3 Pro, 18 GB, macOS 27.0.1 (26A434), Xcode 27.2 (27B52).

## 1. Set as desktop picture from the sandboxed app

**Result: it works.** The installed Release build (ad-hoc signed, App Sandbox, hardened runtime) set a test image on
every display, read it back, and put each display's own picture and options back.

| Display | Pixels | Set | Read back | Restored |
|---|---|---|---|---|
| DELL U2723QE | 6016 x 3384 | yes, no error | yes | yes |
| Built-in Retina Display | 4112 x 2658 | yes, no error | yes | yes |
| LG ULTRAGEAR+ | 6016 x 3384 | yes, no error | yes | yes |

- The test image lived in the app's container (`Application Support/Koppsa/Wallpapers/_probe/probe.png`); the system
  showed it from there. Restoring a picture outside the container (in the user's Documents) also worked from the
  sandbox.
- **`desktopImageURL(for:)` lags.** Read straight after `setDesktopImageURL`, it still returns the old picture; the
  new one shows a moment later. The first probe run read once and so reported "not set" and "not restored" while both
  had happened (the restore read-back returned the probe image, the set's read-back the original). The probe now
  reads again every 50 ms for up to 5 s; with that, every display reads back both ways. The app must not treat an
  immediate read-back as the truth (K4b).

### The probe (kept for support)

```
open -W -a /Applications/Koppsa.app --args -KoppsaDesktopProbe
```

Handled in `applicationWillFinishLaunching`, before any window, then the app quits. It:

1. reads every display's picture and options;
2. writes a 256 x 256 two-tone PNG to `Application Support/Koppsa/Wallpapers/_probe/probe.png`;
3. sets it on every display, recording any error;
4. reads it back (waiting up to 5 s for the system to report it);
5. after 1 s, puts each display's picture and options back and reads them back the same way;
6. deletes `_probe` only if every display was restored;
7. writes `Application Support/Koppsa/Wallpapers/probe-result.json`: macOS version, whether sandboxed, and per display
   the name, pixel size, original picture, set ok, error, read-back ok and URL, restored ok and URL.

In the sandboxed app the folder is
`~/Library/Containers/de.vissor.koppsa/Data/Library/Application Support/Koppsa/Wallpapers/`. If a restore fails, the
JSON's `originalURL` is the picture to set again by hand. Code: `KoppsaWallpaper/WallpaperProbe.swift`.

## 2. Renderer: Core Image or Metal compute

The test image "mesh16" (`KoppsaWallpaper/Tests/KoppsaWallpaperTests/Spike` since K1): 16 points on a 4 x 4 grid with fixed jitter (SplitMix64, seed 42),
each one of Fuji dawn's five tones; every pixel a Gaussian-weighted blend of the points in OKLab (sigma 1.0 cell),
OKLab to linear sRGB, the sRGB transfer, a grain pass (integer hash noise, amount 0.15) and dither, written as 8-bit
sRGB at the exact size. One Metal source, two paths:

- **A, Core Image:** a `[[stitchable]]` Core Image kernel in Metal Shading Language, rendered by a `CIContext`
  without colour management (working format RGBAf) into an RGBA8 bitmap, then a `CGImage`.
- **B, Metal compute:** a compute kernel writing an `rgba8Unorm` texture (shared storage), read back with
  `getBytes` into a `CGImage`.

**Same image:** at 512 x 512 the two paths differ by at most 0/255 on every channel (test: 2/255 allowed).

### Timings

Release (`swift test -c release`), XCTest `measure`, 5 runs, median, end to end including the read-back into a
`CGImage`. Kernel and context set up once before the runs (a preview reuses them); set-up time listed apart. Each size
ran in its own process, so the peak footprint is that size's.

| Size | Budget | Core Image | Metal compute | Core Image headroom |
|---|---|---|---|---|
| 1440 x 900 (preview) | 16 ms | 1.9 ms | 1.7 ms | 88 % |
| 6016 x 3384 (6K) | 1 s | 21.1 ms | 22.3 ms | 98 % |
| 7680 x 4320 (8K) | 2 s | 34.4 ms | 36.5 ms | 98 % |
| 8192 x 8192 (largest custom) | none | 69.1 ms | 75.3 ms | |

| | Core Image | Metal compute |
|---|---|---|
| Set-up (compile the source, make the context or pipeline) | 37 to 42 ms | 29 to 31 ms |
| Peak footprint at 8192 x 8192 (whole test process) | 683 MB | 913 MB |
| Peak footprint at 7680 x 4320 | 392 MB | 494 MB |

### How the Metal source was loaded

- **Build time (not available here):** with the `.metal` file as a processed package resource, `xcodebuild` does
  compile it (`CompileMetalFile`), but the build fails on this Mac: Xcode 27 ships without the Metal Toolchain
  ("cannot execute tool 'metal' due to missing Metal Toolchain; use: xcodebuild -downloadComponent MetalToolchain").
  The toolchain was not downloaded.
- **Run time (used):** the `.metal` file is a copied resource of the package (`Bundle.module`) and is compiled when the
  renderer is made: `device.makeLibrary(source:options:)` for Metal compute, `CIKernel.kernels(withMetalString:)` for
  Core Image (the same source with `KOPPSA_CI` defined). No build step, no toolchain.

### Decision: Core Image

The rule: Core Image if it meets all three budgets with at least 30 % headroom; it does, with 88 % or more. It is
also as fast as Metal compute here, uses less memory at large sizes (Core Image renders in tiles), and needs no
texture or command buffer management.

**What follows for K1:** `CIKernel.kernels(withMetalString:)` needs macOS 15. The app supports macOS 14, where a Core
Image Metal kernel must come from a metallib compiled at build time with `-fcikernel`, which needs the Metal Toolchain
on the build Mac (`xcodebuild -downloadComponent MetalToolchain`). K1 either adds that build step (and keeps the run
time compile as the macOS 15 and later path), or wallpapers require macOS 15. Not settled in K0.
