import Combine
import Foundation
import MessageUI
import UIKit
import UserNotifications

/// Handles SMS alerts and local push notifications when a drone is confirmed.
final class AlertManager: NSObject, ObservableObject {

    // MARK: - Published state

    @Published var phoneNumber: String = ""
    @Published var alertHistory: [AlertEvent] = []
    @Published var pendingSMSMessage: SMSMessage?    // Set to present the SMS composer
    @Published var showNoSMSCapabilityAlert = false
    @Published var notificationsAuthorized = false

    // MARK: - Types

    struct AlertEvent: Identifiable {
        let id = UUID()
        let timestamp: Date
        let method: String
        let confidence: Float
        let source: String
    }

    struct SMSMessage: Identifiable {
        let id = UUID()
        let recipient: String
        let body: String
    }

    // MARK: - Init

    override init() {
        super.init()
        loadSavedPhoneNumber()
        requestNotificationAuthorization()
    }

    // MARK: - Public API

    /// Called by `DroneDetectionManager` when a drone is confirmed.
    func triggerDroneAlert(result: DetectionResult?) {
        let confidence = result?.confidence ?? 1.0
        let source     = result?.source.rawValue ?? "Unknown"
        let timestamp  = Date()

        let body = buildSMSBody(confidence: confidence, source: source, timestamp: timestamp)

        // 1. Send SMS (if device capable & number configured)
        trySendSMS(body: body)

        // 2. Fire local push notification (works even when app is in foreground)
        sendLocalNotification(body: body)

        // 3. Log
        let event = AlertEvent(timestamp: timestamp,
                               method: "SMS + Notification",
                               confidence: confidence,
                               source: source)
        DispatchQueue.main.async {
            self.alertHistory.insert(event, at: 0)
            if self.alertHistory.count > 50 { self.alertHistory.removeLast() }
        }
    }

    // MARK: - Phone number persistence

    func savePhoneNumber(_ number: String) {
        phoneNumber = number
        UserDefaults.standard.set(number, forKey: "droneAlertPhoneNumber")
    }

    private func loadSavedPhoneNumber() {
        phoneNumber = UserDefaults.standard.string(forKey: "droneAlertPhoneNumber") ?? ""
    }

    // MARK: - SMS

    private func trySendSMS(body: String) {
        guard !phoneNumber.isEmpty else { return }

        if MFMessageComposeViewController.canSendText() {
            DispatchQueue.main.async {
                self.pendingSMSMessage = SMSMessage(recipient: self.phoneNumber, body: body)
            }
        } else {
            // Device cannot send SMS (simulator, iPad without cellular, etc.)
            // Fall back to URL scheme which hands off to Messages.
            tryURLSchemeFallback(body: body)
        }
    }

    private func tryURLSchemeFallback(body: String) {
        guard
            !phoneNumber.isEmpty,
            let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
            let url = URL(string: "sms:\(phoneNumber)&body=\(encoded)")
        else { return }

        DispatchQueue.main.async {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Local notifications

    private func requestNotificationAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
            [weak self] granted, _ in
            DispatchQueue.main.async { self?.notificationsAuthorized = granted }
        }
    }

    private func sendLocalNotification(body: String) {
        let content = UNMutableNotificationContent()
        content.title = "⚠️ Drone Detected!"
        content.body  = body
        content.sound = .defaultCritical

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content,
                                            trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Message body

    private func buildSMSBody(confidence: Float, source: String, timestamp: Date) -> String {
        let pct = Int(confidence * 100)
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .medium
        let timeStr = formatter.string(from: timestamp)

        return """
        🚨 DRONE ALERT 🚨
        A drone was detected near your location.
        Time: \(timeStr)
        Confidence: \(pct)%
        Detection method: \(source)
        Stay alert and verify your surroundings.
        — DroneDetector App
        """
    }
}

// MARK: - MFMessageComposeViewControllerDelegate

extension AlertManager: MFMessageComposeViewControllerDelegate {
    func messageComposeViewController(
        _ controller: MFMessageComposeViewController,
        didFinishWith result: MessageComposeResult
    ) {
        controller.dismiss(animated: true)
    }
}
