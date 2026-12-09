import SwiftUI

struct RecorderSheet: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss
    @StateObject private var recorder = AudioRecorder()

    let onFinished: () -> Void

    @State private var pendingURL: URL?
    @State private var pendingID: String?
    @State private var pendingName: String?
    @State private var uploading = false
    @State private var statusText: String?
    @State private var finished = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Spacer()

                // Waveform animation placeholder
                ZStack {
                    Circle()
                        .fill(recorder.isRecording ? Color.red.opacity(0.15) : Theme.primary.opacity(0.12))
                        .frame(width: 180, height: 180)
                        .scaleEffect(recorder.isRecording ? 1.1 : 1.0)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: recorder.isRecording)
                    Image(systemName: recorder.isRecording ? "waveform" : "mic.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(recorder.isRecording ? .red : Theme.primary)
                }

                Text(formatDuration(recorder.elapsed))
                    .font(.system(size: 44, weight: .bold, design: .monospaced))
                    .contentTransition(.numericText())

                if let statusText = statusText {
                    HStack(spacing: 8) {
                        if uploading { ProgressView() }
                        Text(statusText).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }

                Spacer()

                // Controls
                if finished {
                    Button(L("common.done")) { onFinished(); dismiss() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                } else if recorder.isRecording {
                    Button {
                        Task { await stopAndProcess() }
                    } label: {
                        ZStack {
                            Circle().fill(.red).frame(width: 78, height: 78)
                            RoundedRectangle(cornerRadius: 6).fill(.white).frame(width: 28, height: 28)
                        }
                    }
                    .disabled(uploading)
                } else {
                    Button {
                        Task { await startRecording() }
                    } label: {
                        ZStack {
                            Circle().stroke(.red, lineWidth: 4).frame(width: 78, height: 78)
                            Circle().fill(.red).frame(width: 64, height: 64)
                        }
                    }
                }

                Spacer().frame(height: 20)
            }
            .padding()
            .navigationTitle(L("recorder.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common.cancel")) {
                        recorder.cancel(); dismiss()
                    }
                    .disabled(uploading)
                }
            }
            .alert(L("recorder.permissionTitle"), isPresented: $recorder.permissionDenied) {
                Button(L("common.ok")) { }
            } message: {
                Text(L("recorder.permissionMsg"))
            }
        }
        .interactiveDismissDisabled(recorder.isRecording || uploading)
    }

    // MARK: - Recording flow

    private func startRecording() async {
        let target = LocalStore.shared.newRecordingURL()
        pendingID = target.id
        pendingURL = target.url
        pendingName = target.name
        let ok = await recorder.start(to: target.url)
        if !ok { statusText = L("recorder.cantStart") }
    }

    private func stopAndProcess() async {
        let result = recorder.stop()
        guard let url = pendingURL, let id = pendingID, let name = pendingName else { return }

        switch appState.serviceMode {
        case .local:
            // Save locally
            let item = LocalRecording(id: id, fileName: name,
                                      relativePath: url.lastPathComponent,
                                      duration: result.duration,
                                      fileSize: result.size,
                                      createdAt: Date())
            LocalStore.shared.add(item)
            statusText = L("recorder.savedLocal")
            finished = true

        case .cloud:
            // Keep a local copy first, then upload
            uploading = true
            statusText = L("recorder.uploading")
            do {
                let rec = try await APIClient.shared.uploadRecording(fileURL: url, recordedAt: Date(), scene: appState.analysisScene, source: "app")
                statusText = L("recorder.uploadOk")
                _ = rec
                // Delete the local temp file after a successful upload
                try? FileManager.default.removeItem(at: url)
                finished = true
            } catch {
                statusText = "\(L("recorder.uploadFail"))\((error as? APIError)?.errorDescription ?? error.localizedDescription)"
                // On upload failure keep it locally so nothing is lost
                let item = LocalRecording(id: id, fileName: name,
                                          relativePath: url.lastPathComponent,
                                          duration: result.duration,
                                          fileSize: result.size,
                                          createdAt: Date())
                LocalStore.shared.add(item)
                finished = true
            }
            uploading = false
        }
    }
}
