//
//  HistoryView.swift
//  PulseLog (iPhone)
//

import SwiftUI

struct HistoryView: View {
    @StateObject private var model = HistoryModel()

    var body: some View {
        NavigationStack {
            List {
                if !model.episodes.isEmpty {
                    Section("Summary") {
                        LabeledContent("Last 7 days", value: "\(model.count(lastDays: 7)) episodes")
                        LabeledContent("Last 30 days", value: "\(model.count(lastDays: 30)) episodes")
                        if let hr = model.typicalEpisodeHR {
                            LabeledContent("Typical episode HR", value: "\(hr) bpm")
                        }
                        if let hour = model.mostCommonHour {
                            LabeledContent("Most common time", value: hourLabel(hour))
                        }
                    }

                    Section("Episodes") {
                        ForEach(model.episodes) { episode in
                            NavigationLink(value: episode) {
                                EpisodeRow(episode: episode)
                            }
                        }
                    }
                }

                if let error = model.errorMessage {
                    Section { Text(error).foregroundStyle(.orange) }
                }

                Section {
                    Text("PulseLog is a symptom journal, not a medical device, and does not diagnose arrhythmias. Share this log with your doctor. Call 911 for chest pain, fainting, or severe shortness of breath.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("PulseLog")
            .navigationDestination(for: Episode.self) { EpisodeDetailView(episode: $0) }
            .toolbar {
                if let url = model.csvURL, !model.episodes.isEmpty {
                    ShareLink(item: url) {
                        Label("Export CSV", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .overlay {
                if model.loaded && model.episodes.isEmpty && model.errorMessage == nil {
                    ContentUnavailableView("No episodes yet",
                                           systemImage: "heart.text.square",
                                           description: Text("Tap \"Log palpitations\" on Apple Watch when you feel symptoms."))
                }
            }
            .refreshable { await model.load() }
            .task { await model.load() }
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}

struct EpisodeRow: View {
    let episode: Episode

    var body: some View {
        HStack {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(episode.start.formatted(date: .abbreviated, time: .shortened))
                    .font(.headline)
                Text("\(episode.symptom.shortLabel) · \(episode.severity?.label ?? "Unspecified")"
                     + (episode.source == "alert" ? " · from alert" : ""))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let avg = episode.avgHR {
                Text("\(Int(avg)) bpm")
                    .font(.subheadline.monospacedDigit())
            }
        }
    }

    private var color: Color {
        switch episode.severity {
        case .mild?:     return .yellow
        case .moderate?: return .orange
        case .severe?:   return .red
        case nil:        return .gray
        }
    }
}
