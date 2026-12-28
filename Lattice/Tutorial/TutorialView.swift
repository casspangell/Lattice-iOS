import SwiftUI

/// The sections covered by the tutorial, one page each.
private enum TutorialSection: Int, CaseIterable, Identifiable {
    case gettingAround, home, products, messages, organizingMessages, profile

    var id: Int { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .gettingAround: "Getting Around"
        case .home: "Home"
        case .products: "Products"
        case .messages: "Messages"
        case .organizingMessages: "Organizing Messages"
        case .profile: "Profile"
        }
    }

    var captions: [LocalizedStringResource] {
        switch self {
        case .gettingAround: WelcomeDemo.captions
        case .home: HomeDemo.captions
        case .products: ProductsDemo.captions
        case .messages: MessagesDemo.captions
        case .organizingMessages: OrganizingMessagesDemo.captions
        case .profile: ProfileDemo.captions
        }
    }

    @ViewBuilder
    func demo(phase: Int) -> some View {
        switch self {
        case .gettingAround: WelcomeDemo(phase: phase)
        case .home: HomeDemo(phase: phase)
        case .products: ProductsDemo(phase: phase)
        case .messages: MessagesDemo(phase: phase)
        case .organizingMessages: OrganizingMessagesDemo(phase: phase)
        case .profile: ProfileDemo(phase: phase)
        }
    }
}

/// A paged tutorial with a short looping animation showing how to use each section of the app.
struct TutorialView: View {
    /// Switches the app to another tab, used by the final "Get Started" button.
    var selectTab: (AppTab) -> Void = { _ in }

    @State private var currentStep = 0

    private var isLastStep: Bool { currentStep == TutorialSection.allCases.count - 1 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TabView(selection: $currentStep) {
                    ForEach(TutorialSection.allCases) { section in
                        VStack(spacing: 12) {
                            Text(section.title)
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(LatticeTheme.primaryText)
                                .accessibilityAddTraits(.isHeader)

                            DemoPlayer(captions: section.captions, isActive: currentStep == section.rawValue) { phase in
                                section.demo(phase: phase)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        // Leaves room for the page indicator dots.
                        .padding(.bottom, 40)
                        .tag(section.rawValue)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))

                navigationButtons
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .frame(maxWidth: 600)
            }
            .background(LatticeTheme.background.ignoresSafeArea())
            .navigationTitle("Tutorial")
            .navigationBarTitleDisplayMode(.inline)
            .animation(.default, value: currentStep)
        }
    }

    private var navigationButtons: some View {
        HStack(spacing: 12) {
            if currentStep > 0 {
                Button {
                    currentStep -= 1
                } label: {
                    Text("Back")
                        .font(.headline)
                        .foregroundStyle(LatticeTheme.primaryText)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(LatticeTheme.cardBackground, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
                        .overlay {
                            RoundedRectangle(cornerRadius: LatticeTheme.cornerRadius)
                                .strokeBorder(LatticeTheme.border)
                        }
                }
                .buttonStyle(.plain)
            }

            Button {
                if isLastStep {
                    selectTab(.home)
                    currentStep = 0
                } else {
                    currentStep += 1
                }
            } label: {
                Text(isLastStep ? "Get Started" : "Next")
                    .font(.headline)
                    .foregroundStyle(LatticeTheme.primaryText)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(LatticeTheme.accent, in: .rect(cornerRadius: LatticeTheme.cornerRadius))
            }
            .buttonStyle(.plain)
        }
    }
}

/// Plays a demo on a loop: advances its phase on a timer while the page is showing,
/// and shows the caption for the current phase underneath.
private struct DemoPlayer<Demo: View>: View {
    let captions: [LocalizedStringResource]
    let isActive: Bool
    @ViewBuilder let demo: (Int) -> Demo

    @State private var phase = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 16) {
            // Scales the fixed-size miniature screen to fit the available space.
            GeometryReader { geometry in
                let scale = min(
                    geometry.size.width / DemoMetrics.screenWidth,
                    geometry.size.height / DemoMetrics.screenHeight,
                    1.3
                )
                demo(phase)
                    .scaleEffect(scale)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            // The captions describe the animation, so VoiceOver reads those instead.
            .accessibilityHidden(true)

            ZStack {
                Text(captions[phase])
                    .id(phase)
                    .transition(.opacity)
            }
            .font(.body)
            .foregroundStyle(LatticeTheme.secondaryText)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .top)
        }
        .task(id: isActive) {
            phase = 0
            guard isActive else { return }
            while !Task.isCancelled {
                // Lingers a little longer on the final step before starting over.
                let delay: Duration = phase == captions.count - 1 ? .seconds(2.8) : .seconds(2)
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .spring(duration: 0.6)) {
                    phase = (phase + 1) % captions.count
                }
            }
        }
    }
}

#Preview {
    TutorialView()
        .preferredColorScheme(.dark)
}
