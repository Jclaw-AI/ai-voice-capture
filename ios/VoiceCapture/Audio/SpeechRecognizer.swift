import Foundation
import Speech
import AVFoundation

/// Live speech-to-text using the built-in iOS speech recognizer, in the app language. Used for voice questions.
@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var listening = false
    @Published var errorMsg: String?

    private let recognizer: SFSpeechRecognizer? = {
        let id: String
        switch Localizer.shared.lang {
        case .zh: id = "zh-CN"
        case .ja: id = "ja-JP"
        case .en: id = "en-US"
        }
        return SFSpeechRecognizer(locale: Locale(identifier: id))
    }()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let engine = AVAudioEngine()

    /// Requests permissions when the screen appears, so the first tap records instead of only showing the prompt.
    func prepare() {
        SFSpeechRecognizer.requestAuthorization { _ in }
        AVAudioSession.sharedInstance().requestRecordPermission { _ in }
    }

    func toggle() { listening ? stop() : start() }

    func start() {
        errorMsg = nil
        let speechOK = SFSpeechRecognizer.authorizationStatus() == .authorized
        let micOK = AVAudioSession.sharedInstance().recordPermission == .granted
        if speechOK && micOK {
            beginSession()
            return
        }
        // Not authorized yet: request, then start automatically once granted
        SFSpeechRecognizer.requestAuthorization { s in
            DispatchQueue.main.async {
                guard s == .authorized else { self.errorMsg = L("speech.err.speechPermission"); return }
                AVAudioSession.sharedInstance().requestRecordPermission { g in
                    DispatchQueue.main.async {
                        guard g else { self.errorMsg = L("speech.err.micPermission"); return }
                        self.beginSession()
                    }
                }
            }
        }
    }

    private func beginSession() {
        guard let recognizer, recognizer.isAvailable else { errorMsg = L("speech.err.unavailable"); return }
        transcript = ""
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            // Prefer on-device recognition (offline, faster); fall back to server-based otherwise
            if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
            request = req

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0 else { errorMsg = L("speech.err.micUnavailable"); return }
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                self?.request?.append(buffer)
            }
            engine.prepare()
            try engine.start()
            listening = true

            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                guard let self else { return }
                if let result {
                    Task { @MainActor in self.transcript = result.bestTranscription.formattedString }
                }
                // Stop only on error; keep listening until the user taps again
                if error != nil {
                    Task { @MainActor in self.stop() }
                }
            }
        } catch {
            errorMsg = L("speech.err.startFailed")
            stop()
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        if engine.isRunning { engine.stop() }
        request?.endAudio()
        task?.cancel()
        request = nil; task = nil
        listening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
