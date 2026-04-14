import CoreGraphics
import Foundation

/// A single detection event from either the visual or audio pipeline.
struct DetectionResult: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let confidence: Float          // 0 – 1
    let source: DetectionSource
    let boundingBox: CGRect?       // Normalised (0–1) in Vision coordinates; nil for audio detections

    var isHighConfidence: Bool { confidence >= 0.70 }

    enum DetectionSource: String {
        case visual = "Visual"
        case audio  = "Audio"
    }
}

/// Accumulated detection state published to the UI.
struct DetectionState {
    var isDetecting = false
    var lastResult: DetectionResult?
    var recentResults: [DetectionResult] = []
    var alertTriggered = false
}
