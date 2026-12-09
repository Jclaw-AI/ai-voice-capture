import SwiftUI

struct LegalView: View {
    let slug: String
    let titleKey: String

    @State private var doc: APIClient.LegalDoc?
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        Group {
            if loading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if failed {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(L("legal.loadFailed"))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(rendered)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle(doc?.title ?? L(titleKey))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                doc = try await APIClient.shared.legalDoc(slug)
                failed = false
            } catch {
                failed = true
            }
            loading = false
        }
    }

    /// Basic Markdown rendering with a plain-text fallback.
    private var rendered: AttributedString {
        let content = doc?.content ?? ""
        if let attr = try? AttributedString(
            markdown: content,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return attr
        }
        return AttributedString(content)
    }
}
