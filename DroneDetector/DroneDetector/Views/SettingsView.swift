import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var alertManager: AlertManager
    @EnvironmentObject var detectionManager: DroneDetectionManager
    @Environment(\.dismiss) private var dismiss

    @State private var phoneInput: String = ""
    @State private var showSaved = false

    var body: some View {
        NavigationView {
            Form {
                // Phone number
                Section {
                    HStack {
                        Image(systemName: "phone.fill")
                            .foregroundColor(.blue)
                        TextField("+1 (555) 000-0000", text: $phoneInput)
                            .keyboardType(.phonePad)
                            .autocorrectionDisabled()
                    }
                } header: {
                    Text("Alert phone number")
                } footer: {
                    Text("This number receives an SMS each time a drone is confirmed. Leave blank to use notifications only.")
                        .font(.caption)
                }

                // Save
                Section {
                    Button {
                        alertManager.savePhoneNumber(phoneInput)
                        showSaved = true
                    } label: {
                        HStack {
                            Spacer()
                            Text("Save")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .overlay(
                        Group {
                            if showSaved {
                                HStack {
                                    Spacer()
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                    Text("Saved")
                                        .foregroundColor(.green)
                                    Spacer()
                                }
                                .transition(.opacity)
                            }
                        }
                    )
                }

                // Detection info
                Section("Detection pipeline") {
                    InfoRow(label: "Visual",
                            value: "Vision contour heuristics\n(swap in DroneDetector.mlmodel for higher accuracy)")
                    InfoRow(label: "Audio",
                            value: "FFT motor & propeller band analysis")
                    InfoRow(label: "Confirmation",
                            value: "3 consecutive high-confidence frames")
                    InfoRow(label: "Alert cooldown",
                            value: "60 seconds between repeated alerts")
                }

                // Alert history
                if !alertManager.alertHistory.isEmpty {
                    Section("Alert history") {
                        ForEach(alertManager.alertHistory.prefix(10)) { event in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.timestamp, style: .time)
                                    .font(.subheadline.bold())
                                Text("\(event.source) · \(Int(event.confidence * 100))% confidence")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                phoneInput = alertManager.phoneNumber
            }
            .onChange(of: showSaved) { newValue in
                if newValue {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        showSaved = false
                    }
                }
            }
        }
    }
}

private struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.subheadline.bold())
            Text(value).font(.caption).foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}
