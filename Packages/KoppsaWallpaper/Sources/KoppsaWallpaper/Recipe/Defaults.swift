import Foundation
import KoppsaEngine

extension WallpaperRecipe {
    /// A new recipe that already looks finished (doc 10, 4.1 and 4.2), following `palette`.
    /// - Linear: 135 degrees, every tone in palette order, evenly spaced, Smooth.
    /// - Radial: centre at 30 % across and 70 % down, radius 0.9 of the long side, the lightest tone in the centre,
    ///   the darkest outside, the rest between by lightness.
    /// - Conic: centre at 50 % across and 55 % down, start 200 degrees, full sweep, centre softness 0.4, one repeat,
    ///   tones in hue order (`ConicParams.hueOrderStops`).
    /// - Mesh: 4 x 4 regular grid filled Diagonal, warp 0.35, smoothness 0.7, spread 1, pinch 0.3, tangents automatic.
    ///   With `aspect` (the main display's width over height) the grid sits on that display's centred crop
    ///   (`MeshFrame.crop`), so its corners are the picture's corners; without it, on the full square.
    /// - Aurora, Bands, Rings, Stripes, Tiles, Dots, Flow: each params type's `makeDefault`.
    public static func makeDefault(form: WallpaperForm, palette: Palette, seed: UInt64,
                                   aspect: Double? = nil) throws -> WallpaperRecipe {
        let tones = palette.displayed.tones
        let params: FormParams
        switch form {
        case .linear:
            params = .linear(LinearParams(angle: ReferenceView.diagonalAngle, length: ReferenceView.linearDefaultLength,
                                          repeatMode: .none, stops: evenStops(tones)))
        case .radial:
            let byLightness = tones.enumerated()
                .sorted { $0.element.color.L != $1.element.color.L ? $0.element.color.L > $1.element.color.L : $0.offset < $1.offset }
                .map(\.element)
            params = .radial(RadialParams(center: WorkingPoint(x: 0.30, y: 0.70), radius: 0.9,
                                          stops: evenStops(byLightness)))
        case .conic:
            params = .conic(ConicParams(stops: ConicParams.hueOrderStops(tones)))
        case .mesh:
            // Safe: a palette has at least one tone.
            let grid = MeshParams(columns: 4, rows: 4, tone: ToneRef(tones[0]), autoFill: .diagonal,
                                  frame: aspect.map(MeshFrame.crop) ?? .full)
            params = .mesh(grid.autoFilled(.diagonal, tones: ToneTable(palette: palette), seed: seed))
        case .aurora:
            params = .aurora(AuroraParams.makeDefault(tones: ToneTable(palette: palette), seed: seed))
        case .bands:
            params = .bands(BandsParams.makeDefault(tones: ToneTable(palette: palette)))
        case .rings:
            params = .rings(RingsParams.makeDefault(tones: ToneTable(palette: palette)))
        case .stripes:
            params = .stripes(StripesParams.makeDefault(tones: ToneTable(palette: palette), seed: seed))
        case .tiles:
            params = .tiles(TilesParams.makeDefault(tones: ToneTable(palette: palette)))
        case .dots:
            params = .dots(DotsParams.makeDefault(tones: ToneTable(palette: palette)))
        case .flow:
            params = .flow(FlowParams.makeDefault(tones: ToneTable(palette: palette)))
        }
        return WallpaperRecipe(name: "\(palette.name) \(form.rawValue)", paletteID: palette.id, seed: seed,
                               tones: ToneSettings(order: palette.tones.map(\.id)), formParams: params)
    }

    static func evenStops(_ tones: [Tone]) -> [GradientStop] {
        let n = tones.count
        return tones.enumerated().map { i, t in
            GradientStop(position: n > 1 ? Double(i) / Double(n - 1) : 0, tone: ToneRef(t))
        }
    }
}
