import Foundation

/// Audit 1, S18: a door's Open or Make a wallpaper that fails (no store, a store or factory error, no colours) says
/// so in the window's error toast, as Start does, instead of doing nothing.
@MainActor enum DoorFailure {
    static let open = "Couldn’t open the palette"
    static let makeWallpaper = "Couldn’t make the wallpaper"

    static func report(_ text: String, in session: PaletteSession) {
        // Audit 2, I66: a failure is an error toast (it stays until closed).
        session.toastCenter.push(.message(text), kind: .error)
    }
}
