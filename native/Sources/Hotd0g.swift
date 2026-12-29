// GPL-3.0-only. Thin serialized wrapper for Samae's vendored Hotd0gShim.
import Foundation
import Darwin

enum Hotd0g {
    private static let lock = NSRecursiveLock()
    private static var carrierURL: URL?
    private static func check(_ result: [String: Any]) throws {
        guard result["ok"] as? Bool == true else {
            throw TandyError.message("Доступ к системным файлам не получен (\(result["stage"] ?? "service")): \(result["detail"] ?? "unknown"). Проверьте настройку доступа и подпись приложения.")
        }
    }
    static func serialized<T>(_ work: () throws -> T) rethrows -> T {
        lock.lock(); defer { lock.unlock() }; return try work()
    }
    static func saveCarrier(_ url: URL) throws {
        try serialized {
            let opened = url.startAccessingSecurityScopedResource()
            defer { if opened { url.stopAccessingSecurityScopedResource() } }
            let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            hd_set_carrier(bookmark)
            guard hd_carrier_status()["hasFpid"] as? Bool == true else { hd_set_carrier(nil); throw TandyError.message("Выберите папку в разделе «На iPhone» приложения «Файлы».") }
            if let previous = carrierURL { previous.stopAccessingSecurityScopedResource() }
            _ = url.startAccessingSecurityScopedResource(); carrierURL = url
            UserDefaults.standard.set(bookmark, forKey: "Tandy.carrier")
        }
    }
    static func prepare() throws {
        try serialized {
            if !hd_has_carrier() {
                if let saved = UserDefaults.standard.data(forKey: "Tandy.carrier") {
                    var stale = false
                    if let url = try? URL(resolvingBookmarkData: saved, options: [], relativeTo: nil, bookmarkDataIsStale: &stale), !stale {
                        _ = url.startAccessingSecurityScopedResource(); carrierURL = url; hd_set_carrier(saved)
                    }
                }
                if !hd_has_carrier() {
                    let file = TandyPaths.documents.appendingPathComponent("Tandy.carrier")
                    if !FileManager.default.fileExists(atPath: file.path) { try Data("Tandy".utf8).write(to: file) }
                    hd_set_carrier(try file.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil))
                }
            }
            try check(hd_connect())
        }
    }
    static func grant(_ path: String) throws {
        try serialized { if access(path, W_OK) != 0 { try check(hd_grant_path(path)) } }
    }
    static func readOptional(_ path: String) throws -> Data? {
        try serialized {
            let result = hd_read_file(path)
            if result["stage"] as? String == "open", (result["errnoValue"] as? NSNumber)?.int32Value == ENOENT { return nil }
            try check(result); return result["data"] as? Data
        }
    }
    static func writeCreating(_ path: String, _ data: Data) throws {
        try serialized {
            try grant((path as NSString).deletingLastPathComponent)
            let fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
            guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            defer { close(fd) }
            try data.withUnsafeBytes { bytes in
                var offset = 0
                while offset < bytes.count {
                    let n = Darwin.write(fd, bytes.baseAddress!.advanced(by: offset), bytes.count - offset)
                    if n < 0 && errno == EINTR { continue }
                    guard n > 0 else { throw POSIXError(.EIO) }; offset += n
                }
            }
            guard fsync(fd) == 0 else { throw POSIXError(.EIO) }
        }
    }
    static func remove(_ path: String) throws {
        try serialized {
            try grant((path as NSString).deletingLastPathComponent)
            guard unlink(path) == 0 || errno == ENOENT else { throw POSIXError(.EIO) }
        }
    }
}
