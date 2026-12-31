import Foundation

/// Inspect a copy without mutating any profile. File names and provider type
/// identifiers are not part of either library format.
public enum MixerLibraryImport: Sendable {
    case replace(Data, likes: Int, playlists: Int)
    case merge(AndroidBackup)

    public enum Problem: LocalizedError {
        case settings, library, archive, android, newer
        public var errorDescription: String? {
            switch self {
            case .settings: "This is a Mixer settings backup. Open Settings → Mixer → Dosyadan geri yükle."
            case .library: "Choose a library backup from Back Up Library. This file is incomplete or uses another format."
            case .archive: "Choose a Koda Android backup or a ZIP with one iPhone library backup. You can also unzip it in Files and select the JSON."
            case .android: "Choose a Koda for Android backup. For an iPhone library, use Restore from Backup."
            case .newer: "This library was saved by a newer version of Mixer."
            }
        }
    }

    private struct Preview: Decodable {
        let format: String
        let version: Int
        let exported: Date
        let library: Library.Snapshot
        let history: [PlayEvent]?
    }

    public static func inspect(_ data: Data, androidOnly: Bool) throws -> Self {
        if androidOnly {
            guard data.starts(with: [0x50, 0x4b]) else { throw Problem.android }
            return .merge(try AndroidBackup.read(data))
        }
        if data.starts(with: [0x50, 0x4b, 0x03, 0x04]) {
            guard let files = try? ZipReader(data).files() else { throw Problem.archive }
            if files["manifest.json"] != nil {
                return .merge(try AndroidBackup.read(data))
            }
            let backups = files.filter { path, _ in
                !path.hasPrefix("__MACOSX/") && !path.split(separator: "/").contains { $0.hasPrefix(".") }
            }
            guard backups.count == 1, let payload = backups.first?.value else { throw Problem.archive }
            return try inspectLibrary(payload)
        }
        return try inspectLibrary(data)
    }

    private static func inspectLibrary(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(Preview.self, from: data),
              backup.format == "koda-ios-library", backup.version > 0 else {
            if data.count <= 4_000_000,
               let values = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               values.keys.contains(where: { $0.hasPrefix("mx.") }) {
                throw Problem.settings
            }
            throw Problem.library
        }
        guard backup.version <= 2 else { throw Problem.newer }
        return .replace(data, likes: backup.library.liked.count, playlists: backup.library.userPlaylists.count)
    }
}
