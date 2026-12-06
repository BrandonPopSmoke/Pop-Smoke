//
//  Settings.swift
//  PulseLog (shared)
//
//  UserDefaults keys for detector thresholds. Each device keeps its own copy;
//  the watch copy is the one that drives alerts.
//

import Foundation

enum SettingsKey {
    static let alertsEnabled    = "alertsEnabled"
    static let restingThreshold = "restingThreshold"
    static let jumpThreshold    = "jumpThreshold"
    static let lastAlertDate    = "lastAlertDate"
    static let lastIrregularSeen = "lastIrregularSeen"
    static let lastHighHRSeen   = "lastHighHRSeen"
}

extension DetectorSettings {
    /// Current settings from UserDefaults, falling back to defaults.
    static func load(_ defaults: UserDefaults = .standard) -> DetectorSettings {
        var s = DetectorSettings.default
        if let v = defaults.object(forKey: SettingsKey.restingThreshold) as? Double { s.restingThreshold = v }
        if let v = defaults.object(forKey: SettingsKey.jumpThreshold) as? Double { s.jumpThreshold = v }
        return s
    }
}
