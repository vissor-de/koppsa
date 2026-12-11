# KoppsaWallpaper

Wallpapers (doc 10; doc 08, section 18). Depends on KoppsaColor and KoppsaEngine only.

- `Recipe/`: the recipe model (doc 10, 7.1): `WallpaperRecipe`, tone slots (`ToneRef`, `ToneTable`), stops, Finish,
  the parameters of Linear, Radial, Conic, Mesh, Aurora, Bands, Rings, Stripes, Tiles, Dots and Flow and their
  defaults; `Draw` holds the seeded draws they share.
- `Render/`: `CropMap` (output pixels to the square working space), `MeshGeometry` (warp, tangents, tessellation)
  and `WallpaperRenderer`, Metal compute kernels and the mesh render pipeline in
  `Wallpaper.metal`, compiled at run time.
- `WallpaperProbe`: the desktop picture check behind the app's `-KoppsaDesktopProbe` launch argument.

Tests: `swift test`. Goldens live in `Tests/Golden/Wallpaper`; `scripts/update-wallpaper-goldens.sh` rewrites them.
Timings: `KOPPSA_PERF=1 swift test -c release --filter RendererPerformanceTests`. The K0 spike (Core Image and Metal
compute renderings of "mesh16") is kept in `Tests/KoppsaWallpaperTests/Spike` as the record of that measurement
(docs/notes/wallpaper-k0.md).
