//
//  PalpitationDetector.swift
//  PulseLog (shared: iOS + watchOS)
//
//  Pure, Foundation-only detection logic so it can be unit tested without HealthKit.
//  This is a screening heuristic to prompt symptom logging. It is NOT a diagnostic
//  algorithm and must not be presented as one.
//

import Foundation

/// Motion context HealthKit attaches to background heart-rate samples
/// (HKMetadataKeyHeartRateMotionContext). Kept as our own enum so this file has no HealthKit import.
enum MotionContext: Equatable {
    case sedentary
    case active
    case unknown
}

/// One heart-rate reading, normalized from an HKQuantitySample.
struct HRReading: Equatable {
    let date: Date
    let bpm: Double
    let motion: MotionContext
}

/// User-tunable thresholds. Defaults are conservative starting points only;
/// her cardiologist should set the real numbers.
struct DetectorSettings: Equatable {
    /// Flag any at-rest reading at or above this rate (bpm).
    var restingThreshold: Double = 110
    /// Flag an at-rest rise of at least this many bpm above the recent at-rest minimum.
    var jumpThreshold: Double = 30
    /// How far back to look for the at-rest baseline when checking for a jump.
    var jumpWindow: TimeInterval = 10 * 60
    /// Minimum spacing between alerts, so she is not nagged repeatedly for one event.
    var cooldown: TimeInterval = 30 * 60

    static let `default` = DetectorSettings()
}

/// Why the detector fired.
enum DetectionReason: Equatable {
    case highAtRest(bpm: Double)
    case suddenJump(from: Double, to: Double)

    /// Short human-readable text for the notification body and the saved episode.
    var summary: String {
        switch self {
        case .highAtRest(let bpm):
            return "Heart rate \(Int(bpm.rounded())) bpm while at rest"
        case .suddenJump(let from, let to):
            return "Heart rate jumped from \(Int(from.rounded())) to \(Int(to.rounded())) bpm at rest"
        }
    }
}

/// Summary statistics for a capture window.
struct HeartRateSummary: Equatable {
    let minBPM: Double
    let avgBPM: Double
    let maxBPM: Double
    let sampleCount: Int
    /// Root-mean-square of successive differences between consecutive bpm readings.
    /// A rough "how jumpy was the rate" figure. Not true beat-to-beat HRV (RMSSD of RR intervals).
    let successiveVariability: Double
}

enum PalpitationDetector {

    /// Evaluates a window of readings (typically the last ~15 minutes) and returns the most
    /// recent reason to prompt her, or nil. Readings tagged `.active` are ignored so exercise
    /// does not trigger alerts; `.unknown` is treated as eligible because many watch samples
    /// carry no motion context.
    static func evaluate(_ readings: [HRReading],
                         settings: DetectorSettings = .default) -> DetectionReason? {
        let atRest = readings
            .filter { $0.motion != .active && $0.bpm > 0 }
            .sorted { $0.date < $1.date }

        var latestHit: DetectionReason?

        for (index, reading) in atRest.enumerated() {
            // Rule 1: absolute high rate at rest.
            if reading.bpm >= settings.restingThreshold {
                latestHit = .highAtRest(bpm: reading.bpm)
                continue
            }

            // Rule 2: sudden rise versus the lowest at-rest reading in the look-back window.
            let windowStart = reading.date.addingTimeInterval(-settings.jumpWindow)
            let baseline = atRest[..<index]
                .filter { $0.date >= windowStart }
                .map(\.bpm)
                .min()

            if let baseline, reading.bpm - baseline >= settings.jumpThreshold {
                latestHit = .suddenJump(from: baseline, to: reading.bpm)
            }
        }
        return latestHit
    }

    /// True when enough time has passed since the last alert.
    static func cooldownElapsed(lastAlert: Date?, now: Date, settings: DetectorSettings) -> Bool {
        guard let lastAlert else { return true }
        return now.timeIntervalSince(lastAlert) >= settings.cooldown
    }

    /// Summarizes the bpm readings captured during a live measurement.
    static func summarize(_ bpms: [Double]) -> HeartRateSummary? {
        let values = bpms.filter { $0 > 0 }
        guard let minV = values.min(), let maxV = values.max() else { return nil }

        let avg = values.reduce(0, +) / Double(values.count)

        var rmssd = 0.0
        if values.count > 1 {
            let squaredDiffs = zip(values.dropFirst(), values).map { pow($0 - $1, 2) }
            rmssd = (squaredDiffs.reduce(0, +) / Double(squaredDiffs.count)).squareRoot()
        }

        return HeartRateSummary(minBPM: minV,
                                avgBPM: avg,
                                maxBPM: maxV,
                                sampleCount: values.count,
                                successiveVariability: rmssd)
    }
}
