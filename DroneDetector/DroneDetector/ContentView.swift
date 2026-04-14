import MessageUI
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var detectionManager: DroneDetectionManager
    @EnvironmentObject var alertManager: AlertManager

    @State private var showSettings = false
    @State private var showSMSComposer = false
    @State private var pendingSMS: AlertManager.SMSMessage?

    var body: some View {
        ZStack {
            // ── Camera background ──────────────────────────────────────────
            Color.black.ignoresSafeArea()

            if detectionManager.cameraManager.permissionGranted {
                CameraPreviewView(session: detectionManager.cameraManager.session)
                    .ignoresSafeArea()
            } else {
                PermissionPromptView()
                    .ignoresSafeArea()
            }

            // ── Detection overlay ──────────────────────────────────────────
            GeometryReader { geo in
                DetectionOverlayView(detectionState: detectionManager.state,
                                     previewSize: geo.size)
            }
            .ignoresSafeArea()

            // ── Drone detected banner ──────────────────────────────────────
            if detectionManager.state.isDetecting {
                VStack {
                    DroneAlertBanner()
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                }
                .animation(.spring(), value: detectionManager.state.isDetecting)
            }

            // ── Bottom control bar ─────────────────────────────────────────
            VStack {
                Spacer()
                ControlBar(
                    isMonitoring: detectionManager.isMonitoring,
                    onToggle: {
                        if detectionManager.isMonitoring {
                            detectionManager.stopMonitoring()
                        } else {
                            detectionManager.startMonitoring()
                        }
                    },
                    onSettings: { showSettings = true }
                )
                .padding(.bottom, 34)
            }
        }
        // Bind alertManager on first appearance
        .onAppear {
            detectionManager.bind(alertManager: alertManager)
            detectionManager.startMonitoring()
        }
        // Watch for pending SMS from AlertManager
        .onReceive(alertManager.$pendingSMSMessage.compactMap { $0 }) { message in
            pendingSMS = message
            showSMSComposer = true
        }
        // SMS composer sheet
        .sheet(isPresented: $showSMSComposer, onDismiss: {
            alertManager.pendingSMSMessage = nil
        }) {
            if let sms = pendingSMS {
                SMSComposerView(
                    recipients: [sms.recipient],
                    messageBody: sms.body,
                    isPresented: $showSMSComposer
                )
            }
        }
        // Settings sheet
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(alertManager)
                .environmentObject(detectionManager)
        }
        // Camera error overlay
        .overlay(alignment: .top) {
            if let err = detectionManager.cameraManager.error {
                Text(err)
                    .font(.footnote)
                    .foregroundColor(.white)
                    .padding(8)
                    .background(Color.red.opacity(0.85))
                    .cornerRadius(8)
                    .padding(.top, 60)
            }
        }
    }
}

// MARK: - Sub-views

private struct DroneAlertBanner: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.yellow)
            Text("DRONE DETECTED — ALERT SENT")
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.red)
        .cornerRadius(10)
        .shadow(radius: 6)
        .padding(.top, 55)
    }
}

private struct ControlBar: View {
    let isMonitoring: Bool
    let onToggle: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 32) {
            // Settings
            Button(action: onSettings) {
                Image(systemName: "gear")
                    .font(.title2)
                    .foregroundColor(.white)
                    .frame(width: 50, height: 50)
                    .background(Color.white.opacity(0.2))
                    .clipShape(Circle())
            }

            // Main toggle
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .fill(isMonitoring ? Color.red : Color.green)
                        .frame(width: 70, height: 70)
                    Image(systemName: isMonitoring ? "stop.fill" : "eye.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                }
            }
            .shadow(color: isMonitoring ? .red.opacity(0.5) : .green.opacity(0.5),
                    radius: 10)

            // Placeholder to balance HStack
            Color.clear.frame(width: 50, height: 50)
        }
        .padding(.horizontal, 40)
        .padding(.vertical, 14)
        .background(.ultraThinMaterial)
        .cornerRadius(40)
        .padding(.horizontal, 30)
    }
}

private struct PermissionPromptView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill")
                .font(.system(size: 60))
                .foregroundColor(.white.opacity(0.6))
            Text("Camera Access Required")
                .font(.title2.bold())
                .foregroundColor(.white)
            Text("DroneDetector needs camera access to scan for drones. Open Settings and grant Camera permission.")
                .font(.body)
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
    }
}
