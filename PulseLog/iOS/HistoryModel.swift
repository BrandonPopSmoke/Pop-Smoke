//
//  HistoryModel.swift
//  PulseLog (iPhone)
//

import Foundation

@MainActor
final class HistoryModel: ObservableObject {
    @Published private(set) var episodes: [Episode] = []
    @Published private(set) var csvURL: URL?
    @Published private(set) var errorMessage: String?
    @Published private(set) var loaded = false

    func load() async {
        do {
            try await HealthKitManager.shared.requestAuthorization(includeWorkout: false)
            episodes = try await HealthKitManager.shared.fetchEpisodes()
            csvURL = try CSVExporter.write(episodes)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        loaded = true
    }

    func count(lastDays days: Int) -> Int {
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        return episodes.filter { $0.start >= cutoff }.count
    }

    /// Mean of the per-episode average heart rates, where captured.
    var typicalEpisodeHR: Int? {
        let values = episodes.compactMap(\.avgHR)
        guard !values.isEmpty else { return nil }
        return Int((values.reduce(0, +) / Double(values.count)).rounded())
    }

    /// Hour of day with the most episodes; useful pattern for the doctor visit.
    var mostCommonHour: Int? {
        let hours = episodes.map { Calendar.current.component(.hour, from: $0.start) }
        let counts = Dictionary(grouping: hours, by: { $0 }).mapValues(\.count)
        return counts.max { $0.value < $1.value }?.key
    }
}
