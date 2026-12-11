import Foundation

private final class AppSourceBundleToken {}

/// The repository as the source scans see it: App/'s Swift files, copied into the test bundle at build time (the
/// sandboxed test host cannot open files in the repository; a read there waits for folder access and never returns).
enum AppSource {
    /// Holds `App/`, laid out as in the repository.
    static var root: URL {
        Bundle(for: AppSourceBundleToken.self).resourceURL!.appendingPathComponent("AppSource")
    }
}
