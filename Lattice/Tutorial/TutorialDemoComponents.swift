import SwiftUI

/// Fixed geometry of the miniature phone screen used by the tutorial demos.
///
/// Demos lay their content out with fixed sizes so the animated finger can be positioned at
/// exact points on top of it.
enum DemoMetrics {
    static let screenWidth: CGFloat = 240
    static let screenHeight: CGFloat = 420
    static let tabBarHeight: CGFloat = 44
    /// Height of the area above the tab bar.
    static let contentHeight: CGFloat = screenHeight - tabBarHeight
    static let cornerRadius: CGFloat = 28
}

/// Where the demo finger is, and whether it's touching the screen.
struct DemoTouch: Equatable {
    var point: CGPoint
    var isPressed = true
    var isVisible = true

    static func hidden(at point: CGPoint) -> DemoTouch {
        DemoTouch(point: point, isPressed: false, isVisible: false)
    }
}

// MARK: - Screen

/// A miniature app screen: content, the tab bar, an optional cover (sheets and dialogs), and the finger.
struct DemoScreen<Content: View, Cover: View>: View {
    var tab: AppTab
    var badge: Int = 0
    var touch: DemoTouch
    @ViewBuilder var content: Content
    @ViewBuilder var cover: Cover

    var body: some View {
        ZStack(alignment: .topLeading) {
            LatticeTheme.background

            content
                .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.contentHeight, alignment: .topLeading)
                .clipped()

            DemoTabBar(selected: tab, badge: badge)
                .offset(y: DemoMetrics.contentHeight)

            cover

            TouchIndicator(touch: touch)
        }
        .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.screenHeight)
        .clipShape(.rect(cornerRadius: DemoMetrics.cornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: DemoMetrics.cornerRadius)
                .strokeBorder(LatticeTheme.border, lineWidth: 2)
        }
        .shadow(color: LatticeTheme.accent.opacity(0.25), radius: 20)
    }
}

extension DemoScreen where Cover == EmptyView {
    init(tab: AppTab, badge: Int = 0, touch: DemoTouch, @ViewBuilder content: () -> Content) {
        self.init(tab: tab, badge: badge, touch: touch, content: content, cover: { EmptyView() })
    }
}

/// The animated finger: a soft circle that shrinks and shows a ring while pressing.
struct TouchIndicator: View {
    let touch: DemoTouch

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(.white.opacity(0.5), lineWidth: 2)
                .frame(width: 44, height: 44)
                .scaleEffect(touch.isPressed ? 1 : 0.6)
                .opacity(touch.isPressed ? 1 : 0)
            Circle()
                .fill(.white.opacity(touch.isPressed ? 0.6 : 0.35))
                .overlay { Circle().strokeBorder(.white, lineWidth: 1.5) }
                .frame(width: 28, height: 28)
                .scaleEffect(touch.isPressed ? 0.85 : 1)
        }
        .shadow(color: .black.opacity(0.4), radius: 4)
        .position(touch.point)
        .opacity(touch.isVisible ? 1 : 0)
    }
}

/// A miniature copy of the app's tab bar.
struct DemoTabBar: View {
    let selected: AppTab
    let badge: Int

    private let tabs: [(tab: AppTab, icon: String)] = [
        (.home, "house"),
        (.products, "shippingbox"),
        (.messages, "message"),
        (.profile, "person.crop.circle"),
        (.tutorial, "questionmark.circle"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.tab) { item in
                Image(systemName: item.icon)
                    .font(.system(size: 16))
                    .foregroundStyle(item.tab == selected ? LatticeTheme.accent : LatticeTheme.secondaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .topTrailing) {
                        if item.tab == .messages && badge > 0 {
                            Text(badge, format: .number)
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(LatticeTheme.background)
                                .frame(minWidth: 14, minHeight: 14)
                                .background(LatticeTheme.newMessage, in: .capsule)
                                .offset(x: -8, y: 6)
                                .contentTransition(.numericText())
                        }
                    }
            }
        }
        .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.tabBarHeight)
        .background(LatticeTheme.cardBackground)
        .overlay(alignment: .top) {
            Rectangle().fill(LatticeTheme.border).frame(height: 1)
        }
    }
}

