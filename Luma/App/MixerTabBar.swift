// Adapted from Poster Lab 1.1.1, PosterTabBar in ios-app/View/ContentView.swift.
// Copyright (c) 2026 gerdaroot and Johnny Franks. See Notices/PosterLab-LICENSE.txt.

#if os(iOS)
import SwiftUI
import UIKit

struct MixerTabItem: Identifiable {
    let id: AppTab
    let title: LocalizedStringKey
    let icon: String

    static let music: [Self] = [
        .init(id: .home, title: "Home", icon: "house.fill"),
        .init(id: .discover, title: "Discover", icon: "square.grid.2x2.fill"),
        .init(id: .radio, title: "Radio", icon: "dot.radiowaves.left.and.right"),
        .init(id: .library, title: "Library", icon: "music.note.square.stack.fill"),
        .init(id: .search, title: "Search", icon: "magnifyingglass")
    ]

    static func video(subscriptions: Bool) -> [Self] {
        var items = [Self(id: .videos, title: "Home", icon: "play.rectangle.fill")]
        if subscriptions {
            items.append(.init(id: .subscriptions, title: "Subscriptions", icon: "person.2.crop.square.stack.fill"))
        }
        items.append(.init(id: .watched, title: "Library", icon: "rectangle.stack.fill"))
        items.append(.init(id: .videoSearch, title: "Search", icon: "magnifyingglass"))
        return items
    }
}

struct MixerTabBar: View {
    let items: [MixerTabItem]
    let selected: AppTab
    let select: (AppTab) -> Void
    @Namespace private var tabNS
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = 9

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let active = selected == item.id
                Button {
                    // Siri and deep links move the selection silently.
                    if !active {
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    }
                    select(item.id)
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: item.icon)
                            .font(.system(size: 17, weight: .medium))
                            .symbolRenderingMode(.hierarchical)
                        Text(item.title)
                            .font(.system(size: min(labelSize, 13), weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(contrast == .increased ? 0.95 : 0.64)))
                    .brightness(active && scheme == .light ? -0.16 : 0)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                    .background {
                        if active {
                            Capsule()
                                .fill(.tint)
                                .opacity(contrast == .increased ? 0.23 : 0.12)
                                .matchedGeometryEffect(id: "tabPill", in: tabNS)
                                .padding(.horizontal, 4)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(item.title))
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("mixer.tab.\(item.id)")
            }
        }
        .padding(6)
        .background {
            Group {
                if solid {
                    Capsule().fill(Color(uiColor: .secondarySystemBackground))
                } else {
                    Capsule().fill(.clear).glassEffect(.clear, in: Capsule())
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(scheme == .dark ? 0.22 : 0.10), radius: 16, y: 8)
            .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
