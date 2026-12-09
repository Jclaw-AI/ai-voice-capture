import SwiftUI

struct LoginView: View {
    @EnvironmentObject var appState: AppState

    @State private var mode: ServiceMode = .cloud
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var localName = ""
    @State private var isRegister = false
    @State private var loading = false
    @State private var errorMsg: String?
    @State private var showServerConfig = false
    @State private var serverURL = ""
    @State private var legalSlug: String?

    var body: some View {
        ZStack {
            Theme.gradient.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    Spacer().frame(height: 50)

                    // Logo
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(.white)
                                .frame(width: 108, height: 108)
                                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                            BrandLogo(size: 78)
                        }
                        Text(L("app.name"))
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(.white)
                        Text(L("app.slogan"))
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    // Card
                    VStack(spacing: 20) {
                        // Mode selection
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("login.selectMode"))
                                .font(.headline)
                            HStack(spacing: 12) {
                                ForEach(ServiceMode.allCases, id: \.self) { m in
                                    ModeCard(mode: m, selected: mode == m) {
                                        withAnimation { mode = m; errorMsg = nil }
                                    }
                                }
                            }
                        }

                        Divider()

                        if mode == .cloud {
                            cloudForm
                        } else {
                            localForm
                        }

                        if let errorMsg = errorMsg {
                            Text(errorMsg)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        // Submit button
                        Button(action: submit) {
                            HStack {
                                if loading { ProgressView().tint(.white) }
                                Text(submitTitle).fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.gradient)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(loading)
                    }
                    .padding(24)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .shadow(color: .black.opacity(0.15), radius: 20, y: 10)
                    .padding(.horizontal, 20)

                    // Legal document links (viewable before sign-in)
                    HStack(spacing: 18) {
                        Button(L("legal.privacy")) { legalSlug = "privacy" }
                        Text("·").foregroundStyle(.white.opacity(0.6))
                        Button(L("legal.terms")) { legalSlug = "terms" }
                    }
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))

                    Spacer().frame(height: 40)
                }
            }
        }
        .sheet(isPresented: $showServerConfig) {
            ServerConfigSheet(serverURL: $serverURL) { url in
                appState.updateServerURL(url)
            }
        }
        .sheet(item: Binding(
            get: { legalSlug.map { LegalSheetItem(slug: $0) } },
            set: { legalSlug = $0?.slug }
        )) { item in
            NavigationStack {
                LegalView(slug: item.slug, titleKey: "legal.\(item.slug)")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(L("common.done")) { legalSlug = nil }
                        }
                    }
            }
        }
        .onAppear {
            mode = appState.serviceMode
            serverURL = appState.serverURL
        }
    }

    // MARK: - Form

    private var cloudForm: some View {
        VStack(spacing: 14) {
            Picker("", selection: $isRegister) {
                Text(L("login.signIn")).tag(false)
                Text(L("login.register")).tag(true)
            }
            .pickerStyle(.segmented)

            field(icon: "envelope", placeholder: L("login.email"), text: $email, keyboard: .emailAddress)
            if isRegister {
                field(icon: "person", placeholder: L("login.username"), text: $username)
            }
            field(icon: "lock", placeholder: L("login.password"), text: $password, secure: true)

            Button {
                showServerConfig = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "server.rack").font(.caption)
                    Text("\(L("login.server"))\(appState.serverURL)")
                        .font(.caption)
                        .lineLimit(1)
                }
                .foregroundStyle(.secondary)
            }
        }
    }

    private var localForm: some View {
        VStack(spacing: 14) {
            Text(L("login.localHint"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            field(icon: "person", placeholder: L("login.nickname"), text: $localName)
        }
    }

    private func field(icon: String, placeholder: String, text: Binding<String>, secure: Bool = false, keyboard: UIKeyboardType = .default) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 20)
            if secure {
                SecureField(placeholder, text: text)
            } else {
                TextField(placeholder, text: text)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var submitTitle: String {
        if mode == .local { return L("login.submit.local") }
        return isRegister ? L("login.submit.register") : L("login.submit.signIn")
    }

    // MARK: - Submit

    private func submit() {
        errorMsg = nil
        if mode == .local {
            appState.localLogin(name: localName)
            return
        }

        guard !email.isEmpty, !password.isEmpty else {
            errorMsg = L("login.err.emailPassword"); return
        }
        if isRegister && username.isEmpty {
            errorMsg = L("login.err.username"); return
        }

        loading = true
        Task {
            do {
                await APIClient.shared.setBaseURL(appState.serverURL)
                let resp: TokenResponse
                if isRegister {
                    resp = try await APIClient.shared.register(email: email, username: username, password: password)
                } else {
                    resp = try await APIClient.shared.login(email: email, password: password)
                }
                appState.cloudLogin(token: resp.accessToken, user: resp.user)
            } catch {
                errorMsg = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
            loading = false
        }
    }
}

// MARK: - Mode card

private struct ModeCard: View {
    let mode: ServiceMode
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: mode.icon)
                    .font(.system(size: 26))
                    .foregroundStyle(selected ? Theme.primary : .secondary)
                Text(mode.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(selected ? Theme.primary : .primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(selected ? Theme.primary.opacity(0.1) : Color(.secondarySystemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected ? Theme.primary : .clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct LegalSheetItem: Identifiable {
    let slug: String
    var id: String { slug }
}

// MARK: - Server configuration

struct ServerConfigSheet: View {
    @Binding var serverURL: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(L("server.section")) {
                    TextField("http://192.0.2.10:8090", text: $text)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Text(L("server.hint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(L("server.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("common.save")) {
                        let v = text.trimmingCharacters(in: .whitespaces)
                        if !v.isEmpty { serverURL = v; onSave(v) }
                        dismiss()
                    }
                }
            }
            .onAppear { text = serverURL }
        }
    }
}