// MARK: - Mock pieces

/// Large navigation title, occupying y 12–44 of the screen.
struct DemoTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(LatticeTheme.primaryText)
            .frame(height: 32, alignment: .leading)
            .padding(.top, 12)
    }
}

/// A "‹ Back" navigation button, occupying y 12–32 of the screen.
struct MockBackButton: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "chevron.left")
            Text(title)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(LatticeTheme.accent)
        .frame(height: 20)
        .padding(.top, 12)
    }
}

/// A rounded card with a fixed height.
struct MockCard<Content: View>: View {
    var height: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: height, alignment: .topLeading)
            .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(LatticeTheme.border)
            }
    }
}

/// A full-width button, 216 × 40.
struct MockButton: View {
    let title: LocalizedStringKey
    let icon: String
    var isFilled = true
    var tint: Color = LatticeTheme.secondaryAccent

    var body: some View {
        Label(title, systemImage: icon)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isFilled ? LatticeTheme.primaryText : tint)
            .frame(width: 216, height: 40)
            .background(isFilled ? LatticeTheme.accent : LatticeTheme.cardBackground, in: .rect(cornerRadius: 10))
            .overlay {
                if !isFilled {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(LatticeTheme.border)
                }
            }
    }
}

/// A grey bar standing in for a line of text.
struct MockLine: View {
    let width: CGFloat

    var body: some View {
        Capsule()
            .fill(LatticeTheme.border)
            .frame(width: width, height: 6)
    }
}

/// A circle with initials, standing in for an avatar.
struct MockAvatar: View {
    let initials: String
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(LatticeTheme.accent.opacity(0.3))
            .overlay {
                Text(verbatim: initials)
                    .font(.system(size: size * 0.36, weight: .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
            }
            .frame(width: size, height: size)
    }
}

/// A sample message shown in the demos.
struct MockMessage: Identifiable {
    let id: Int
    let preview: LocalizedStringKey
    var isUnread: Bool

    static var samples: [MockMessage] {
        [
            MockMessage(id: 0, preview: "Great progress this week!", isUnread: true),
            MockMessage(id: 1, preview: "Your new plan is ready", isUnread: true),
            MockMessage(id: 2, preview: "Remember to stay hydrated", isUnread: false),
        ]
    }
}

/// A message row from the coach.
struct MockMessageRow: View {
    let message: MockMessage
    var height: CGFloat = 56
    var isHighlighted = false

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(message.isUnread ? LatticeTheme.newMessage : .clear)
                .frame(width: 6, height: 6)
            MockAvatar(initials: "JL", size: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "Jordan Lee")
                    .font(.system(size: 11, weight: message.isUnread ? .bold : .semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                Text(message.preview)
                    .font(.system(size: 10))
                    .foregroundStyle(LatticeTheme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: height)
        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isHighlighted ? LatticeTheme.accent : LatticeTheme.border, lineWidth: isHighlighted ? 2 : 1)
        }
        .scaleEffect(isHighlighted ? 1.03 : 1)
    }
}

/// A context menu item.
struct MockMenuItem {
    let title: LocalizedStringKey
    let icon: String
}

/// A context menu, 160 wide with 34-point rows.
struct MockMenu: View {
    let items: [MockMenuItem]
    var highlightedIndex: Int?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                HStack {
                    Text(items[index].title)
                    Spacer()
                    Image(systemName: items[index].icon)
                }
                .font(.system(size: 11))
                .foregroundStyle(LatticeTheme.primaryText)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(index == highlightedIndex ? LatticeTheme.border : .clear)
            }
        }
        .frame(width: 160)
        .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(LatticeTheme.border)
        }
        .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
    }
}

/// Text that types itself out one character at a time.
struct TypingText: View {
    let text: String
    @State private var count = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(verbatim: String(text.prefix(count)))
            .font(.system(size: 11))
            .foregroundStyle(LatticeTheme.primaryText)
            .task {
                guard !reduceMotion else {
                    count = text.count
                    return
                }
                for index in 0...text.count {
                    count = index
                    try? await Task.sleep(for: .milliseconds(35))
                    if Task.isCancelled { return }
                }
            }
    }
}
