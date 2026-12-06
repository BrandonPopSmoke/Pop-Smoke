//
//  EpisodeDetailView.swift
//  PulseLog (iPhone)
//
//  Heart rate 15 minutes either side of the episode, plus any ECG taken within 30 minutes.
//

import SwiftUI
import Charts
import HealthKit

struct EpisodeDetailView: View {
    let episode: Episode

    @State private var readings: [HRReading] = []
    @State private var ecgs: [HKElectrocardiogram] = []
    @State private var loading = true

    var body: some View {
        List {
            Section("Heart rate ±15 min") {
                if loading {
                    ProgressView()
                } else if readings.isEmpty {
                    Text("No heart-rate samples recorded around this time.")
                        .foregroundStyle(.secondary)
                } else {
                    chart.frame(height: 220)
                }
            }

            Section("Details") {
                LabeledContent("Symptom", value: episode.symptom.label)
                LabeledContent("Severity", value: episode.severity?.label ?? "Unspecified")
                LabeledContent("Started", value: episode.start.formatted(date: .abbreviated, time: .standard))
                LabeledContent("Measured for", value: "\(Int(episode.end.timeIntervalSince(episode.start))) s")
                LabeledContent("Logged via", value: episode.source)
                if let trigger = episode.trigger {
                    LabeledContent("Alert reason", value: trigger)
                }
                if let min = episode.minHR, let avg = episode.avgHR, let max = episode.maxHR {
                    LabeledContent("Min / Avg / Max", value: "\(Int(min)) / \(Int(avg)) / \(Int(max)) bpm")
                }
                if let v = episode.variability {
                    LabeledContent("Rate variability", value: String(format: "%.1f bpm", v))
                }
                LabeledContent("Recorded by", value: episode.recordedBy)
            }

            Section("ECG within 30 min") {
                if ecgs.isEmpty {
                    Text("None. Recording an ECG during symptoms gives your doctor the most useful data.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(ecgs, id: \.uuid) { ecg in
                        LabeledContent(ecg.startDate.formatted(date: .omitted, time: .shortened),
                                       value: ecg.classification.label)
                    }
                }
            }
        }
        .navigationTitle(episode.start.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var chart: some View {
        Chart {
            ForEach(Array(readings.enumerated()), id: \.offset) { _, r in
                LineMark(x: .value("Time", r.date), y: .value("BPM", r.bpm))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Time", r.date), y: .value("BPM", r.bpm))
                    .symbolSize(12)
                    .foregroundStyle(r.motion == .active ? Color.gray : Color.red)
            }
            if episode.end.timeIntervalSince(episode.start) > 5 {
                RectangleMark(xStart: .value("Start", episode.start),
                              xEnd: .value("End", episode.end))
                    .foregroundStyle(.red.opacity(0.12))
            }
            RuleMark(x: .value("Episode", episode.start))
                .foregroundStyle(.red)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .chartYAxisLabel("bpm")
    }

    private func load() async {
        let hk = HealthKitManager.shared
        readings = (try? await hk.heartRateReadings(from: episode.start.addingTimeInterval(-15 * 60),
                                                    to: episode.end.addingTimeInterval(15 * 60))) ?? []
        ecgs = (try? await hk.electrocardiograms(from: episode.start.addingTimeInterval(-30 * 60),
                                                 to: episode.end.addingTimeInterval(30 * 60))) ?? []
        loading = false
    }
}
