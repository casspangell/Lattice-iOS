import SwiftUI

/// The personalized home dashboard.
struct HomeView: View {
    @Environment(DashboardStore.self) private var dashboard
    @Environment(\.scenePhase) private var scenePhase

    /// Switches the selected tab, used when a dashboard card is tapped.
    let selectTab: (AppTab) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                        .padding(.bottom, 8)

                    AccountOverviewCard(profile: dashboard.profile)

                    Button { selectTab(.products) } label: {
                        ProductsSummaryCard()
                    }
                    .buttonStyle(CardButtonStyle())
                    .accessibilityHint("Opens My Products")

                    Button { selectTab(.messages) } label: {
                        MessagesSummaryCard()
                    }
                    .buttonStyle(CardButtonStyle())
                    .accessibilityHint("Opens Messages")

                    RecentActivityCard()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .background(LatticeTheme.background.ignoresSafeArea())
            .refreshable { await dashboard.refresh() }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
        .task { await dashboard.loadIfNeeded() }
        .onChange(of: scenePhase) { _, phase in
            // Pick up new messages or assignments when the client returns to the app.
            guard phase == .active else { return }
            Task { await dashboard.loadIfNeeded() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 20) {
            LatticeLogo()

            VStack(alignment: .leading, spacing: 6) {
                Text(greeting)
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text("Here's an overview of your plan and conversations.")
                    .font(.body)
                    .foregroundStyle(LatticeTheme.secondaryText)
            }
        }
    }

    private var greeting: String {
        let firstName = dashboard.profile.firstName.trimmingCharacters(in: .whitespaces)
        return firstName.isEmpty
            ? String(localized: "Welcome back.")
            : String(localized: "Welcome back, \(firstName).")
    }
}

// MARK: - Account Overview

private struct AccountOverviewCard: View {
    let profile: ClientProfile

