import SwiftUI

private struct ChatMsg: Identifiable {
    let id = UUID()
    let mine: Bool
    let text: String
    var sources: [APIClient.AskSource] = []
}

struct AskView: View {
    @EnvironmentObject var appState: AppState
    @State private var input = ""
    @State private var msgs: [ChatMsg] = []
    @State private var sending = false
    @State private var openRow: RecordingRow?
    @StateObject private var speech = SpeechRecognizer()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            if msgs.isEmpty { hint }
                            ForEach(msgs) { m in bubble(m) }
                            if sending { HStack { ProgressView(); Text(L("ask.thinking")).font(.caption).foregroundStyle(.secondary) } }
                        }
                        .padding()
                        .id("bottom")
                    }
                    .onChange(of: msgs.count) { _ in withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
                }
                inputBar
            }
            .navigationTitle(L("ask.title"))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { speech.prepare() }
            .alert(speech.errorMsg ?? "", isPresented: Binding(
                get: { speech.errorMsg != nil }, set: { if !$0 { speech.errorMsg = nil } }
            )) { Button(L("common.confirm")) { speech.errorMsg = nil } }
            .sheet(item: $openRow) { row in
                NavigationStack {
                    RecordingDetailView(row: row).environmentObject(appState)
                }
            }
        }
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right.fill").font(.largeTitle).foregroundStyle(Theme.primary)
            Text(L("ask.hint.title")).font(.headline)
            Text(L("ask.hint.body")).font(.subheadline).foregroundStyle(.secondary)
            ForEach([L("ask.example1"), L("ask.example2"), L("ask.example3")], id: \.self) { ex in
                Button { input = ex; Task { await send() } } label: {
                    Text("“\(ex)”").font(.subheadline).foregroundStyle(Theme.primary)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Theme.primary.opacity(0.08)).clipShape(Capsule())
                }.buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bubble(_ m: ChatMsg) -> some View {
        HStack {
            if m.mine { Spacer() }
            VStack(alignment: .leading, spacing: 8) {
                Text(m.text).font(.subheadline)
                    .foregroundStyle(m.mine ? .white : .primary)
                if !m.sources.isEmpty {
                    Divider()
                    Text(L("ask.sources")).font(.caption2).foregroundStyle(.secondary)
                    ForEach(m.sources) { s in
                        Button { Task { await open(s) } } label: {
                            HStack(spacing: 6) {
                                Text("[\(s.n)]").font(.caption2.bold())
                                Image(systemName: "waveform").font(.caption2)
                                Text(s.title).font(.caption).lineLimit(1)
                                Image(systemName: "chevron.right").font(.system(size: 9))
                            }.foregroundStyle(Theme.primary)
                        }.buttonStyle(.plain)
                    }
                }
            }
            .padding(12)
            .background(m.mine ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Theme.cardBg))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: 300, alignment: .leading)
            if !m.mine { Spacer() }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            // Voice question
            Button { toggleVoice() } label: {
                Image(systemName: speech.listening ? "waveform.circle.fill" : "mic.circle.fill")
                    .font(.title)
                    .foregroundStyle(speech.listening ? Color.red : Theme.primary)
                    .symbolEffect(.pulse, isActive: speech.listening)
            }
            TextField(speech.listening ? L("ask.listening") : L("ask.placeholder"), text: $input, axis: .vertical)
                .lineLimit(1...4)
                .padding(10).background(Theme.cardBg).clipShape(RoundedRectangle(cornerRadius: 12))
                .onSubmit { Task { await send() } }
            Button { Task { await send() } } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title)
                    .foregroundStyle(input.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary : Theme.primary)
            }.disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || sending)
        }
        .padding(10)
        .background(.bar)
        .onChange(of: speech.transcript) { _ in if speech.listening { input = speech.transcript } }
    }

    private func toggleVoice() {
        if speech.listening {
            speech.stop()
        } else {
            speech.start()
        }
    }

    private func send() async {
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !sending else { return }
        input = ""
        msgs.append(ChatMsg(mine: true, text: q))
        sending = true
        defer { sending = false }
        do {
            let r = try await APIClient.shared.askRecordings(question: q)
            msgs.append(ChatMsg(mine: false, text: r.answer, sources: r.sources))
        } catch {
            msgs.append(ChatMsg(mine: false, text: L("ask.failed")))
        }
    }

    private func open(_ s: APIClient.AskSource) async {
        guard let rec = try? await APIClient.shared.getRecording(id: s.recordingId) else { return }
        openRow = RecordingRow(id: rec.id, title: rec.fileName, createdAt: rec.createdAt,
                               duration: rec.duration, status: rec.status, isLocal: false,
                               source: rec.syncSource, remote: rec, local: nil)
    }
}
