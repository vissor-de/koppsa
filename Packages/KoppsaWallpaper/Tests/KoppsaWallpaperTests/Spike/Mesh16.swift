import CoreGraphics
import CoreImage
import Foundation
import KoppsaColor
import KoppsaEngine
import Metal

/// K0 spike (docs/notes/wallpaper-k0.md): the "mesh16" test image, rendered by Core Image (path A) and by a Metal
/// compute kernel (path B) from the same Metal source, to choose the wallpaper renderer.
public enum Mesh16 {
    /// 16 points on a 4 x 4 grid, jittered by SplitMix64(42), each one of Fuji dawn's five tones; Gaussian spread
    /// 1.0 cell; grain 0.15; hash seed 42.
    public struct Spec: Sendable {
        /// Point centres in grid units (0...1 across the image), row by row from the top.
        public var points: [SIMD2<Float>]
        /// Each point's tone in OKLab.
        public var labs: [SIMD3<Float>]
        public var spread: Float = 1
        public var grain: Float = 0.15
        public var seed: UInt32 = 42

        public static var fujiDawn: Spec {
            var rng = SplitMix64(seed: 42)
            let tones = Fixtures.fujiDawn.tones.map { t -> SIMD3<Float> in
                let lab = t.color.lab
                return SIMD3(Float(lab.L), Float(lab.a), Float(lab.b))
            }
            var points = [SIMD2<Float>]()
            var labs = [SIMD3<Float>]()
            for row in 0..<4 {
                for col in 0..<4 {
                    let jx = Float(Double(rng.next() >> 11) / Double(1 << 53)) * 0.5 - 0.25
                    let jy = Float(Double(rng.next() >> 11) / Double(1 << 53)) * 0.5 - 0.25
                    points.append(SIMD2((Float(col) + 0.5 + jx) / 4, (Float(row) + 0.5 + jy) / 4))
                    labs.append(tones[Int(rng.next() % UInt64(tones.count))])
                }
            }
            return Spec(points: points, labs: labs)
        }
    }

    public enum SpikeError: Error, CustomStringConvertible {
        case noDevice, noSource, kernel(String), render(String)
        public var description: String {
            switch self {
            case .noDevice: "No Metal device"
            case .noSource: "Mesh16.metal is not in the bundle"
            case .kernel(let s): "Kernel: \(s)"
            case .render(let s): "Render: \(s)"
            }
        }
    }

    /// How the Metal library was obtained: a metallib compiled at build time in the package bundle, or the .metal
    /// source compiled at run time.
    public enum LoadMethod: String, Sendable { case bundleMetallib, runtimeSource }

    public static func source() throws -> String {
        guard let url = Bundle.module.url(forResource: "Mesh16", withExtension: "metal") else { throw SpikeError.noSource }
        return try String(contentsOf: url, encoding: .utf8)
    }

    static func sRGB8(width: Int, height: Int, bytes: Data) throws -> CGImage {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let provider = CGDataProvider(data: bytes as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw SpikeError.render("CGImage") }
        return image
    }
}

/// Path B: a Metal compute kernel writing an rgba8Unorm texture, read back into a CGImage.
public final class Mesh16Compute: @unchecked Sendable {
    public let device: MTLDevice
    public let loadMethod: Mesh16.LoadMethod
    /// Seconds to get the library and pipeline (once per app run).
    public let setupSeconds: Double
    private let queue: MTLCommandQueue
    private let pipeline: MTLComputePipelineState

