//
//  PulseLogWatchApp.swift
//  PulseLog Watch App
//
//  Entry point. HealthKit observer queries must be registered at launch so the system
//  can wake the app for background delivery, hence the WKApplicationDelegate.
//

import SwiftUI
import WatchKit
import UserNotifications

@main
struct PulseLogWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(AppRouter.shared)
        }
    }
}

/// Shared navigation state so a notification tap can open the capture flow.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    @Published var captureRequested = false
    @Published private(set) var pendingTrigger: String?

    func requestCapture(trigger: String?) {
        pendingTrigger = trigger
        captureRequested = true
    }

    func reset() {
        captureRequested = false
        pendingTrigger = nil
    }
}

final class WatchAppDelegate: NSObject, WKApplicationDelegate, UNUserNotificationCenterDelegate {

    func applicationDidFinishLaunching() {
        UNUserNotificationCenter.current().delegate = self
        AlertNotifier.registerCategories()
        BackgroundMonitor.shared.start()
    }

    /// HealthKit background delivery calls the observer query handlers directly; any other
    /// background task the system hands us is simply completed.
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        backgroundTasks.forEach { $0.setTaskCompletedWithSnapshot(false) }
    }

    // Show the alert even when the app is in the foreground.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    // "Log episode" (or tapping the notification body) opens the capture flow.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        guard content.categoryIdentifier == AlertNotifier.category,
              response.actionIdentifier != AlertNotifier.dismissAction else { return }
        let trigger = content.userInfo[AlertNotifier.triggerKey] as? String
        await MainActor.run { AppRouter.shared.requestCapture(trigger: trigger) }
    }
}
