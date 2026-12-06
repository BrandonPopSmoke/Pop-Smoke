//
//  SettingsView.swift
//  PulseLog Watch App
//
//  Alert thresholds. Defaults are placeholders; set them with her cardiologist.
//

import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.alertsEnabled) private var alertsEnabled = true
    @AppStorage(SettingsKey.restingThreshold) private var restingThreshold = DetectorSettings.default.restingThreshold
    @AppStorage(SettingsKey.jumpThreshold) private var jumpThreshold = DetectorSettings.default.jumpThreshold

    var body: some View {
        Form {
            Section {
                Toggle("Background alerts", isOn: $alertsEnabled)
            } footer: {
                Text("Prompts you to log when your heart rate looks unusual while at rest. Checks run a few times per hour, not continuously.")
            }

            Section("High at rest") {
                Stepper(value: $restingThreshold, in: 90...160, step: 5) {
                    Text("\(Int(restingThreshold)) bpm")
                }
            }

            Section {
                Stepper(value: $jumpThreshold, in: 15...60, step: 5) {
                    Text("+\(Int(jumpThreshold)) bpm")
                }
            } header: {
                Text("Sudden jump")
            } footer: {
                Text("Rise above your lowest resting reading in the previous 10 minutes.")
            }

            Section {
                Text("PulseLog is a symptom journal, not a medical device. Keep Apple's Irregular Rhythm and High Heart Rate notifications turned on in the Watch app on iPhone. Call 911 for chest pain, fainting, or shortness of breath.")
                    .font(.footnote)
            }
        }
        .navigationTitle("Settings")
    }
}
