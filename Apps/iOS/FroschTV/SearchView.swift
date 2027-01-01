import SwiftUI
import FroschKit

struct SearchView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var hits: [ChannelHit] = []
    @State private var archiveHits: [ArchiveSearchHit] = []
    @State private var error = ""
    @State private var searching = false

    var body: some View {
        List {
            if query.isEmpty {
                Section("Zuletzt gesucht") {
                    ForEach(model.searchHistory, id: \.self) { item in
                        Button(item) {
                            query = item
                            Task { await runSearch() }
                        }
                    }
                }
            }
            if searching { ProgressView() }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Section("Kanäle") {
                ForEach(hits) { hit in
                    NavigationLink(value: hit.live ? Route.live(hit.login) : Route.channel(hit.login)) {
                        HStack {
                            AvatarView(url: hit.profileImage, live: hit.live)
                            VStack(alignment: .leading) {
                                Text(hit.displayName).font(.headline)
                                Text(hit.live ? hit.title : "Offline").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
            if !archiveHits.isEmpty {
                Section("Archiv") {
                    ForEach(archiveHits) { hit in
                        NavigationLink(value: Route.archive(hit.jobId)) {
                            VStack(alignment: .leading) {
                                Text(hit.title)
                                Text(hit.snippet).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Suche")
        .searchable(text: $query, prompt: "Kanal suchen")
        .onSubmit(of: .search) { Task { await runSearch() } }
        .onChange(of: query) { _, newValue in
            if newValue.isEmpty {
                hits = []
                archiveHits = []
            }
        }
    }

    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searching = true
        defer { searching = false }
        do {
            hits = try await model.search(trimmed)
            archiveHits = await model.searchArchive(trimmed)
            error = ""
        } catch {
            self.error = error.localizedDescription
        }
    }
}
