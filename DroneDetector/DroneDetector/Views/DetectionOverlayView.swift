import SwiftUI

/// Draws bounding boxes and confidence labels over the camera preview.
struct DetectionOverlayView: View {
    let detectionState: DetectionState
    let previewSize: CGSize

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Bounding box for the most recent visual detection
                if detectionState.isDetecting,
                   let result = detectionState.lastResult,
                   let box = result.boundingBox {
                    let rect = visionToScreen(box, in: geo.size)
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(boxColor(for: result.confidence), lineWidth: 2.5)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(.easeInOut(duration: 0.15), value: rect)

                    // Label
                    Text("DRONE \(Int(result.confidence * 100))%")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(boxColor(for: result.confidence).opacity(0.85))
                        .cornerRadius(4)
                        .position(x: rect.minX + rect.width / 2,
                                  y: max(rect.minY - 14, 14))
                }

                // Status indicator (top-left corner)
                VStack(alignment: .leading) {
                    StatusPillView(isDetecting: detectionState.isDetecting,
                                  lastResult: detectionState.lastResult)
                        .padding(.top, 8)
                        .padding(.leading, 12)
                    Spacer()
                }
            }
        }
    }

    // MARK: - Helpers

    /// Converts a Vision-normalised bounding box (origin bottom-left) to screen coordinates.
    private func visionToScreen(_ box: CGRect, in size: CGSize) -> CGRect {
        let x      = box.origin.x * size.width
        let y      = (1 - box.origin.y - box.height) * size.height  // flip Y
        let width  = box.width  * size.width
        let height = box.height * size.height
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func boxColor(for confidence: Float) -> Color {
        confidence >= 0.80 ? .red : (confidence >= 0.60 ? .orange : .yellow)
    }
}

// MARK: - Status pill

private struct StatusPillView: View {
    let isDetecting: Bool
    let lastResult: DetectionResult?

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isDetecting ? Color.red : Color.green)
                .frame(width: 8, height: 8)
                .overlay(
                    Circle()
                        .stroke(isDetecting ? Color.red.opacity(0.4) : Color.clear, lineWidth: 4)
                        .scaleEffect(isDetecting ? 2 : 1)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                                   value: isDetecting)
                )

            Text(isDetecting ? "DRONE DETECTED" : "SCANNING")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(.white)

            if let result = lastResult, isDetecting {
                Text("· \(result.source.rawValue.uppercased())")
                    .font(.system(size: 10, weight: .regular, design: .monospaced))
                    .foregroundColor(.white.opacity(0.7))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.55))
        .cornerRadius(20)
    }
}
