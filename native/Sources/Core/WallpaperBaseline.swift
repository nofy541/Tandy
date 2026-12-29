import Foundation

/// A write-ahead record of the first state seen by Tandy, kept independently
/// from the installed-wallpaper list and individual transaction backups.
struct WallpaperBaseline: Codable {
    struct Descriptor: Codable {
        let token: UUID
        let provider: String
        let id: String
        let existed: Bool
    }
    struct Preferences: Codable { let existed: Bool }
    let containerID: UUID
    let storeVersion: Int
    let created: Date
    let originalManifest: Data?
    var descriptors: [Descriptor] = []
    var gallery: Preferences?

    static let providers: Set<String> = [
        "com.apple.WallpaperKit.CollectionsPoster", "com.apple.Posters.CollectionsPosterApp",
        "com.apple.PhotosUIPrivate.PhotosPosterProvider", "com.apple.MercuryPoster"
    ]
    func validate() throws {
        var keys = Set<String>(), tokens = Set<UUID>()
        guard (1...100000).contains(storeVersion), descriptors.count <= 3000 else {
            throw TandyError.message("Некорректный журнал исходного состояния обоев.")
        }
        for item in descriptors {
            guard Self.providers.contains(item.provider), UUID(uuidString: item.id) != nil,
                  keys.insert(item.provider + ":" + item.id.uppercased()).inserted,
                  tokens.insert(item.token).inserted else {
                throw TandyError.message("Журнал содержит неизвестный провайдер или неверный идентификатор обоев.")
            }
        }
    }
}

final class WallpaperBaselineStore {
    let root: URL
    private let fm = FileManager.default
    var metadataURL: URL { root.appendingPathComponent("baseline.json") }
    var galleryURL: URL { root.appendingPathComponent("gallery.plist") }
    init(root: URL = TandyPaths.documents.appendingPathComponent("Tandy/OriginalWallpaperState")) { self.root = root }
    func backupURL(_ entry: WallpaperBaseline.Descriptor) -> URL { root.appendingPathComponent("Objects/" + entry.token.uuidString) }
    func load() throws -> WallpaperBaseline? {
        try read()?.state
    }
    func read() throws -> (state: WallpaperBaseline, data: Data)? {
        guard fm.fileExists(atPath: metadataURL.path) else { return nil }
        let data = try Data(contentsOf: metadataURL)
        guard data.count <= 4 * 1024 * 1024 else { throw TandyError.message("Журнал исходного состояния слишком большой.") }
        let state = try JSONDecoder().decode(WallpaperBaseline.self, from: data)
        try state.validate()
        return (state, data)
    }
    private func state(containerID: UUID, version: Int, manifest: Data?) throws -> WallpaperBaseline {
        if let state = try load() {
            guard state.containerID == containerID, state.storeVersion == version else {
                throw TandyError.message("Хранилище PosterBoard изменилось. Исходная копия сохранена; автоматическое сопоставление отменено.")
            }
            return state
        }
        return WallpaperBaseline(containerID: containerID, storeVersion: version, created: Date(), originalManifest: manifest)
    }
    private func save(_ state: WallpaperBaseline) throws {
        try state.validate()
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: metadataURL, options: .atomic)
    }
    func captureDescriptor(containerID: UUID, version: Int, manifest: Data?, provider: String, id: String, source: URL) throws {
        var state = try state(containerID: containerID, version: version, manifest: manifest)
        guard !state.descriptors.contains(where: { $0.provider == provider && $0.id == id }) else { return }
        let entry = WallpaperBaseline.Descriptor(token: UUID(), provider: provider, id: id, existed: fm.fileExists(atPath: source.path))
        state.descriptors.append(entry)
        try state.validate()
        if entry.existed {
            let backup = backupURL(entry)
            try fm.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: source, to: backup)
        }
        // Metadata is durable before the caller starts changing system files.
        try save(state)
    }
    func captureGallery(containerID: UUID, version: Int, manifest: Data?, original: Data?) throws {
        var state = try state(containerID: containerID, version: version, manifest: manifest)
        guard state.gallery == nil else { return }
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        if let original { try original.write(to: galleryURL, options: .atomic) }
        state.gallery = .init(existed: original != nil)
        try save(state)
    }
}
