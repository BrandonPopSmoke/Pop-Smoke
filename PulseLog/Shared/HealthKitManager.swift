//
//  HealthKitManager.swift
//  PulseLog (shared)
//
//  Thin async wrapper around HKHealthStore for authorization, saving episodes and
//  reading heart-rate context. Uses the iOS 15.4 / watchOS 8.5 query descriptors.
//

import Foundation
import HealthKit

enum HealthKitError: LocalizedError {
    case unavailable
    var errorDescription: String? { "Apple Health is not available on this device." }
}

final class HealthKitManager {
    static let shared = HealthKitManager()
    let store = HKHealthStore()

    // MARK: Types

    static let heartRate   = HKQuantityType(.heartRate)
    static let restingHR   = HKQuantityType(.restingHeartRate)
    static let hrvSDNN     = HKQuantityType(.heartRateVariabilitySDNN)
    static let irregular   = HKCategoryType(.irregularHeartRhythmEvent)
    static let highHREvent = HKCategoryType(.highHeartRateEvent)
    static let bpm         = HKUnit.count().unitDivided(by: .minute())

    private var writeTypes: Set<HKSampleType> {
        Set(EpisodeSymptom.allCases.map(\.categoryType))
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [Self.heartRate, Self.restingHR, Self.hrvSDNN,
                                        Self.irregular, Self.highHREvent,
                                        HKObjectType.electrocardiogramType()]
        EpisodeSymptom.allCases.forEach { types.insert($0.categoryType) }
        return types
    }

    // MARK: Authorization

    /// - Parameter includeWorkout: true on watchOS, where a short workout session is used
    ///   to get high-frequency heart-rate readings during a capture.
    func requestAuthorization(includeWorkout: Bool) async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthKitError.unavailable }
        var share = writeTypes
        if includeWorkout { share.insert(HKObjectType.workoutType()) }
        try await store.requestAuthorization(toShare: share, read: readTypes)
    }

    // MARK: Write

    func saveEpisode(symptom: EpisodeSymptom,
                     severity: EpisodeSeverity,
                     start: Date,
                     end: Date,
                     summary: HeartRateSummary?,
                     source: String,
                     trigger: String?) async throws {
        var metadata: [String: Any] = [EpisodeMetadataKey.source: source]
        if let trigger { metadata[EpisodeMetadataKey.trigger] = trigger }
        if let s = summary {
            metadata[EpisodeMetadataKey.minHR] = NSNumber(value: s.minBPM.rounded())
            metadata[EpisodeMetadataKey.avgHR] = NSNumber(value: s.avgBPM.rounded())
            metadata[EpisodeMetadataKey.maxHR] = NSNumber(value: s.maxBPM.rounded())
            metadata[EpisodeMetadataKey.sampleCount] = NSNumber(value: s.sampleCount)
            metadata[EpisodeMetadataKey.variability] = NSNumber(value: (s.successiveVariability * 10).rounded() / 10)
        }

        let sample = HKCategorySample(type: symptom.categoryType,
                                      value: severity.hkValue.rawValue,
                                      start: start,
                                      end: max(end, start),
                                      metadata: metadata)
        try await store.save(sample)
    }

    // MARK: Read

    /// All palpitation symptom samples, newest first, including ones logged in the Health app.
    func fetchEpisodes(since: Date? = nil, limit: Int = 500) async throws -> [Episode] {
        let predicate = since.map { HKQuery.predicateForSamples(withStart: $0, end: nil) }
        var episodes: [Episode] = []
        for symptom in EpisodeSymptom.allCases {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.categorySample(type: symptom.categoryType, predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
                limit: limit)
            let samples = try await descriptor.result(for: store)
            episodes += samples.map { Episode(sample: $0, symptom: symptom) }
        }
        return episodes.sorted { $0.start > $1.start }
    }

    /// Heart-rate readings in a time window, oldest first, with motion context.
    func heartRateReadings(from start: Date, to end: Date) async throws -> [HRReading] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: Self.heartRate, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)])
        let samples = try await descriptor.result(for: store)

        return samples.map { sample in
            let raw = (sample.metadata?[HKMetadataKeyHeartRateMotionContext] as? NSNumber)?.intValue
            let motion: MotionContext
            switch raw.flatMap(HKHeartRateMotionContext.init(rawValue:)) {
            case .sedentary?: motion = .sedentary
            case .active?:    motion = .active
            default:         motion = .unknown
            }
            return HRReading(date: sample.startDate,
                             bpm: sample.quantity.doubleValue(for: Self.bpm),
                             motion: motion)
        }
    }

    /// Most recent sample of a category type (used for Apple's irregular-rhythm and
    /// high-heart-rate notifications).
    func latestCategorySample(_ type: HKCategoryType) async throws -> HKCategorySample? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: type)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1)
        return try await descriptor.result(for: store).first
    }

    /// ECGs recorded in a window (e.g. around an episode), so the timeline can show
    /// whether she took a clinical-grade reading.
    func electrocardiograms(from start: Date, to end: Date) async throws -> [HKElectrocardiogram] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.electrocardiogram(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)])
        return try await descriptor.result(for: store)
    }
}

extension HKElectrocardiogram.Classification {
    /// Plain-language label for Apple's ECG classification.
    var label: String {
        switch self {
        case .sinusRhythm:               return "Sinus rhythm"
        case .atrialFibrillation:        return "Atrial fibrillation"
        case .inconclusiveLowHeartRate:  return "Inconclusive (low heart rate)"
        case .inconclusiveHighHeartRate: return "Inconclusive (high heart rate)"
        case .inconclusivePoorReading:   return "Inconclusive (poor reading)"
        case .inconclusiveOther:         return "Inconclusive"
        case .unrecognized:              return "Unrecognized"
        case .notSet:                    return "Not classified"
        @unknown default:                return "Unknown"
        }
    }
}
