import SwiftUI

/// Placeholder for the client's conversations. The Message Portal is a later phase.
struct MessagesView: View {
    var body: some View {
        NavigationStack {
            PlaceholderScreen(
                systemImage: "message",
                description: "Conversations with the Lattice team will appear here."
            )
            .navigationTitle("Messages")
        }
    }
}

#Preview {
    MessagesView()
        .preferredColorScheme(.dark)
}
