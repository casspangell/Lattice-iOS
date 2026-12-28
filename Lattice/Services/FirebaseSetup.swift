import Foundation
import FirebaseCore

/// Configures Firebase from `GoogleService-Info.plist`, refusing to start against any project
/// other than the one used by the Lattice web portal.
enum FirebaseSetup {
    /// The Firebase project shared with the Lattice web portal.
    static let expectedProjectID = "lattice-660b1"

    enum Status: Equatable {
        case configured
        case missingConfigurationFile
        case wrongProject(found: String)
    }

    /// Call once at launch, before any Auth or Firestore access.
    static func configure() -> Status {
        if FirebaseApp.app() != nil { return .configured }

        guard
            let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
            let options = FirebaseOptions(contentsOfFile: path)
        else {
            return .missingConfigurationFile
        }

        guard options.projectID == expectedProjectID else {
            return .wrongProject(found: options.projectID ?? "unknown")
        }

        FirebaseApp.configure(options: options)
        return .configured
    }
}
