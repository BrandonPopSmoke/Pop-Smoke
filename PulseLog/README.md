# PulseLog — Apple Watch palpitation journal

PulseLog lets the wearer record heart palpitations on Apple Watch at the moment they happen. It captures a
60-second live heart-rate measurement, saves the episode to Apple Health, and alerts her when her heart
rate looks unusual while she is at rest. An iPhone companion shows each episode against her heart-rate
timeline and exports a CSV for her cardiologist.

> **Not a medical device.** PulseLog is a symptom journal. It does not detect or diagnose arrhythmias.
> Use Apple's FDA-cleared features (ECG app and Irregular Rhythm Notifications) for that, and call 911 for
> chest pain, fainting, or severe shortness of breath.

## 1. Turn on Apple's built-in features first

These features are clinically validated and do work that a third-party app cannot.

| Feature | Where to enable (iPhone) | What it does |
|---|---|---|
| Irregular Rhythm Notifications | Watch app → Heart → Irregular Rhythm | Background screening for signs of AFib |
| High / Low Heart Rate Notifications | Watch app → Heart | Alerts above or below a threshold while inactive |
| ECG app | Health app → Browse → Heart → Electrocardiograms | 30-second single-lead ECG on demand (Series 4 or later, not SE) |
| AFib History | Health app → Heart | Weekly AFib burden, if she has an AFib diagnosis |

PulseLog adds what those features lack: one-tap symptom logging with heart-rate context, alerts tuned to
her thresholds, and a single history to share with her doctor.

## 2. How it works

```
 Apple Watch                                   Apple Health                 iPhone
 ┌───────────────────────────────┐             ┌──────────────────┐         ┌───────────────────────┐
 │ "Log palpitations" button     │             │ Symptom samples  │  sync   │ History + summary     │
 │   └─ 60 s live HR session ────┼─ save ────▶ │  - Rapid/Pounding│ ──────▶ │ Episode detail:       │
 │      (workout discarded)      │             │  - Skipped beat  │         │  HR chart ±15 min     │
 │   └─ type + severity          │             │  + HR metadata   │         │  ECGs within 30 min   │
 │                               │             │                  │         │ CSV export            │
 │ BackgroundMonitor             │ ◀─ observe ─│ Heart rate,      │         └───────────────────────┘
 │   └─ PalpitationDetector ─────┼─ notify ──▶ "Feeling palpitations? Tap to log"
 └───────────────────────────────┘             │ Irregular rhythm │
                                               │ High HR events   │
                                               └──────────────────┘
```

### Capture flow (watch)

1. She taps **Log palpitations**. The watch starts a short workout session, which samples heart rate about
   once per second instead of every few minutes.
2. After 60 seconds (or when she taps **Done**), she picks the type and severity.
3. The episode is saved to Apple Health as a standard symptom (`Rapid, Pounding, or Fluttering Heartbeat`
   or `Skipped Heartbeat`). Min, average and max heart rate travel with it as metadata. The workout is
   discarded so it does not show up in Fitness.
4. The watch reminds her to record an ECG if symptoms are still present.

### Background alerts (watch)

`PalpitationDetector` checks the last 15 minutes of heart-rate samples whenever HealthKit wakes the app:

| Rule | Default | Notes |
|---|---|---|
| High at rest | ≥ 110 bpm | Samples tagged *active* (exercise) are ignored |
| Sudden jump at rest | +30 bpm over the lowest reading in the prior 10 min | Catches abrupt onset |
| Cooldown | 30 min between alerts | Avoids repeat alerts for one event |
| Apple events | Any new Irregular Rhythm or High Heart Rate event | Prompts her to log symptoms for it |

Thresholds are adjustable in **Settings** on the watch. Set them with her cardiologist.

**Limits.** watchOS budgets background delivery, so checks run a few times per hour, not continuously, and
the watch records background heart rate only periodically. Short episodes can be missed. The manual button
is the primary capture path. Apple does not let third-party apps start the ECG app or read raw sensor data
continuously.

## 3. Project layout

| Path | Purpose |
|---|---|
| `Shared/PalpitationDetector.swift` | Detection rules and capture statistics. Foundation only, unit tested |
| `Shared/HealthKitManager.swift` | Authorization, save episode, heart-rate / ECG / event queries |
| `Shared/Episode.swift` | Symptom and severity mapping to HealthKit, metadata keys |
| `Shared/Settings.swift` | UserDefaults keys and threshold loading |
| `Watch/LiveCaptureSession.swift` | 60 s high-frequency heart-rate capture via `HKWorkoutSession` |
| `Watch/BackgroundMonitor.swift` | `HKObserverQuery` + background delivery, alert logic |
| `Watch/AlertNotifier.swift` | Local notifications with **Log episode** / **I feel fine** actions |
| `Watch/*View.swift` | Watch UI: home, capture flow, settings |
| `iOS/*` | iPhone history, episode detail chart, CSV export |
| `Tests/PalpitationDetectorTests.swift` | XCTest coverage for the detector |
| `project.yml` | XcodeGen spec that generates the Xcode project |

## 4. Build and install

**Requirements**

- Mac with Xcode 15 or later
- iPhone on iOS 17+, paired Apple Watch on watchOS 10+
- Apple Developer Program membership (recommended). Free personal teams have limited capability support
  and their apps expire after 7 days.

**Steps**

1. `brew install xcodegen`
2. `cd PulseLog && xcodegen generate`
3. Open `PulseLog.xcodeproj`. For both the **PulseLog** and **PulseLogWatch** targets, select your team
   under *Signing & Capabilities*. Replace `com.example` with your own prefix in `project.yml`
   (both bundle IDs and `WKCompanionAppBundleIdentifier`) and regenerate.
4. Confirm the HealthKit capability is present on both targets and that **Background Delivery** is checked
   on the watch target.
5. Run the **PulseLog** scheme on her iPhone. The watch app installs with it (or from the Watch app on the
   iPhone → *Available Apps*).
6. On first launch, on both devices, allow Health access and notifications.
7. Add a PulseLog complication or Smart Stack widget to her watch face for one-tap access. This also gives
   the app more background time. (The widget extension is not yet included; see Roadmap.)

**Fallback if XcodeGen gives you trouble:** in Xcode, create a new *iOS App with Watch App* project, add
the HealthKit capability (plus Background Delivery on the watch), add *Workout processing* under watch
Background Modes, then drag in `Shared/` (to both targets), `Watch/` and `iOS/`.

**Tests:** `xcodebuild test -scheme PulseLog -destination 'platform=iOS Simulator,name=iPhone 15'`.
HealthKit capture and background alerts must be validated on real hardware.

## 5. Privacy

All data stays in Apple Health on her own devices and in her iCloud Health sync. PulseLog has no server,
no analytics and no network calls. Sharing happens only when she exports the CSV or uses Health app
Sharing with her provider.

## 6. Roadmap

- Watch complication / Smart Stack widget for one-tap launch
- Optional note and trigger tags (caffeine, stress, exercise, alcohol, sleep)
- Notify a family member (via Messages shortcut or a Health Sharing contact) when a severe episode is logged
- PDF report for appointments
