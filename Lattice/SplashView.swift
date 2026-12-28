import SwiftUI

/// The splash shown once at launch.
///
/// The background and logo match the static launch screen (`UILaunchScreen` in Info.plist:
/// the `LaunchBackground` color with the 120pt `LaunchLogo` mark centered) and never move.
/// The only animation is the "Lattice" wordmark being written in, letter by letter, beneath
/// the logo. When it finishes, `onFinished` is called so the root view can fade the splash away.
struct SplashView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isWritten = false

    private let letters = Array("Lattice")
    private let letterDelay = 0.09
    private let letterDuration = 0.35

    var body: some View {
        ZStack {
            LatticeTheme.background

            // Same geometry as the LaunchLogo asset: 2×54pt tiles + 12pt gap = 120pt.
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    tile(LatticeTheme.accent)
                    tile(LatticeTheme.secondaryAccent)
                }
                HStack(spacing: 12) {
                    tile(LatticeTheme.secondaryAccent)
                    tile(LatticeTheme.accent)
                }
            }

            wordmark
                .offset(y: 108)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lattice")
        // onAppear fires before the first frame is committed, so the first letter starts writing
        // the moment the splash replaces the launch screen (`.task` would start a frame or more later).
        .onAppear { isWritten = true }
        .task {
            let writeTime = reduceMotion
                ? letterDuration
                : Double(letters.count - 1) * letterDelay + letterDuration
            // Hold briefly on the finished wordmark before handing off.
            try? await Task.sleep(for: .seconds(writeTime + 0.6))
            onFinished()
        }
    }

    /// Each letter fades, un-blurs, and rises into place, staggered left to right.
    private var wordmark: some View {
        HStack(spacing: 0) {
            ForEach(letters.indices, id: \.self) { index in
                Text(String(letters[index]))
                    .opacity(isWritten ? 1 : 0)
                    .blur(radius: isWritten || reduceMotion ? 0 : 6)
                    .offset(y: isWritten || reduceMotion ? 0 : 8)
                    .animation(
                        .easeOut(duration: letterDuration)
                            .delay(reduceMotion ? 0 : Double(index) * letterDelay),
                        value: isWritten
                    )
            }
        }
        .font(.largeTitle.weight(.semibold))
        .foregroundStyle(LatticeTheme.primaryText)
    }

    private func tile(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 13)
            .fill(color)
            .frame(width: 54, height: 54)
    }
}

#Preview {
    SplashView(onFinished: {})
}
