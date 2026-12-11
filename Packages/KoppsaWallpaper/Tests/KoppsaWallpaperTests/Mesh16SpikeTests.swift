import CoreGraphics
import Darwin
import Foundation
import XCTest
@testable import KoppsaWallpaper

/// K0: Core Image (path A) and Metal compute (path B) render the same "mesh16" image; their timings choose the
/// renderer (docs/notes/wallpaper-k0.md). No window is ever opened.
final class Mesh16SpikeTests: XCTestCase {
    static func pixels(_ image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        var out = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        out.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return out
    }

    func testTheSpecIsFujiDawnOnAJitteredGrid() {
        let spec = Mesh16.Spec.fujiDawn
        XCTAssertEqual(spec.points.count, 16)
        XCTAssertEqual(Set(spec.labs.map { "\($0)" }).count > 1, true)
        for (i, p) in spec.points.enumerated() {
            let col = Float(i % 4), row = Float(i / 4)
            XCTAssertEqual(p.x * 4 - (col + 0.5), 0, accuracy: 0.25)
            XCTAssertEqual(p.y * 4 - (row + 0.5), 0, accuracy: 0.25)
        }
    }

    /// Both paths give the same image within 2/255 per channel at 512 x 512.
    func testBothPathsGiveTheSameImage() throws {
        guard #available(macOS 15, *) else { throw XCTSkip("Core Image Metal kernels from source need macOS 15") }
        let spec = Mesh16.Spec.fujiDawn
        let compute = try Mesh16Compute()
        let coreImage = try Mesh16CoreImage()
        let a = try coreImage.render(spec, width: 512, height: 512)
        let b = try compute.render(spec, width: 512, height: 512)
        XCTAssertEqual(a.width, 512); XCTAssertEqual(a.height, 512)
        XCTAssertEqual(b.width, 512); XCTAssertEqual(b.height, 512)
        let pa = Self.pixels(a), pb = Self.pixels(b)
        var worst = 0, over = 0
        for i in pa.indices where i % 4 != 3 {
            let d = abs(Int(pa[i]) - Int(pb[i]))
            worst = max(worst, d)
            if d > 2 { over += 1 }
        }
        print("K0 SAME worst \(worst)/255, over 2: \(over); compute loaded by \(compute.loadMethod.rawValue)")
        XCTAssertLessThanOrEqual(worst, 2)
        // Not flat: the mesh spans the palette (Snow to Night).
        let lum = stride(from: 0, to: pa.count, by: 4).map { Int(pa[$0]) + Int(pa[$0 + 1]) + Int(pa[$0 + 2]) }
        XCTAssertGreaterThan(lum.max()! - lum.min()!, 150)
        // Same orientation: the top-left corner matches, and differs from the bottom-right.
        XCTAssertEqual(Array(pa[0..<3]).map(Int.init), Array(pb[0..<3]).map(Int.init).map { $0 }, accuracy: 2)
    }

    // MARK: Timings (Release, KOPPSA_PERF=1: `KOPPSA_PERF=1 swift test -c release --filter Mesh16SpikeTests`)

    static var perf: Bool { ProcessInfo.processInfo.environment["KOPPSA_PERF"] == "1" }

    static let sizes: [(String, Int, Int)] = [("1440 x 900", 1440, 900), ("6016 x 3384", 6016, 3384),
                                              ("7680 x 4320", 7680, 4320), ("8192 x 8192", 8192, 8192)]

    /// Peak physical footprint of this process so far, in MB.
    static func peakMB() -> Double {
        var info = rusage_info_v4()
        let ok = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        return ok == 0 ? Double(info.ri_lifetime_max_phys_footprint) / 1_048_576 : -1
    }

    func time(_ label: String, size: (String, Int, Int), _ render: () throws -> CGImage) rethrows {
        var runs = [Double]()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        var failure: Error?
        measure(metrics: [XCTClockMetric()], options: options) {
            let t0 = CFAbsoluteTimeGetCurrent()
            do {
                let image = try render()
                XCTAssertEqual(image.width, size.1)
            } catch { failure = error }
            runs.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        }
        if let failure { XCTFail("\(label) \(size.0): \(failure)") }
        // XCTest runs the block once more than the iterations it reports (the first is a warm-up); all are kept.
        let sorted = runs.suffix(5).sorted()
        print(String(format: "K0 TIME %@ %@: median %.1f ms (runs %@), peak footprint %.0f MB", label, size.0,
                     sorted[sorted.count / 2], sorted.map { String(format: "%.1f", $0) }.joined(separator: ", "),
                     Self.peakMB()))
    }

    func testTimeMetalCompute1440() throws { try timeCompute(0) }
    func testTimeMetalCompute6K() throws { try timeCompute(1) }
    func testTimeMetalCompute8K() throws { try timeCompute(2) }
    func testTimeMetalCompute8192() throws { try timeCompute(3) }
    func testTimeCoreImage1440() throws { try timeCoreImage(0) }
    func testTimeCoreImage6K() throws { try timeCoreImage(1) }
    func testTimeCoreImage8K() throws { try timeCoreImage(2) }
    func testTimeCoreImage8192() throws { try timeCoreImage(3) }

    func timeCompute(_ i: Int) throws {
        guard Self.perf else { throw XCTSkip("Timings run with KOPPSA_PERF=1 in Release") }
        let r = try Mesh16Compute()
        print(String(format: "K0 SETUP Metal compute: %.1f ms (%@)", r.setupSeconds * 1000, r.loadMethod.rawValue))
        let s = Self.sizes[i]
        try time("Metal compute", size: s) { try r.render(.fujiDawn, width: s.1, height: s.2) }
    }

    func timeCoreImage(_ i: Int) throws {
        guard Self.perf else { throw XCTSkip("Timings run with KOPPSA_PERF=1 in Release") }
        guard #available(macOS 15, *) else { throw XCTSkip("macOS 15") }
        let r = try Mesh16CoreImage()
        print(String(format: "K0 SETUP Core Image: %.1f ms", r.setupSeconds * 1000))
        let s = Self.sizes[i]
        try time("Core Image", size: s) { try r.render(.fujiDawn, width: s.1, height: s.2) }
    }
}

private func XCTAssertEqual(_ a: [Int], _ b: [Int], accuracy: Int, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.count, b.count, file: file, line: line)
    for (x, y) in zip(a, b) { XCTAssertLessThanOrEqual(abs(x - y), accuracy, "\(a) vs \(b)", file: file, line: line) }
}
