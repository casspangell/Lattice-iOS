import SwiftUI

// Each demo draws one frame of its animation for a given `phase`. `DemoPlayer` advances the
// phase on a timer, and SwiftUI animates between phases. Points passed to `DemoTouch` are in the
// 240 × 420 screen's coordinates and match the fixed layout of each demo.

// MARK: - Getting around

/// Taps through each tab of the bottom bar.
struct WelcomeDemo: View {
    let phase: Int

    static var captions: [LocalizedStringResource] {
        [
            "Home gives you an overview of your plan.",
            "Products lists everything your coach assigned.",
            "Messages is where you talk with your coach.",
            "Profile shows your account details.",
            "Tutorial brings you back here any time.",
        ]
    }

    private var section: (tab: AppTab, icon: String, name: LocalizedStringKey) {
        switch phase {
        case 1: (.products, "shippingbox", "Products")
        case 2: (.messages, "message", "Messages")
        case 3: (.profile, "person.crop.circle", "Profile")
        case 4: (.tutorial, "questionmark.circle", "Tutorial")
        default: (.home, "house", "Home")
        }
    }

    var body: some View {
        let tabWidth = DemoMetrics.screenWidth / 5
        let touch = DemoTouch(point: CGPoint(
            x: tabWidth / 2 + tabWidth * CGFloat(phase),
            y: DemoMetrics.contentHeight + DemoMetrics.tabBarHeight / 2
        ))

        DemoScreen(tab: section.tab, badge: 1, touch: touch) {
            VStack(spacing: 12) {
                Image(systemName: section.icon)
                    .font(.system(size: 48, weight: .light))
                    .foregroundStyle(LatticeTheme.accent)
                Text(section.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(LatticeTheme.primaryText)
            }
            .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.contentHeight)
            .id(phase)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }
}

// MARK: - Home

/// Touch and hold a recent message, then archive it from the menu.
struct HomeDemo: View {
    let phase: Int

    static var captions: [LocalizedStringResource] {
        [
            "Home shows your coach and your recent messages.",
            "Touch and hold a recent message…",
            "…to see quick actions.",
            "Tap Archive to tidy up your list.",
            "Archived messages move out of the way.",
        ]
    }

    private var showsMenu: Bool { phase == 2 || phase == 3 }

    private var touch: DemoTouch {
        switch phase {
        case 1: DemoTouch(point: CGPoint(x: 150, y: 171), isPressed: false)
        case 2: DemoTouch(point: CGPoint(x: 150, y: 171))
        case 3: DemoTouch(point: CGPoint(x: 140, y: 285))
        case 4: .hidden(at: CGPoint(x: 140, y: 285))
        default: .hidden(at: CGPoint(x: 150, y: 171))
        }
    }

    private var messages: [MockMessage] {
        phase >= 4 ? Array(MockMessage.samples.dropFirst()) : MockMessage.samples
    }

    var body: some View {
        DemoScreen(tab: .home, badge: 2, touch: touch) {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    DemoTitle("Home")

                    // y 54–110
                    HStack(spacing: 10) {
                        MockAvatar(initials: "JL", size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your coach")
                                .font(.system(size: 9))
                                .foregroundStyle(LatticeTheme.secondaryText)
                            Text(verbatim: "Jordan Lee")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(LatticeTheme.primaryText)
                        }
                        Spacer()
                        Image(systemName: "message.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(LatticeTheme.accent)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 56)
                    .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(LatticeTheme.border) }
                    .padding(.top, 10)

                    // y 122–138
                    Text("Recent messages")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(LatticeTheme.secondaryText)
                        .frame(height: 16)
                        .padding(.top, 12)

                    // Rows start at y 146, 50 tall with 8 spacing.
                    VStack(spacing: 8) {
                        ForEach(messages) { message in
                            MockMessageRow(message: message, height: 50, isHighlighted: message.id == 0 && showsMenu)
                                .transition(.move(edge: .leading).combined(with: .opacity))
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 12)

                if showsMenu {
                    // Spans y 200–302; "Archive" is the third row, centered at y 285.
                    MockMenu(
                        items: [
                            MockMenuItem(title: "Mark as Read", icon: "envelope.open"),
                            MockMenuItem(title: "Keep as New", icon: "envelope.badge"),
                            MockMenuItem(title: "Archive", icon: "archivebox"),
                        ],
                        highlightedIndex: phase == 3 ? 2 : nil
                    )
                    .position(x: 140, y: 251)
                    .transition(.scale(scale: 0.8, anchor: .top).combined(with: .opacity))
                }
            }
        }
    }
}

// MARK: - Profile

/// Pull to refresh, then log out.
struct ProfileDemo: View {
    let phase: Int

