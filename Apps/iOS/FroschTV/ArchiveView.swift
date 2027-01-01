import SwiftUI
import FroschKit

struct ArchiveView: View {
    @EnvironmentObject private var model: AppModel
    @State private var pendingDelete: ArchiveJob?

    var body: some View {
        List {
            if !model.settings.hidePi {
                Section {
                    HStack {
                        Circle().fill(model.piStatus.online ? Color.green : Color.orange).frame(width: 10, height: 10)
                        Text(model.piStatus.online ? "Pi verbunden" : "Pi nicht erreichbar")
                        Spacer()
                        if let download = model.piStatus.download, !download.isEmpty {
                            Text(download).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            }
            if !model.config.hasArchive {
                EmptyStateView(title: "Archiv nicht eingerichtet", detail: "Unter Mehr die Archiv-Server-URL eintragen. Der Raspberry Pi bleibt unverändert.")
            } else if model.archiveJobs.isEmpty {
                EmptyStateView(title: "Archiv ist leer", detail: "Gespeicherte Aufzeichnungen erscheinen hier.")
            }
            ForEach(model.archiveJobs) { job in
                NavigationLink(value: Route.archive(job.id)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.title).font(.headline)
                        Text("\(job.login) · \(statusText(job))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if job.status == "downloading" || job.status == "queued" {
                            ProgressView(value: job.progress)
                        }
                    }
                }
                .swipeActions {
                    Button("Löschen", role: .destructive) { pendingDelete = job }
                }
            }
        }
        .navigationTitle("Archiv")
        .refreshable { await model.refreshArchive() }
        .task { await model.refreshArchive() }
        .confirmationDialog("Aufzeichnung löschen?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("Löschen", role: .destructive) {
                if let job = pendingDelete {
                    Task { try? await model.deleteArchive(id: job.id) }
                }
                pendingDelete = nil
            }
        }
    }

    private func statusText(_ job: ArchiveJob) -> String {
        switch job.status {
        case "ready": return Formatters.duration(job.durationSeconds)
        case "failed": return job.error.isEmpty ? "Fehlgeschlagen" : job.error
        default: return job.detail.isEmpty ? job.status : job.detail
        }
    }
}
