import AppKit
import SwiftUI

/// The hidden "Design system" window: opened only when the app runs with `-KoppsaGallery YES` (or
/// `defaults write de.vissor.koppsa KoppsaGallery -bool YES`). It has no menu item and is left out of the Window menu.
@MainActor
enum DesignGallery {
    static let defaultsKey = "KoppsaGallery"
    private static var window: NSWindow?

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: defaultsKey) }

    static func openIfRequested() {
        guard isEnabled, window == nil else { return }
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 900),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        w.title = "Design system"
        w.isExcludedFromWindowsMenu = true
        w.isReleasedWhenClosed = false
        w.contentViewController = NSHostingController(rootView: DesignGalleryView().focusEffectDisabled())
        w.center()
        w.makeKeyAndOrderFront(nil)
        window = w
    }
}

struct DesignGalleryView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KMetrics.Space.x32) {
                GallerySection("Colours") { ColourList() }
                GallerySection("Text styles") { TextStyleList() }
                GallerySection("Icons") { IconGrid() }
                HStack(alignment: .top, spacing: KMetrics.Space.x24) {
                    AppearanceHost(.darkAqua) { ControlSheet(title: "Controls, dark") }
                    AppearanceHost(.aqua) { ControlSheet(title: "Controls, light") }
                }
                HStack(alignment: .top, spacing: KMetrics.Space.x24) {
                    AppearanceHost(.darkAqua) { PartsSheet(title: "Surfaces, dials, rulers, tracks, dark", scheme: .dark) }
                    AppearanceHost(.aqua) { PartsSheet(title: "Surfaces, dials, rulers, tracks, light", scheme: .light) }
                }
                HStack(alignment: .top, spacing: KMetrics.Space.x24) {
                    AppearanceHost(.darkAqua) { WheelSheet(title: "Wheels, dark", scheme: .dark) }
                    AppearanceHost(.aqua) { WheelSheet(title: "Wheels, light", scheme: .light) }
                }
            }
            .padding(KMetrics.Space.x32)
        }
        .background(KColor.bgWindow)
        .foregroundStyle(KColor.textPrimary)
    }
}

struct GallerySection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x18) {
            Text(title).textStyle(KType.sectionTitle)
            content
        }
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 24, trailing: 24))
        .frame(maxWidth: .infinity, alignment: .leading)
        .kPanel()
    }
}

/// Every colour with its name and both values, dark and light side by side (drawn from the static values).
private struct ColourList: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: KMetrics.Space.x12)],
                  alignment: .leading, spacing: KMetrics.Space.x12) {
            ForEach(KColor.all) { token in
                HStack(spacing: KMetrics.Space.x10) {
                    swatch(token.dark)
                    swatch(token.light)
                    VStack(alignment: .leading, spacing: KMetrics.Space.x2) {
                        Text(token.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        Text("\(token.dark.css)  /  \(token.light.css)").textStyle(KType.monoKey)
                            .foregroundStyle(KColor.textHint)
                    }
                }
            }
        }
    }

    private func swatch(_ c: RGBA) -> some View {
        RoundedRectangle(cornerRadius: KMetrics.Radius.r8)
            .fill(c.color)
            .frame(width: 36, height: 36)
            .overlay(RoundedRectangle(cornerRadius: KMetrics.Radius.r8).strokeBorder(KColor.swatchStroke))
            .accessibilityLabel(c.css)
    }
}

private struct TextStyleList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x10) {
            ForEach(KType.all) { style in
                HStack(alignment: .firstTextBaseline, spacing: KMetrics.Space.x16) {
                    Text(style.name).textStyle(KType.monoKey).foregroundStyle(KColor.textHint).frame(width: 140, alignment: .leading)
                    Text("Fuji dawn 1.67 #efeeff").textStyle(style)
                    Text(spec(style)).textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
                }
            }
        }
    }

    private func spec(_ s: TextStyle) -> String {
        var parts = ["\(s.family.rawValue) \(Int(s.size))/\(s.weight)"]
        if let lh = s.lineHeight { parts.append("lh \(lh)") }
        if s.letterSpacingEm != 0 { parts.append("ls \(s.letterSpacingEm)em") }
        return parts.joined(separator: " · ")
    }
}

