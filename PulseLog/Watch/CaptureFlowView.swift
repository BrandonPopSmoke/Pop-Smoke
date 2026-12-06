//
//  CaptureFlowView.swift
//  PulseLog Watch App
//
//  Measure (60 s live heart rate) -> classify (type + severity) -> saved to Apple Health.
//  Measurement starts immediately because the data during the episode matters most;
//  she can classify after.
//

import SwiftUI
import WatchKit

struct CaptureFlowView: View {
    let trigger: String?

    @EnvironmentObject private var router: AppRouter
    @StateObject private var capture = LiveCaptureSession(duration: 60)
    @State private var phase: Phase = .measuring
    @State private var symptom: EpisodeSymptom = .pounding
    @State private var saveError: String?

    private enum Phase { case measuring, classify, saving, done }

    var body: some View {
        Group {
            switch phase {
            case .measuring: measuringView
            case .classify:  classifyView
            case .saving:    ProgressView("Saving…")
            case .done:      doneView
            }
        }
        .onAppear {
            capture.start()
            WKInterfaceDevice.current().play(.start)
        }
        .onChange(of: capture.finished) { _, finished in
            if finished && phase == .measuring {
                WKInterfaceDevice.current().play(.stop)
                phase = .classify
            }
        }
        .onDisappear {
            if !capture.finished { capture.cancel() }
        }
    }

    // MARK: Measuring

    private var measuringView: some View {
        VStack(spacing: 6) {
            Text(capture.currentBPM.map { "\(Int($0.rounded()))" } ?? "--")
                .font(.system(size: 48, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text("BPM").font(.caption2).foregroundStyle(.secondary)

            ProgressView(value: capture.progress)
                .tint(.red)

            Text(capture.notice ?? "Sit still, arm relaxed · \(capture.secondsRemaining)s")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button("Done") { Task { await capture.stop() } }
                .tint(.red)
        }
    }

    // MARK: Classify

    private var classifyView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let s = capture.summary {
                    Text("Avg \(Int(s.avgBPM.rounded())) · Max \(Int(s.maxBPM.rounded())) bpm")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Text("What did it feel like?").font(.headline)
                ForEach(EpisodeSymptom.allCases) { option in
                    Button {
                        symptom = option
                    } label: {
                        Label(option.label,
                              systemImage: symptom == option ? "checkmark.circle.fill" : "circle")
                    }
                }

                Text("How bad?").font(.headline)
                ForEach(EpisodeSeverity.allCases) { severity in
                    Button(severity.label) { save(severity) }
                        .tint(color(for: severity))
                }

                if let saveError {
                    Text(saveError).font(.footnote).foregroundStyle(.orange)
                }

                Button("Discard", role: .destructive) { router.reset() }
                    .padding(.top, 6)
            }
        }
    }

    // MARK: Done

    private var doneView: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.green)
                Text("Saved to Health").font(.headline)
                Text("If it is still happening, open the ECG app now and record a 30-second reading for your doctor.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Close") { router.reset() }
            }
        }
    }

    // MARK: Actions

    private func save(_ severity: EpisodeSeverity) {
        phase = .saving
        Task {
            do {
                let start = capture.startDate ?? Date()
                try await HealthKitManager.shared.saveEpisode(
                    symptom: symptom,
                    severity: severity,
                    start: start,
                    end: capture.endDate ?? Date(),
                    summary: capture.summary,
                    source: trigger == nil ? "manual" : "alert",
                    trigger: trigger)
                WKInterfaceDevice.current().play(.success)
                phase = .done
            } catch {
                saveError = "Could not save: \(error.localizedDescription)"
                WKInterfaceDevice.current().play(.failure)
                phase = .classify
            }
        }
    }

    private func color(for severity: EpisodeSeverity) -> Color {
        switch severity {
        case .mild:     return .yellow
        case .moderate: return .orange
        case .severe:   return .red
        }
    }
}