    var body: some View {
        LatticeCard {
            HStack(spacing: 14) {
                InitialsAvatar(profile: profile)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.fullName)
                        .font(.headline)
                        .foregroundStyle(LatticeTheme.primaryText)
                    if !profile.email.isEmpty, profile.email != profile.fullName {
                        Text(profile.email)
                            .font(.subheadline)
                            .foregroundStyle(LatticeTheme.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer(minLength: 8)
                StatusPill(text: statusLabel, isHighlighted: profile.status == .active)
            }
            .accessibilityElement(children: .combine)

            if let coachName = profile.coachName {
                Divider().overlay(LatticeTheme.border)
                HStack(spacing: 10) {
                    Image(systemName: "person.2.fill")
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                        .accessibilityHidden(true)
                    Text("Your coach")
                        .foregroundStyle(LatticeTheme.secondaryText)
                    Spacer()
                    Text(coachName)
                        .foregroundStyle(LatticeTheme.primaryText)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var statusLabel: String {
        switch profile.status {
        case .active: String(localized: "Active")
        case .inactive: String(localized: "Inactive")
        case .archived: String(localized: "Archived")
        }
    }
}

// MARK: - My Products

private struct ProductsSummaryCard: View {
    @Environment(DashboardStore.self) private var dashboard

    var body: some View {
        LatticeCard {
            CardHeader(title: "My Products", systemImage: "shippingbox.fill", showsChevron: true)

            switch dashboard.assignments {
            case nil:
                CardLoading()
            case .loaded(let assignments):
                StatValue(
                    value: dashboard.activeAssignments.count,
                    caption: dashboard.activeAssignments.count == 1 ? "active product" : "active products"
                )
                if assignments.isEmpty {
                    CardMessage(
                        systemImage: "tray",
                        message: String(localized: "Your coach hasn't assigned any products yet.")
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(dashboard.productPreview) { assignment in
                            ProductPreviewRow(assignment: assignment)
                            if assignment.id != dashboard.productPreview.last?.id {
                                Divider().overlay(LatticeTheme.border)
                            }
                        }
                    }
                }
            case .unavailable:
                CardMessage(
                    systemImage: "clock",
                    message: String(localized: "Products your coach assigns will appear here soon.")
                )
            case .failed:
                CardMessage(
                    systemImage: "wifi.exclamationmark",
                    message: String(localized: "We couldn't load your products. Pull down to try again.")
                )
            }
        }
    }
}

private struct ProductPreviewRow: View {
    let assignment: ProductAssignment

    private var details: String? {
        let parts = [assignment.dosage, assignment.frequency].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(assignment.productName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LatticeTheme.primaryText)
                if let brand = assignment.brand {
                    Text(brand)
                        .font(.footnote)
                        .foregroundStyle(LatticeTheme.secondaryAccent)
                }
                if let details {
                    Text(details)
                        .font(.footnote)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
            }
            Spacer(minLength: 8)
            StatusPill(text: assignment.status.label, isHighlighted: assignment.status == .active)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Messages

private struct MessagesSummaryCard: View {
    @Environment(DashboardStore.self) private var dashboard

    var body: some View {
        LatticeCard {
            CardHeader(title: "Messages", systemImage: "message.fill", showsChevron: true)

            switch dashboard.conversations {
            case nil:
                CardLoading()
            case .loaded:
                StatValue(
                    value: dashboard.unreadMessageCount,
                    caption: dashboard.unreadMessageCount == 1 ? "unread message" : "unread messages"
                )
                if let message = dashboard.latestMessage {
                    MessagePreview(
                        sender: message.sender == .owner ? coachName : String(localized: "You"),
                        text: message.body,
                        date: message.date
                    )
                } else if let conversation = dashboard.latestConversation, let text = conversation.lastMessage {
                    // Individual messages couldn't be read; the conversation's summary has no sender.
                    MessagePreview(sender: nil, text: text, date: conversation.lastMessageAt)
                } else {
                    CardMessage(
                        systemImage: "bubble.left.and.bubble.right",
                        message: String(localized: "No messages yet. Conversations with your coach will show up here.")
                    )
                }
            case .unavailable:
                CardMessage(
                    systemImage: "clock",
                    message: String(localized: "Messaging with your coach will be available here soon.")
                )
            case .failed:
                CardMessage(
                    systemImage: "wifi.exclamationmark",
                    message: String(localized: "We couldn't load your messages. Pull down to try again.")
                )
            }
        }
    }

    private var coachName: String {
        dashboard.profile.coachName ?? String(localized: "Your coach")
    }
}

private struct MessagePreview: View {
    let sender: String?
    let text: String
    let date: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                if let sender {
                    Text(sender)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LatticeTheme.primaryText)
                } else {
                    Text("Latest message")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LatticeTheme.primaryText)
                }
                Spacer()
                if let date {
                    Text(date, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(LatticeTheme.secondaryText)
                }
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(LatticeTheme.secondaryText)
                .lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LatticeTheme.background.opacity(0.6), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Recent Activity

private struct RecentActivityCard: View {
    @Environment(DashboardStore.self) private var dashboard

    var body: some View {
        LatticeCard {
            CardHeader(title: "Recent Activity", systemImage: "clock.arrow.circlepath")

            if dashboard.snapshot == nil {
                CardLoading()
            } else if dashboard.activityFailed {
                CardMessage(
                    systemImage: "wifi.exclamationmark",
                    message: String(localized: "We couldn't load your recent activity. Pull down to try again.")
                )
            } else if dashboard.activity.isEmpty {
                CardMessage(
                    systemImage: "sparkles",
                    message: String(localized: "You're all caught up. New messages and product updates will appear here.")
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(dashboard.activity) { item in
                        ActivityRow(item: item)
                    }
                }
            }
        }
    }
}

private struct ActivityRow: View {
    let item: ActivityItem

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: item.kind.systemImage)
                .font(.footnote)
                .foregroundStyle(LatticeTheme.secondaryAccent)
                .frame(width: 28, height: 28)
                .background(LatticeTheme.accent.opacity(0.14), in: .circle)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline)
                    .foregroundStyle(LatticeTheme.primaryText)
                if let detail = item.detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(LatticeTheme.secondaryText)
                        .lineLimit(1)
                }
                Text(item.date, format: .relative(presentation: .named))
                    .font(.caption)
                    .foregroundStyle(LatticeTheme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

#Preview("Loaded") {
    HomeView(selectTab: { _ in })
        .environment(DashboardStore.preview)
        .preferredColorScheme(.dark)
}

#Preview("Empty") {
    HomeView(selectTab: { _ in })
        .environment(DashboardStore.emptyPreview)
        .preferredColorScheme(.dark)
}
