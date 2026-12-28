import Foundation
import Observation
import FirebaseCore

/// Holds the signed-in client's dashboard data and shares it across tabs.
///
/// One instance is created per signed-in profile by `MainTabView`. Signing out removes that view,
/// which discards the store, so no client data outlives the session.
@MainActor
@Observable
final class DashboardStore {
    private(set) var profile: ClientProfile
    private(set) var isRefreshingProfile = false
    /// Set when the latest profile refresh failed; the previously loaded profile stays visible.
    private(set) var profileError: ClientProfileError?

    /// `nil` until the first load finishes.
    private(set) var snapshot: DashboardSnapshot?
    private(set) var isLoading = false

    @ObservationIgnored private let service: DashboardService
    @ObservationIgnored private let profileService = ClientProfileService()
    @ObservationIgnored private var lastLoadedAt: Date?
    /// Data younger than this is reused instead of re-querying Firestore.
    @ObservationIgnored private let freshness: TimeInterval = 120

    init(profile: ClientProfile, service: DashboardService = DashboardService(), snapshot: DashboardSnapshot? = nil) {
        self.profile = profile
        self.service = service
        self.snapshot = snapshot
        if snapshot != nil { lastLoadedAt = .now }
    }

    // MARK: - Loading

    /// Loads only when there's no data yet or it has gone stale, e.g. when returning to the app.
    func loadIfNeeded() async {
        if let lastLoadedAt, Date.now.timeIntervalSince(lastLoadedAt) < freshness { return }
        await refresh()
    }

    /// Always re-queries Firestore. Used by pull-to-refresh.
    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        // Keep the result even if the calling view's task was cancelled (e.g. a tab switch):
        // it's still valid for this session, and discarding it would only cause a re-query.
        snapshot = await service.loadDashboard(for: profile)
        lastLoadedAt = .now
    }

    /// Re-reads the signed-in client's profile from Firestore and replaces the displayed one.
    /// Keeps the current profile on failure so the screen never goes blank.
    func refreshProfile() async {
        // Previews and misconfigured builds have no Firebase app; Auth would crash.
        guard !isRefreshingProfile, FirebaseApp.app() != nil,
              let user = AuthService().currentUser, user.uid == profile.uid
        else { return }

        isRefreshingProfile = true
        defer { isRefreshingProfile = false }

        do {
            profile = try await profileService.fetchProfile(for: user)
            profileError = nil
        } catch {
            profileError = error
        }
    }

    // MARK: - Derived values

    var assignments: SectionResult<[ProductAssignment]>? { snapshot?.assignments }

    var activeAssignments: [ProductAssignment] {
        assignments?.value?.filter { $0.status == .active } ?? []
    }

    /// Up to three products for the home preview, active ones first.
    var productPreview: [ProductAssignment] {
        let all = assignments?.value ?? []
        let active = all.filter { $0.status == .active }
        return Array((active.isEmpty ? all : active).prefix(3))
    }

    var conversations: SectionResult<[ConversationSummary]>? { snapshot?.conversations }

    /// Total unread messages from the coach across all conversations.
    var unreadMessageCount: Int {
        conversations?.value?.reduce(0) { $0 + $1.unreadCount } ?? 0
    }

    /// The newest message the client can see, when messages could be read.
    var latestMessage: ClientMessage? {
        snapshot?.recentMessages.value?.first
    }

    /// The most recently updated conversation, used when individual messages aren't readable.
    var latestConversation: ConversationSummary? {
        conversations?.value?.first { $0.lastMessage != nil }
    }

    var activity: [ActivityItem] {
        ActivityItem.timeline(
            messages: snapshot?.recentMessages.value ?? [],
            assignments: assignments?.value ?? [],
            coachName: profile.coachName
        )
    }

    /// True when every activity source failed outright, so an empty list isn't "no activity".
    var activityFailed: Bool {
        guard let snapshot else { return false }
        return snapshot.assignments == .failed && snapshot.recentMessages == .failed
    }
}
