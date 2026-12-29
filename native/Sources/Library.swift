import Foundation
import CryptoKit

struct LocalPackage: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    let fileName: String
    let date: Date
    let bytes: Int
    var url: URL { TandyPaths.library.appendingPathComponent(fileName) }
}

enum PackageLibrary {
    static var indexURL: URL { TandyPaths.library.appendingPathComponent("index.json") }
    static func list() -> [LocalPackage] {
        guard let data = try? Data(contentsOf: indexURL), let rows = try? JSONDecoder().decode([LocalPackage].self, from: data) else { return [] }
        return rows.filter { FileManager.default.fileExists(atPath: $0.url.path) }.sorted { $0.date > $1.date }
    }
    static func save(_ items: [LocalPackage]) throws { try JSONEncoder().encode(items).write(to: indexURL, options: .atomic) }
    static func importFile(_ url: URL, name: String? = nil) throws -> LocalPackage {
        let scope = url.startAccessingSecurityScopedResource(); defer { if scope { url.stopAccessingSecurityScopedResource() } }
        guard url.pathExtension.lowercased() == "tendies" else { throw TandyError.message("Выберите файл .tendies. Шаблон .batter нужно сначала открыть в редакторе.") }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= SafeArchive.maxArchive else { throw TandyError.message("Пакет больше 64 МБ или пуст.") }
        let data = try Data(contentsOf: url)
        let id = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let inspection = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try SafeArchive.extract(url, to: inspection)
        defer { try? FileManager.default.removeItem(at: inspection) }
        let walker = FileManager.default.enumerator(at: inspection, includingPropertiesForKeys: nil)
        var descriptorFound = false
        while let child = walker?.nextObject() as? URL {
            if child.lastPathComponent == "com.apple.posterkit.provider.descriptor.identifier" { descriptorFound = true; break }
        }
        guard descriptorFound else { throw TandyError.message("В пакете не найден дескриптор системных обоев.") }
        try FileManager.default.createDirectory(at: TandyPaths.library, withIntermediateDirectories: true)
        let item = LocalPackage(id: id, name: name ?? url.deletingPathExtension().lastPathComponent, fileName: id + ".tendies", date: Date(), bytes: size)
        try data.write(to: item.url, options: .atomic)
        var items = list(); items.removeAll { $0.id == id }; items.insert(item, at: 0); try save(items)
        return item
    }
    static func remove(_ item: LocalPackage) throws {
        var items = list(); items.removeAll { $0.id == item.id }; try save(items)
        try FileManager.default.removeItem(at: item.url)
    }
    static func download(_ wallpaper: Wallpaper) async throws -> URL {
        guard let url = URL(string: wallpaper.downloadUrl), Catalog.allowed(url), !wallpaper.isTemplate else { throw TandyError.message("Источник этого пакета не поддерживается.") }
        let (temp, response) = try await URLSession.shared.download(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let finalURL = response.url, Catalog.allowed(finalURL) else { throw TandyError.message("Не удалось скачать пакет.") }
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".tendies")
        try FileManager.default.moveItem(at: temp, to: destination)
        return destination
    }
}
