import Foundation
import AVFoundation
import Combine

@MainActor
final class AudioPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isPlaying = false
    @Published var current: TimeInterval = 0      // Current position (seconds)
    @Published var duration: TimeInterval = 0
    @Published var rate: Float = 1.0              // Playback rate
    @Published var voiceOnly = false              // Voice only (skip silence)
    @Published var loaded = false

    /// Voice segments [start, end] in seconds, used by voice-only mode to skip silence
    var segments: [(start: Double, end: Double)] = []

    private var player: AVAudioPlayer?
    private var timer: Timer?

    /// Loads a local file (cloud recordings must be downloaded first)
    @discardableResult
    func load(url: URL) -> Bool {
        stop()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.enableRate = true
            p.prepareToPlay()
            player = p
            duration = p.duration
            current = 0
            loaded = true
            return true
        } catch {
            loaded = false
            return false
        }
    }

    func togglePlay() { isPlaying ? pause() : play() }

    func play() {
        guard let p = player else { return }
        p.enableRate = true
        p.rate = rate
        p.play()
        isPlaying = true
        startTimer()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        stopTimer()
    }

    func stop() {
        player?.stop()
        player = nil
        isPlaying = false
        current = 0
        loaded = false
        stopTimer()
    }

    /// Seek (scrubber)
    func seek(to seconds: TimeInterval) {
        guard let p = player else { return }
        let t = max(0, min(seconds, duration))
        p.currentTime = t
        current = t
    }

    func setRate(_ r: Float) {
        rate = r
        if isPlaying { player?.rate = r }
    }

    func setVoiceOnly(_ on: Bool) {
        voiceOnly = on
        if on { skipIfInGap() }
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, let p = self.player else { return }
                self.current = p.currentTime
                if self.voiceOnly { self.skipIfInGap() }
            }
        }
    }

    private func stopTimer() { timer?.invalidate(); timer = nil }

    /// Voice-only mode: if in a silent gap, jump to the start of the next voice segment
    private func skipIfInGap() {
        guard voiceOnly, !segments.isEmpty, let p = player else { return }
        let t = p.currentTime
        // Inside a segment: do nothing
        if segments.contains(where: { t >= $0.start - 0.15 && t <= $0.end + 0.15 }) { return }
        if let next = segments.first(where: { $0.start > t }) {
            p.currentTime = next.start
            current = next.start
        } else {
            // Past the last voice segment -> finish
            p.stop(); isPlaying = false; current = 0; stopTimer()
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.current = 0
            self.stopTimer()
        }
    }
}
