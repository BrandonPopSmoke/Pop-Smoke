//
//  Episode.swift
//  PulseLog (shared)
//
//  An episode is stored in Apple Health as a standard symptom sample, so the data
//  lives in her Health record, syncs watch -> phone automatically, and can be shared
//  with her care team through the Health app. Capture details ride along as metadata.
//

import Foundation
import HealthKit

/// Custom metadata keys. HealthKit accepts custom keys that do not start with "HK"
/// and whose values are String, NSNumber or Date.
enum EpisodeMetadataKey {
    static let source      = "PulseLogSource"       // "manual" or "alert"
    static let trigger     = "PulseLogTrigger"      // detector reason, if any
    static let minHR       = "PulseLogMinHR"
    static let avgHR       = "PulseLogAvgHR"
    static let maxHR       = "PulseLogMaxHR"
    static let sampleCount = "PulseLogSampleCount"
    static let variability = "PulseLogVariability"
}

/// The two palpitation symptom types Apple Health defines.
enum EpisodeSymptom: String, CaseIterable, Identifiable {
    case pounding   // "Rapid, Pounding, or Fluttering Heartbeat"
    case skipped    // "Skipped Heartbeat"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pounding: return "Racing / pounding / fluttering"
        case .skipped:  return "Skipped or extra beat"
        }
    }

    var shortLabel: String {
        switch self {
        case .pounding: return "Racing"
        case .skipped:  return "Skipped"
        }
    }

    var categoryType: HKCategoryType {
        switch self {
        case .pounding: return HKCategoryType(.rapidPoundingOrFlutteringHeartbeat)
        case .skipped:  return HKCategoryType(.skippedHeartbeat)
        }
    }
}

/// Severity uses HealthKit's own symptom severity scale.
enum EpisodeSeverity: Int, CaseIterable, Identifiable {
    case mild, moderate, severe

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .mild:     return "Mild"
        case .moderate: return "Moderate"
        case .severe:   return "Severe"
        }
    }

    var hkValue: HKCategoryValueSeverity {
        switch self {
        case .mild:     return .mild
        case .moderate: return .moderate
        case .severe:   return .severe
        }
    }

    init?(hkRawValue: Int) {
        switch HKCategoryValueSeverity(rawValue: hkRawValue) {
        case .mild?:     self = .mild
        case .moderate?: self = .moderate
        case .severe?:   self = .severe
        default:        return nil   // .unspecified / .notPresent
        }
    }
}

/// Read-side model built from a saved HKCategorySample.
struct Episode: Identifiable, Hashable {
    let id: UUID
    let start: Date
    let end: Date
    let symptom: EpisodeSymptom
    let severity: EpisodeSeverity?
    let source: String          // "manual", "alert", or "other app"
    let trigger: String?
    let minHR: Double?
    let avgHR: Double?
    let maxHR: Double?
    let variability: Double?
    let recordedBy: String      // app name that wrote the sample

    init(sample: HKCategorySample, symptom: EpisodeSymptom) {
        let md = sample.metadata ?? [:]
        func number(_ key: String) -> Double? { (md[key] as? NSNumber)?.doubleValue }

        id = sample.uuid
        start = sample.startDate
        end = sample.endDate
        self.symptom = symptom
        severity = EpisodeSeverity(hkRawValue: sample.value)
        source = md[EpisodeMetadataKey.source] as? String ?? "other app"
        trigger = md[EpisodeMetadataKey.trigger] as? String
        minHR = number(EpisodeMetadataKey.minHR)
        avgHR = number(EpisodeMetadataKey.avgHR)
        maxHR = number(EpisodeMetadataKey.maxHR)
        variability = number(EpisodeMetadataKey.variability)
        recordedBy = sample.sourceRevision.source.name
    }
}
