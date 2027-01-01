import SwiftUI
import AVKit
import FroschKit

enum WatchMode: Hashable {
    case live(String)
    case vod(String)
    case archive(String)
}

struct WatchView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    let mode: WatchMode

    @State private var title = "Wird geladen…"
    @State private var subtitle = ""
    @State private var login = ""
    @State private var userID = ""
    @State private var videoID = ""
    @State private var messages: [ChatMessage] = []
    @State private var chatStatus = "Chat"
    @State private var emotes: [String: EmoteInfo] = [:]
    @State private var draft = ""
    @State private var chatNote = ""
    @State private var showChatSheet = false
    @State private var showBugReport = false
    @State private var liveChat: LiveChatClient?
    @State private var replay: VODReplayController?
    @State private var overlayOffset = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            let wide = sizeClass == .regular || geo.size.width > 700
            ZStack {
                Color.black.ignoresSafeArea()
                if wide && model.settings.chatDock != .unten && !model.settings.chatHidden {
                    HStack(spacing: 0) {
                        if model.settings.chatDock == .links { chatPane }
                        playerColumn
                        if model.settings.chatDock != .links { chatPane }
                    }
                } else {
                    VStack(spacing: 0) {
                        playerColumn
                        if !model.settings.chatHidden && model.settings.chatDock != .frei {
                            chatPane.frame(height: model.settings.chatHeight)
                        }
                    }
                    if model.settings.chatDock == .frei && !model.settings.chatHidden {
                        chatPane
                            .frame(width: model.settings.chatWidth, height: model.settings.chatHeight)
                            .background(.black.opacity(model.settings.overlayOpacity))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .offset(overlayOffset)
                            .gesture(
                                DragGesture()
                                    .onChanged { overlayOffset = $0.translation }
                                    .onEnded { _ in
                                        DiagnosticRingBuffer.shared.record(category: "chat", message: "Chat verschoben")
                                    }
                            )
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Chat") { showChatSheet = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Fehler melden") { showBugReport = true }
            }
        }
        .sheet(isPresented: $showChatSheet) { ChatSheet() }
        .sheet(isPresented: $showBugReport) { BugReportView() }
        .task { await start() }
        .onDisappear { stop() }
        .onReceive(model.playback.$currentTime) { time in
            Task { await syncReplay(time) }
        }
    }

    private var playerColumn: some View {
        VStack(spacing: 8) {
            ZStack {
                VideoPlayer(player: model.playback.player)
                    .aspectRatio(16 / 9, contentMode: .fit)
                if model.playback.recovery.showReloadControl || model.playback.recovery.health == .failed || model.playback.recovery.health == .stalled {
                    VStack(spacing: 10) {
                        Text(model.playback.recovery.message.isEmpty ? "Wiedergabe unterbrochen" : model.playback.recovery.message)
                            .foregroundStyle(.white)
                        Button("Video neu laden") {
                            Task { await model.playback.reload() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .background(.black.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            HStack {
                VStack(alignment: .leading) {
                    Text(title).font(.headline).foregroundStyle(.white).lineLimit(2)
                    Text(subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if case .vod = mode {
                    Button("Speichern") {
                        Task {
                            do { try await model.saveToArchive(videoID: videoID) }
                            catch { chatNote = error.localizedDescription }
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 12)
            controls
        }
    }

    private var controls: some View {
        HStack {
            Button(model.playback.recovery.health == .paused ? "Weiter" : "Pause") {
                if model.playback.recovery.health == .paused {
                    model.playback.play()
                } else {
                    model.playback.pause()
                }
            }
            if case .live = mode {
                Text("Live").foregroundStyle(FroschTheme.live)
            } else {
                Slider(
                    value: Binding(
                        get: { model.playback.currentTime },
                        set: { model.playback.seek(to: $0) }
                    ),
                    in: 0...max(model.playback.duration, 1)
                )
                Text(Formatters.clock(model.playback.currentTime))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white)
            }
            Menu("Tempo") {
                ForEach([0.5, 1.0, 1.25, 1.5, 2.0], id: \.self) { value in
                    Button("\(value, specifier: "%g")×") { model.playback.setRate(Float(value)) }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var chatPane: some View {
        VStack(spacing: 0) {
            HStack {
                Text(chatStatus).font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(8)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: model.settings.chatCompact ? 2 : 6) {
                        ForEach(messages) { message in
                            ChatLine(message: message, fontSize: model.settings.chatFontSize, emoteSize: model.settings.emoteSize)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, 8)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
            if model.session != nil, case .live = mode {
                HStack {
                    TextField("Nachricht", text: $draft)
                        .textFieldStyle(.roundedBorder)
                    Button("Senden") { Task { await send() } }
                }
                .padding(8)
            }
            if !chatNote.isEmpty {
                Text(chatNote).font(.caption).foregroundStyle(.orange).padding(.horizontal, 8)
            }
        }
        .background(Color(red: 0.07, green: 0.07, blue: 0.08))
    }

    private func start() async {
        DiagnosticRingBuffer.shared.record(category: "ansicht", message: "Wiedergabeansicht geöffnet")
        do {
            switch mode {
            case .live(let channel):
                login = channel
                let page = try await model.loadChannel(channel)
                title = page?.live?.title ?? channel
                subtitle = page?.displayName ?? channel
                userID = page?.id ?? ""
                RecentStore.shared.remember(RecentChannel(login: channel, displayName: page?.displayName ?? channel, profileImage: page?.profileImage ?? ""))
                await model.playback.start(.live(login: channel))
                startLiveChat(channel)
            case .vod(let id):
                videoID = id
                let video = try await model.loadVideo(id)
                title = video?.title ?? "Aufzeichnung"
                subtitle = video?.owner.displayName ?? ""
                login = video?.owner.login ?? ""
                userID = video?.owner.id ?? ""
                let resume = ProgressStore.shared.position(for: id)
                await model.playback.start(.vod(id: id), resumeAt: resume)
                replay = model.makeVodReplay(videoID: id)
            case .archive(let id):
                let job = try await model.archiveJob(id: id)
                title = job.title
                subtitle = job.login
                login = job.login
                videoID = job.videoId
                userID = job.ownerId
                await model.playback.start(.archive(jobID: job.id, videoBytes: job.videoBytes), resumeAt: ProgressStore.shared.position(for: id))
                replay = model.makeArchiveReplay(jobID: id)
            }
            if !userID.isEmpty {
                emotes = await model.loadEmotes(userID: userID, login: login)
            }
            applyQuality()
        } catch {
            chatNote = error.localizedDescription
            DiagnosticRingBuffer.shared.record(category: "player", message: "Wiedergabe konnte nicht starten")
        }
    }

    private func startLiveChat(_ channel: String) {
        let client = model.makeLiveChat(login: channel)
        client.onStatus = { status in
            Task { @MainActor in chatStatus = status }
        }
        client.onMessage = { message in
            Task { @MainActor in
                var next = message
                next.fragments = await EmoteCatalog().apply(to: message.fragments, emotes: emotes)
                messages.append(next)
                if messages.count > 220 { messages.removeFirst(messages.count - 220) }
            }
        }
        client.connect()
        liveChat = client
        chatStatus = "Live-Chat"
    }

    private func syncReplay(_ time: Double) async {
        guard let replay else { return }
        do {
            let result = try await replay.visibleMessages(at: time, delay: model.settings.chatDelay)
            messages = result.messages
            chatStatus = result.status
        } catch {
            chatStatus = "Chat-Replay unterbrochen"
        }
        if case .vod = mode {
            ProgressStore.shared.save(WatchProgress(id: videoID, title: title, login: login, thumbnail: "", position: time, duration: model.playback.duration, kind: "vod"))
        }
        if case .archive(let id) = mode {
            ProgressStore.shared.save(WatchProgress(id: id, title: title, login: login, thumbnail: "", position: time, duration: model.playback.duration, kind: "archive"))
        }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        do {
            try await model.sendChat(broadcasterID: userID, message: text)
            draft = ""
        } catch {
            chatNote = error.localizedDescription
        }
    }

    private func applyQuality() {
        switch model.settings.quality {
        case .auto: model.playback.setQuality(maxHeight: 0)
        case .p720: model.playback.setQuality(maxHeight: 720)
        case .p480: model.playback.setQuality(maxHeight: 480)
        case .p360: model.playback.setQuality(maxHeight: 360)
        }
    }

    private func stop() {
        liveChat?.disconnect()
        model.playback.stop()
        DiagnosticRingBuffer.shared.record(category: "ansicht", message: "Wiedergabeansicht geschlossen")
    }
}

struct ChatLine: View {
    let message: ChatMessage
    let fontSize: Double
    let emoteSize: Double

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Text(message.displayName)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(Color(hex: message.color))
            fragments
        }
    }

    private var fragments: some View {
        HStack(spacing: 2) {
            ForEach(Array(message.fragments.enumerated()), id: \.offset) { _, fragment in
                switch fragment {
                case .text(let text):
                    Text(text).font(.system(size: fontSize)).foregroundStyle(.white)
                case .twitchEmote(_, let id):
                    AsyncImage(url: URL(string: "https://static-cdn.jtvnw.net/emoticons/v2/\(id)/default/dark/2.0")) { image in
                        image.resizable().scaledToFit()
                    } placeholder: { Color.clear }
                    .frame(width: emoteSize, height: emoteSize)
                case .thirdParty(_, let url, _):
                    AsyncImage(url: URL(string: url)) { image in
                        image.resizable().scaledToFit()
                    } placeholder: { Color.clear }
                    .frame(width: emoteSize, height: emoteSize)
                }
            }
        }
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: cleaned.count == 6 ? r : 0.84, green: cleaned.count == 6 ? g : 0.86, blue: cleaned.count == 6 ? b : 0.89)
    }
}
