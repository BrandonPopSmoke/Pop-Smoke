//
//  ContentView.swift
//  PulseLog Watch App
//
//  Home screen: one large button to start logging, plus settings.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var router: AppRouter
    @AppStorage(SettingsKey.alertsEnabled) private var alertsEnabled = true
    @State private var setupError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Button {
                        router.requestCapture(trigger: nil)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "heart.text.square.fill")
                                .font(.system(size: 34))
                            Text("Log palpitations")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 90)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                    Label(alertsEnabled ? "Background alerts on" : "Background alerts off",
                          systemImage: alertsEnabled ? "bell.fill" : "bell.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }

                    if let setupError {
                        Text(setupError)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.horizontal, 4)
            }
            .navigationTitle("PulseLog")
        }
        .fullScreenCover(isPresented: $router.captureRequested, onDismiss: { router.reset() }) {
            CaptureFlowView(trigger: router.pendingTrigger)
        }
        .task { await setUp() }
    }

    /// Requests Health and notification permission (prompts only the first time).
    private func setUp() async {
        do {
            try await HealthKitManager.shared.requestAuthorization(includeWorkout: true)
            BackgroundMonitor.shared.enableBackgroundDelivery()
        } catch {
            setupError = error.localizedDescription
        }
        await AlertNotifier.requestPermission()
    }
}
