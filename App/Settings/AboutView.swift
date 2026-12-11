import AppKit
import SwiftUI

/// About Koppsa (doc 07 6.10; screen 70): the icon, name and version from the bundle, the line, the four links, the
/// credits and the maker.
struct AboutView: View {
    @Environment(\.openURL) private var openURL

    private typealias M = KMetrics.About
    private typealias C = AboutCopy

    var body: some View {
        VStack(spacing: M.gap) {
            Color.clear.frame(height: M.lightsRowHeight).accessibilityHidden(true)
            icon
            VStack(spacing: M.nameGap) {
                Text(C.name).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
                Text(C.version(bundle: .main)).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
            }
            Text(C.tagline).textStyle(KType.calloutRelaxed).foregroundStyle(KColor.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: M.taglineWidth)
                .fixedSize(horizontal: false, vertical: true)
            links
            credits
            Text(C.madeBy).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
        }
        .padding(.top, M.paddingTop)
        .padding([.horizontal, .bottom], M.padding)
        .frame(width: M.width)
        .fixedSize(horizontal: false, vertical: true)
        .background { KPanelFill(wash: .dialog).ignoresSafeArea() }
        .background(DialogWindowChrome(title: "About Koppsa", leading: M.padding,
                                       centreY: M.paddingTop + M.lightsRowHeight / 2))
    }

    private var icon: some View {
        let shape = RoundedRectangle(cornerRadius: M.iconRadius, style: .continuous)
        return Image("koppsa-symbol").renderingMode(.template).resizable()
            .frame(width: M.symbol, height: M.symbol)
            .foregroundStyle(KColor.textPrimary)
            .frame(width: M.icon, height: M.icon)
            .background(LinearGradient(colors: [KColor.aboutIconTop, KColor.aboutIconBottom], startPoint: .top,
                                       endPoint: .bottom), in: shape)
            .overlay(shape.strokeBorder(KColor.aboutIconBorder, lineWidth: KMetrics.Stroke.hairline))
            .accessibilityHidden(true)
    }

    private var links: some View {
        let columns = [GridItem(.flexible(), spacing: M.linkGap), GridItem(.flexible(), spacing: M.linkGap)]
        return LazyVGrid(columns: columns, spacing: M.linkGap) {
            ForEach(C.links, id: \.title) { link in
                Button { openURL(link.url) } label: {
                    HStack(spacing: M.linkIconGap) {
                        Icon(link.icon, size: M.linkIcon).foregroundStyle(KColor.textSecondary)
                        Text(link.title).textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, M.linkPaddingX)
                    .frame(height: M.linkHeight)
                    .overlay(RoundedRectangle(cornerRadius: M.linkRadius, style: .continuous)
                        .strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline).allowsHitTesting(false))
                    .contentShape(RoundedRectangle(cornerRadius: M.linkRadius, style: .continuous))
                }
                .buttonStyle(KRowButtonStyle(radius: M.linkRadius, surface: KColor.wellToken, drawsSurface: true))
                .accessibilityLabel(link.title)
                .accessibilityAddTraits(.isLink)
            }
        }
    }

    /// Built with: the two lines screen 70 draws. (The Fuji photo credit belongs to the website, not the app.)
    private var credits: some View {
        VStack(alignment: .leading, spacing: M.creditsGap) {
            Text(C.builtWith).textStyle(KType.captionStrong).foregroundStyle(KColor.textPrimary)
            ForEach(C.credits, id: \.self) { line in
                Text(line).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, M.creditsPaddingY)
        .padding(.horizontal, M.creditsPaddingX)
        .kCard(radius: M.creditsRadius)
    }
}
