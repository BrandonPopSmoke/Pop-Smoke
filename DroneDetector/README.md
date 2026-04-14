# DroneDetector — iPhone App

An iOS app that continuously monitors camera and microphone input to detect nearby drones and automatically sends an SMS alert to a configured phone number.

---

## Features

| Feature | Detail |
|---|---|
| **Visual detection** | Vision framework contour analysis + optional CoreML model |
| **Audio detection** | Real-time FFT analysis of motor (80–300 Hz) and propeller (1–8 kHz) frequency bands |
| **Confirmation window** | 3 consecutive high-confidence frames before firing an alert (reduces false positives) |
| **SMS alert** | Opens iOS Messages with a pre-filled message to your saved number |
| **Push notification** | Fires a local `UNUserNotification` even when the alert sheet is dismissed |
| **Alert cooldown** | 60-second minimum between repeated alerts |
| **Alert history** | Last 50 alerts logged in-app with timestamp, confidence, and method |

---

## Requirements

- **Xcode 15+**
- **iOS 16.0+**
- **Physical iPhone** (camera required; SMS requires cellular capability)
- Apple Developer account (for device signing)

---

## Getting Started

### 1. Clone and open

```bash
git clone <repo-url>
cd DroneDetector
open DroneDetector.xcodeproj
```

### 2. Set your Team

In Xcode → Target → Signing & Capabilities, select your Apple Developer Team.

### 3. Build and run on device

Connect your iPhone and press **Run** (⌘R). The simulator cannot test the camera or SMS.

### 4. Configure your alert number

Tap the **gear icon** → enter your phone number in E.164 format (`+15550001234`) → tap **Save**.

---

## Upgrading to a trained CoreML model (recommended)

The app ships with a Vision contour heuristic as the visual detector. To use a real drone-detection CoreML model:

1. **Obtain a model** — train one with [Create ML](https://developer.apple.com/machine-learning/create-ml/) or convert an open-source YOLO drone checkpoint with [coremltools](https://github.com/apple/coremltools).
2. **Drag `DroneDetector.mlmodel`** into the Xcode project (check "Add to target: DroneDetector").
3. **Uncomment the CoreML block** in `DroneDetectionManager.swift` under `setupVisualPipeline()` and remove the fallback call.

### Recommended open-source models

| Model | Notes |
|---|---|
| [YOLOv8-drone](https://github.com/ultralytics/ultralytics) | Train on a drone dataset, then `coremltools` export |
| [DroneDetect dataset](https://github.com/ctu-mrs/DroneDetect) | ~4 k labelled images, multiple environments |

---

## Architecture

```
DroneDetector/
├── DroneDetectorApp.swift        # @main entry; injects environment objects
├── ContentView.swift             # Root SwiftUI view + SMS sheet wiring
├── Models/
│   └── DetectionResult.swift    # Value types: DetectionResult, DetectionState
├── Managers/
│   ├── CameraManager.swift      # AVCaptureSession → CMSampleBuffer stream
│   ├── DroneAudioAnalyzer.swift # AVAudioEngine + vDSP FFT
│   ├── DroneDetectionManager.swift  # Orchestrates visual + audio pipelines
│   └── AlertManager.swift       # MFMessageComposeViewController + UNUserNotificationCenter
└── Views/
    ├── CameraPreviewView.swift   # AVCaptureVideoPreviewLayer wrapper
    ├── DetectionOverlayView.swift# Bounding box + status pill overlay
    ├── SMSComposerView.swift     # UIViewControllerRepresentable for MFMessageComposeViewController
    └── SettingsView.swift        # Phone number config + alert history
```

### Detection pipeline

```
Camera frames (30 fps)
        │
        ▼
CameraManager (AVFoundation)
        │  CMSampleBuffer
        ▼
DroneDetectionManager
  ├── VNDetectContoursRequest (fallback)
  │       └── dronelikenessScore()  →  DetectionResult (visual)
  └── VNCoreMLRequest (when model present)
              └── label == "drone"  →  DetectionResult (visual)

Microphone samples (4096-frame blocks)
        │
        ▼
DroneAudioAnalyzer (vDSP FFT)
  └── motor + propeller band ratios → DetectionResult (audio)

Both pipelines feed into:
DroneDetectionManager.handleDetection()
  └── Sliding confirmation window (3 frames)
          └── AlertManager.triggerDroneAlert()
                  ├── MFMessageComposeViewController (SMS)
                  └── UNUserNotificationCenter (push notification)
```

---

## Privacy

All processing is **on-device**. No video, audio, or location data is sent to any server. The only network activity is the SMS you send.

---

## License

MIT
