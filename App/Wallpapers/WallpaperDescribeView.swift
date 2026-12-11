import AppKit
import KoppsaWallpaper
import SwiftUI

/// K6 (doc 10 5.6; screens 73 to 93): the "Describe it" ghost pill in the editor's header, after "From <palette>"
/// and drawn as it is (32 high, 8 before the sparkle, 10 after, 8 apart, 13 pt); ⌘J or a click opens the field row.
/// At the minimum window (87) only the sparkle shows, in a 32 pt circle, with "Describe it" as its label and tooltip.
struct WallpaperDescribePill: View {
    typealias M = KMetrics.Wallpaper
    let describe: WallpaperDescribeModel
    var iconOnly = false

    var body: some View {
        Button { describe.open() } label: {
            HStack(spacing: M.fromGap) {
                Icon(.sparkles, size: M.fromChevron).foregroundStyle(KColor.wallpaperDescribeSparkle)
                if !iconOnly {
                    Text("Describe it").textStyle(KType.callout)
                    Text("⌘J").textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
                }
            }
            .foregroundStyle(KColor.textPrimary)
            .padding(.leading, iconOnly ? 0 : M.fromLeading)
            .padding(.trailing, iconOnly ? 0 : M.fromTrailing)
            .frame(width: iconOnly ? M.fromHeight : nil, height: M.fromHeight)
            .background { KGhostFill().clipShape(Capsule().inset(by: 1)) }
            .kGradientStroke(Capsule(), .card)
            .contentShape(Capsule())
        }
        .buttonStyle(KStateButtonStyle(focus: iconOnly ? .circle : .capsule))
        .focusEffectDisabled()
        .fixedSize()
        .help(iconOnly ? "Describe it (⌘J)" : "Describe the wallpaper in words (⌘J)")
        .accessibilityLabel("Describe it")
    }
}

/// The field row under the header (screen 92) and, after Return, the applied row (screen 93), with the line under
/// each.
struct WallpaperDescribeRow: View {
    typealias M = KMetrics.Wallpaper
    let describe: WallpaperDescribeModel

    var body: some View {
        VStack(alignment: .leading, spacing: M.editorGap - M.describeLineOverlap) {
            field
            line
        }
        .escapeLayer(.field, active: describe.isOpen) {
            describe.close()
            return true
        }
    }

