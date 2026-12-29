import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct Wallpaper: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let description: String
    let author: String
    let category: String
    let downloadUrl: String
    let previewUrl: String
    var isTemplate: Bool { category == "template" || downloadUrl.lowercased().hasSuffix(".batter") }
    var matchesQuery: String { "\(name) \(description) \(author)".lowercased() }
}

enum Catalog {
    static let base = URL(string: "https://raw.githubusercontent.com/SerStars/nugget-wallpapers/main/")!
    static func allowed(_ url: URL) -> Bool {
        url.scheme == "https" && ["raw.githubusercontent.com", "atums.world"].contains(url.host ?? "") && url.user == nil && url.password == nil
    }
    private struct Remote: Decodable {
        let id: Int; let name: String; let description: String?; let authors: String?; let url: String; let preview: String
    }
    static func parse(_ data: Data, category: String) throws -> [Wallpaper] {
        guard data.count <= 4 * 1024 * 1024 else { throw TandyError.message("Каталог слишком большой.") }
        let rows = try JSONDecoder().decode([Remote].self, from: data)
        guard rows.count <= 5000 else { throw TandyError.message("В каталоге слишком много записей.") }
        var seen = Set<String>()
        return try rows.map { row in
            guard let download = URL(string: row.url, relativeTo: base)?.absoluteURL,
                  let preview = URL(string: row.preview, relativeTo: base)?.absoluteURL,
                  allowed(download), allowed(preview), ["tendies", "batter"].contains(download.pathExtension.lowercased()),
                  seen.insert("\(category):\(row.id)").inserted else { throw TandyError.message("Некорректная запись каталога.") }
            return Wallpaper(id: "\(category):\(row.id)", name: row.name, description: row.description ?? "", author: row.authors ?? "", category: category, downloadUrl: download.absoluteString, previewUrl: preview.absoluteString)
        }
    }
    static func refresh() async throws -> [Wallpaper] {
        var result: [Wallpaper] = []
        for category in ["custom", "apple", "template"] {
            let (data, response) = try await URLSession.shared.data(from: base.appendingPathComponent("wallpapers-\(category).json"))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw TandyError.message("Сервер каталога недоступен. Сохранённые данные оставлены.") }
            result += try parse(data, category: category)
        }
        return result
    }
}
