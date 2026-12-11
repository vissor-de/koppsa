import AppKit
import ImageIO
import KoppsaEngine
import SwiftUI
import UniformTypeIdentifiers

/// Dropping an image on a window (doc 07 section 6.1, screen 03). Accepted: what the Image door reads (doc 08
/// section 6.2): PNG, JPEG, HEIC, TIFF, WebP and PDF.
enum ImageDrop {
    static let acceptedTypes: [UTType] = [.png, .jpeg, .heic, .tiff, .webP, .pdf]

    static func accepts(_ url: URL) -> Bool {
        guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return acceptedTypes.contains { type.conforms(to: $0) }
    }

    /// C3: a file dropped anywhere on the window goes to the Image door, read or not: one it cannot read shows
    /// screen 34's message there (a PSD, a Keynote file) instead of being refused with nothing said. Folders and
    /// web links are not files to read.
    static func takes(_ url: URL) -> Bool { url.isFileURL && !url.hasDirectoryPath }

    /// Hands the file to the Image door. The URL only: H6 starts and stops security-scoped access when it reads it.
    @MainActor @discardableResult static func receive(_ url: URL, in session: PaletteSession) -> Bool {
        guard takes(url) else { return false }
        session.pendingImageURL = url
        session.destination = .image
        return true
    }

    /// "fuji-dawn.jpg · 2576 × 1610 · stays on your Mac"; without the size when it cannot be read.
    static func detail(name: String, pixelSize: CGSize?) -> String {
        var parts = [name]
        if let s = pixelSize { parts.append("\(Int(s.width)) × \(Int(s.height))") }
        parts.append("stays on your Mac")
        return parts.joined(separator: " · ")
    }
}

/// What the drop state shows about the file being dragged.
struct ImageDropPreview: Equatable {
    let url: URL
    let pixelSize: CGSize?
    let thumbnail: NSImage?

    var detail: String { ImageDrop.detail(name: url.lastPathComponent, pixelSize: pixelSize) }

    /// Audit 2, I69 (decided): whether the Image door reads this type. A file it does not read still shows the drop
    /// state, in its "can't read this type" variant, before it is dropped.
    var readable: Bool { ImageDrop.accepts(url) }

    /// The drop state's title and line.
    var title: String { readable ? "Drop to extract colours" : "Koppsa can’t read this type" }
    var line: String { readable ? detail : Self.unreadableLine(name: url.lastPathComponent) }

    static func unreadableLine(name: String) -> String {
        "\(name) · Koppsa reads PNG, JPEG, HEIC, TIFF, WebP and PDF"
    }

    /// The drop state for a file the door does not read: its name only, nothing read from it.
    static func unreadable(_ url: URL) -> ImageDropPreview { ImageDropPreview(url: url, pixelSize: nil, thumbnail: nil) }

    /// The long edge, in pixels, a thumbnail needs to cover a `box` (points) at `scale` without being enlarged:
    /// the photo's long edge at the cover scale, never more than the photo has, and never less than the drop
    /// preview's 2 x 220.
    static func thumbnailPixels(cover box: CGSize, image: CGSize, scale: CGFloat) -> CGFloat {
        let least = 2 * KMetrics.Drop.previewWidth
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return least }
        let cover = max(box.width / image.width, box.height / image.height)
        let long = max(image.width, image.height)
        return min(long, max(least, (long * cover * scale).rounded(.up)))
    }

    /// Reads the size and a small picture from the file's header, never the whole image. With `cover` (a box in
    /// points and the display's scale), the picture is made as large as that box needs, so it is never enlarged.
    ///
    /// Audit 1, S33: never on the main thread; a main-thread call traps in debug builds and tests.
    static func read(_ url: URL, cover: (box: CGSize, scale: CGFloat)? = nil) -> ImageDropPreview {
        ImagePreviewReader.requireOffMain()
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true {
            let image = NSImage(contentsOf: url)
            return ImageDropPreview(url: url, pixelSize: image?.size, thumbnail: image)
        }
        // A `cover` thumbnail is made as large as the box needs, from the size in the header.
        let (size, picture) = ImagePreviewReader.read(url) { size in
            Double(cover.map { thumbnailPixels(cover: $0.box, image: size ?? .zero, scale: $0.scale) }
                ?? 2 * KMetrics.Drop.previewWidth)
        }
        return ImageDropPreview(url: url, pixelSize: size, thumbnail: picture.map { NSImage(cgImage: $0, size: .zero) })
    }
}

/// Audit 1, S23: one token per drag over a window. A preview read in the background is shown only while its drag
/// is still over the window (not exited, not dropped).
@MainActor final class DropPreviewGate {
    private var current = 0
    private var active = false

    /// A drag entered: its token.
    func begin() -> Int {
        current += 1
        active = true
        return current
    }

    /// The drag exited or dropped: a late read is ignored.
    func end() {
        current += 1
        active = false
    }

