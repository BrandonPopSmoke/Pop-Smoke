//
//  BackgroundMonitor.swift
//  PulseLog Watch App
//
//  Watches HealthKit for new heart-rate samples and for Apple's own irregular-rhythm and
//  high-heart-rate events, then prompts her to log how she feels.
//
//  Limits worth knowing:
//  - Background delivery on watchOS is budgeted by the system. Expect checks every few
//    minutes to tens of minutes, not real time. Keeping a PulseLog complication on the
//    active watch face improves the budget.
//  - The watch only records background heart rate periodically, so short episodes can be
//    missed. The manual "Log palpitations" button is the primary capture path.
//

import Foundation
import HealthKit

final class BackgroundMonitor {
    static let shared = BackgroundMonitor()

    private let hk = HealthKitManager.shared
    private let defaults = UserDefaults.standard
    private var queries: [HKObserverQuery] = []

    private var observedTypes: [HKSampleType] {
        [HealthKitManager.heartRate, HealthKitManager.irregular, HealthKitManager.highHREvent]
    }

    /// Registers observer queries. Call from applicationDidFinishLaunching. Idempotent.
    func start() {
        guard queries.isEmpty else { return }
        seedWatermarks()

        for type in observedTypes {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completion, error in
                guard let self, error == nil else { completion(); return }
                Task {
                    await self.handleUpdate(for: type)
                    completion()   // must always be called or the system stops waking us
                }
            }
            hk.store.execute(query)
            queries.append(query)
        }
        enableBackgroundDelivery()
    }

    /// Safe to call repeatedly, e.g. again after the user grants Health access.
    func enableBackgroundDelivery() {
        for type in observedTypes {
            hk.store.enableBackgroundDelivery(for: type, frequency: .immediate) { _, _ in }
        }
    }

    // MARK: - Handling

    private func handleUpdate(for type: HKSampleType) async {
        guard defaults.object(forKey: SettingsKey.alertsEnabled) as? Bool ?? true else { return }

        if type == HealthKitManager.heartRate {
            await checkHeartRate()
        } else if type == HealthKitManager.irregular {
            await checkAppleEvent(HealthKitManager.irregular,
                                  watermarkKey: SettingsKey.lastIrregularSeen,
                                  title: "Irregular rhythm flagged",
                                  body: "Apple Watch flagged an irregular rhythm. Tap to log how you feel, then record an ECG.")
        } else if type == HealthKitManager.highHREvent {
            await checkAppleEvent(HealthKitManager.highHREvent,
                                  watermarkKey: SettingsKey.lastHighHRSeen,
                                  title: "High heart rate flagged",
                                  body: "Apple Watch flagged a high heart rate at rest. Tap to log how you feel.")
        }
    }

    private func checkHeartRate() async {
        let now = Date()
        let settings = DetectorSettings.load(defaults)
        let lastAlert = defaults.object(forKey: SettingsKey.lastAlertDate) as? Date

        guard PalpitationDetector.cooldownElapsed(lastAlert: lastAlert, now: now, settings: settings),
              let readings = try? await hk.heartRateReadings(from: now.addingTimeInterval(-15 * 60), to: now),
              let reason = PalpitationDetector.evaluate(readings, settings: settings)
        else { return }

        defaults.set(now, forKey: SettingsKey.lastAlertDate)
        await AlertNotifier.post(title: "Heart rate check",
                                 body: "\(reason.summary). Feeling palpitations? Tap to log.",
                                 trigger: reason.summary)
    }

    private func checkAppleEvent(_ type: HKCategoryType,
                                 watermarkKey: String,
                                 title: String,
                                 body: String) async {
        guard let sample = try? await hk.latestCategorySample(type) else { return }
        let lastSeen = defaults.object(forKey: watermarkKey) as? Date ?? .distantPast
        guard sample.endDate > lastSeen else { return }

        defaults.set(sample.endDate, forKey: watermarkKey)
        await AlertNotifier.post(title: title, body: body, trigger: title)
    }

    /// On first launch, mark "now" as already seen so historical events don't fire alerts.
    private func seedWatermarks() {
        for key in [SettingsKey.lastIrregularSeen, SettingsKey.lastHighHRSeen]
        where defaults.object(forKey: key) == nil {
            defaults.set(Date(), forKey: key)
        }
    }
}
