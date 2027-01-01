import SwiftUI
import FroschKit

struct ChannelView: View {
    @EnvironmentObject private var model: AppModel
    let login: String
    @State private var page: ChannelPage?
    @State private var error = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let page {
                    HStack(spacing: 12) {
                        AvatarView(url: page.profileImage, live: page.live != nil, size: 76)
                        VStack(alignment: .leading) {
                            Text(page.displayName).font(.system(size: 28, weight: .bold))
                            Text("\(Formatters.viewers(page.followers)) Follower").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            model.toggleFavorite(FavoriteChannel(login: page.login, displayName: page.displayName, profileImage: page.profileImage))
                        } label: {
                            Image(systemName: model.favorites.contains(where: { $0.login == page.login }) ? "star.fill" : "star")
                                .foregroundStyle(FroschTheme.star)
                        }
                    }
                    if let live = page.live {
                        NavigationLink(value: Route.live(page.login)) {
                            StreamCardView(stream: live)
                        }
                        .buttonStyle(.plain)
                    }
                    if !page.description.isEmpty {
                        Text(page.description).foregroundStyle(.secondary)
                    }
                    Text("Aufzeichnungen").font(.title2.bold())
                    ForEach(page.archives) { video in
                        NavigationLink(value: Route.vod(video.id)) { VideoRow(video: video) }
                    }
                    Text("Highlights").font(.title2.bold())
                    ForEach(page.highlights) { video in
                        NavigationLink(value: Route.vod(video.id)) { VideoRow(video: video) }
                    }
                } else if !error.isEmpty {
                    EmptyStateView(title: "Kanal fehlt", detail: error)
                } else {
                    ProgressView()
                }
            }
            .padding(16)
        }
        .navigationTitle(login)
        .task {
            do {
                page = try await model.loadChannel(login)
                if page == nil { error = "Kanal nicht gefunden" }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
