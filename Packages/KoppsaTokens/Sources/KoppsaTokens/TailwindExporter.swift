import Foundation
import KoppsaColor

public struct TailwindOptions: Sendable, Hashable, Codable {
    public var darkSwitch: DarkSwitch = .both
    public var darkSelector = "[data-theme=\"dark\"]"
    public var lightSelector = "[data-theme=\"light\"]"
    /// Adds "--color-*: initial;" at the top of @theme.
    public var replaceDefaultColors = false

    public init(darkSwitch: DarkSwitch = .both, darkSelector: String = "[data-theme=\"dark\"]",
                lightSelector: String = "[data-theme=\"light\"]", replaceDefaultColors: Bool = false) {
        self.darkSwitch = darkSwitch
        self.darkSelector = darkSelector
        self.lightSelector = lightSelector
        self.replaceDefaultColors = replaceDefaultColors
    }
}

/// Tailwind v4 theme (doc 05, 8.2), file koppsa-theme.css, imported after `@import "tailwindcss";`. Uses effective
/// refs.
public enum TailwindExporter {
    public static let fileName = "koppsa-theme.css"

    /// Tailwind names of the default semantic tokens (doc 05, 8.2).
    public static let names: [String: String] = [
        "bg": "page", "surface": "surface", "surface.strong": "surface-strong", "border": "line",
        "border.strong": "line-strong", "text.primary": "fg", "text.secondary": "fg-secondary", "text.muted": "fg-muted",
        "text.inverse": "fg-inverse", "text.accent": "fg-accent", "text.on-accent": "fg-on-accent", "accent": "accent",
        "accent.hover": "accent-hover", "accent.pressed": "accent-pressed", "accent.subtle": "accent-subtle",
        "focus.ring": "ring-focus",
    ]

    /// The Tailwind name of a token: the table for default tokens, the name with dots as hyphens for custom ones.
    public static func name(of token: SemanticToken) -> String {
        if TokenSystem.customNumber(token.id) == nil, let n = names[token.id] { return n }
        return token.name.replacingOccurrences(of: ".", with: "-")
    }

    public static func export(_ system: TokenSystem, context: ExportContext, options: TailwindOptions,
                              colorFormat: ColorFormat = .both) throws -> String {
        try NumberFormat.checkSelector(options.darkSelector)
        try NumberFormat.checkSelector(options.lightSelector)
        var taken = Set<String>()
        let groups = NumberFormat.primitiveGroups(system, onlyInUse: false)
        for g in groups { for e in g.entries { taken.insert(NumberFormat.primitiveName(g, e.key)) } }
        for t in system.semantic {
            let n = name(of: t)
            guard taken.insert(n).inserted else { throw TokenError.tailwindNameCollision(n) }
        }

        let dark = options.darkSelector, light = options.lightSelector
        var lines = NumberFormat.header(system, context)
        switch options.darkSwitch {
        case .system:
            break
        case .attribute:
            lines += ["", "@custom-variant dark (&:where(\(dark), \(dark) *));"]
        case .both:
            lines += ["", "@custom-variant dark {", "  &:where(\(dark), \(dark) *) {", "    @slot;", "  }",
                      "  @media (prefers-color-scheme: dark) {", "    &:where(:root:not(\(light)), :root:not(\(light)) *) {",
                      "      @slot;", "    }", "  }", "}"]
        }

        lines += ["", "@theme {"]
        if options.replaceDefaultColors { lines.append("  --color-*: initial;") }
        for g in groups {
            for e in g.entries {
                let value = colorFormat == .hex ? NumberFormat.hex(e.colour) : NumberFormat.oklch(e.colour)
                lines.append("  --color-\(NumberFormat.primitiveName(g, e.key)): \(value);")
            }
        }
        lines.append("}")

        func variables(_ mode: Mode, indent: String) -> [String] {
            system.semantic.map { t in
                "\(indent)--kp-\(name(of: t)): var(--color-\(NumberFormat.primitive(system, NumberFormat.effective(system, t, mode))));"
            }
        }
        lines += ["", ":root {"]
        lines += variables(.light, indent: "  ")
        lines.append("}")
        if options.darkSwitch != .attribute {
            let selector = options.darkSwitch == .both ? ":root:not(\(light))" : ":root"
            lines += ["", "@media (prefers-color-scheme: dark) {", "  \(selector) {"]
            lines += variables(.dark, indent: "    ")
            lines += ["  }", "}"]
        }
        if options.darkSwitch != .system {
            lines += ["", "\(dark) {"]
            lines += variables(.dark, indent: "  ")
            lines.append("}")
        }

        lines += ["", "@theme inline {"]
        lines += system.semantic.map { "  --color-\(name(of: $0)): var(--kp-\(name(of: $0)));" }
        lines.append("}")
        return NumberFormat.file(lines)
    }
}
