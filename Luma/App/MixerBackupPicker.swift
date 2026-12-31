#if os(iOS)
import Foundation
import KodaCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Import a local copy. Files providers may advertise a JSON backup as plain text
// or generic data. Only the relevant backup decoder can decide if it is usable.
private struct MixerBackupPicker: UIViewControllerRepresentable {
    let finish: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data, .item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIDocumentPickerViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private var completion: ((URL?) -> Void)?
        init(_ finish: @escaping (URL?) -> Void) { completion = finish }

        private func complete(_ url: URL?) {
            let callback = completion
            completion = nil
            callback?(url)
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            complete(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            complete(nil)
        }
    }
}

nonisolated struct MixerSelectedBackup<Value: Sendable>: Sendable {
    let name: String
    let value: Value

    static func read(_ url: URL, limit: Int, decode: (Data) throws -> Value) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard info.isRegularFile == true else { throw CocoaError(.fileReadUnknown) }
        guard (info.fileSize ?? 0) <= limit else { throw CocoaError(.fileReadTooLarge) }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var bytes = Data()
        while let block = try handle.read(upToCount: min(256 * 1024, limit + 1 - bytes.count)), !block.isEmpty {
            guard bytes.count + block.count <= limit else { throw CocoaError(.fileReadTooLarge) }
            bytes.append(block)
        }
        guard !bytes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return Self(name: url.lastPathComponent, value: try decode(bytes))
    }
}

private struct MixerBackupImport<Value: Sendable>: ViewModifier {
    @Binding var picking: Bool
    let limit: Int
    let decode: @Sendable (Data) throws -> Value
    let completion: (Result<MixerSelectedBackup<Value>, Error>) -> Void
    @State private var pickedURL: URL?
    @State private var loading = false

    func body(content: Content) -> some View {
        content
            .disabled(loading)
            .overlay {
                if loading { ProgressView().padding().glassEffect() }
            }
            .sheet(isPresented: $picking, onDismiss: loadCopy) {
                MixerBackupPicker { url in
                    pickedURL = url
                    picking = false
                }
                .ignoresSafeArea()
            }
    }

    // Wait until Files has left the presentation stack before showing confirmation.
    private func loadCopy() {
        guard let url = pickedURL else { return }
        pickedURL = nil
        loading = true
        let maximum = limit
        let decodeFile = decode
        Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) {
                try MixerSelectedBackup<Value>.read(url, limit: maximum, decode: decodeFile)
            }.result
            loading = false
            completion(result)
        }
    }
}

extension View {
    func mixerBackupImporter<Value: Sendable>(
        isPresented: Binding<Bool>, limit: Int,
        decode: @escaping @Sendable (Data) throws -> Value,
        completion: @escaping (Result<MixerSelectedBackup<Value>, Error>) -> Void
    ) -> some View {
        modifier(MixerBackupImport(picking: isPresented, limit: limit, decode: decode, completion: completion))
    }
}

// The two library actions use one stable presentation host, outside lazy Form rows.
struct MixerBackupSettingsView: View {
    @Environment(Library.self) private var library
    @State private var exportDocument: LibraryBackupDocument?
    @State private var exporting = false
    @State private var picking = false
    @State private var androidOnly = false
    @State private var review: MixerSelectedBackup<MixerLibraryImport>?
    @State private var outcome: String?

    var body: some View {
        Form {
            Section {
                Button {
                    guard let data = library.backupData() else {
                        outcome = "Mixer couldn't create a library backup."
                        return
                    }
                    exportDocument = LibraryBackupDocument(data: data)
                    exporting = true
                } label: {
                    Label("Back Up Library", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Saves liked songs, playlists, saved albums and artists, history, stats and lyric timings to Files or iCloud Drive.")
            }
            Section {
                Button {
                    androidOnly = false
                    picking = true
                } label: {
                    Label("Restore from Backup", systemImage: "square.and.arrow.down")
                }
                .accessibilityIdentifier("mixer.backup.restore")
            } footer: {
                Text("Choose your library backup in Files. Review the contents before replacing your library.")
            }
            Section {
                Button {
                    androidOnly = true
                    picking = true
                } label: {
                    Label("Import from Koda for Android", systemImage: "square.and.arrow.down.on.square")
                }
            } footer: {
                Text(AndroidImportSummary.explanation)
            }
        }
        .navigationTitle("Back Up and Restore")
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json,
                      defaultFilename: "Mixer Library \(Date().formatted(.iso8601.year().month().day())).json") { result in
            switch result {
            case .success: outcome = "Your library is backed up."
            case .failure(let error): outcome = error.localizedDescription
            }
        }
        .mixerBackupImporter(isPresented: $picking, limit: 128 << 20, decode: { [androidOnly] data in
            try MixerLibraryImport.inspect(data, androidOnly: androidOnly)
        }) { result in
            switch result {
            case .success(let file): review = file
            case .failure(let error): outcome = error.localizedDescription
            }
        }
        .confirmationDialog(review?.name ?? "Backup", isPresented: Binding(
            get: { review != nil }, set: { if !$0 { review = nil } }
        ), titleVisibility: .visible, presenting: review) { file in
            switch file.value {
            case .replace(let data, _, _):
                Button("Replace Library", role: .destructive) {
                    do {
                        try library.restore(from: data)
                        outcome = "Your library is restored."
                    } catch { outcome = error.localizedDescription }
                }
            case .merge(let backup):
                Button("Add to Library") { outcome = library.importAndroid(backup).sentence }
            }
            Button("Cancel", role: .cancel) {}
        } message: { file in
            switch file.value {
            case .replace(_, let likes, let playlists):
                Text("This backup contains \(likes) liked songs and \(playlists) personal playlists. It will replace the current library.")
            case .merge(let backup):
                Text("Android backup with \(backup.liked.count) liked songs and \(backup.playlists.count) playlists. These will be added without replacing your library.")
            }
        }
        .alert(outcome ?? "", isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }
}
#endif
