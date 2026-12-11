import Foundation
import KoppsaColor

public struct CSSOptions: Sendable, Hashable, Codable {
    public var darkSwitch: DarkSwitch = .both
    public var darkSelector = "[data-theme=\"dark\"]"
    public var lightSelector = "[data-theme=\"light\"]"
    /// Empty, or lowercase letters, digits and hyphens starting with a letter; written as "<prefix>-".
    public var prefix = ""
    public var onlyStepsInUse = false
    public var p3Block = false

    public init(darkSwitch: DarkSwitch = .both, darkSelector: String = "[data-theme=\"dark\"]",
                lightSelector: String = "[data-theme=\"light\"]", prefix: String = "", onlyStepsInUse: Bool = false,
                p3Block: Bool = false) {
        self.darkSwitch = darkSwitch
        self.darkSelector = darkSelector
        self.lightSelector = lightSelector
        self.prefix = prefix
        self.onlyStepsInUse = onlyStepsInUse
        self.p3Block = p3Block
    }
}

/// CSS custom properties (doc 05, 8.1), file koppsa-tokens.css. Uses effective refs.
public enum CSSExporter {
    public static let fileName = "koppsa-tokens.css"

    public static func export(_ system: TokenSystem, context: ExportContext, options: CSSOptions,
                              colorFormat: ColorFormat = .both) throws -> String {
        let p = options.prefix
        guard p.isEmpty || p.range(of: "^[a-z][a-z0-9-]*$", options: .regularExpression) != nil else {
            throw TokenError.invalidPrefix(p)
        }
        try NumberFormat.checkSelector(options.darkSelector)
        try NumberFormat.checkSelector(options.lightSelector)
        let v = p.isEmpty ? "--color-" : "--\(p)-color-"

        let steps = NumberFormat.steps(system, onlyInUse: options.onlyStepsInUse)
        var lines = NumberFormat.header(system, context)
        let groups = NumberFormat.primitiveGroups(system, onlyInUse: options.onlyStepsInUse)
        func primitives(indent: String, _ value: (OKLCH) -> String) -> [String] {
            groups.flatMap { g in
                g.entries.map { "\(indent)\(v)\(NumberFormat.primitiveName(g, $0.key)): \(value($0.colour));" }
            }
        }
        func semantic(_ mode: Mode, indent: String) -> [String] {
            system.semantic.map { t in
                let name = t.name.replacingOccurrences(of: ".", with: "-")
                return "\(indent)\(v)\(name): var(\(v)\(NumberFormat.primitive(system, NumberFormat.effective(system, t, mode))));"
            }
        }

        switch colorFormat {
        case .both:
            lines += ["", "/* Primitives, hex for every browser */", ":root {"]
            lines += primitives(indent: "  ", NumberFormat.hex)
            lines += ["}", "", "/* Primitives, OKLCH where supported */", "@supports (color: oklch(0% 0 0)) {", "  :root {"]
            lines += primitives(indent: "    ", NumberFormat.oklch)
            lines += ["  }", "}"]
        case .hex:
            lines += ["", "/* Primitives, hex for every browser */", ":root {"]
            lines += primitives(indent: "  ", NumberFormat.hex)
            lines.append("}")
        case .oklch:
            lines += ["", "/* Primitives, OKLCH */", ":root {"]
            lines += primitives(indent: "  ", NumberFormat.oklch)
            lines.append("}")
        }
        lines += ["", "/* Semantic, light */", ":root {"]
        lines += semantic(.light, indent: "  ")
        lines.append("}")

        if options.darkSwitch != .attribute {
            let selector = options.darkSwitch == .both ? ":root:not(\(options.lightSelector))" : ":root"
            lines += ["", "/* Semantic, dark (system setting) */", "@media (prefers-color-scheme: dark) {", "  \(selector) {"]
            lines += semantic(.dark, indent: "    ")
            lines += ["  }", "}"]
        }
        if options.darkSwitch != .system {
            lines += ["", "/* Semantic, dark (explicit) */", "\(options.darkSelector) {"]
            lines += semantic(.dark, indent: "  ")
            lines.append("}")
        }

        if options.p3Block {
            let wide = zip(system.ramps, steps).flatMap { ramp, list in
                list.filter { NumberFormat.isOutsideSRGB(ramp.color(at: $0)) }.map {
                    "    \(v)\(ramp.name)-\(ramp.stepNumbers[$0]): \(NumberFormat.displayP3(ramp.color(at: $0)));"
                }
            }
            if !wide.isEmpty {
                lines += ["", "/* Primitives, Display P3 where the screen supports it */", "@media (color-gamut: p3) {", "  :root {"]
                lines += wide
                lines += ["  }", "}"]
            }
        }
        return NumberFormat.file(lines)
    }
}
