import SwiftUI

/// "Make a wallpaper" (doc 10 2): right after every "Open in Iterate", in the same row, the secondary (ghost) style
/// at its neighbour's size, the wallpaper icon. Every one calls the window's shared action.
struct MakeWallpaperButton: View {
    /// The palette's name, for VoiceOver.
    let paletteName: String
    var size: KButtonStyle.Size = .large
    var showsIcon = true
    let action: () -> Void

    static let title = "Make a wallpaper"

    /// "Make a wallpaper from Fuji dawn".
    static func label(_ name: String) -> String { "Make a wallpaper from \(name)" }

    var body: some View {
        Button(action: action) {
            if showsIcon { Icon(.wallpaper, size: KMetrics.Button.iconSize) }
            Text(Self.title).lineLimit(1)
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: size))
        .fixedSize()
        .focusEffectDisabled()
        .accessibilityLabel(Self.label(paletteName))
    }
}
