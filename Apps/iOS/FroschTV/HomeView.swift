import SwiftUI
import FroschKit

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var filter = "all"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FroschTV").font(.system(size: 34, weight: .bold))
                        Text(subtitle).foregroundStyle(FroschTheme.muted(model.settings.theme))
                    }
                    Spacer()
                    if let user = model.session?.user {
                        AvatarView(url: user.profileImage, size: 36)
                    } else {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 28))
                            .foregroundStyle(FroschTheme.muted(model.settings.theme))
                    }
                }

                Picker("Filter", selection: $filter) {
                    Text("Alles").tag("all")
                    Text("Nur live").tag("live")
                    Text("Favoriten").tag("favorites")
                    Text("Archiv").tag("archive")
                }
                .pickerStyle(.segmented)

                if model.loadingHome {
                    ProgressView("Streams werden geladen…")
                }
                if !model.homeError.isEmpty {
                    EmptyStateView(title: "Streams fehlen gerade", detail: model.homeError)
                }

                if filter != "archive" {
                    if !model.progress.isEmpty {
                        section("Weiterschauen") {
                            ForEach(model.progress.prefix(6)) { item in
                                NavigationLink(value: route(for: item)) {
                                    VideoRow(video: VideoCard(id: item.id, title: item.title, lengthSeconds: Int(item.duration), publishedAt: "", views: 0, thumbnail: item.thumbnail, type: item.kind))
                                }
                            }
                        }
                    }
                    if !model.recent.isEmpty {
                        section("Zuletzt geöffnet") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(model.recent) { channel in
                                        NavigationLink(value: Route.channel(channel.login)) {
                                            VStack {
                                                AvatarView(url: channel.profileImage, size: 48)
                                                Text(channel.displayName).font(.caption).lineLimit(1)
                                            }
                                            .frame(width: 72)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    favoriteSection
                    if !model.follows.isEmpty {
                        section("Gefolgt") {
                            channelStrip(model.follows)
                        }
                    }
                    streamSection("Live auf Deutsch", streams: model.home.german)
                    streamSection("Live auf Englisch", streams: model.home.english)
                }

                if filter == "all" || filter == "archive" {
                    section("Archiv") {
                        if model.archiveJobs.filter({ $0.status == "ready" }).isEmpty {
                            EmptyStateView(title: "Noch nichts gespeichert", detail: "Auf einer Aufzeichnung auf Speichern tippen.")
                        } else {
                            ForEach(model.archiveJobs.filter { $0.status == "ready" }.prefix(filter == "archive" ? 24 : 4)) { job in
                                NavigationLink(value: Route.archive(job.id)) {
                                    VideoRow(video: VideoCard(id: job.videoId, title: job.title, lengthSeconds: job.durationSeconds, publishedAt: "", views: 0, thumbnail: job.thumbnail, type: "ARCHIVE"))
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(FroschTheme.background(model.settings.theme))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refreshHome(); await model.refreshArchive() }
        .task { await model.refreshHome() }
    }

    private var subtitle: String {
        let live = model.favorites.filter { favorite in
            (model.home.german + model.home.english + model.home.top).contains { $0.login == favorite.login }
        }
        if !live.isEmpty { return "\(live.count) \(live.count == 1 ? "Favorit" : "Favoriten") live" }
        if !model.favorites.isEmpty { return "Favoriten gerade offline" }
        return "Live, Chat und Archiv"
    }

    @ViewBuilder
    private var favoriteSection: some View {
        let liveFavorites = (model.home.german + model.home.english + model.home.top).filter { stream in
            model.favorites.contains { $0.login == stream.login }
        }
        if filter == "favorites" && model.favorites.isEmpty {
            EmptyStateView(title: "Noch keine Favoriten", detail: "Tippe auf den Stern bei einem Kanal, dann erscheint er hier.")
        } else if !model.favorites.isEmpty {
            section("Favoriten") {
                if liveFavorites.isEmpty {
                    ForEach(model.favorites) { favorite in
                        NavigationLink(value: Route.channel(favorite.login)) {
                            HStack {
                                AvatarView(url: favorite.profileImage)
                                Text(favorite.displayName)
                                Spacer()
                            }
                        }
                    }
                } else {
                    ForEach(liveFavorites) { stream in
                        NavigationLink(value: Route.live(stream.login)) {
                            StreamCardView(stream: stream)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func streamSection(_ title: String, streams: [StreamCard]) -> some View {
        let favoriteLogins = Set(model.favorites.map(\.login))
        let filtered = streams.filter { stream in
            if filter == "favorites" { return favoriteLogins.contains(stream.login) }
            return true
        }
        return section(title) {
            if filtered.isEmpty {
                EmptyStateView(title: "Gerade niemand live", detail: "Sobald ein Stream startet, erscheint er hier.")
            } else {
                ForEach(filtered) { stream in
                    NavigationLink(value: Route.live(stream.login)) {
                        StreamCardView(stream: stream)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func channelStrip(_ channels: [ChannelHit]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(channels) { channel in
                    NavigationLink(value: channel.live ? Route.live(channel.login) : Route.channel(channel.login)) {
                        VStack {
                            AvatarView(url: channel.profileImage, live: channel.live, size: 48)
                            Text(channel.displayName).font(.caption).lineLimit(1)
                        }
                        .frame(width: 76)
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 22, weight: .bold))
            content()
        }
    }

    private func route(for item: WatchProgress) -> Route {
        switch item.kind {
        case "live": return .live(item.login)
        case "archive": return .archive(item.id)
        default: return .vod(item.id)
        }
    }
}
