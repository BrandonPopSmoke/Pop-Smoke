//
//  LiveCaptureSession.swift
//  PulseLog Watch App
//
//  Runs a short HKWorkoutSession so the optical sensor samples heart rate about once per
//  second during an episode, instead of the every-few-minutes background cadence.
//  The workout itself is discarded afterwards so it does not appear in Fitness/Activity.
//

import Foundation
import HealthKit

@MainActor
final class LiveCaptureSession: NSObject, ObservableObject {
    @Published private(set) var currentBPM: Double?
    @Published private(set) var secondsRemaining: Int
    @Published private(set) var finished = false
    @Published private(set) var summary: HeartRateSummary?
    @Published private(set) var notice: String?

    let duration: Int
    private(set) var startDate: Date?
    private(set) var endDate: Date?

    private var readings: [Double] = []
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var countdown: Task<Void, Never>?
    private var stopping = false
    private let store = HealthKitManager.shared.store

    init(duration: Int = 60) {
        self.duration = duration
        self.secondsRemaining = duration
    }

    var progress: Double { Double(duration - secondsRemaining) / Double(duration) }

    func start() {
        guard startDate == nil else { return }
        let start = Date()
        startDate = start

        let config = HKWorkoutConfiguration()
        config.activityType = .mindAndBody
        config.locationType = .indoor

        do {
            let session = try HKWorkoutSession(healthStore: store, configuration: config)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
            builder.delegate = self
            session.delegate = self
            self.session = session
            self.builder = builder

            session.startActivity(with: start)
            builder.beginCollection(withStart: start) { _, _ in }
        } catch {
            // Still allow logging; heart rate falls back to background samples.
            notice = "Live heart rate unavailable. You can still log the episode."
        }

        countdown = Task { [weak self] in
            while let self, self.secondsRemaining > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
                self.secondsRemaining -= 1
            }
            await self?.stop()
        }
    }

    /// Ends measurement (on timeout or when she taps "Done") and computes the summary.
    func stop() async {
        guard !stopping else { return }
        stopping = true
        countdown?.cancel()

        let end = Date()
        endDate = end

        if let session = self.session, let builder = self.builder {
            session.end()
            try? await builder.endCollection(at: end)
            builder.discardWorkout()
        }
        session = nil
        builder = nil

        summary = PalpitationDetector.summarize(readings)

        // Fallback: if the live session produced nothing, use whatever the watch recorded.
        if summary == nil, let startDate {
            let recent = try? await HealthKitManager.shared
                .heartRateReadings(from: startDate.addingTimeInterval(-5 * 60), to: end)
            summary = PalpitationDetector.summarize(recent?.map(\.bpm) ?? [])
        }
        finished = true
    }

    /// Abandons the capture without saving anything.
    func cancel() {
        countdown?.cancel()
        if let session = self.session, let builder = self.builder {
            session.end()
            builder.discardWorkout()
        }
        session = nil
        builder = nil
    }

    fileprivate func record(_ bpm: Double) {
        guard !stopping else { return }
        currentBPM = bpm
        readings.append(bpm)
    }
}

// MARK: - HealthKit delegates

extension LiveCaptureSession: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder,
                                    didCollectDataOf collectedTypes: Set<HKSampleType>) {
        guard collectedTypes.contains(HealthKitManager.heartRate),
              let bpm = workoutBuilder.statistics(for: HealthKitManager.heartRate)?
                .mostRecentQuantity()?
                .doubleValue(for: HealthKitManager.bpm)
        else { return }
        Task { @MainActor [weak self] in self?.record(bpm) }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}

extension LiveCaptureSession: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession,
                                    didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState,
                                    date: Date) {}

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            self?.notice = "Heart-rate sensor stopped. Your episode can still be saved."
        }
    }
}