    private var field: some View {
        let applied = describe.applied != nil
        return HStack(spacing: M.describeGap) {
            Icon(.sparkles, size: M.describeIcon).foregroundStyle(KColor.wallpaperDescribeSparkle)
            WallpaperDescribeTextField(describe: describe)
                .frame(maxWidth: .infinity)
                .opacity(describe.running ? KMetrics.Control.disabledOpacity : 1)
            if let _ = describe.applied {
                undoButton
            } else {
                Text(describe.engineLabel).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                    .fixedSize()
                if describe.running {
                    ProgressView().controlSize(.mini).accessibilityLabel("Reading the description")
                } else {
                    Text("↵").textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
                }
            }
        }
        .padding(.leading, M.describeLeading)
        .padding(.trailing, M.describeTrailing)
        .frame(height: M.describeHeight)
        .background {
            if applied {
                Capsule().fill(KColor.wallpaperDescribeBottom)
            } else {
                Capsule().fill(LinearGradient(colors: [KColor.wallpaperDescribeTop, KColor.wallpaperDescribeBottom],
                                              startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay {
            if applied {
                Capsule().strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline)
            } else {
                GeometryReader { geo in
                    Capsule().strokeBorder(KGradient.glow.linear(in: geo.size), lineWidth: KMetrics.Stroke.hairline)
                        .opacity(M.describeBorderOpacity)
                }
                .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Describe it")
    }

    private var undoButton: some View {
        Button { describe.undo() } label: {
            HStack(spacing: M.describeUndoGap) {
                Icon(.arrowBackUp, size: M.describeUndoIcon).foregroundStyle(KColor.textSecondary)
                Text("Undo")
                Text("⌘Z").textStyle(KType.monoKey).foregroundStyle(KColor.textHint)
            }
        }
        .buttonStyle(WallpaperPillButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .accessibilityLabel("Undo the description")
    }

    @ViewBuilder private var line: some View {
        HStack(spacing: M.describeLineGap) {
            if let applied = describe.applied {
                Icon(.check, size: M.describeCheck).foregroundStyle(KColor.statusOk)
                // Describe it: colour requests. What changed, in one sentence.
                Text(applied.summary).foregroundStyle(KColor.textPrimary).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: M.describeLineGap)
                Text("Palette unchanged: \(applied.paletteName)").foregroundStyle(KColor.textSecondary).lineLimit(1)
                    .fixedSize()
            } else if let failure = describe.failure {
                // Describe it: never silent. Why the last Return changed nothing.
                Text(failure.message).foregroundStyle(KColor.textSecondary).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: M.describeLineGap)
            } else {
                let s = describe.summary
                if let understood = s.understood {
                    Text(understood).lineLimit(1).fixedSize()
                    if !s.unknown.isEmpty {
                        Text("·").foregroundStyle(KColor.wallpaperDescribeDot)
                        (Text(WallpaperDescribeModel.list(s.unknown)).foregroundColor(KColor.textSecondary)
                         + Text(WallpaperDescribeModel.unknownTail(s.unknown.count)))
                            .lineLimit(1).truncationMode(.tail)
                    }
                } else {
                    Text(WallpaperDescribeModel.hint).lineLimit(1).truncationMode(.tail)
                }
                Spacer(minLength: M.describeLineGap)
                Text(WallpaperDescribeModel.scope).lineLimit(1).fixedSize()
            }
        }
        .textStyle(KType.caption)
        .foregroundStyle(describe.applied == nil ? KColor.textHint : KColor.textSecondary)
        .padding(.horizontal, M.describeLinePaddingX)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(describe.applied == nil ? [] : .updatesFrequently)
    }
}

/// The text field: an AppKit field so the words can be marked while they are typed (understood in the primary
/// text with a dotted underline, unknown greyed, stop words plain). Return reads it; Esc closes the row.
struct WallpaperDescribeTextField: NSViewRepresentable {
    let describe: WallpaperDescribeModel

    func makeCoordinator() -> Coordinator { Coordinator(describe: describe) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: describe.text)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = KType.body.nsFont
        field.textColor = KColor.textSecondaryToken.nsColor
        field.lineBreakMode = .byClipping
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.placeholderString = Self.placeholder
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Description")
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    static let placeholder = "Describe the wallpaper: calm, grainy, waves…"

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.describe = describe
        // Describe it: never silent. While the request runs the field is switched off and its hint says so.
        field.isEnabled = !describe.running
        field.placeholderString = describe.running ? WallpaperDescribeModel.busy : Self.placeholder
        if field.currentEditor() == nil, field.stringValue != describe.text { field.stringValue = describe.text }
        Self.mark(field, describe.marks, text: describe.text)
        if context.coordinator.focusRequest != describe.focusRequest {
            context.coordinator.focusRequest = describe.focusRequest
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
    }

    /// Colours the words as marked: in the field editor while typing (display only, the text is untouched), else
    /// the field's own string.
    static func mark(_ field: NSTextField, _ marks: WallpaperWordsResult?, text: String) {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        let attributes = Self.attributes(marks, text: text)
        if let editor = field.currentEditor() as? NSTextView, let layout = editor.layoutManager,
           (editor.string as NSString).length == ns.length {
            layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: full)
            layout.removeTemporaryAttribute(.underlineStyle, forCharacterRange: full)
            layout.removeTemporaryAttribute(.underlineColor, forCharacterRange: full)
            for (range, attrs) in attributes { layout.addTemporaryAttributes(attrs, forCharacterRange: range) }
        } else if field.currentEditor() == nil {
            let s = NSMutableAttributedString(string: text, attributes: [
                .font: KType.body.nsFont, .foregroundColor: KColor.textSecondaryToken.nsColor,
            ])
            for (range, attrs) in attributes { s.addAttributes(attrs, range: range) }
            field.attributedStringValue = s
        }
    }

    static func attributes(_ marks: WallpaperWordsResult?, text: String) -> [(NSRange, [NSAttributedString.Key: Any])] {
        guard let marks, marks.text == text else { return [] }
        // Spans count characters; the text system counts UTF-16 units.
        let count = text.count
        return marks.marks.compactMap { m in
            guard m.span.start >= 0, m.span.length > 0, m.span.start + m.span.length <= count else { return nil }
            let lo = text.index(text.startIndex, offsetBy: m.span.start)
            let hi = text.index(lo, offsetBy: m.span.length)
            let range = NSRange(lo..<hi, in: text)
            switch m.mark {
            case .understood:
                return (range, [
                    .foregroundColor: KColor.textPrimaryToken.nsColor,
                    .underlineStyle: NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue,
                    .underlineColor: KColor.textPrimaryToken.nsColor
                        .withAlphaComponent(KMetrics.Wallpaper.describeUnderlineOpacity),
                ])
            // Audit 4, A6 (decided): an unknown word in the secondary text colour only, no underline of any kind.
            case .unknown:
                return (range, [.foregroundColor: KColor.textSecondaryToken.nsColor])
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var describe: WallpaperDescribeModel
        var focusRequest = 0

        init(describe: WallpaperDescribeModel) { self.describe = describe }

        func controlTextDidChange(_ note: Notification) {
            guard let field = note.object as? NSTextField else { return }
            describe.textChanged(field.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                describe.submit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                describe.close()
                return true
            default:
                return false
            }
        }
    }
}
