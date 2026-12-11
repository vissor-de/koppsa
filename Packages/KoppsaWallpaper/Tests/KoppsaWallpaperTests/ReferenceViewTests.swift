import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// K2c: every default is laid out for the reference view, the centred 16:10 crop of the working space (doc 10, 7.1).
@Suite struct ReferenceViewTests {
    /// The palette tones a recipe's form uses.
    static func used(_ params: FormParams) -> Set<UUID> {
        var refs: [ToneRef] = params.stops.map(\.tone)
        switch params {
        case .mesh(let p): refs += p.points.map(\.tone)
        case .aurora(let p): refs += [p.ground] + p.shapes.map(\.tone)
        case .bands(let p): refs += p.bands.map(\.tone)
        case .rings(let p): refs += p.rings.map(\.tone)
        case .stripes(let p): refs += p.stripes.map(\.tone)
        case .tiles(let p): refs.append(p.ground)
        case .dots(let p): refs.append(p.ground)
        default: break
        }
        return Set(refs.map(\.tone))
    }

    /// How many sampled pixels (every third pixel both ways) are nearest each palette tone by OKLab distance.
    static func coverage(_ px: Pixels, tones: [ToneTable.Entry]) -> [UUID: Int] {
        var out: [UUID: Int] = [:]
        for y in stride(from: 1, to: px.height, by: 3) {
            for x in stride(from: 1, to: px.width, by: 3) {
                let c = px.oklch(x: x, y: y).lab
                let nearest = tones.min { a, b in
                    let da = (a.lab.L - c.L) * (a.lab.L - c.L) + (a.lab.a - c.a) * (a.lab.a - c.a) + (a.lab.b - c.b) * (a.lab.b - c.b)
                    let db = (b.lab.L - c.L) * (b.lab.L - c.L) + (b.lab.a - c.a) * (b.lab.a - c.a) + (b.lab.b - c.b) * (b.lab.b - c.b)
                    return da < db
                }!
                out[nearest.id, default: 0] += 1
            }
        }
        return out
    }

    @Test(arguments: WallpaperForm.allCases.filter { WallpaperForm.available.contains($0) })
    func everyDefaultToneShowsOnADesktop(form: WallpaperForm) throws {
        let recipe = try WallpaperRecipe.makeDefault(form: form, palette: WP.palette, seed: 42)
        let px = try WP.render(recipe, 1440, 900)
        let table = ToneTable(palette: WP.palette)
        let counts = Self.coverage(px, tones: table.usable)
        for id in Self.used(recipe.formParams) {
            let name = table.usable.first { $0.id == id }?.name ?? "?"
            #expect(counts[id, default: 0] >= 200, "\(form.rawValue): \(name) covers \(counts[id, default: 0]) samples")
        }
    }
}
