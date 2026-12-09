import SwiftUI

struct RecordingDetailView: View {
    @EnvironmentObject var appState: AppState
    let row: RecordingRow

    @StateObject private var player = AudioPlayer()
    @State private var analysis: Analysis?
    @State private var recording: Recording?
    @State private var loadingAnalysis = false
    @State private var analysisMsg: String?
    @State private var localFileURL: URL?
    @State private var downloadedURL: URL?
    @State private var downloading = false
    @State private var pendingSeek: Double?
    @State private var editingTranscript = false
    @State private var transcriptDraft = ""
    @State private var reanalyzeMsg: String?
    @State private var feedbackVote: String?
    // Local-mode analysis
    @State private var localItem: LocalRecording?
    @State private var localAnalyzing = false
    @State private var localAnalyzeMsg: String?
    // Speaker labels
    @State private var speakerLabels: [String: String] = [:]
    @State private var autoSpeakers: Set<String> = []
    @State private var renamingSpeaker: String?
    @State private var renameText: String = ""
    @State private var savingSpeaker = false
    @State private var renameError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                playerCard

                if appState.serviceMode == .cloud {
                    if let transcript = (recording?.transcript ?? row.remote?.transcript), !transcript.isEmpty {
                        let speakers = detectedSpeakers(in: transcript)
                        if !speakers.isEmpty {
                            speakerSection(speakers)
                        }
                        let sentences = recording?.transcriptSentences ?? row.remote?.transcriptSentences ?? []
                        if !sentences.isEmpty {
                            sentenceTranscriptCard(sentences)
                        } else {
                            transcriptCard(displayTranscript(transcript))
                        }
                    }
                    analysisSection
                } else {
                    localNote
                }
            }
            .padding()
        }
        .navigationTitle(row.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if appState.serviceMode == .cloud, let t = (recording?.transcript ?? row.remote?.transcript), !t.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { transcriptDraft = t; editingTranscript = true } label: {
                        Image(systemName: "square.and.pencil")
                    }
                }
            }
        }
        .sheet(isPresented: $editingTranscript) {
            NavigationStack {
                TextEditor(text: $transcriptDraft)
                    .padding()
                    .navigationTitle(L("detail.editTranscript"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button(L("common.cancel")) { editingTranscript = false } }
                        ToolbarItem(placement: .confirmationAction) { Button(L("common.save")) { Task { await saveTranscript() } } }
                    }
            }
        }
        .task { await load() }
        .onDisappear { player.stop() }
    }

    private func saveTranscript() async {
        editingTranscript = false
        guard !row.id.isEmpty else { return }
        if let updated = try? await APIClient.shared.updateTranscript(recordingId: row.id, transcript: transcriptDraft) {
            recording = updated
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(statusLabel(row.status), systemImage: "circle.fill")
                    .font(.caption)
                    .foregroundStyle(Color.statusColor(row.status))
                Spacer()
                Text(localizedDateTime(row.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                Label(formatDuration(row.duration), systemImage: "clock")
                if let size = (recording?.fileSize ?? row.remote?.fileSize ?? row.local?.fileSize) {
                    Label(formatSize(size), systemImage: "doc")
                }
                let m = sourceMeta(row.source)
                Label(m.label, systemImage: m.icon).foregroundStyle(Theme.primary)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Player

    private var playerCard: some View {
        VStack(spacing: 12) {
            // Draggable scrubber
            Slider(
                value: Binding(
                    get: { player.current },
                    set: { player.seek(to: $0) }
                ),
                in: 0...max(player.duration, 0.1)
            )
            .tint(Theme.primary)
            .disabled(!player.loaded)

            HStack {
                Text(timeStr(player.current)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                Text(timeStr(player.duration)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }

            HStack(spacing: 18) {
                // Back 15s
                Button { player.seek(to: player.current - 15) } label: {
                    Image(systemName: "gobackward.15").font(.title3)
                }.disabled(!player.loaded)

                Button { togglePlayPrepared() } label: {
                    if downloading {
                        ProgressView()
                    } else {
                        Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 52)).foregroundStyle(Theme.primary)
                    }
                }

                // Forward 15s
                Button { player.seek(to: player.current + 15) } label: {
                    Image(systemName: "goforward.15").font(.title3)
                }.disabled(!player.loaded)

                Spacer()

                // Playback rate
                Menu {
                    ForEach([0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { r in
                        Button { player.setRate(Float(r)) } label: {
                            Label(String(format: "%.2gx", r), systemImage: player.rate == Float(r) ? "checkmark" : "")
                        }
                    }
                } label: {
                    Text(String(format: "%.2gx", player.rate))
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.primary.opacity(0.12))
                        .foregroundStyle(Theme.primary)
                        .clipShape(Capsule())
                }
            }
            .foregroundStyle(Theme.primary)

            // Voice only (when segment data is available)
            if !(player.segments.isEmpty) {
                Toggle(isOn: Binding(get: { player.voiceOnly }, set: { player.setVoiceOnly($0) })) {
                    Label(L("detail.voiceOnly"), systemImage: "waveform.path")
                        .font(.subheadline)
                }
                .tint(Theme.primary)
            }
        }
        .padding()
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func timeStr(_ t: TimeInterval) -> String {
        guard t.isFinite, t >= 0 else { return "0:00" }
        let s = Int(t); return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Plays from the given second (tapping a transcript line or source); loads first if needed
    private func seekAndPlay(_ t: Double) {
        if player.loaded { player.seek(to: t); player.play(); return }
        pendingSeek = t
        if let url = localFileURL {
            if player.load(url: url) { player.seek(to: t); player.play(); pendingSeek = nil }
        } else {
            Task { await downloadAndPlay() }
        }
    }

    /// Prepares playback (load local files directly, download cloud files first), then plays
    private func togglePlayPrepared() {
        if player.loaded {
            player.togglePlay()
            return
        }
        if let url = localFileURL {
            if player.load(url: url) {
                player.segments = (row.local == nil ? row.remote?.segments : nil)?.map { ($0.start, $0.end) } ?? []
                player.play()
            }
        } else {
            Task { await downloadAndPlay() }
        }
    }

    // MARK: - Transcript

    // MARK: - Speakers

    /// Extracts speaker numbers from the transcript. The server labels lines as "说话人N：" (Speaker N), so that token is matched literally. Sorted numerically.
    private func detectedSpeakers(in text: String) -> [String] {
        var found = Set<String>()
        let pattern = "说话人([0-9]+)"
        if let re = try? NSRegularExpression(pattern: pattern) {
            let ns = text as NSString
            for m in re.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                if m.numberOfRanges > 1 { found.insert(ns.substring(with: m.range(at: 1))) }
            }
        }
        return found.sorted { (Int($0) ?? 0) < (Int($1) ?? 0) }
    }

    /// Replaces the server's "Speaker N" labels in the transcript with assigned names
    private func displayTranscript(_ text: String) -> String {
        var out = text
        for (num, name) in speakerLabels where !name.isEmpty {
            out = out.replacingOccurrences(of: "说话人\(num)：", with: "\(name)：")
            out = out.replacingOccurrences(of: "说话人\(num):", with: "\(name):")
        }
        return out
    }

    private func speakerName(_ num: String) -> String {
        if let n = speakerLabels[num], !n.isEmpty { return n }
        return L("detail.speaker") + num
    }

    private func speakerSection(_ speakers: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("detail.speakers"), systemImage: "person.2.fill").font(.headline)
            Text(L("detail.speakers.hint")).font(.caption).foregroundStyle(.secondary)
            FlexibleView(data: speakers, spacing: 8, lineSpacing: 8) { num in
                let isGuess = autoSpeakers.contains(num)
                return Button {
                    renamingSpeaker = num
                    renameText = speakerLabels[num] ?? ""
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isGuess ? "sparkles" : "person.crop.circle")
                            .font(.caption)
                            .foregroundStyle(isGuess ? Color.orange : Color.primary)
                        Text(speakerName(num)).font(.subheadline)
                        if isGuess {
                            Text(L("detail.speakers.guess")).font(.caption2)
                                .foregroundStyle(.orange)
                        }
                        Image(systemName: "pencil").font(.caption2).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Theme.cardBg)
                    .overlay(
                        Capsule().strokeBorder(isGuess ? Color.orange.opacity(0.6) : Color.clear,
                                               style: StrokeStyle(lineWidth: 1, dash: [3]))
                    )
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .sheet(isPresented: Binding(
            get: { renamingSpeaker != nil },
            set: { if !$0 { renamingSpeaker = nil } }
        )) {
            NavigationStack {
                Form {
                    Section {
                        TextField(L("detail.speakers.namePlaceholder"), text: $renameText)
                            .textInputAutocapitalization(.never)
                            .submitLabel(.done)
                            .onSubmit { Task { await saveSpeakerName() } }
                    } header: {
                        Text(L("detail.speakers.rename"))
                    } footer: {
                        if let e = renameError { Text(e).foregroundStyle(.red) }
                    }
                }
                .navigationTitle(L("detail.speakers.rename"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L("common.cancel")) { renamingSpeaker = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("common.save")) { Task { await saveSpeakerName() } }
                            .disabled(savingSpeaker)
                    }
                }
            }
            .presentationDetents([.height(200)])
        }
    }

    private func saveSpeakerName() async {
        guard let num = renamingSpeaker else { return }
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        savingSpeaker = true
        renameError = nil
        defer { savingSpeaker = false }
        do {
            let updated = try await APIClient.shared.setSpeakerLabels(recordingId: row.id, labels: [num: name])
            // Use the server response as the source of truth
            speakerLabels = updated.speakerLabels ?? speakerLabels
            autoSpeakers = Set(updated.autoSpeakers ?? Array(autoSpeakers))
            recording = updated
            renamingSpeaker = nil   // Close only after a successful save
        } catch {
            renameError = (error as? APIError)?.errorDescription ?? L("common.saveFailed")
        }
    }

    // Tappable per-sentence transcript: tap a line to play from there
    private func sentenceTranscriptCard(_ sentences: [TranscriptSentence]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(L("detail.transcript"), systemImage: "text.quote").font(.headline)
                Spacer()
                Text(L("detail.tapToPlay")).font(.caption2).foregroundStyle(.secondary)
            }
            ForEach(sentences) { s in
                Button { seekAndPlay(s.start) } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Text(timeStr(s.start)).font(.caption2.monospacedDigit())
                            .foregroundStyle(Theme.primary).frame(width: 38, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            if let sp = s.speaker {
                                Text(speakerName("\(sp)")).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            Text(s.text).font(.subheadline).foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func transcriptCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("detail.transcript"), systemImage: "text.quote").font(.headline)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.primary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - Analysis

    @ViewBuilder
    private var analysisSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(L("detail.aiAnalysis"), systemImage: "sparkles").font(.headline)

            if loadingAnalysis {
                HStack { ProgressView(); Text(L("detail.analyzing")).foregroundStyle(.secondary) }
                    .font(.subheadline)
            } else if let a = analysis {
                if let insight = a.insight, !insight.isEmpty {
                    insightCard(insight)
                }
                if let summary = a.summary, !summary.isEmpty {
                    card(title: L("detail.summary"), icon: "doc.text") {
                        Text(summary).font(.subheadline)
                    }
                }
                if !a.tags.isEmpty {
                    card(title: L("detail.tags"), icon: "tag") {
                        FlowTags(tags: a.tags)
                    }
                }
                if !a.keyPoints.isEmpty {
                    card(title: L("detail.keyPoints"), icon: "list.bullet") {
                        bullets(a.keyPoints)
                    }
                }
                if !a.actionItems.isEmpty {
                    card(title: L("detail.todos"), icon: "checklist") {
                        bullets(a.actionItems.map { $0.displayText })
                    }
                }
                if !a.reminders.isEmpty {
                    card(title: L("detail.reminders"), icon: "bell") {
                        bullets(a.reminders.map { $0.displayText })
                    }
                }
                if !a.commitments.isEmpty {
                    card(title: L("detail.commitments"), icon: "hand.raised") {
                        bullets(a.commitments.map { c in
                            let who = (c.who?.isEmpty == false) ? "\(c.who!)：" : ""
                            return who + c.content
                        })
                    }
                }
                HStack(spacing: 16) {
                    ShareLink(item: shareText(a)) {
                        Label(L("detail.share"), systemImage: "square.and.arrow.up").font(.subheadline)
                    }
                    Spacer()
                    // Feedback
                    Button { Task { await vote("up") } } label: {
                        Image(systemName: feedbackVote == "up" ? "hand.thumbsup.fill" : "hand.thumbsup")
                            .foregroundStyle(feedbackVote == "up" ? Brand.green : .secondary)
                    }.buttonStyle(.plain)
                    Button { Task { await vote("down") } } label: {
                        Image(systemName: feedbackVote == "down" ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                            .foregroundStyle(feedbackVote == "down" ? Brand.red : .secondary)
                    }.buttonStyle(.plain)
                }.padding(.top, 4)

                Button { Task { await reanalyze() } } label: {
                    Label(reanalyzeMsg ?? L("detail.reanalyze"), systemImage: "arrow.clockwise")
                        .font(.subheadline).foregroundStyle(Theme.primary)
                }.disabled(reanalyzeMsg != nil)
            } else {
                Text(analysisMsg ?? L("detail.noAnalysis"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button(L("detail.refreshAnalysis")) { Task { await loadAnalysis() } }
                    .font(.subheadline)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var localNote: some View {
        let item = localItem ?? row.local
        // Transcript
        if let t = item?.transcript, !t.isEmpty {
            transcriptCard(t)
        }
        VStack(alignment: .leading, spacing: 14) {
            Label(L("detail.aiAnalysis"), systemImage: "sparkles").font(.headline)

            if let a = item?.localAnalysis {
                if let insight = a.insight, !insight.isEmpty {
                    insightCard(insight)
                }
                if let summary = a.summary, !summary.isEmpty {
                    card(title: L("detail.summary"), icon: "doc.text") { Text(summary).font(.subheadline) }
                }
                if !a.tags.isEmpty {
                    card(title: L("detail.tags"), icon: "tag") { FlowTags(tags: a.tags) }
                }
                if !a.keyPoints.isEmpty {
                    card(title: L("detail.keyPoints"), icon: "list.bullet") { bullets(a.keyPoints) }
                }
                if !a.actionItems.isEmpty {
                    card(title: L("detail.todos"), icon: "checklist") { bullets(a.actionItems.map { $0.displayText }) }
                }
                if !a.reminders.isEmpty {
                    card(title: L("detail.reminders"), icon: "bell") { bullets(a.reminders.map { $0.displayText }) }
                }
                Button { Task { await analyzeLocal() } } label: {
                    Label(L("detail.local.reanalyze"), systemImage: "arrow.clockwise").font(.subheadline)
                }.disabled(localAnalyzing)
            } else {
                Text(L("detail.local.note"))
                    .font(.subheadline).foregroundStyle(.secondary)
                if let msg = localAnalyzeMsg {
                    Text(msg).font(.caption).foregroundStyle(localAnalyzing ? Color.secondary : Color.red)
                }
                Button { Task { await analyzeLocal() } } label: {
                    HStack {
                        if localAnalyzing { ProgressView() } else { Image(systemName: "sparkles") }
                        Text(localAnalyzing ? L("detail.local.analyzing") : L("detail.local.analyze"))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.gradient)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }.disabled(localAnalyzing)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func analyzeLocal() async {
        guard let item = (localItem ?? row.local) else { return }
        localAnalyzing = true
        localAnalyzeMsg = L("detail.local.uploading")
        let fileURL = LocalStore.shared.fileURL(for: item)
        do {
            let r = try await APIClient.shared.analyzeOneshot(fileURL: fileURL)
            var updated = item
            updated.transcript = r.transcript
            updated.localAnalysis = LocalAnalysis(
                insight: r.insight, summary: r.summary, keyPoints: r.keyPoints, actionItems: r.actionItems,
                tags: r.tags, reminders: r.reminders, sentiment: r.sentiment,
                importance: r.importance ?? 3)
            LocalStore.shared.update(updated)
            localItem = updated
            localAnalyzeMsg = nil
        } catch {
            localAnalyzeMsg = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
        localAnalyzing = false
    }

    // MARK: - Helpers

    private func vote(_ v: String) async {
        feedbackVote = (feedbackVote == v) ? nil : v
        await APIClient.shared.submitFeedback(itemKey: "insight:\(row.id)", vote: feedbackVote ?? "none")
    }

    private func reanalyze() async {
        reanalyzeMsg = L("detail.reanalyzing")
        _ = try? await APIClient.shared.reanalyze(recordingId: row.id)
        // Poll until done (up to ~90s)
        for _ in 0..<30 {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if let r = try? await APIClient.shared.getRecording(id: row.id) {
                recording = r
                if r.status == "done" || r.status == "error" || r.status == "no_speech" {
                    if r.status == "done" { try? await loadAnalysisFresh() }
                    break
                }
            }
        }
        reanalyzeMsg = nil
    }

    private func loadAnalysisFresh() async throws {
        analysis = try await APIClient.shared.getAnalysis(recordingId: row.id)
    }

    /// Builds the shareable summary text
    private func shareText(_ a: Analysis) -> String {
        var s = "【\(row.title)】\n"
        if let i = a.insight, !i.isEmpty { s += "\n\(i)\n" }
        if let sum = a.summary, !sum.isEmpty { s += "\n\(L("share.summary"))\(sum)\n" }
        if !a.keyPoints.isEmpty { s += "\n\(L("share.keyPoints"))\n" + a.keyPoints.map { "· \($0)" }.joined(separator: "\n") + "\n" }
        if !a.actionItems.isEmpty { s += "\n\(L("share.todos"))\n" + a.actionItems.map { "□ \($0.displayText)" }.joined(separator: "\n") + "\n" }
        s += "\n— Voice Capture"
        return s
    }

    /// Analysis overview card (most prominent, pinned to the top)
    private func insightCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(L("detail.insight"), systemImage: "lightbulb.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.primary)
            Text(text).font(.subheadline).foregroundStyle(.primary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.primary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func card<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.primary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bullets(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text("•").foregroundStyle(Theme.primary)
                    Text(item).font(.subheadline)
                }
            }
        }
    }

    // MARK: - Load

    private func load() async {
        if row.isLocal, let item = row.local {
            localFileURL = LocalStore.shared.fileURL(for: item)
            // Fetch the latest (analysis may already exist)
            localItem = LocalStore.shared.load().first(where: { $0.id == item.id }) ?? item
        } else {
            await loadAnalysis()
        }
    }

    private func loadAnalysis() async {
        guard appState.serviceMode == .cloud, let rec = row.remote else { return }
        // Refresh recording details (to get the transcript)
        recording = try? await APIClient.shared.getRecording(id: rec.id)
        speakerLabels = recording?.speakerLabels ?? rec.speakerLabels ?? [:]
        autoSpeakers = Set(recording?.autoSpeakers ?? rec.autoSpeakers ?? [])
        loadingAnalysis = true
        analysisMsg = nil
        do {
            analysis = try await APIClient.shared.getAnalysis(recordingId: rec.id)
        } catch {
            analysis = nil
            analysisMsg = (error as? APIError)?.errorDescription ?? L("detail.noAnalysisShort")
        }
        loadingAnalysis = false
    }

    private func downloadAndPlay() async {
        guard let rec = row.remote,
              let url = await APIClient.shared.downloadURL(for: rec.id),
              let token = KeychainHelper.read(key: "token") else { return }
        downloading = true
        defer { downloading = false }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 120
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                analysisMsg = "\(L("detail.downloadFail"))（HTTP \(http.statusCode)）"; return
            }
            // Save with an extension so AVAudioPlayer can detect the format
            let ext = (rec.fileName as NSString).pathExtension.isEmpty ? "wav" : (rec.fileName as NSString).pathExtension
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("play_\(rec.id).\(ext)")
            try? FileManager.default.removeItem(at: tmp)
            try data.write(to: tmp)
            downloadedURL = tmp
            if player.load(url: tmp) {
                // Load voice segments for voice-only mode
                let segs = (recording?.segments ?? rec.segments) ?? []
                player.segments = segs.map { ($0.start, $0.end) }
                if let t = pendingSeek { player.seek(to: t); pendingSeek = nil }
                player.play()
            } else {
                analysisMsg = L("detail.downloadFail")
            }
        } catch {
            analysisMsg = L("detail.downloadFail")
        }
    }
}

func formatSize(_ bytes: Int) -> String {
    let b = Double(bytes)
    if b >= 1_073_741_824 { return String(format: "%.2f GB", b / 1_073_741_824) }
    if b >= 1_048_576 { return String(format: "%.2f MB", b / 1_048_576) }
    if b >= 1024 { return String(format: "%.1f KB", b / 1024) }
    return "\(bytes) B"
}

/// Simple flow layout for tags
struct FlowTags: View {
    let tags: [String]
    var body: some View {
        FlexibleView(data: tags, spacing: 8, lineSpacing: 8) { tag in
            Text(tag)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.primary.opacity(0.12))
                .foregroundStyle(Theme.primary)
                .clipShape(Capsule())
        }
    }
}

/// Wrapping layout
struct FlexibleView<Data: Collection, Content: View>: View where Data.Element: Hashable {
    let data: Data
    let spacing: CGFloat
    let lineSpacing: CGFloat
    let content: (Data.Element) -> Content

    @State private var totalHeight: CGFloat = .zero

    var body: some View {
        GeometryReader { geo in
            self.generateContent(in: geo)
        }
        .frame(height: totalHeight)
    }

    private func generateContent(in geo: GeometryProxy) -> some View {
        var width = CGFloat.zero
        var height = CGFloat.zero
        return ZStack(alignment: .topLeading) {
            ForEach(Array(data), id: \.self) { item in
                content(item)
                    .padding(.trailing, spacing)
                    .padding(.bottom, lineSpacing)
                    .alignmentGuide(.leading) { d in
                        if abs(width - d.width) > geo.size.width {
                            width = 0
                            height -= d.height
                        }
                        let result = width
                        if item == Array(data).last { width = 0 } else { width -= d.width }
                        return result
                    }
                    .alignmentGuide(.top) { _ in
                        let result = height
                        if item == Array(data).last { height = 0 }
                        return result
                    }
            }
        }
        .background(heightReader)
    }

    private var heightReader: some View {
        GeometryReader { geo -> Color in
            DispatchQueue.main.async { self.totalHeight = geo.size.height }
            return .clear
        }
    }
}
