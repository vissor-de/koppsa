import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import Metal
import os

/// An output size in pixels.
public struct WallpaperSize: Sendable, Hashable, Codable {
    public static let sideRange = 16...8192

    public var width: Int
    public var height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }
}

/// Renders recipes with Metal compute (doc 10, 7; docs/notes/wallpaper-k0.md).
///
/// Concurrency: the renderer is immutable after `init` (device, queue, library and one pipeline per kernel, all made
/// once) and Metal's device, queue and pipeline states are safe to use from any thread, so it is `@unchecked
/// Sendable` and renders may run in parallel; each render makes its own textures and command buffer. The one shared
/// mutable state, Flow's push-field cache, sits behind its own lock and holds only fields whose command buffer has
/// completed (and which nothing writes again).
/// `shared()` keeps one renderer per app run behind a lock, so the Metal source is compiled once a session.
public final class WallpaperRenderer: @unchecked Sendable {
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    /// The kernels for sRGB output, compiled in init.
    private let srgb: Pipelines
    /// The kernels for Display P3 output (K4b), compiled on first use.
    private let p3 = OSAllocatedUnfairLock<Pipelines?>(initialState: nil)
    private let source: String

    /// One compile of the Metal source: the compute kernels and Mesh's render pipeline (doc 10, 7.2).
    struct Pipelines: @unchecked Sendable {
        let compute: [String: MTLComputePipelineState]
        let mesh: MTLRenderPipelineState
    }
    /// Seconds spent compiling the source and making the pipelines.
    public let setupSeconds: Double

    private static let cache = OSAllocatedUnfairLock<WallpaperRenderer?>(initialState: nil)

    /// The first build, which callers of `ready()` await together.
    private static let gate = OSAllocatedUnfairLock<Task<WallpaperRenderer, any Error>?>(initialState: nil)

    /// The session's renderer, made on first use. Audit 6, S19: the Metal compile runs outside the lock, so a
    /// caller never blocks a thread on it; two first calls at once may both compile, and the first made is kept.
    public static func shared() throws -> WallpaperRenderer {
        if let cached = cache.withLock({ $0 }) { return cached }
        let made = try WallpaperRenderer()
        return cache.withLock { cached in
            if let cached { return cached }
            cached = made
            return made
        }
    }

    /// The session's renderer, built once off the caller's thread; every caller awaits the same build. A failed
    /// build is tried again on the next call.
    public static func ready() async throws -> WallpaperRenderer {
        if let cached = cache.withLock({ $0 }) { return cached }
        let task = gate.withLock { running in
            if let running { return running }
            let made = Task.detached(priority: .userInitiated) { () throws -> WallpaperRenderer in
                try shared()
            }
            running = made
            return made
        }
        do {
            return try await task.value
        } catch {
            gate.withLock { if $0 == task { $0 = nil } }
            throw error
        }
    }

    /// A Flow push field after the first `count` pushes of a recipe, keyed by those pushes.
    struct FieldEntry: @unchecked Sendable {
        var key: Int
        var count: Int
        var texture: MTLTexture
    }

    /// The last fields built: after all of a recipe's pushes and after all but the last, so a re-render reuses the
    /// whole field and a drag rebuilds only the live push (doc 10, 7.5).
    private let fieldCache = OSAllocatedUnfairLock<[FieldEntry]>(initialState: [])
    static let fieldCacheSize = 4

    /// Mesh: a pinched point weighs 1 + pinchBoost x pinch (doc 10, 7.2).
    static let pinchBoost = 3.0

    /// Flow: how far the noise value is spread over the stops (t = 0.5 + 0.5 tanh(noise x spread)).
    static let flowSpread = 4.0

    static let kernels = ["wp_linear", "wp_radial", "wp_conic", "wp_aurora", "wp_bands", "wp_rings", "wp_stripes",
                          "wp_tiles", "wp_dots", "wp_flow", "wp_flow_push", "wp_blur", "wp_finish"]

