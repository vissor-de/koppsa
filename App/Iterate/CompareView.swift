import KoppsaColor
import KoppsaEngine
import SwiftUI

/// Compare branches (screen 16), in place of Iterate's cards: New branch and Done comparing, the branch graph, then
/// one column per branch with its strip, five figures and their difference from main.
struct CompareView: View {
    typealias M = KMetrics.Compare
    typealias I = KMetrics.Iterate
    let session: PaletteSession
    let model: CompareModel
    let header: AnyView
    /// The branch whose name is being edited in place (Group 7A), and the typed name.
    @State private var renaming: UUID?
    @State private var draft = ""
    @FocusState private var nameFocused: Bool
    /// Each branch's ⋯ button, for its menu (A6).
    @State private var moreAnchors = KMenuAnchors()

    var body: some View {
        VStack(alignment: .leading, spacing: I.gap) {
            header
            VStack(alignment: .leading, spacing: M.historyGap) {
                HStack {
                    Text("History").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    Spacer(minLength: KMetrics.Space.x8)
                    Text(CompareModel.note).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                }
                BranchGraphView(graph: model.graph)
                    .frame(height: M.graphHeight)
            }
            .padding(M.historyPadding)
            .kCard(radius: M.historyRadius)
            HStack(alignment: .top, spacing: M.columnGap) {
                ForEach(model.columns) { column($0) }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The column's buttons: Current, or Continue here and Make main; then More (Rename, Make main).
    func buttons(_ b: BranchModel, makeMain: Bool) -> some View {
        HStack(spacing: M.buttonGap) {
            if b.isCurrent {
                Button {} label: {
                    Icon(.check, size: KMetrics.Button.iconSize)
                    Text("Current")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
                .allowsHitTesting(false)
                .accessibilityAddTraits(.isSelected)
            } else {
                Button { Task { await session.switchBranch(to: b.head) } } label: { Text("Continue here") }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .medium))
                if makeMain, !b.isMain {
                    Button { session.makeMain(b.head) } label: { Text("Make main") }
                        .buttonStyle(KButtonStyle(kind: .primary, size: .medium))
                }
            }
            // More holds the branch's menu: Rename and Make main. A6: an AppKit menu placed under the button, 6
            // below, right edges aligned, as every ⋯ menu.
            Button { openMore(b) } label: {
                Icon(.dots, size: M.moreIcon).foregroundStyle(KColor.textSecondary)
                    .frame(width: M.more, height: M.more)
                    .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                    .kGradientStroke(Circle(), .card)
                    .contentShape(Circle())
            }
            .buttonStyle(KStateButtonStyle(focus: .circle))
            .focusEffectDisabled()
            .background(KMenuAnchor(key: b.head, anchors: moreAnchors))
            .fixedSize()
            .accessibilityLabel("More")
        }
        .fixedSize()
    }

    private func column(_ c: CompareColumn) -> some View {
        let b = c.branch
        let shape = RoundedRectangle(cornerRadius: M.columnRadius, style: .continuous)
        let cards = cards(b.strip)
        return VStack(alignment: .leading, spacing: M.columnInner) {
            HStack {
                HStack(spacing: M.headerGap) {
                    Icon(.gitBranch, size: M.headerIcon).foregroundStyle(KColor.textSecondary)
                    name(b)
                    Text(b.label).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: KMetrics.Space.x8)
                Text("\(b.changes) \(b.changes == 1 ? "change" : "changes")").textStyle(KType.caption)
                    .foregroundStyle(KColor.textSecondary)
            }
            .padding(M.headerPadding)
            .contextMenu { branchMenu(b) }
            KSwatchStrip(colours: cards.map { KTrackGradient.colour($0.colour) }, radius: M.stripRadius) { i in
                Text(session.displayHex(cards[i].hex)).textStyle(KType.mono10)
                    .foregroundStyle(KTrackGradient.colour(cards[i].label))
                    .padding(M.stripHexPadding)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            // 230 as drawn; shorter when the window is (F1), the spacer below giving way first.
            .frame(minHeight: 0, maxHeight: M.stripHeight)
            .accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(c.metrics, id: \.title) { m in
                    HStack(spacing: 0) {
                        Text(m.title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        Spacer(minLength: KMetrics.Space.x8)
                        Text(m.value).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
                        Text(m.delta ?? "").textStyle(KType.monoKey)
                            .foregroundStyle(m.rising ? KColor.glowFrom : KColor.compareDeltaDown)
                            .frame(width: M.deltaWidth, alignment: .trailing)
                    }
                    .frame(height: M.figureRow)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, M.figuresInset)
            Spacer(minLength: 0).layoutPriority(-1)
            // Screen 49's rule: where the column is too narrow for every button, Make main leaves the row (More
            // keeps it); no button is squeezed (D95).
            ViewThatFits(in: .horizontal) {
                buttons(b, makeMain: true)
                buttons(b, makeMain: false)
            }
            .focusEffectDisabled()
        }
        .padding(M.columnPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .kCard(radius: M.columnRadius)
        .overlay {
            if b.isCurrent {
                shape.strokeBorder(KColor.proposalSelected, lineWidth: M.currentOutline).allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(b.name), \(b.label), \(b.changes) changes")
    }

    /// The branch name; a double-click edits it in place: return saves, esc keeps the name, clicking away saves
    /// what was typed.
    @ViewBuilder private func name(_ b: BranchModel) -> some View {
        if renaming == b.head {
            TextField("", text: $draft)
                .textFieldStyle(.plain)
                .textStyle(KType.sectionTitle)
                .foregroundStyle(KColor.textPrimary)
                .focused($nameFocused)
                // Audit 2, I80: focus once the field is there, as Your library's rename field does.
                .onAppear { nameFocused = true }
                .onSubmit { endRename(save: true) }
                .onChange(of: nameFocused) { _, focused in if !focused { endRename(save: true) } }
                .escapeLayer(.field, active: true) { endRename(save: false); return true }
                .accessibilityLabel("Branch name")
        } else {
            Text(b.name).textStyle(KType.sectionTitle).foregroundStyle(KColor.textPrimary).lineLimit(1)
                .onClick { n in if KClick.isDouble(n) { beginRename(b) } }
        }
    }

    @ViewBuilder private func branchMenu(_ b: BranchModel) -> some View {
        Button("Rename") { beginRename(b) }
        Button("Make main") { session.makeMain(b.head) }
            .disabled(b.isMain)
    }

    private func openMore(_ b: BranchModel) {
        guard let view = moreAnchors.views[b.head] else { return }
        let menu = NSMenu(title: "More")
        menu.autoenablesItems = false
        menu.addItem(KMenuPopUp.item("Rename") { beginRename(b) })
        menu.addItem(KMenuPopUp.item("Make main", enabled: !b.isMain) { session.makeMain(b.head) })
        KMenuPopUp.show(menu, under: view)
    }

    private func beginRename(_ b: BranchModel) {
        draft = b.name
        renaming = b.head
    }

    private func endRename(save: Bool) {
        guard let head = renaming else { return }
        renaming = nil
        if save { session.renameBranch(head, to: draft) }
    }

    /// The strip's colours as cards, so each gets its hex and ink as on Iterate.
    private func cards(_ colours: [OKLCH]) -> [IterateCard] {
        let tones = colours.map { Tone(color: $0, weight: 1) }
        guard let p = try? Palette(name: "", tones: tones, source: .manual) else { return [] }
        return IterateCard.cards(p, naming: nil)
    }
}

/// Screen 16's graph: main along the top, each other branch leaving it on its own lane, a dot per change, the
/// current head larger and white, each branch named at its head.
struct BranchGraphView: View {
    typealias M = KMetrics.Compare
    let graph: BranchGraph
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            // The 1040 wide drawing, scaled down to fit and centred, never up.
            let scale = min(size.width / M.graphWidth, size.height / M.graphHeight, 1)
            let dx = (size.width - M.graphWidth * scale) / 2
            context.translateBy(x: dx, y: (size.height - M.graphHeight * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            func x(_ f: Double) -> CGFloat { M.nodeStart + CGFloat(f) * (M.nodeEnd - M.nodeStart) }
            func y(_ lane: Int) -> CGFloat { M.laneY[min(lane, M.laneY.count - 1)] }
            func colour(_ lane: Int) -> Color {
                switch lane {
                case 0: KColor.compareGraphNodeToken.color(scheme)
                case 1: KColor.glowFromToken.color(scheme)
                default: KColor.compareDeltaDownToken.color(scheme)
                }
            }
            func opacity(_ lane: Int) -> Double { lane >= 2 ? M.secondLaneOpacity : 1 }

            var main = Path()
            main.move(to: CGPoint(x: M.lineStart, y: y(0)))
            main.addLine(to: CGPoint(x: M.lineEnd, y: y(0)))
            context.stroke(main, with: .color(KColor.compareGraphLineToken.color(scheme)), lineWidth: M.lineWidth)
            for (i, lane) in graph.lanes.enumerated() where i > 0 {
                guard let forkX = lane.forkX else { continue }
                let start = CGPoint(x: x(forkX), y: y(lane.forkLane))
                var p = Path()
                p.move(to: start)
                p.addCurve(to: CGPoint(x: start.x + M.forkRun, y: y(i)),
                           control1: CGPoint(x: start.x + M.forkControl, y: start.y),
                           control2: CGPoint(x: start.x + M.forkControl, y: y(i)))
                p.addLine(to: CGPoint(x: max(x(lane.headX), start.x + M.forkRun), y: y(i)))
                context.stroke(p, with: .color(colour(i).opacity(opacity(i))), lineWidth: M.lineWidth)
            }
            let window = KColor.bgWindowToken.color(scheme)
            for node in graph.nodes {
                let c = CGPoint(x: x(node.x), y: y(node.lane))
                let current = node.isHead && graph.lanes.indices.contains(node.lane) && graph.lanes[node.lane].isCurrent
                if current {
                    let r = M.currentDot
                    context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(KColor.textPrimaryToken.color(scheme)))
                } else if node.isHead {
                    let r = M.headDot
                    context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                                 with: .color(colour(node.lane)))
                } else {
                    let r = M.dot
                    let dot = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                    context.fill(dot, with: .color(window))
                    context.stroke(dot, with: .color(colour(node.lane)), lineWidth: M.dotRim)
                }
            }
            for (i, lane) in graph.lanes.enumerated() where i > 0 {
                let p = CGPoint(x: x(lane.headX) + M.nameOffset.x, y: y(i) + M.nameOffset.y)
                context.draw(Text(lane.name).font(.custom("Geist-Regular", size: M.graphName))
                    .foregroundStyle(KColor.textSecondaryToken.color(scheme)), at: p, anchor: .bottomLeading)
            }
            if let source = graph.source {
                context.draw(Text(source).font(.custom("GeistMono-Regular", size: M.graphSource))
                    .foregroundStyle(KColor.textHintToken.color(scheme)), at: M.sourcePoint, anchor: .bottomLeading)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Branch graph")
        .accessibilityValue(graph.lanes.map(\.name).joined(separator: ", "))
    }
}
