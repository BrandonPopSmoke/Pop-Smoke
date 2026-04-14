import AVFoundation
import Accelerate

/// Listens for the characteristic high-frequency buzz of drone motors (typically 80–300 Hz
/// fundamental with harmonics, plus propeller noise 1–8 kHz).
final class DroneAudioAnalyzer {

    // MARK: - Public callback

    /// Called on the main queue with a confidence score 0–1 when drone audio is detected.
    var onDroneDetected: ((Float) -> Void)?

    // MARK: - Private

    private let engine = AVAudioEngine()
    private let fftSize = 4096
    private var isRunning = false

    // Characteristic drone frequency bands (Hz)
    private let motorBand:     ClosedRange<Float> = 80...300
    private let propellerBand: ClosedRange<Float> = 1000...8000
    private let harmonicBand:  ClosedRange<Float> = 600...1200

    // MARK: - Control

    func start() {
        guard !isRunning else { return }
        requestMicrophonePermission { [weak self] granted in
            guard granted else { return }
            self?.beginListening()
        }
    }

    func stop() {
        guard isRunning else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        isRunning = false
    }

    // MARK: - Setup

    private func requestMicrophonePermission(completion: @escaping (Bool) -> Void) {
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            completion(true)
        case .undetermined:
            AVAudioSession.sharedInstance().requestRecordPermission { completion($0) }
        default:
            completion(false)
        }
    }

    private func beginListening() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord,
                                    mode: .measurement,
                                    options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
        } catch {
            print("DroneAudioAnalyzer: AVAudioSession setup failed – \(error)")
            return
        }

        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(fftSize), format: format) {
            [weak self] buffer, _ in
            self?.analyzeBuffer(buffer, sampleRate: Float(format.sampleRate))
        }

        do {
            try engine.start()
            isRunning = true
        } catch {
            print("DroneAudioAnalyzer: AVAudioEngine start failed – \(error)")
        }
    }

    // MARK: - FFT Analysis

    private func analyzeBuffer(_ buffer: AVAudioPCMBuffer, sampleRate: Float) {
        guard
            let channelData = buffer.floatChannelData?[0]
        else { return }

        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }

        // Copy samples
        var samples = [Float](repeating: 0, count: fftSize)
        let copyCount = min(frameCount, fftSize)
        samples.withUnsafeMutableBufferPointer { ptr in
            channelData.withMemoryRebound(to: Float.self, capacity: copyCount) { src in
                ptr.baseAddress!.assign(from: src, count: copyCount)
            }
        }

        // Apply Hann window
        var window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        vDSP_vmul(samples, 1, window, 1, &samples, 1, vDSP_Length(fftSize))

        // FFT
        let log2n = vDSP_Length(log2(Float(fftSize)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        var realPart = samples
        var imagPart = [Float](repeating: 0, count: fftSize)
        var splitComplex = DSPSplitComplex(realp: &realPart, imagp: &imagPart)

        vDSP_fft_zip(fftSetup, &splitComplex, 1, log2n, FFTDirection(FFT_FORWARD))

        // Magnitude spectrum
        var magnitudes = [Float](repeating: 0, count: fftSize / 2)
        vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(fftSize / 2))

        // Analyse bands
        let binHz = sampleRate / Float(fftSize)
        let motorEnergy    = bandEnergy(magnitudes: magnitudes, band: motorBand, binHz: binHz)
        let propellerEnergy = bandEnergy(magnitudes: magnitudes, band: propellerBand, binHz: binHz)
        let harmonicEnergy = bandEnergy(magnitudes: magnitudes, band: harmonicBand, binHz: binHz)

        // Total energy for normalisation
        var totalEnergy: Float = 0
        vDSP_sve(magnitudes, 1, &totalEnergy, vDSP_Length(magnitudes.count))
        guard totalEnergy > 1e-6 else { return }

        let motorRatio     = motorEnergy / totalEnergy
        let propellerRatio = propellerEnergy / totalEnergy
        let harmonicRatio  = harmonicEnergy / totalEnergy

        // Weighted confidence score
        let confidence = (motorRatio * 0.4 + propellerRatio * 0.35 + harmonicRatio * 0.25)
                         .clamped(to: 0...1)

        // Threshold: fire only when clearly above background noise
        if confidence > 0.55 {
            DispatchQueue.main.async {
                self.onDroneDetected?(confidence)
            }
        }
    }

    private func bandEnergy(magnitudes: [Float], band: ClosedRange<Float>, binHz: Float) -> Float {
        let low  = max(0, Int(band.lowerBound / binHz))
        let high = min(magnitudes.count - 1, Int(band.upperBound / binHz))
        guard low <= high else { return 0 }
        var energy: Float = 0
        vDSP_sve(Array(magnitudes[low...high]), 1, &energy, vDSP_Length(high - low + 1))
        return energy
    }
}

private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