    /// Throws `renderFailed` without a Metal device or when the source does not compile.
    public init() throws {
        let t0 = CFAbsoluteTimeGetCurrent()
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw WallpaperError.renderFailed("No Metal device")
        }
        self.device = device
        self.queue = queue
        guard let url = Bundle.module.url(forResource: "Wallpaper", withExtension: "metal"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            throw WallpaperError.renderFailed("Wallpaper.metal is not in the bundle")
        }
        self.source = source
        srgb = try Self.compile(source, device: device, colorSpace: .sRGB)
        setupSeconds = CFAbsoluteTimeGetCurrent() - t0
    }

    /// Compiles the source for one output colour space: Display P3 defines WP_P3, so OKLab converts to linear P3.
    static func compile(_ source: String, device: MTLDevice, colorSpace: WallpaperColorSpace) throws -> Pipelines {
        let options = MTLCompileOptions()
        // Precise math: the same bytes on every run.
        if #available(macOS 15, *) { options.mathMode = .safe } else { options.fastMathEnabled = false }
        if colorSpace == .displayP3 { options.preprocessorMacros = ["WP_P3": NSNumber(value: 1)] }
        var pipelines = [String: MTLComputePipelineState]()
        do {
            let library = try device.makeLibrary(source: source, options: options)
            for name in kernels {
                guard let function = library.makeFunction(name: name) else {
                    throw WallpaperError.renderFailed("No kernel \(name)")
                }
                pipelines[name] = try device.makeComputePipelineState(function: function)
            }
            let mesh = MTLRenderPipelineDescriptor()
            mesh.vertexFunction = library.makeFunction(name: "wp_mesh_vertex")
            mesh.fragmentFunction = library.makeFunction(name: "wp_mesh_fragment")
            guard mesh.vertexFunction != nil, mesh.fragmentFunction != nil else {
                throw WallpaperError.renderFailed("No mesh functions")
            }
            mesh.colorAttachments[0].pixelFormat = .rgba16Float
            return Pipelines(compute: pipelines, mesh: try device.makeRenderPipelineState(descriptor: mesh))
        } catch let error as WallpaperError {
            throw error
        } catch {
            throw WallpaperError.renderFailed(String(describing: error))
        }
    }

    private func pipelines(_ colorSpace: WallpaperColorSpace) throws -> Pipelines {
        guard colorSpace == .displayP3 else { return srgb }
        return try p3.withLock { cached in
            if let cached { return cached }
            let made = try Self.compile(source, device: device, colorSpace: .displayP3)
            cached = made
            return made
        }
    }

    /// An 8-bit image at exactly `size` in `colorSpace` (sRGB, or Display P3 with the sRGB transfer; K4b), with that
    /// colour space attached. The same recipe, palette, size and colour space always give the same bytes. Throws
    /// `sizeOutOfRange` outside 16...8192 per side, `paletteMissing`, `noStops`, `outOfMemory` when the GPU has no
    /// room for the textures, or `renderFailed` when the GPU fails otherwise.
    ///
    /// `frame` (K5): the output's own size inside a larger render, centred (a preview that shows more of the working
    /// square than the output). The light falloff is measured on it, and grain and dither count from its corner, so
    /// the render inside the frame equals a render at the frame's size. Nil: the whole render is the output.
    public func render(recipe: WallpaperRecipe, palette: Palette?, size: WallpaperSize,
                       colorSpace: WallpaperColorSpace = .sRGB, frame: WallpaperSize? = nil) async throws -> CGImage {
        // Audit 6, S9: the command buffer (and with it the working texture) is gone before the image is returned;
        // the image wraps the output's own memory, without a copy.
        let (output, size, colorSpace) = try await {
            let job = try encode(recipe: recipe, palette: palette, size: size, colorSpace: colorSpace, frame: frame)
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                job.buffer.addCompletedHandler { _ in done.resume() }
                job.buffer.commit()
            }
            try job.check()
            return (job.output, job.size, job.colorSpace)
        }()
        return try Job.image(output, size: size, colorSpace: colorSpace)
    }

    /// The same as `render`, waiting on the calling thread (tests and timings).
    func renderNow(recipe: WallpaperRecipe, palette: Palette?, size: WallpaperSize,
                   colorSpace: WallpaperColorSpace = .sRGB, frame: WallpaperSize? = nil) throws -> CGImage {
        let (output, size, colorSpace) = try {
            let job = try encode(recipe: recipe, palette: palette, size: size, colorSpace: colorSpace, frame: frame)
            job.buffer.commit()
            job.buffer.waitUntilCompleted()
            try job.check()
            return (job.output, job.size, job.colorSpace)
        }()
        return try Job.image(output, size: size, colorSpace: colorSpace)
    }

    /// The path before audit 6 (batch 4), kept for tests: the job alive until the image is made, and the output
    /// copied into a zero-filled Data.
    func renderCopying(recipe: WallpaperRecipe, palette: Palette?, size: WallpaperSize,
                       colorSpace: WallpaperColorSpace = .sRGB, frame: WallpaperSize? = nil) throws -> CGImage {
        let job = try encode(recipe: recipe, palette: palette, size: size, colorSpace: colorSpace, frame: frame,
                             separateWork: true)
        job.buffer.commit()
        job.buffer.waitUntilCompleted()
        return try job.imageByCopy()
    }

    // MARK: Encoding

    struct FormUniforms {
        var m0: SIMD4<Float>
        var m1: SIMD4<Float>
        var shape0: SIMD4<Float>
        var shape1: SIMD4<Float>
        var base: SIMD4<Float>
        var misc: SIMD4<Float>
        var extra: SIMD4<Float>
        var flags: SIMD4<UInt32>
    }

    struct MeshUniforms {
        var inv0: SIMD4<Float>
        var inv1: SIMD4<Float>
        var size: SIMD4<Float>
        var look: SIMD4<Float>
        var flags: SIMD4<UInt32>
    }

    struct GPUStop {
        var lab: SIMD4<Float>
        var shape: SIMD4<Float>
    }

    struct FinishUniforms {
        var size: SIMD4<UInt32>
        var grain: SIMD4<Float>
        var falloff: SIMD4<Float>
        var darkLab: SIMD4<Float>
        var lightLab: SIMD4<Float>
        var darkLinear: SIMD4<Float>
        var lightLinear: SIMD4<Float>
        var origin: SIMD4<Int32>
    }

    struct Job {
        let buffer: MTLCommandBuffer
        let output: Output
        let size: WallpaperSize
        let colorSpace: WallpaperColorSpace

        /// The output: a texture over a shared buffer whose rows the image reads in place.
        struct Output: @unchecked Sendable {
            let texture: MTLTexture
            let storage: MTLBuffer
            let rowBytes: Int
        }

        func check() throws {
            if let error = buffer.error {
                if (error as NSError).domain == MTLCommandBufferErrorDomain,
                   (error as NSError).code == MTLCommandBufferError.outOfMemory.rawValue {
                    throw WallpaperError.outOfMemory(width: size.width, height: size.height)
                }
                throw WallpaperError.renderFailed(String(describing: error))
            }
            guard buffer.status == .completed else { throw WallpaperError.renderFailed("GPU status \(buffer.status.rawValue)") }
        }

        /// The image over the output's buffer; the buffer lives as long as the image.
        static func image(_ output: Output, size: WallpaperSize, colorSpace: WallpaperColorSpace) throws -> CGImage {
            let keep = Unmanaged.passRetained(BufferBox(output.storage))
            guard let space = CGColorSpace(name: colorSpace.cgName),
                  let provider = CGDataProvider(dataInfo: keep.toOpaque(), data: output.storage.contents(),
                                                size: output.rowBytes * size.height,
                                                releaseData: { info, _, _ in
                                                    if let info { Unmanaged<BufferBox>.fromOpaque(info).release() }
                                                }),
                  let image = CGImage(width: size.width, height: size.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: output.rowBytes, space: space,
                                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { throw WallpaperError.renderFailed("CGImage") }
            return image
        }

        func imageByCopy() throws -> CGImage {
            let output = self.output.texture
            if let error = buffer.error {
                if (error as NSError).domain == MTLCommandBufferErrorDomain,
                   (error as NSError).code == MTLCommandBufferError.outOfMemory.rawValue {
                    throw WallpaperError.outOfMemory(width: size.width, height: size.height)
                }
                throw WallpaperError.renderFailed(String(describing: error))
            }
            guard buffer.status == .completed else { throw WallpaperError.renderFailed("GPU status \(buffer.status.rawValue)") }
            let rowBytes = size.width * 4
            var bytes = Data(count: rowBytes * size.height)
            bytes.withUnsafeMutableBytes { raw in
                // Safe: a Data of count rowBytes * height has a base address.
                output.getBytes(raw.baseAddress!, bytesPerRow: rowBytes,
                                from: MTLRegionMake2D(0, 0, size.width, size.height), mipmapLevel: 0)
            }
            guard let space = CGColorSpace(name: colorSpace.cgName), let provider = CGDataProvider(data: bytes as CFData),
                  let image = CGImage(width: size.width, height: size.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: rowBytes, space: space,
                                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { throw WallpaperError.renderFailed("CGImage") }
            return image
        }
    }

    /// Where the output and the working texture sit in the render's buffer, and the finish pass's bands.
    struct Layout {
        var length: Int
        var outputRow: Int
        var workRow: Int
        /// The working texture's offset when it shares the buffer; nil when it is a texture of its own (a blurred
        /// render, whose working texture is smaller than the output).
        var workOffset: Int?
        var bands: [Range<Int>]
    }

    static func layout(size: WallpaperSize, workW: Int, workH: Int, device: MTLDevice, separate: Bool = false) -> Layout {
        let a8 = device.minimumLinearTextureAlignment(for: .rgba8Unorm)
        let a16 = device.minimumLinearTextureAlignment(for: .rgba16Float)
        let outputRow = (size.width * 4 + a8 - 1) / a8 * a8
        let workRow = (workW * 8 + a16 - 1) / a16 * a16
        let alone = Layout(length: outputRow * size.height, outputRow: outputRow, workRow: workRow, workOffset: nil,
                           bands: [0..<size.height])
        guard !separate, workW == size.width, workH == size.height else { return alone }
        // A margin of an eighth of the output's rows before the working rows.
        let margin = max(4, size.height / 8)
        let unit = max(a8, a16)
        let workOffset = (margin * outputRow + unit - 1) / unit * unit
        guard let bands = finishBands(height: size.height, outputRow: outputRow, workRow: workRow,
                                      workOffset: workOffset) else { return alone }
        return Layout(length: workOffset + workRow * workH, outputRow: outputRow, workRow: workRow,
                      workOffset: workOffset, bands: bands)
    }

    /// Bands of output rows such that the rows a band writes cover only working rows that neither it nor a later
    /// band reads (a band reads its own rows and the rows next to them). Nil when no band can start.
    static func finishBands(height: Int, outputRow: Int, workRow: Int, workOffset: Int) -> [Range<Int>]? {
        var bands = [Range<Int>]()
        var a = 0
        while a < height {
            // Output rows below b end at or before working row a - 1 begins.
            let b = min(height, (workOffset + max(0, a - 1) * workRow) / outputRow)
            guard b > a else { return nil }
            bands.append(a..<b)
            a = b
        }
        return bands
    }

    /// Keeps a Metal buffer alive for a CGDataProvider.
    /// Audit 6, S9: when the image goes, its pages go at once (Metal otherwise keeps a freed buffer's memory for a
    /// while, so the next 8K render would hold two).
    final class BufferBox {
        let buffer: MTLBuffer
        init(_ buffer: MTLBuffer) { self.buffer = buffer }
        deinit { buffer.setPurgeableState(.empty) }
    }

    static func v4(_ lab: OKLab, _ w: Double) -> SIMD4<Float> { SIMD4(Float(lab.L), Float(lab.a), Float(lab.b), Float(w)) }
    static func v4(_ c: LinearRGB) -> SIMD4<Float> { SIMD4(Float(c.r), Float(c.g), Float(c.b), 1) }

    /// Output pixels per working-texture pixel and the working blur sigma: a wide blur works on a smaller texture
    /// (the blurred picture has no detail finer than the blur), so 8K with blur 100 stays inside the budget.
    static func blurPlan(finish: Finish, long: Int) -> (scale: Int, sigma: Double) {
        let sigma = finish.blur * Double(long) / 1440 / 3
        guard sigma > 0 else { return (1, 0) }
        let scale = max(1, Int(sigma / 2.5))
        return (scale, sigma / Double(scale))
    }

    func encode(recipe raw: WallpaperRecipe, palette: Palette?, size: WallpaperSize,
                colorSpace: WallpaperColorSpace = .sRGB, frame rawFrame: WallpaperSize? = nil,
                separateWork: Bool = false) throws -> Job {
        guard WallpaperSize.sideRange.contains(size.width), WallpaperSize.sideRange.contains(size.height) else {
            throw WallpaperError.sizeOutOfRange(width: size.width, height: size.height)
        }
        let recipe = raw.validated()
        let gamut = colorSpace.gamut
        let table = try ToneTable(recipe: recipe, palette: palette).mapped(to: gamut)
        let pipes = try pipelines(colorSpace)
        let long = max(size.width, size.height)
        let finish = recipe.finish
        let map = CropMap(outputSize: size.width, size.height, finish: finish)
        let (scale, sigma) = Self.blurPlan(finish: finish, long: long)
        let workW = (size.width + scale - 1) / scale, workH = (size.height + scale - 1) / scale

        func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, shared: Bool, target: Bool = false) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            d.usage = target ? [.shaderRead, .shaderWrite, .renderTarget] : [.shaderRead, .shaderWrite]
            d.storageMode = shared ? .shared : .private
            guard let t = device.makeTexture(descriptor: d) else {
                throw WallpaperError.outOfMemory(width: size.width, height: size.height)
            }
            return t
        }
        let isMesh: Bool
        if case .mesh = recipe.formParams { isMesh = true } else { isMesh = false }
        // Audit 6, S9: the output is a linear texture over a shared buffer, so the image reads it without a copy.
        // At full size the working texture shares that buffer: the output's rows start in a margin before the
        // working rows and the finish pass runs in bands, each writing only over working rows no later band reads.
        let layout = Self.layout(size: size, workW: workW, workH: workH, device: device, separate: separateWork)
        guard let storage = device.makeBuffer(length: layout.length, options: .storageModeShared) else {
            throw WallpaperError.outOfMemory(width: size.width, height: size.height)
        }
        func linear(_ format: MTLPixelFormat, _ w: Int, _ h: Int, offset: Int, rowBytes: Int, target: Bool) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            d.usage = target ? [.shaderRead, .shaderWrite, .renderTarget] : [.shaderRead, .shaderWrite]
            d.storageMode = .shared
            guard let t = storage.makeTexture(descriptor: d, offset: offset, bytesPerRow: rowBytes) else {
                throw WallpaperError.outOfMemory(width: size.width, height: size.height)
            }
            return t
        }
        let output = Job.Output(texture: try linear(.rgba8Unorm, size.width, size.height, offset: 0,
                                                    rowBytes: layout.outputRow, target: false),
                                storage: storage, rowBytes: layout.outputRow)
        let work = try layout.workOffset.map {
            try linear(.rgba16Float, workW, workH, offset: $0, rowBytes: layout.workRow, target: isMesh)
        } ?? texture(.rgba16Float, workW, workH, shared: false, target: isMesh)
        guard let buffer = queue.makeCommandBuffer() else { throw WallpaperError.renderFailed("No command buffer") }

        if case .mesh(let m) = recipe.formParams {
            try encodeMesh(m, recipe: recipe, table: table, map: map, into: work, pipeline: pipes.mesh,
                           extent: (workW * scale, workH * scale), buffer: buffer)
        }
        guard let encoder = buffer.makeComputeCommandEncoder() else { throw WallpaperError.renderFailed("No encoder") }
        func dispatch(_ name: String, width: Int, height: Int) {
            // Safe: every name in `kernels` has a pipeline (made in init).
            let pipeline = pipes.compute[name]!
            encoder.setComputePipelineState(pipeline)
            let w = pipeline.threadExecutionWidth, h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
            encoder.dispatchThreads(MTLSize(width: width, height: height, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1))
        }

        if !isMesh {
            var form = FormUniforms(
                m0: SIMD4(Float(map.a), Float(map.b), Float(map.tx), 0),
                m1: SIMD4(Float(map.c), Float(map.d), Float(map.ty), 0),
                shape0: .zero, shape1: .zero, base: .zero,
                misc: SIMD4(Float(scale), 0, 0, 0),
                extra: .zero,
                flags: SIMD4(0, finish.blend.code, 0, 0))
            // One working-texture pixel in working units (the softest edge any shape gets: antialiasing).
            let pixel = Double(scale) * (map.a * map.a + map.c * map.c).squareRoot()
            let (kernel, elements) = try formPass(recipe, table: table, size: size, long: long, pixel: pixel, form: &form)
            if case .flow(let f) = recipe.formParams {
                // The push field, once per render, before the form pass (doc 10, 7.5).
                let field = try encodeFlowField(f.pushes, texture: texture, dispatch: dispatch, encoder: encoder,
                                                buffer: buffer)
                encoder.setTexture(field, index: 1)
                form.shape1.w = f.pushes.isEmpty ? 0 : 1
            }
            encoder.setTexture(work, index: 0)
            encoder.setBytes(&form, length: MemoryLayout<FormUniforms>.stride, index: 0)
            // setBytes takes at most 4 KB; larger element lists (Tiles) go in a buffer.
            if elements.count <= 4096 {
                elements.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 1) }
            } else {
                let buffer = try elements.withUnsafeBytes { raw -> MTLBuffer in
                    guard let b = device.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared) else {
                        throw WallpaperError.renderFailed("Could not make the element buffer")
                    }
                    return b
                }
                encoder.setBuffer(buffer, offset: 0, index: 1)
            }
            dispatch(kernel, width: workW, height: workH)
        }

        let dark = table.darkest, light = table.lightest
        // The output frame, centred, never larger than the render.
        let frame = WallpaperSize(width: min(rawFrame?.width ?? size.width, size.width),
                                  height: min(rawFrame?.height ?? size.height, size.height))
        let originX = (size.width - frame.width) / 2, originY = (size.height - frame.height) / 2
        let halfDiagonal = 0.5 * (Double(frame.width * frame.width + frame.height * frame.height)).squareRoot()
        var fin = FinishUniforms(
            size: SIMD4(UInt32(size.width), UInt32(size.height), UInt32(truncatingIfNeeded: recipe.seed),
                        UInt32(truncatingIfNeeded: recipe.seed >> 32)),
            grain: SIMD4(1 / Float(scale), Float(finish.grainAmount),
                         Float(max(1, finish.grainSize.cell * Double(long) / 1440)), finish.grainTinted ? 1 : 0),
            falloff: SIMD4(Float(finish.falloff), Float(originX) + Float(frame.width) / 2,
                           Float(originY) + Float(frame.height) / 2, Float(1 / halfDiagonal)),
            darkLab: Self.v4(dark.lab, 1), lightLab: Self.v4(light.lab, 1),
            darkLinear: Self.v4(dark.linear(in: gamut)), lightLinear: Self.v4(light.linear(in: gamut)),
            origin: SIMD4(Int32(originX), Int32(originY), 0, 0))

        if sigma > 0 {
            let temp = try texture(.rgba16Float, workW, workH, shared: false)
            let radius = Float((3 * sigma).rounded(.up))
            for (src, dst, horizontal) in [(work, temp, Float(1)), (temp, work, Float(0))] {
                var p = SIMD4<Float>(Float(sigma), radius, horizontal, 0)
                encoder.setTexture(src, index: 0)
                encoder.setTexture(dst, index: 1)
                encoder.setBytes(&p, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
                dispatch("wp_blur", width: workW, height: workH)
            }
        }

        // The finish pass, band by band; each band's encoder waits for the one before (the bands' textures share
        // memory, which Metal does not track).
        var current = encoder
        var fence: MTLFence?
        for (k, band) in layout.bands.enumerated() {
            if k > 0 {
                guard let f = device.makeFence() else { throw WallpaperError.renderFailed("No fence") }
                current.updateFence(f)
                current.endEncoding()
                guard let next = buffer.makeComputeCommandEncoder() else { throw WallpaperError.renderFailed("No encoder") }
                next.waitForFence(f)
                current = next
                fence = f
            }
            fin.origin.z = Int32(band.lowerBound)
            let pipeline = pipes.compute["wp_finish"]!
            current.setComputePipelineState(pipeline)
            current.setTexture(work, index: 0)
            current.setTexture(output.texture, index: 1)
            current.setBytes(&fin, length: MemoryLayout<FinishUniforms>.stride, index: 0)
            let w = pipeline.threadExecutionWidth, h = max(1, pipeline.maxTotalThreadsPerThreadgroup / w)
            current.dispatchThreads(MTLSize(width: size.width, height: band.count, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1))
        }
        _ = fence
        current.endEncoding()
        return Job(buffer: buffer, output: output, size: size, colorSpace: colorSpace)
    }

    /// Flow's push field: 512 x 512 rg16Float over the working square, built push by push (oldest first), each on top
    /// of the field before it. With no pushes, a 1 x 1 texture the kernel never reads.
    static let flowFieldSize = 512

    struct PushUniforms { var stroke: SIMD4<Float>; var box: SIMD4<Float> }

    private func encodeFlowField(_ pushes: [FlowPush],
                                 texture: (MTLPixelFormat, Int, Int, Bool, Bool) throws -> MTLTexture,
                                 dispatch: (String, Int, Int) -> Void,
                                 encoder: MTLComputeCommandEncoder,
                                 buffer: MTLCommandBuffer) throws -> MTLTexture {
        guard !pushes.isEmpty else { return try texture(.rg16Float, 1, 1, false, false) }
        let n = Self.flowFieldSize
        // keys[k]: the first k pushes.
        var hasher = Hasher()
        var keys = [hasher.finalize()]
        hasher = Hasher()
        for push in pushes {
            hasher.combine(push)
            let copy = hasher
            keys.append(copy.finalize())
        }
        let prefixKeys = keys
        let cached = fieldCache.withLock { entries in
            entries.filter { $0.count <= pushes.count && $0.key == prefixKeys[$0.count] }.max { $0.count < $1.count }
        }
        var start = 0
        var current: MTLTexture? = nil
        if let cached {
            start = cached.count
            current = cached.texture
        }
        var made: [FieldEntry] = []
        for k in start..<pushes.count {
            // The stroke within a quarter of a field texel: the same field, far fewer segments for dense strokes.
            let push = FlowPush(points: Self.simplified(pushes[k].points, tolerance: 0.25 / Double(n)),
                                radius: pushes[k].radius, strength: pushes[k].strength)
            let out = try texture(.rg16Float, n, n, false, false)
            let pts = push.points.map { SIMD2<Float>(Float($0.x), Float($0.y)) }
            let reach = 2 * push.radius + 2 / Double(n)
            let xs = push.points.map(\.x), ys = push.points.map(\.y)
            // Safe: a validated push has at least two points.
            let box = SIMD4<Float>(Float(((xs.min()! - reach) * Double(n)).rounded(.down)),
                                   Float(((ys.min()! - reach) * Double(n)).rounded(.down)),
                                   Float(((xs.max()! + reach) * Double(n)).rounded(.up)),
                                   Float(((ys.max()! + reach) * Double(n)).rounded(.up)))
            // Chunk c holds segments 4c ..< 4c + 4 (points 4c ... 4c + 4): their reach box in working space.
            let chunks = stride(from: 0, to: pts.count - 1, by: 4).map { c -> SIMD4<Float> in
                let part = push.points[c...min(c + 4, pts.count - 1)]
                // Safe: every chunk has at least two points.
                return SIMD4(Float(part.map(\.x).min()! - reach), Float(part.map(\.y).min()! - reach),
                             Float(part.map(\.x).max()! + reach), Float(part.map(\.y).max()! + reach))
            }
            var u = PushUniforms(stroke: SIMD4(Float(pts.count), Float(push.radius), Float(push.strength * 0.15),
                                               current == nil ? 1 : 0),
                                 box: box)
            // With no earlier field the kernel never reads texture 0; it still needs one bound.
            encoder.setTexture(current ?? out, index: 0)
            encoder.setTexture(out, index: 1)
            encoder.setBytes(&u, length: MemoryLayout<PushUniforms>.stride, index: 0)
            pts.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 1) }
            chunks.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 2) }
            dispatch("wp_flow_push", n, n)
            current = out
            if k >= pushes.count - 2 { made.append(FieldEntry(key: keys[k + 1], count: k + 1, texture: out)) }
        }
        if !made.isEmpty {
            // Cached only once the GPU has written them, so no other render reads a field still being built.
            let done = made
            buffer.addCompletedHandler { [fieldCache] _ in
                fieldCache.withLock { entries in
                    entries.removeAll { e in done.contains { $0.count == e.count && $0.key == e.key } }
                    entries.append(contentsOf: done)
                    if entries.count > Self.fieldCacheSize { entries.removeFirst(entries.count - Self.fieldCacheSize) }
                }
            }
        }
        // Safe: pushes is not empty, so a field was cached or built.
        return current!
    }

    /// Douglas-Peucker: the fewest points (first and last kept) whose path stays within `tolerance` of every point.
    static func simplified(_ points: [WorkingPoint], tolerance: Double) -> [WorkingPoint] {
        guard points.count > 2 else { return points }
        var keep = [Bool](repeating: false, count: points.count)
        keep[0] = true
        keep[points.count - 1] = true
        var spans = [(0, points.count - 1)]
        while let (a, b) = spans.popLast() {
            guard b > a + 1 else { continue }
            let p = points[a], q = points[b]
            let dx = q.x - p.x, dy = q.y - p.y, len2 = dx * dx + dy * dy
            var far = -1.0, at = a
            for i in (a + 1)..<b {
                let r = points[i]
                let s = len2 > 0 ? min(max(((r.x - p.x) * dx + (r.y - p.y) * dy) / len2, 0), 1) : 0
                let d = hypot(r.x - (p.x + s * dx), r.y - (p.y + s * dy))
                if d > far { far = d; at = i }
            }
            if far > tolerance {
                keep[at] = true
                spans.append((a, at))
                spans.append((at, b))
            }
        }
        return points.enumerated().filter { keep[$0.offset] }.map(\.element)
    }

    static func bytes<T>(_ values: [T]) -> Data {
        values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    struct AuroraLight { var geom: SIMD4<Float>; var axes: SIMD4<Float>; var colour: SIMD4<Float> }
    struct BandShape { var lab, wave, misc, nodesA, nodesB: SIMD4<Float> }
    struct RingShape { var geom: SIMD4<Float>; var lab: SIMD4<Float> }
    struct StripeShape { var lab: SIMD4<Float>; var edge: SIMD4<Float> }
    struct TileShape { var lab, soft, geom, misc: SIMD4<Float> }

    static func lab4(_ lab: OKLab) -> SIMD4<Float> { SIMD4(Float(lab.L), Float(lab.a), Float(lab.b), 0) }

    /// Pass 1 of the compute forms: the kernel, its uniforms (filled into `form`) and its element buffer.
    private func formPass(_ recipe: WallpaperRecipe, table: ToneTable, size: WallpaperSize, long: Int, pixel: Double,
                          form: inout FormUniforms) throws -> (String, Data) {
        let blend = recipe.finish.blend.code
        switch recipe.formParams {
        case .linear, .radial, .conic:
            let stops = recipe.formParams.stops
            guard !stops.isEmpty else { throw WallpaperError.noStops }
            let resolved = stops.map { table.resolve($0.tone) }
            let gpuStops = zip(stops, resolved).map { stop, tone in
                GPUStop(lab: Self.v4(tone.lab, tone.alpha),
                        shape: SIMD4(Float(stop.position), Float(stop.midpoint), stop.easing.code, 0))
            }
            form.base = Self.v4(ResolvedTone(lab: resolved[0].lab).linear(in: table.gamut))
            let count = UInt32(gpuStops.count)
            switch recipe.formParams {
            case .linear(let p):
                let a = p.angle * .pi / 180
                let dir = (sin(a), -cos(a))
                let length = p.length * (abs(sin(a)) + abs(cos(a)))
                form.shape0 = SIMD4(0.5, 0.5, Float(dir.0 / length), Float(dir.1 / length))
                form.flags = SIMD4(p.repeatMode.code, blend, count, 0)
                return ("wp_linear", Self.bytes(gpuStops))
            case .radial(let p):
                let r = p.rotation * .pi / 180, fa = p.focalAngle * .pi / 180
                let rx = p.radius * p.ellipseRatio, ry = p.radius
                form.shape0 = SIMD4(Float(p.center.x), Float(p.center.y),
                                    Float(p.focalDistance * cos(fa)), Float(p.focalDistance * sin(fa)))
                form.shape1 = SIMD4(Float(cos(r) / rx), Float(sin(r) / rx), Float(-sin(r) / ry), Float(cos(r) / ry))
                form.flags = SIMD4(p.repeatMode.code, blend, count, 0)
                return ("wp_radial", Self.bytes(gpuStops))
            case .conic(let p):
                let short = Double(min(size.width, size.height)) / Double(long)
                form.shape0 = SIMD4(Float(p.center.x), Float(p.center.y), Float(p.startAngle), Float(p.sweep))
                form.shape1 = SIMD4(Float(p.repeatCount), Float(p.centreSoftness * 0.35 * short), 0, 0)
                let mean = resolved.reduce(SIMD4<Double>.zero) { $0 + SIMD4($1.lab.L, $1.lab.a, $1.lab.b, $1.alpha) }
                    / Double(resolved.count)
                form.extra = SIMD4(Float(mean.x), Float(mean.y), Float(mean.z), Float(mean.w))
                form.flags = SIMD4(RepeatMode.none.code, blend, count, 0)
                return ("wp_conic", Self.bytes(gpuStops))
            default:
                throw WallpaperError.noStops
            }

        case .aurora(let p):
            guard !p.shapes.isEmpty else { throw WallpaperError.noStops }
            let centers = p.driftedCenters(seed: recipe.seed)
            let lights = zip(p.shapes, centers).map { shape, c -> AuroraLight in
                let r = shape.rotation * .pi / 180
                let major = shape.size, minor = shape.size / shape.stretch
                let e = min(max(shape.softness * (0.4 + 0.6 * p.softness), 0.02), 1)
                let tone = table.resolve(shape.tone)
                let lin = ResolvedTone(lab: tone.lab).linear(in: table.gamut)
                return AuroraLight(geom: SIMD4(Float(c.x), Float(c.y), Float(cos(r)), Float(sin(r))),
                                   axes: SIMD4(Float(1 / major), Float(1 / minor), Float(e), Float(shape.opacity * tone.alpha)),
                                   colour: SIMD4(Float(lin.r), Float(lin.g), Float(lin.b), shape.blend.code))
            }
            form.shape0 = Self.v4(table.resolve(p.ground).linear(in: table.gamut))
            form.shape1 = SIMD4(Float(p.glow), Float(table.lightest.lab.L), 0, 0)
            form.flags = SIMD4(0, blend, UInt32(lights.count), 0)
            return ("wp_aurora", Self.bytes(lights))

        case .bands(let p):
            guard !p.bands.isEmpty else { throw WallpaperError.noStops }
            let waves = p.drawn(seed: recipe.seed)
            let front = p.bands.count - 1
            let shapes = p.bands.enumerated().map { i, band -> BandShape in
                var lab = table.resolve(band.tone).lab
                // Depth: k places behind the front band, lighter by depth x 0.04 x k.
                lab.L = min(lab.L + p.depth * 0.04 * Double(front - i), 1)
                lab = OKLCH(lab).mapped(to: table.gamut).lab
                let w = waves[i]
                var nodes = band.nodes.map(Float.init)
                while nodes.count < 8 { nodes.append(0) }
                return BandShape(
                    lab: SIMD4(Float(lab.L), Float(lab.a), Float(lab.b), 0),
                    wave: SIMD4(Float(band.offset), Float(w.height), Float(2 * Double.pi / w.length), Float(w.phase * .pi / 180)),
                    misc: SIMD4(Float(p.edge * band.edge * 0.08 / 2), Float(band.nodes.count), 0, 0),
                    nodesA: SIMD4(nodes[0], nodes[1], nodes[2], nodes[3]),
                    nodesB: SIMD4(nodes[4], nodes[5], nodes[6], nodes[7]))
            }
            let d = p.direction * .pi / 180
            form.shape0 = SIMD4(Float(cos(d)), Float(sin(d)), Float(pixel), 0)
            form.flags = SIMD4(0, blend, UInt32(shapes.count), 0)
            return ("wp_bands", Self.bytes(shapes))

        case .rings(let p):
            guard !p.rings.isEmpty else { throw WallpaperError.noStops }
            let drawn = p.drawn(seed: recipe.seed)
            let labs = p.rings.map { table.resolve($0.tone).lab }
            let shapes = drawn.enumerated().map { j, d -> RingShape in
                let ring = p.rings[d.ring]
                let next = p.rings[drawn[min(j + 1, drawn.count - 1)].ring]
                // Blend into the next ring over edge x min(width, next width) x 0.5, centred on the boundary.
                let half = ring.edge * min(ring.width, next.width) * 0.5 / 2
                let lab = labs[d.ring]
                return RingShape(geom: SIMD4(Float(d.center.x), Float(d.center.y), Float(d.outer), Float(half)),
                                 lab: SIMD4(Float(lab.L), Float(lab.a), Float(lab.b), 0))
            }
            let r = p.rotation * .pi / 180
            form.shape0 = SIMD4(Float(cos(r)), Float(sin(r)), Float(1 / p.ellipseRatio), Float(pixel))
            form.flags = SIMD4(0, blend, UInt32(shapes.count), 0)
            return ("wp_rings", Self.bytes(shapes))

        case .stripes(let p):
            guard p.stripes.count >= 2 else { throw WallpaperError.noStops }
            let a = p.angle * .pi / 180
            let extent = abs(sin(a)) + abs(cos(a))
            let bounds = p.boundaries
            let shapes = p.stripes.enumerated().map { i, stripe -> StripeShape in
                // Softened over max(this stripe's softness, edge x 12 pt), at least one working pixel; half each side.
                let soft = max(stripe.softness, p.edge * 12) / 1440
                let half = max(soft / 2, pixel) / extent
                return StripeShape(lab: Self.lab4(table.resolve(stripe.tone).lab),
                                   edge: SIMD4(Float(i < bounds.count ? bounds[i] : 2), Float(half), 0, 0))
            }
            form.shape0 = SIMD4(Float(sin(a)), Float(-cos(a)), Float(1 / extent), 0)
            form.shape1 = SIMD4(Float(p.bend * 0.06), Float(2 * Double.pi / p.bendLength), 0, 0)
            form.flags = SIMD4(0, blend, UInt32(shapes.count), 0)
            return ("wp_stripes", Self.bytes(shapes))

        case .tiles(let p):
            guard !p.stops.isEmpty else { throw WallpaperError.noStops }
            let tiles = p.drawn(tones: table, seed: recipe.seed).map { t -> TileShape in
                let softAngle = (t.soft?.angle ?? 0) * .pi / 180
                return TileShape(
                    lab: Self.lab4(table.resolve(t.tone).lab),
                    soft: t.soft.map { var v = Self.lab4(table.resolve($0.tone).lab); v.w = 1; return v } ?? .zero,
                    geom: SIMD4(Float(t.offset.dx), Float(t.offset.dy), Float(t.scale),
                                Float(t.cornerRadius.map { $0 / 1440 } ?? -1)),
                    misc: SIMD4(Float(sin(softAngle)), Float(-cos(softAngle)), t.hidden ? 1 : 0, 0))
            }
            let shape: Float = switch p.shape {
            case .square: 0
            case .rounded: 1
            case .circle: 2
            case .pill: 3
            }
            form.shape0 = SIMD4(Float(p.columns), Float(p.rows), Float(p.gap / 1440), Float(p.cornerRadius / 1440))
            form.shape1 = SIMD4(shape, Float(pixel), 0, 0)
            form.extra = Self.lab4(table.resolve(p.ground).lab)
            form.flags = SIMD4(0, blend, UInt32(tiles.count), 0)
            return ("wp_tiles", Self.bytes(tiles))

        case .dots(let p):
            guard !p.stops.isEmpty else { throw WallpaperError.noStops }
            let gpuStops = p.stops.map { stop -> GPUStop in
                let tone = table.resolve(stop.tone)
                return GPUStop(lab: Self.v4(tone.lab, tone.alpha),
                               shape: SIMD4(Float(stop.position), Float(stop.midpoint), stop.easing.code, 0))
            }
            form.shape0 = SIMD4(Float(p.start.x), Float(p.start.y), Float(p.end.x), Float(p.end.y))
            form.shape1 = SIMD4(Float(p.spacing / 1440), Float(p.sizeMin / 1440), Float(p.sizeMax / 1440), Float(pixel))
            form.extra = Self.lab4(table.resolve(p.ground).lab)
            form.misc.y = p.shape.code
            form.flags = SIMD4(p.grid == .hex ? 1 : 0, blend, UInt32(gpuStops.count), p.drive.code)
            return ("wp_dots", Self.bytes(gpuStops))

        case .flow(let p):
            guard !p.stops.isEmpty else { throw WallpaperError.noStops }
            let gpuStops = p.stops.map { stop -> GPUStop in
                let tone = table.resolve(stop.tone)
                return GPUStop(lab: Self.v4(tone.lab, tone.alpha),
                               shape: SIMD4(Float(stop.position), Float(stop.midpoint), stop.easing.code, 0))
            }
            let a = p.stretchAngle * .pi / 180
            form.shape0 = SIMD4(Float(1 / p.scale), Float(p.swirl * 0.6), Float(sin(a)), Float(-cos(a)))
            form.shape1 = SIMD4(Float(1 / (1 + 3 * p.stretchAmount)), Float(p.contrast), Float(Self.flowSpread), 0)
            // Safe: the low 32 bits of the seed, mixed with the high ones.
            let seed = UInt32(truncatingIfNeeded: recipe.seed ^ (recipe.seed >> 32))
            form.flags = SIMD4(seed, blend, UInt32(gpuStops.count), UInt32(p.detail))
            return ("wp_flow", Self.bytes(gpuStops))

        case .mesh:
            throw WallpaperError.renderFailed("Mesh is drawn by the render pipeline")
        }
    }

    /// Mesh, pass 1: the tessellated grid drawn into the working texture (offscreen; no window or layer).
    /// `extent` is the working texture's size in output pixels.
    private func encodeMesh(_ m: MeshParams, recipe: WallpaperRecipe, table: ToneTable, map: CropMap, into work: MTLTexture,
                            pipeline meshPipeline: MTLRenderPipelineState,
                            extent: (Int, Int), buffer: MTLCommandBuffer) throws {
        // Validation repairs a short point list; a mesh built in code without it fails cleanly here.
        guard m.points.count == m.columns * m.rows, m.columns >= 2, m.rows >= 2 else { throw WallpaperError.noStops }
        let vertices = MeshGeometry.triangles(m, seed: recipe.seed)
        guard let vertexBuffer = device.makeBuffer(bytes: vertices, length: MemoryLayout<SIMD4<Float>>.stride * vertices.count,
                                                   options: .storageModeShared)
        else { throw WallpaperError.renderFailed("Could not allocate the mesh") }
        let points = m.points.enumerated().map { i, point -> GPUStop in
            let tone = table.resolve(point.tone)
            return GPUStop(lab: Self.v4(tone.lab, point.opacity * tone.alpha),
                           shape: SIMD4(Float(i % m.columns), Float(i / m.columns), Float(point.spread), Float(point.pinch)))
        }
        let det = map.a * map.d - map.b * map.c
        var uniforms = MeshUniforms(
            inv0: SIMD4(Float(map.d / det), Float(-map.b / det), Float((map.b * map.ty - map.d * map.tx) / det), 0),
            inv1: SIMD4(Float(-map.c / det), Float(map.a / det), Float((map.c * map.tx - map.a * map.ty) / det), 0),
            size: SIMD4(Float(extent.0), Float(extent.1), 0, 0),
            look: SIMD4(Float(0.25 + 0.6 * m.smoothness), Float(Self.pinchBoost), 0, 0),
            flags: SIMD4(recipe.finish.blend.code, UInt32(points.count), 0, 0))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = work
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else {
            throw WallpaperError.renderFailed("No render encoder")
        }
        encoder.setRenderPipelineState(meshPipeline)
        encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<MeshUniforms>.stride, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MeshUniforms>.stride, index: 0)
        encoder.setFragmentBytes(points, length: MemoryLayout<GPUStop>.stride * points.count, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertices.count)
        encoder.endEncoding()
    }
}
