import SwiftUI

/// The web header reserves the middle of its 52 pt row for the native switcher.
struct StudioHeader: ToolbarContent {
    let studio: StudioSession
    let language: String

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            item.sharedBackgroundVisibility(.hidden)
        } else {
            item
        }
    }

    private var item: some ToolbarContent {
        ToolbarItem(placement: .principal) { StudioPageSwitch(studio: studio, language: language) }
    }
}

private struct StudioPageSwitch: View {
    @ObservedObject var studio: StudioSession
    let language: String
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private let segment: CGFloat = 112
    private let ink = Color(red: 0.14, green: 0.14, blue: 0.13)

    var body: some View {
        let covered = studio.modalPages.contains(studio.page)
        switcher
            .environment(\.colorScheme, .light)
            .accessibilityRepresentation { StudioPagePicker(studio: studio) }
            .disabled(covered)
            .opacity(covered ? 0 : 1)
            .allowsHitTesting(!covered)
            .accessibilityHidden(covered)
    }

    @ViewBuilder private var switcher: some View {
        if #available(macOS 26.0, *), !reduceTransparency, contrast == .standard {
            buttons.glassEffect(.regular.interactive(), in: Capsule())
                .overlay { Capsule().strokeBorder(ink.opacity(0.12)).allowsHitTesting(false) }
        } else {
            buttons.background(.white, in: Capsule())
                .overlay { Capsule().strokeBorder(ink.opacity(contrast == .increased ? 0.8 : 0.25)) }
        }
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            ForEach(StudioPage.tabs, id: \.self) { page in
                let selected = studio.page == page
                Button { studio.navigate(page) } label: {
                    HStack(spacing: language == "en" ? 4 : 6) {
                        Image(systemName: page == .palette ? "square.grid.2x2" : "photo")
                        Text(page.name)
                            .minimumScaleFactor(0.85)
                    }
                    .font(.system(size: language == "en" ? 12 : 13, weight: selected ? .semibold : .medium))
                    .foregroundStyle(selected ? Color.white : ink)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(width: segment, height: 30)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .background(alignment: studio.page == .palette ? .leading : .trailing) {
            Capsule().fill(ink).frame(width: segment)
        }
        .padding(3)
    }
}
