import Foundation

enum TandyError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

func L(_ text: String) -> String { text }

enum TandyPaths {
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var library: URL { documents.appendingPathComponent("Packages", isDirectory: true) }
    static var backups: URL { documents.appendingPathComponent("Backups", isDirectory: true) }
}