    /// Shows a read only for the drag still over the window.
    func deliver(_ read: ImageDropPreview, token: Int, show: (ImageDropPreview) -> Void) {
        guard active, token == current else { return }
        show(read)
    }
}

/// The window's drop target: reads the dragged file's URL as soon as it enters, shows the drop state only for an
/// accepted image, and hands the file to the session on drop.
struct ImageDropDelegate: DropDelegate {
    let session: PaletteSession
    @Binding var preview: ImageDropPreview?

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.fileURL]) }

    func dropEntered(info: DropInfo) {
        // Audit 1, S23: this drag's token; a header read that finishes after the drag left or dropped is dropped.
        let token = session.dropGate.begin()
        guard let provider = info.itemProviders(for: [.fileURL]).first else { return }
        let gate = session.dropGate
        let binding = $preview
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            // Audit 2, I69: a file the door does not read shows the "can't read this type" state; folders and web
            // links (not taken) show none.
            guard let url, ImageDrop.takes(url) else { return }
            let read = ImageDrop.accepts(url) ? ImageDropPreview.read(url) : ImageDropPreview.unreadable(url)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { gate.deliver(read, token: token) { binding.wrappedValue = $0 } }
            }
        }
    }

    /// B16, C3: every file is taken (validateDrop asks for a file URL), also before its header has been read; the
    /// drop state shows once an image's header is read, or at once for a type the door does not read (I69).
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

    func dropExited(info: DropInfo) {
        session.dropGate.end()
        preview = nil
    }

    func performDrop(info: DropInfo) -> Bool {
        let read = preview?.url
        session.dropGate.end()
        preview = nil
        return Self.deliver(read: read, providers: info.itemProviders(for: [.fileURL]), session: session)
    }

    /// B16: the file the header read found, or, when the drop came before that read finished, the URL once the
    /// provider has loaded it. True when a file is on its way to the Image door.
    @MainActor static func deliver(read: URL?, providers: [NSItemProvider], session: PaletteSession) -> Bool {
        if let read { return ImageDrop.receive(read, in: session) }
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url, ImageDrop.takes(url) else { return }
            Task { @MainActor in ImageDrop.receive(url, in: session) }
        }
        return true
    }
}

/// The drop state over the main panel (screen 03): the panel dimmed, a dashed frame, the picture turned a little
/// with the Copy pill, "Drop to extract colours" and the file's name, size and "stays on your Mac".
struct ImageDropOverlay: View {
    typealias D = KMetrics.Drop
    let preview: ImageDropPreview

    var body: some View {
        let radius = KMetrics.Panel.radius
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(KColor.dropDim)
            RoundedRectangle(cornerRadius: KMetrics.innerRadius(outer: radius, inset: D.frameInset), style: .continuous)
                .strokeBorder(KColor.dropDash, style: StrokeStyle(lineWidth: D.dashWidth, dash: [D.dash, D.dash]))
                .padding(D.frameInset)
            VStack(spacing: D.stackGap) {
                if preview.readable {
                    picture
                } else {
                    // I69: no picture to show; the warning mark in its place.
                    Icon(.alertTriangle, size: D.pillIcon * 2).foregroundStyle(KColor.dropTitle)
                        .accessibilityHidden(true)
                }
                Text(preview.title).textStyle(KType.title3).foregroundStyle(KColor.dropTitle)
                Text(preview.line).textStyle(KType.callout).foregroundStyle(KColor.dropDetail)
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .onAppear {
            AccessibilityNotification.Announcement("\(preview.title), \(preview.line)").post()
        }
    }

    private var picture: some View {
        ZStack(alignment: .topLeading) {
            photo
                .frame(width: D.photoWidth, height: D.photoHeight)
                .clipShape(RoundedRectangle(cornerRadius: D.photoRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: D.photoRadius, style: .continuous)
                    .strokeBorder(KColor.dropPhotoBorder, lineWidth: D.photoBorder))
                .rotationEffect(.degrees(D.photoRotation))
                .offset(x: D.photoX, y: D.photoY)
            HStack(spacing: D.pillGap) {
                Icon(.plus, size: D.pillIcon, stroke: D.pillIconStroke)
                Text("Copy").textStyle(KType.captionStrong)
            }
            .foregroundStyle(KColor.dropPillLabel)
            .padding(.horizontal, D.pillPaddingX)
            .frame(height: D.pillHeight)
            .background(KColor.dropPill, in: Capsule(style: .continuous))
            .frame(width: D.previewWidth + D.pillOverhang, height: D.previewHeight, alignment: .bottomTrailing)
        }
        .frame(width: D.previewWidth, height: D.previewHeight, alignment: .topLeading)
    }

    @ViewBuilder private var photo: some View {
        if let image = preview.thumbnail {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
        } else {
            KColor.bgCard
        }
    }
}
