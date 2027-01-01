import SwiftUI
import FroschKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var clientID = ""
    @State private var clientSecret = ""
    @State private var gqlClientID = ""
    @State private var archiveURL = ""
    @State private var archiveToken = ""
    @State private var gateHeader = ""
    @State private var gateValue = ""
    @State private var showBugReport = false

    var body: some View {
        Form {
            Section("Twitch") {
                if let user = model.session?.user {
                    HStack {
                        AvatarView(url: user.profileImage)
                        VStack(alignment: .leading) {
                            Text(user.displayName)
                            Text("Angemeldet").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Button("Abmelden", role: .destructive) {
                        Task { await model.logout() }
                    }
                } else {
                    Button("Mit Twitch anmelden") {
                        Task { await model.startBrowserLogin() }
                    }
                    Button("Mit Gerätecode anmelden") {
                        Task { await model.startDeviceLogin() }
                    }
                    if let device = model.deviceCode {
                        Text("Code: \(device.userCode)").font(.title2.monospaced())
                        Text(device.verificationURI).font(.footnote)
                    }
                }
                if !model.authMessage.isEmpty {
                    Text(model.authMessage).foregroundStyle(.orange)
                }
            }

            Section("Zugangsdaten") {
                Text("Keine Schlüssel liegen im öffentlichen Repo. Client-ID und optionales Secret bleiben auf dem Gerät.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextField("Twitch-Client-ID", text: $clientID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Twitch-Client-Secret, nur falls die App Confidential ist", text: $clientSecret)
                TextField("GQL-Client-ID für Katalog und Wiedergabe", text: $gqlClientID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Archiv-Server-URL", text: $archiveURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Archiv-Zugang, falls der Server ihn braucht", text: $archiveToken)
                TextField("Optionaler Gate-Header", text: $gateHeader)
                    .textInputAutocapitalization(.never)
                SecureField("Wert des Gate-Headers", text: $gateValue)
                Button("Zugangsdaten speichern") {
                    Task {
                        var next = model.config
                        next.twitchClientID = clientID
                        next.twitchClientSecret = clientSecret
                        next.gqlClientID = gqlClientID
                        next.archiveBaseURL = archiveURL
                        next.archiveAccessToken = archiveToken
                        next.archiveGateHeaderName = gateHeader
                        next.archiveGateHeaderValue = gateValue
                        await model.saveConfig(next)
                    }
                }
            }

            Section("Darstellung") {
                Picker("Design", selection: setting(\.theme)) {
                    Text("Dunkel").tag(ThemePref.dunkel)
                    Text("Hell").tag(ThemePref.hell)
                }
                Picker("Akzent", selection: setting(\.accent)) {
                    Text("Grün").tag(AccentPref.gruen)
                    Text("Blau").tag(AccentPref.blau)
                    Text("Lila").tag(AccentPref.lila)
                    Text("Orange").tag(AccentPref.orange)
                }
                Picker("Qualität", selection: setting(\.quality)) {
                    Text("Automatisch").tag(QualityPref.auto)
                    Text("720p").tag(QualityPref.p720)
                    Text("480p").tag(QualityPref.p480)
                    Text("360p").tag(QualityPref.p360)
                }
                Toggle("Pi-Status ausblenden", isOn: setting(\.hidePi))
            }

            Section("Hilfe") {
                Button("Fehler melden") { showBugReport = true }
            }

            Section {
                let version = model.appVersion()
                Text("Version \(version.0) (\(version.1))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Mehr")
        .sheet(isPresented: $showBugReport) { BugReportView() }
        .onAppear {
            clientID = model.config.twitchClientID
            clientSecret = model.config.twitchClientSecret
            gqlClientID = model.config.gqlClientID
            archiveURL = model.config.archiveBaseURL
            archiveToken = model.config.archiveAccessToken
            gateHeader = model.config.archiveGateHeaderName
            gateValue = model.config.archiveGateHeaderValue
        }
    }

    private func setting<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.settings[keyPath: keyPath] },
            set: { value in
                var next = model.settings
                next[keyPath: keyPath] = value
                model.saveSettings(next)
            }
        )
    }
}
