import SwiftUI
import PhotosUI
import FroschKit
import UIKit

struct BugReportView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var description = ""
    @State private var photo: PhotosPickerItem?
    @State private var screenshot: UIImage?
    @State private var exportURL: URL?
    @State private var message = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Was ist passiert?") {
                    TextField("Kurze Beschreibung", text: $description, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section("Screenshot, optional") {
                    PhotosPicker("Bild wählen", selection: $photo, matching: .images)
                    if screenshot != nil {
                        Text("Screenshot angehängt")
                    }
                }
                Section {
                    Text("Der Bericht enthält automatisch die letzten technischen Ereignisse, die App-Version und die Uhrzeit. Chattexte, Streaminhalt und Zugangsdaten werden nicht aufgenommen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !message.isEmpty {
                    Text(message)
                }
            }
            .navigationTitle("Fehler melden")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bericht erstellen") { buildReport() }
                        .disabled(description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: photo) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        screenshot = UIImage(data: data)
                    }
                }
            }
            .sheet(item: Binding(
                get: { exportURL.map(ShareItem.init) },
                set: { exportURL = $0?.url }
            )) { item in
                ShareSheet(items: [item.url])
            }
        }
    }

    private func buildReport() {
        let version = model.appVersion()
        DiagnosticRingBuffer.shared.record(category: "fehlerbericht", message: "Fehlerbericht erstellt")
        let payload = BugReportBuilder.make(
            description: description,
            screenshotAttached: screenshot != nil,
            appVersion: version.0,
            build: version.1,
            platform: UIDevice.current.userInterfaceIdiom == .pad ? "iPadOS" : "iOS",
            osVersion: UIDevice.current.systemVersion
        )
        do {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("froschtv-bericht-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let jsonURL = folder.appendingPathComponent("fehlerbericht.json")
            try BugReportBuilder.jsonData(payload).write(to: jsonURL)
            if let screenshot, let data = screenshot.jpegData(compressionQuality: 0.8) {
                try data.write(to: folder.appendingPathComponent("screenshot.jpg"))
            }
            exportURL = jsonURL
            message = "Bericht liegt bereit zum Teilen."
        } catch {
            message = "Bericht konnte nicht geschrieben werden."
        }
    }
}

private struct ShareItem: Identifiable {
    var url: URL
    var id: String { url.absoluteString }
}

private struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
