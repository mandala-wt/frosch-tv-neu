import SwiftUI
import FroschKit

struct StreamCardView: View {
    @EnvironmentObject private var model: AppModel
    let stream: StreamCard

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: URL(string: stream.thumbnail)) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(white: 0.08)
                }
                .frame(maxWidth: .infinity)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipped()
                Text("LIVE")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(FroschTheme.live)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .padding(8)
                VStack {
                    Spacer()
                    HStack {
                        if !stream.game.isEmpty {
                            Text(stream.game)
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(.black.opacity(0.52))
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                        Spacer()
                        Text(Formatters.viewers(stream.viewers))
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.52))
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .foregroundStyle(.white)
                    .padding(8)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            HStack(alignment: .top, spacing: 10) {
                AvatarView(url: stream.profileImage, live: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stream.displayName).font(.system(size: 15, weight: .semibold))
                    Text(stream.title).font(.system(size: 13)).foregroundStyle(FroschTheme.muted(model.settings.theme)).lineLimit(2)
                }
                Spacer()
                Button {
                    model.toggleFavorite(FavoriteChannel(login: stream.login, displayName: stream.displayName, profileImage: stream.profileImage))
                } label: {
                    Image(systemName: model.favorites.contains(where: { $0.login == stream.login }) ? "star.fill" : "star")
                        .foregroundStyle(FroschTheme.star)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct AvatarView: View {
    let url: String
    var live: Bool = false
    var size: CGFloat = 36

    var body: some View {
        AsyncImage(url: URL(string: url)) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Circle().fill(Color.gray.opacity(0.3))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            if live {
                Circle().stroke(FroschTheme.live, lineWidth: 2)
            }
        }
    }
}

struct EmptyStateView: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 8) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding()
    }
}

struct VideoRow: View {
    let video: VideoCard

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: URL(string: video.thumbnail)) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.gray.opacity(0.2)
            }
            .frame(width: 128, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(video.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
                Text("\(Formatters.duration(video.lengthSeconds)) · \(Formatters.viewers(video.views)) Aufrufe")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}
