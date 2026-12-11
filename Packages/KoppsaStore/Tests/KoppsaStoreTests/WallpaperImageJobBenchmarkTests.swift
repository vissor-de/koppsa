#if !DEBUG
import Darwin
import Foundation
import Testing
import KoppsaEngine
@testable import KoppsaWallpaper
@testable import KoppsaStore

/// Audit 6, S9: memory over five consecutive 8K renders with their PNG encode, the path before (the reference:
/// the output copied, the job alive until the copy) and the job. Release only, serial, when KOPPSA_SPEED is set.
/// Run with: KOPPSA_SPEED=1 swift test -c release --filter WallpaperImageJobBenchmark
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct WallpaperImageJobBenchmarkTests {
    typealias F = WallpaperJobFixtures

    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    /// The highest footprint while `body` runs, sampled every 0.5 ms on another thread.
    final class PeakSampler: @unchecked Sendable {
        private let lock = NSLock()
        private var peak = 0.0, on = true
        func start() {
            Thread.detachNewThread { [self] in
                while lock.withLock({ on }) {
                    let f = WallpaperImageJobBenchmarkTests.footprintMB()
                    lock.withLock { peak = max(peak, f) }
                    usleep(500)
                }
            }
        }
        func stop() -> Double { lock.withLock { on = false; return peak } }
    }

    /// Lets freed memory go back to the system (malloc keeps freed pages until asked), so the baseline is the floor.
    static func settle() async {
        try? await Task.sleep(for: .milliseconds(300))
        malloc_zone_pressure_relief(nil, 0)
        try? await Task.sleep(for: .milliseconds(200))
    }

    static func measure(_ label: String, _ body: (WallpaperForm) async throws -> Data) async throws
        -> (peak: Double, after: Double, ms: Double, worst: [WallpaperForm: Double]) {
        await settle()
        let baseline = footprintMB()
        let sampler = PeakSampler()
        sampler.start()
        let forms: [WallpaperForm] = [.linear, .mesh, .flow, .linear, .mesh]
        let t0 = DispatchTime.now().uptimeNanoseconds
        var each = [String]()
        var worst: [WallpaperForm: Double] = [:]
        for form in forms {
            let start = footprintMB() - baseline
            let one = PeakSampler()
            one.start()
            _ = try await body(form)
            let peak = one.stop() - baseline
            worst[form] = max(worst[form] ?? 0, peak)
            each.append(String(format: "%@ +%.0f (from +%.0f)", form.rawValue, peak, start))
        }
        print("SPEED wallpaper 8K PNG \(label), peak per image: \(each.joined(separator: ", "))")
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6 / Double(forms.count)
        let peak = sampler.stop() - baseline
        await settle()
        let after = footprintMB() - baseline
        print(String(format: "SPEED wallpaper 8K PNG %@: baseline %.0f MB, peak +%.0f MB, after the jobs +%.0f MB, %.0f ms per image",
                     label, baseline, peak, after, ms))
        return (peak, after, ms, worst)
    }

    @Test func fiveEightKRenders() async throws {
        // As at launch (WallpaperWarmUp): the renderer made and every form drawn once, tiny, before the baseline.
        let renderer = try await WallpaperRenderer.ready()
        for form in WallpaperForm.allCases {
            _ = try await renderer.render(recipe: try F.recipe(form), palette: F.palette,
                                          size: WallpaperSize(width: WallpaperSize.sideRange.lowerBound, height: WallpaperSize.sideRange.lowerBound))
        }
        let size = F.eightK
        // Without blur: the largest working texture (blur renders a smaller one).
        func recipe(_ form: WallpaperForm) throws -> WallpaperRecipe {
            var r = try F.recipe(form)
            r.set(\.finish.blur, 0)
            return r
        }
        let new = try await Self.measure("job") { try await F.job(recipe($0), size: size, format: .png) }
        let old = try await Self.measure("before (reference)") { try F.reference(recipe($0), size: size, format: .png) }
        // Linear and Flow stay under 350 MB above the baseline; Mesh's render pass needs more on the GPU (recorded
        // in docs/audit/06-speed.md, S9), so the whole run's peak is reported, not held to it.
        #expect((new.worst[.linear] ?? .infinity) < 350 && (new.worst[.flow] ?? .infinity) < 350)
        #expect(new.after < 50)
        #expect(new.peak < old.peak)
    }
}
#endif
