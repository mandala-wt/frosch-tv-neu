import SwiftUI
import FroschKit

enum AppTab: String, CaseIterable, Identifiable {
    case start, suche, archiv, mehr
    var id: String { rawValue }
    var title: String {
        switch self {
        case .start: return "Start"
        case .suche: return "Suche"
        case .archiv: return "Archiv"
        case .mehr: return "Mehr"
        }
    }
    var icon: String {
        switch self {
        case .start: return "house"
        case .suche: return "magnifyingglass"
        case .archiv: return "archivebox"
        case .mehr: return "ellipsis.circle"
        }
    }
}

enum Route: Hashable {
    case channel(String)
    case live(String)
    case vod(String)
    case archive(String)
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab: AppTab = .start
    @State private var path: [Route] = []

    var body: some View {
        Group {
            if sizeClass == .regular {
                NavigationSplitView {
                    List(AppTab.allCases) { item in
                        Button {
                            tab = item
                        } label: {
                            Label(item.title, systemImage: item.icon)
                        }
                    }
                    .navigationTitle("FroschTV")
                } detail: {
                    NavigationStack(path: $path) {
                        tabContent
                            .navigationDestination(for: Route.self, destination: destination)
                    }
                }
            } else {
                TabView(selection: $tab) {
                    ForEach(AppTab.allCases) { item in
                        NavigationStack(path: $path) {
                            tabContent(for: item)
                                .navigationDestination(for: Route.self, destination: destination)
                        }
                        .tabItem { Label(item.title, systemImage: item.icon) }
                        .tag(item)
                    }
                }
            }
        }
        .background(FroschTheme.background(model.settings.theme).ignoresSafeArea())
    }

    @ViewBuilder
    private var tabContent: some View {
        tabContent(for: tab)
    }

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .start: HomeView()
        case .suche: SearchView()
        case .archiv: ArchiveView()
        case .mehr: SettingsView()
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .channel(let login):
            ChannelView(login: login)
        case .live(let login):
            WatchView(mode: .live(login))
        case .vod(let id):
            WatchView(mode: .vod(id))
        case .archive(let id):
            WatchView(mode: .archive(id))
        }
    }
}
