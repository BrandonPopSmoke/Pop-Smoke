import SwiftUI

@main
struct DroneDetectorApp: App {
    @StateObject private var detectionManager = DroneDetectionManager()
    @StateObject private var alertManager = AlertManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(detectionManager)
                .environmentObject(alertManager)
        }
    }
}