private struct IconGrid: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: KMetrics.Space.x12)],
                  alignment: .leading, spacing: KMetrics.Space.x12) {
            ForEach(TablerIcon.allCases, id: \.self) { icon in
                ForEach(icon.allAssetNames, id: \.self) { asset in
                    HStack(spacing: KMetrics.Space.x8) {
                        Image(asset).renderingMode(.template).resizable().frame(width: 17, height: 17)
                            .foregroundStyle(KColor.textSecondary)
                        Text(asset.replacingOccurrences(of: "tabler-", with: "")).textStyle(KType.footnote)
                            .foregroundStyle(KColor.textHint)
                    }
                }
            }
        }
    }
}

/// Every control in every state the Controls file draws, in one appearance.
private struct ControlSheet: View {
    @State private var segment = "Mixed"
    @State private var small = "Chroma"
    @State private var on = true
    @State private var off = false
    @State private var query = ""
    @State private var filled = "dawn"
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Space.x18) {
            Text(title).textStyle(KType.sectionTitle)
            ForEach([false, true], id: \.self) { focus in
                VStack(alignment: .leading, spacing: KMetrics.Space.x14) {
                    Text(focus ? "Focused" : "Rest").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    HStack(spacing: KMetrics.Space.x10) {
                        Button {} label: { Text("Generate"); ButtonShortcut(text: "↵") }
                            .buttonStyle(KButtonStyle(kind: .primary))
                        Button {} label: { Text("Cancel"); ButtonShortcut(text: "esc") }
                            .buttonStyle(KButtonStyle(kind: .ghost))
                        Button {} label: { Text("Generate") }
                            .buttonStyle(KButtonStyle(kind: .primary, size: .large))
                    }
                    HStack(spacing: KMetrics.Space.x10) {
                        Button {} label: { Icon(.download); Text("Download update") }
                            .buttonStyle(KButtonStyle(kind: .glow))
                        Button {} label: { Icon(.trash); Text("Delete palette") }
                            .buttonStyle(KButtonStyle(kind: .destructive))
                    }
                    HStack(spacing: KMetrics.Space.x4) {
                        KIconButton(icon: .arrowBackUp, label: "Undo") {}
                        KIconButton(icon: .arrowForwardUp, label: "Redo") {}
                        KIconButton(icon: .history, label: "History") {}
                        KIconButton(icon: .layoutSidebar, label: "Toggle sidebar") {}
                        KSearchPill {}
                    }
                    HStack(spacing: KMetrics.Space.x8) {
                        KIconButton(icon: .copy, label: "Copy", kind: .ghost) {}
                        KIconButton(icon: .lock, label: "Lock", kind: .ghost) {}
                        KIconButton(icon: .arrowsShuffle, label: "Shuffle", kind: .ghost) {}
                        Keycap(modifiers: [.option, .command], key: "T")
                    }
                    KSegmented("Fit", selection: $segment,
                               options: [("Fit in", "Fit in"), ("Mixed", "Mixed"), ("Stand out", "Stand out")])
                    KSegmented("Similar by", selection: $filled,
                               options: [("whole", "Whole palette"), ("dawn", "Mood only"), ("hues", "Hues only")],
                               size: .compact)
                    KSegmented("Ramp", selection: $small, options: [("Chroma", "Chroma"), ("Lightness", "Lightness")],
                               size: .small)
                    HStack(spacing: KMetrics.Space.x8) {
                        KToggle("Keep mood while shuffling", isOn: $on)
                        KToggle("Off", isOn: $off)
                    }
                    KSearchField("Search your palettes", text: $query)
                }
                .environment(\.kForceFocus, focus)
            }
        }
        .padding(EdgeInsets(top: 22, leading: 24, bottom: 24, trailing: 24))
        .kPanel()
        .background(KColor.bgWindow)
    }
}

/// Hosts SwiftUI content in a fixed appearance, so the dynamic NSColors resolve to that side.
struct AppearanceHost<Content: View>: NSViewRepresentable {
    let appearance: NSAppearance.Name
    let content: Content

    init(_ appearance: NSAppearance.Name, @ViewBuilder content: () -> Content) {
        self.appearance = appearance
        self.content = content()
    }

    func makeNSView(context: Context) -> NSHostingView<Content> {
        let view = NSHostingView(rootView: content)
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        view.appearance = NSAppearance(named: appearance)
        return view
    }

    func updateNSView(_ view: NSHostingView<Content>, context: Context) { view.rootView = content }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSHostingView<Content>, context: Context) -> CGSize? {
        nsView.fittingSize
    }
}
