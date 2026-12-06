//
//  PulseLogApp.swift
//  PulseLog (iPhone)
//
//  Companion app: reviews episodes the watch saved to Apple Health and exports them
//  for her care team.
//

import SwiftUI

@main
struct PulseLogApp: App {
    var body: some Scene {
        WindowGroup {
            HistoryView()
        }
    }
}
