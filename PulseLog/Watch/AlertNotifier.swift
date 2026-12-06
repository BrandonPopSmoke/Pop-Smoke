//
//  AlertNotifier.swift
//  PulseLog Watch App
//
//  Local notifications that ask her to confirm and log a possible episode.
//

import Foundation
import UserNotifications

enum AlertNotifier {
    static let category      = "PALPITATION_CHECK"
    static let logAction     = "LOG_EPISODE"
    static let dismissAction = "FEEL_FINE"
    static let triggerKey    = "trigger"

    static func registerCategories() {
        let log = UNNotificationAction(identifier: logAction,
                                       title: "Log episode",
                                       options: [.foreground])
        let fine = UNNotificationAction(identifier: dismissAction,
                                        title: "I feel fine",
                                        options: [])
        let category = UNNotificationCategory(identifier: category,
                                              actions: [log, fine],
                                              intentIdentifiers: [],
                                              options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func post(title: String, body: String, trigger: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.categoryIdentifier = category
        content.userInfo = [triggerKey: trigger]

        let request = UNNotificationRequest(identifier: UUID().uuidString,
                                            content: content,
                                            trigger: nil)   // deliver immediately
        try? await UNUserNotificationCenter.current().add(request)
    }
}
