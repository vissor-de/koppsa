import CoreGraphics
import Foundation
import ImageIO
import KoppsaWallpaper
import UniformTypeIdentifiers

/// An exported image's bytes (doc 10 5.2; K4b): PNG; HEIC at quality 0.9; JPEG at quality 0.92. The colour profile
/// comes from the image's colour space (sRGB or Display P3); the wallpaper's name is the title (PNG title, TIFF image
/// description and IPTC object name; a JPEG also carries orientation 1, without which ImageIO drops the description).
/// Nothing else.
public enum WallpaperImageFile {
    public enum EncodeError: Error { case failed }

    public static let heicQuality = 0.9
    public static let jpegQuality = 0.92

    public static func type(_ format: WallpaperFormat) -> UTType {
        switch format {
        case .png: .png
        case .heic: .heic
        case .jpeg: .jpeg
        }
    }

    public static func data(_ image: CGImage, format: WallpaperFormat, title: String) throws -> Data {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, type(format).identifier as CFString, 1, nil) else {
            throw EncodeError.failed
        }
        var props: [CFString: Any] = [:]
        switch format {
        case .png:
            props[kCGImagePropertyPNGDictionary] = [kCGImagePropertyPNGTitle: title]
        case .heic, .jpeg:
            props[kCGImageDestinationLossyCompressionQuality] = format == .heic ? heicQuality : jpegQuality
            var tiff: [CFString: Any] = [kCGImagePropertyTIFFImageDescription: title]
            // ImageIO writes a JPEG's TIFF block only with an orientation in it: 1, upright, as drawn.
            if format == .jpeg { tiff[kCGImagePropertyTIFFOrientation] = 1 }
            props[kCGImagePropertyTIFFDictionary] = tiff
            props[kCGImagePropertyIPTCDictionary] = [kCGImagePropertyIPTCObjectName: title]
        }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw EncodeError.failed }
        return out as Data
    }
}

/// Audit 6, S2 and S9: a wallpaper image rendered and encoded off the main actor, at most two at once app-wide (an
/// 8K render with its encode holds a few hundred MB). The image's memory goes as soon as its file bytes are made.
public enum WallpaperImageJob {
    public static let gate = WallpaperJobGate(limit: 2)

    /// Renders with `render`, then encodes; off the caller's actor. Cancelling the caller cancels the job: a job
    /// not yet started never starts, and one between its render and its encode stops there.
    public static func make(format: WallpaperFormat, title: String,
                            render: @escaping @Sendable () async throws -> CGImage) async throws -> Data {
        try await gate.run {
            let job = Task.detached(priority: .userInitiated) { () throws -> Data in
                try Task.checkCancellation()
                let image = try await render()
                try Task.checkCancellation()
                return try autoreleasepool { try WallpaperImageFile.data(image, format: format, title: title) }
            }
            return try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
        }
    }

    /// Writes bytes to a file atomically, off the caller's actor.
    public static func write(_ data: Data, to url: URL) async throws {
        try await Task.detached(priority: .userInitiated) { try data.write(to: url, options: .atomic) }.value
    }
}

/// At most `limit` jobs at once; the rest wait in order. A waiting job whose task is cancelled leaves the queue.
public actor WallpaperJobGate {
    public let limit: Int
    private var running = 0
    private var waiting: [(id: UUID, resume: CheckedContinuation<Void, any Error>)] = []
    /// The most jobs that ran at once. For tests.
    public private(set) var mostAtOnce = 0

    public init(limit: Int) { self.limit = limit }

    public func run<T: Sendable>(_ body: @Sendable () async throws -> T) async throws -> T {
        try await enter()
        defer { leave() }
        return try await body()
    }

    private func enter() async throws {
        try Task.checkCancellation()
        if running < limit {
            running += 1
            mostAtOnce = max(mostAtOnce, running)
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, any Error>) in
                // Cancelled before it queued: the cancel's drop would find nothing.
                if Task.isCancelled { c.resume(throwing: CancellationError()) } else { waiting.append((id, c)) }
            }
        } onCancel: {
            Task { await self.drop(id) }
        }
    }

    private func drop(_ id: UUID) {
        guard let i = waiting.firstIndex(where: { $0.id == id }) else { return }
        waiting.remove(at: i).resume.resume(throwing: CancellationError())
    }

    private func leave() {
        if waiting.isEmpty {
            running -= 1
        } else {
            // The slot passes to the next job.
            waiting.removeFirst().resume.resume()
        }
    }
}
