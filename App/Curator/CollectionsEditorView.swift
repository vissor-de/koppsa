import KoppsaLibrary
import SwiftUI

/// The collections editor (doc 04 5.2). No screen draws it, so it is made from screen 29's parts: the header with
/// its actions, an editor card per collection (title, id, description, palettes as chips with the cover filled),
/// the + chip to add a library palette, and the collection rules' problems in the danger colour. Save writes
/// library/collections.json; it is off while a rule fails or nothing changed.
struct CollectionsEditorView: View {
    typealias M = KMetrics.Curator
    var session: PaletteSession?
    let service: CuratorService
    @State private var model: CuratorCollections?
    @State private var saveError = false
    /// Audit 2, I25: the repo was looked for; until then no "No repo folder" card.
    @State private var looked = false
    /// The collection New collection just made.
    @State private var created: String?

    var body: some View {
        VStack(alignment: .leading, spacing: M.gap) {
            if let model {
                header(model)
                VStack(alignment: .leading, spacing: M.columnGap) {
                    ForEach(model.collections, id: \.id) {
                        CollectionCard(model: model, collection: $0, focusesTitle: $0.id == created)
                    }
                }
            } else {
                // B110: no blank panel: the header and the way to choose the repo folder.
                Text("Collections").textStyle(KType.title3).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if looked { CuratorRepoPrompt(service: service) { model = service.openCollectionsEditor() } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            service.openPage()
            model = service.openCollectionsEditor()
            looked = true
        }
    }

    private func header(_ model: CuratorCollections) -> some View {
        HStack {
            Text("Collections").textStyle(KType.title3).foregroundStyle(KColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: M.headerButtonGap)
            HStack(spacing: M.headerButtonGap) {
                // Audit 2, I25: a new collection's title takes focus, ready to be named.
                Button { created = model.create(title: "New collection") } label: {
                    Icon(.plus, size: KMetrics.Button.iconSize)
                    Text("New collection")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                Button { save(model) } label: {
                    Icon(.check, size: KMetrics.Button.iconSize)
                    Text("Save")
                }
                .buttonStyle(KButtonStyle(kind: .primary, size: .action))
                .disabled(!model.hasChanges || !model.issues.isEmpty)
            }
        }
    }

    private func save(_ model: CuratorCollections) {
        // Audit 2, I66: a failure is an error toast; a save says so.
        let saved = Self.save({ try model.save() }, reload: { service.reloadLibrary() },
                              notice: { text in session?.toastCenter.push(.message(text), kind: .error) })
        if saved { session?.toastCenter.push(.message(Self.savedText), kind: .info) }
    }

    /// B111: Save writes collections.json and reads the library again; a failure is said in the error toast (and
    /// logged), and nothing is lost: the edits stay so Save can run again.
    @discardableResult static func save(_ write: () throws -> Void, reload: () -> Void,
                                        notice: (String) -> Void) -> Bool {
        do {
            try write()
            reload()
            return true
        } catch {
            AppServices.log.error("Collections not saved: \(String(describing: error), privacy: .public)")
            notice(failureText(error))
            return false
        }
    }

    static let savedText = "Saved the collections"

    static func failureText(_ error: any Error) -> String {
        let reason = (error as? LocalizedError)?.errorDescription ?? (error as NSError).localizedDescription
        return "Collections not saved. \(reason)"
    }
}

/// One collection: title (editable), id, description, its palettes in order (click sets the cover; the menu moves
/// or removes one), the + chip, and its problems.
private struct CollectionCard: View {
    typealias M = KMetrics.Curator
    let model: CuratorCollections
    let collection: KoppsaLibrary.Collection
    var focusesTitle = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: M.cardGap) {
            HStack(alignment: .firstTextBaseline, spacing: M.nameGap) {
                TextField("", text: Binding(get: { collection.title }, set: { model.rename(collection.id, title: $0) }))
                    .textFieldStyle(.plain)
                    .textStyle(KType.subheading)
                    .foregroundStyle(KColor.textPrimary)
                    .focused($titleFocused)
                    .onAppear { if focusesTitle { titleFocused = true } }
                    .accessibilityLabel("Title")
                Text(collection.id).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
            }
            TextField("", text: Binding(get: { collection.description }, set: { model.setDescription(collection.id, $0) }),
                      prompt: Text("Description").foregroundStyle(KColor.textTertiary))
                .textFieldStyle(.plain)
                .textStyle(KType.callout)
                .foregroundStyle(KColor.textSecondary)
                .accessibilityLabel("Description")
            CuratorFlow(spacing: M.chipGap) {
                ForEach(collection.palettes, id: \.self) { chip($0) }
                plus
            }
            let problems = model.issues.filter { $0.message.contains("\u{201C}\(collection.id)\u{201D}") }
            ForEach(problems, id: \.message) { issue in
                Text(issue.message).textStyle(KType.caption).foregroundStyle(KColor.dangerText)
            }
        }
        .padding(M.cardPadding)
        .kCard(radius: M.cardRadius)
        .contextMenu {
            Button("Move up") { model.move(collection.id, by: -1) }
            Button("Move down") { model.move(collection.id, by: 1) }
            Divider()
            Button("Delete collection") { model.delete(collection.id) }
        }
    }

    private func name(_ id: String) -> String { model.palettes.first { $0.id == id }?.name ?? id }

    private func chip(_ id: String) -> some View {
        let cover = collection.cover == id
        let shape = Capsule()
        return Button { model.setCover(collection.id, id) } label: {
            Text(name(id))
                .textStyle(cover ? KType.captionStrong : KType.caption)
                .foregroundStyle(cover ? KColor.textPrimary : KColor.textSecondary)
                .padding(.horizontal, M.chipPaddingX)
                .frame(height: M.chipHeight)
                // Audit 2, I57: a chip's well steps on hover as a row on it does; the cover keeps its fill.
                .kRowHover(selected: cover, radius: M.chipHeight / 2, surface: KColor.wellToken)
                .background { if cover { KGradient.primaryFill.clipShape(shape) } else { shape.fill(KColor.well) } }
                .overlay { if !cover { shape.strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline) } }
                .contentShape(shape)
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .capsule))
        .contextMenu {
            Button("Set as cover") { model.setCover(collection.id, id) }
            Button("Move left") { model.move(id, in: collection.id, by: -1) }
            Button("Move right") { model.move(id, in: collection.id, by: 1) }
            Divider()
            Button("Remove") { model.remove(id, from: collection.id) }
        }
        .accessibilityLabel(name(id))
        .accessibilityValue(cover ? "Cover" : "")
        .help("\(id)\(cover ? " · cover" : "")")
    }

    private var plus: some View {
        let more = model.palettes.filter { !collection.palettes.contains($0.id) }
        return Menu {
            ForEach(more, id: \.id) { p in Button("\(p.name) · \(p.id)") { model.add(p.id, to: collection.id) } }
        } label: {
            Icon(.plus, size: M.plusIcon).foregroundStyle(KColor.textSecondary)
                .frame(width: M.chipHeight, height: M.chipHeight)
                .overlay {
                    Circle().strokeBorder(KColor.menuStroke,
                                          style: StrokeStyle(lineWidth: KMetrics.Stroke.hairline, dash: [M.dash, M.dash]))
                }
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(more.isEmpty)
        .accessibilityLabel("Add a palette")
    }
}
