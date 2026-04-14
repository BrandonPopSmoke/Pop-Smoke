import AVFoundation
import Combine
import CoreML
import Foundation
import Vision

/// Orchestrates visual (CoreML / Vision) and audio drone detection.
/// Publishes `DetectionState` for the UI and triggers `AlertManager` when a drone is confirmed.
final class DroneDetectionManager: ObservableObject {

    // MARK: - Published

    @Published var state = DetectionState()
    @Published var isMonitoring = false

    // MARK: - Dependencies

    let cameraManager = CameraManager()
    private let audioAnalyzer = DroneAudioAnalyzer()
    private var alertManager: AlertManager?

    // MARK: - Vision

    /// Swap this for a real `VNCoreMLModel` once you have a trained .mlmodel.
    /// Drop `DroneDetector.mlmodel` into the Xcode project and uncomment the CoreML block below.
    private var visualRequest: VNRequest?

    // Sliding window: require N consecutive high-confidence frames before firing an alert.
    private let confirmationThreshold = 3
    private var consecutiveDetections = 0

    // Cooldown between repeated alerts (seconds).
    private let alertCooldown: TimeInterval = 60
    private var lastAlertTime: Date?

    // MARK: - Init

    init() {
        cameraManager.onFrame = { [weak self] buffer in
            self?.processVideoFrame(buffer)
        }
        audioAnalyzer.onDroneDetected = { [weak self] confidence in
            self?.handleAudioDetection(confidence: confidence)
        }
        setupVisualPipeline()
    }

    func bind(alertManager: AlertManager) {
        self.alertManager = alertManager
    }

    // MARK: - Control

    func startMonitoring() {
        cameraManager.checkPermissionAndStart()
        audioAnalyzer.start()
        isMonitoring = true
    }

    func stopMonitoring() {
        cameraManager.stop()
        audioAnalyzer.stop()
        isMonitoring = false
        DispatchQueue.main.async { self.state.isDetecting = false }
    }

    // MARK: - Visual pipeline

    private func setupVisualPipeline() {
        // --- Option A: CoreML model (preferred) ---
        // Uncomment once you have DroneDetector.mlmodel in your project:
        //
        // guard
        //     let modelURL = Bundle.main.url(forResource: "DroneDetector", withExtension: "mlmodelc"),
        //     let coreMLModel = try? MLModel(contentsOf: modelURL),
        //     let vnModel = try? VNCoreMLModel(for: coreMLModel)
        // else { setupFallbackPipeline(); return }
        //
        // let req = VNCoreMLRequest(model: vnModel) { [weak self] req, _ in
        //     self?.handleVisionResults(req.results)
        // }
        // req.imageCropAndScaleOption = .scaleFill
        // visualRequest = req

        // --- Option B: Fallback heuristic pipeline ---
        setupFallbackPipeline()
    }

    /// Fallback: detects small, high-contrast moving objects in the sky region
    /// using a VNDetectContoursRequest combined with size / aspect-ratio heuristics.
    private func setupFallbackPipeline() {
        let req = VNDetectContoursRequest { [weak self] request, _ in
            self?.handleContourResults(request.results as? [VNContoursObservation])
        }
        req.detectsDarkOnLight = true
        req.contrastAdjustment = 1.5
        visualRequest = req
    }

    // MARK: - Frame processing

    private func processVideoFrame(_ sampleBuffer: CMSampleBuffer) {
        guard
            let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer),
            let request = visualRequest
        else { return }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer,
                                            orientation: .up,
                                            options: [:])
        try? handler.perform([request])
    }

    // MARK: - CoreML result handler

    private func handleVisionResults(_ results: [VNObservation]?) {
        guard let observations = results as? [VNRecognizedObjectObservation] else { return }

        let droneObservations = observations.filter { obs in
            obs.labels.first?.identifier.lowercased().contains("drone") == true
        }

        if let best = droneObservations.max(by: { $0.confidence < $1.confidence }) {
            let result = DetectionResult(
                timestamp: Date(),
                confidence: best.confidence,
                source: .visual,
                boundingBox: best.boundingBox
            )
            handleDetection(result)
        } else {
            decrementConsecutive()
        }
    }

    // MARK: - Contour (fallback) result handler

    private func handleContourResults(_ results: [VNContoursObservation]?) {
        guard let observations = results else { return }

        // Score each contour by how "drone-like" its bounding box is.
        var bestScore: Float = 0
        var bestBox: CGRect?

        for observation in observations {
            guard let topContour = try? observation.contourAtIndex(0) else { continue }

            let box = topContour.normalizedPath.boundingBox
            let score = dronelikenessScore(box: box)
            if score > bestScore {
                bestScore = score
                bestBox = box
            }
        }

        if bestScore > 0.45 {
            let result = DetectionResult(
                timestamp: Date(),
                confidence: bestScore,
                source: .visual,
                boundingBox: bestBox
            )
            handleDetection(result)
        } else {
            decrementConsecutive()
        }
    }

    /// Heuristic: drones are small (< 15 % of frame), roughly square, and appear in upper 2/3 of frame.
    private func dronelikenessScore(box: CGRect) -> Float {
        let area = box.width * box.height
        guard area > 0.0005, area < 0.15 else { return 0 }

        let aspectRatio = box.width / max(box.height, 0.001)
        let aspectScore = 1.0 - abs(Float(aspectRatio) - 1.0).clamped(to: 0...1)

        // Vision coordinates: y=0 at bottom; sky is upper region (y > 0.33)
        let skyScore: Float = box.minY > 0.33 ? 1.0 : Float(box.minY / 0.33)

        // Small size bonus
        let sizeScore: Float = area < 0.05 ? 1.0 : Float(1.0 - (area - 0.05) / 0.10)

        return (aspectScore * 0.4 + skyScore * 0.3 + sizeScore * 0.3)
    }

    // MARK: - Audio detection handler

    private func handleAudioDetection(confidence: Float) {
        let result = DetectionResult(
            timestamp: Date(),
            confidence: confidence,
            source: .audio,
            boundingBox: nil
        )
        DispatchQueue.main.async { self.handleDetection(result) }
    }

    // MARK: - Shared detection logic

    private func handleDetection(_ result: DetectionResult) {
        DispatchQueue.main.async {
            self.state.lastResult = result
            self.state.recentResults.insert(result, at: 0)
            if self.state.recentResults.count > 20 {
                self.state.recentResults.removeLast()
            }

            if result.isHighConfidence {
                self.consecutiveDetections += 1
            } else {
                self.consecutiveDetections = max(0, self.consecutiveDetections - 1)
            }

            self.state.isDetecting = self.consecutiveDetections >= self.confirmationThreshold

            if self.state.isDetecting {
                self.maybeTriggerAlert()
            }
        }
    }

    private func decrementConsecutive() {
        DispatchQueue.main.async {
            self.consecutiveDetections = max(0, self.consecutiveDetections - 1)
            if self.consecutiveDetections == 0 {
                self.state.isDetecting = false
            }
        }
    }

    private func maybeTriggerAlert() {
        let now = Date()
        if let last = lastAlertTime, now.timeIntervalSince(last) < alertCooldown { return }
        lastAlertTime = now
        state.alertTriggered = true
        alertManager?.triggerDroneAlert(result: state.lastResult)
    }
}

// MARK: - Float clamped helper

private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