    public init() throws {
        let t0 = CFAbsoluteTimeGetCurrent()
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw Mesh16.SpikeError.noDevice
        }
        self.device = device
        self.queue = queue
        let library: MTLLibrary
        if let built = try? device.makeDefaultLibrary(bundle: .module), built.functionNames.contains("mesh16_compute") {
            library = built
            loadMethod = .bundleMetallib
        } else {
            do { library = try device.makeLibrary(source: try Mesh16.source(), options: nil) } catch {
                throw Mesh16.SpikeError.kernel(String(describing: error))
            }
            loadMethod = .runtimeSource
        }
        guard let function = library.makeFunction(name: "mesh16_compute") else { throw Mesh16.SpikeError.kernel("mesh16_compute") }
        pipeline = try device.makeComputePipelineState(function: function)
        setupSeconds = CFAbsoluteTimeGetCurrent() - t0
    }

    struct Params {
        var width: UInt32
        var height: UInt32
        var cell: SIMD2<Float>
        var spread: Float
        var grain: Float
        var seed: UInt32
    }

    public func render(_ spec: Mesh16.Spec, width: Int, height: Int) throws -> CGImage {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height,
                                                            mipmapped: false)
        desc.usage = [.shaderWrite]
        desc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: desc), let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeComputeCommandEncoder() else { throw Mesh16.SpikeError.render("texture") }
        var params = Params(width: UInt32(width), height: UInt32(height),
                            cell: SIMD2(Float(width) / 4, Float(height) / 4), spread: spec.spread, grain: spec.grain,
                            seed: spec.seed)
        var points = [SIMD4<Float>]()
        for (p, lab) in zip(spec.points, spec.labs) {
            points.append(SIMD4(p.x * Float(width), p.y * Float(height), 0, 0))
            points.append(SIMD4(lab.x, lab.y, lab.z, 0))
        }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setBytes(&params, length: MemoryLayout<Params>.stride, index: 0)
        encoder.setBytes(points, length: MemoryLayout<SIMD4<Float>>.stride * points.count, index: 1)
        let w = pipeline.threadExecutionWidth, h = pipeline.maxTotalThreadsPerThreadgroup / w
        encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1))
        encoder.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        if let error = buffer.error { throw Mesh16.SpikeError.render(String(describing: error)) }
        var bytes = Data(count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            texture.getBytes(raw.baseAddress!, bytesPerRow: width * 4,
                             from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return try Mesh16.sRGB8(width: width, height: height, bytes: bytes)
    }
}

/// Path A: a Core Image kernel written in Metal Shading Language, compiled from the same source at run time
/// (CIKernel.kernels(withMetalString:), macOS 15 and later), rendered without colour management into 8-bit sRGB.
@available(macOS 15, *)
public final class Mesh16CoreImage: @unchecked Sendable {
    public let setupSeconds: Double
    private let kernel: CIKernel
    private let context: CIContext

    public init() throws {
        let t0 = CFAbsoluteTimeGetCurrent()
        let kernels: [CIKernel]
        do { kernels = try CIKernel.kernels(withMetalString: "#define KOPPSA_CI 1\n" + Mesh16.source()) } catch {
            throw Mesh16.SpikeError.kernel(String(describing: error))
        }
        guard let kernel = kernels.first(where: { $0.name == "mesh16_ci" }) else {
            throw Mesh16.SpikeError.kernel("mesh16_ci not among \(kernels.map(\.name))")
        }
        self.kernel = kernel
        context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(),
                                      .workingFormat: CIFormat.RGBAf, .cacheIntermediates: false])
        setupSeconds = CFAbsoluteTimeGetCurrent() - t0
    }

    public func render(_ spec: Mesh16.Spec, width: Int, height: Int) throws -> CGImage {
        // 16 x 2 float pixels: the bitmap's first row is the top row (positions), the second the tones.
        var data = [Float]()
        for p in spec.points { data += [p.x * Float(width), p.y * Float(height), 0, 1] }
        for lab in spec.labs { data += [lab.x, lab.y, lab.z, 1] }
        let points = CIImage(bitmapData: data.withUnsafeBytes { Data($0) }, bytesPerRow: 16 * 16,
                             size: CGSize(width: 16, height: 2), format: .RGBAf, colorSpace: nil)
        let extent = CGRect(x: 0, y: 0, width: width, height: height)
        let geometry = CIVector(x: CGFloat(width), y: CGFloat(height), z: CGFloat(width) / 4, w: CGFloat(height) / 4)
        let look = CIVector(x: CGFloat(spec.spread), y: CGFloat(spec.grain), z: CGFloat(spec.seed))
        guard let output = kernel.apply(extent: extent, roiCallback: { _, _ in points.extent },
                                        arguments: [points, geometry, look])
        else { throw Mesh16.SpikeError.render("apply") }
        var bytes = Data(count: width * height * 4)
        bytes.withUnsafeMutableBytes { raw in
            context.render(output, toBitmap: raw.baseAddress!, rowBytes: width * 4, bounds: extent, format: .RGBA8,
                           colorSpace: nil)
        }
        return try Mesh16.sRGB8(width: width, height: height, bytes: bytes)
    }
}