    static var captions: [LocalizedStringResource] {
        [
            "Profile shows your account details.",
            "Pull down…",
            "…to refresh your information.",
            "Your details are now up to date.",
            "Tap Log Out when you're finished.",
            "Confirm, and you're signed out.",
        ]
    }

    private var touch: DemoTouch {
        switch phase {
        case 1: DemoTouch(point: CGPoint(x: 120, y: 110))
        case 2: DemoTouch(point: CGPoint(x: 120, y: 190))
        case 3: .hidden(at: CGPoint(x: 120, y: 190))
        case 4: DemoTouch(point: CGPoint(x: 120, y: 292))
        case 5: .hidden(at: CGPoint(x: 120, y: 292))
        default: .hidden(at: CGPoint(x: 120, y: 110))
        }
    }

    private let details: [(label: LocalizedStringKey, value: String)] = [
        ("First name", "Alex"),
        ("Last name", "Rivera"),
        ("Email", "alex@example.com"),
    ]

    var body: some View {
        DemoScreen(tab: .profile, touch: touch) {
            ZStack(alignment: .topLeading) {
                if phase == 2 {
                    ProgressView()
                        .tint(LatticeTheme.secondaryText)
                        .position(x: 120, y: 26)
                        .transition(.opacity)
                }

                VStack(spacing: 0) {
                    DemoTitle("My Profile")
                        .frame(maxWidth: .infinity, alignment: .leading)

                    // y 60–114
                    MockAvatar(initials: "AR", size: 54)
                        .padding(.top, 16)

                    // y 120–138
                    Text(verbatim: "Alex Rivera")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(LatticeTheme.primaryText)
                        .frame(height: 18)
                        .padding(.top, 6)

                    // y 150–258
                    VStack(spacing: 0) {
                        ForEach(details.indices, id: \.self) { index in
                            if index > 0 {
                                Rectangle().fill(LatticeTheme.border).frame(height: 1)
                            }
                            HStack {
                                Text(details[index].label)
                                    .font(.system(size: 10))
                                    .foregroundStyle(LatticeTheme.secondaryText)
                                Spacer()
                                Text(verbatim: details[index].value)
                                    .font(.system(size: 11))
                                    .foregroundStyle(LatticeTheme.primaryText)
                            }
                            .frame(maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 108)
                    .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: 10))
                    .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(LatticeTheme.border) }
                    .padding(.top, 12)

                    // y 272–312
                    MockButton(title: "Log Out", icon: "rectangle.portrait.and.arrow.right", isFilled: false, tint: LatticeTheme.error)
                        .padding(.top, 14)
                }
                .padding(.horizontal, 12)
                .offset(y: phase == 2 ? 40 : 0)
            }
        } cover: {
            if phase == 5 {
                Color.black.opacity(0.45)
                    .transition(.opacity)
                logoutDialog
                    .transition(.move(edge: .bottom))
            }
        }
    }

    private var logoutDialog: some View {
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                Text("Log out of Lattice?")
                    .font(.system(size: 10))
                    .foregroundStyle(LatticeTheme.secondaryText)
                    .frame(height: 34)
                Rectangle().fill(LatticeTheme.border).frame(height: 1)
                Text("Log Out")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LatticeTheme.error)
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: 14))

            Text("Cancel")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(LatticeTheme.accent)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(LatticeTheme.inputBackground, in: .rect(cornerRadius: 14))
        }
        .padding(10)
        .frame(width: DemoMetrics.screenWidth, height: DemoMetrics.screenHeight, alignment: .bottom)
    }
}

#Preview("Home – menu") { HomeDemo(phase: 3).padding().background(LatticeTheme.background) }
#Preview("Profile – pull") { ProfileDemo(phase: 2).padding().background(LatticeTheme.background) }
