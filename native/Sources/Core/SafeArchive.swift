import Foundation
import ZIPFoundation

enum SafeArchive {
    static let maxArchive = 64 * 1024 * 1024
    static let maxExpanded = 160 * 1024 * 1024
    static func validatePath(_ path: String) throws {
        guard !path.isEmpty, path.utf8.count <= 1024, !path.hasPrefix("/"),
              !path.contains("\\"), !path.contains("\0"), !path.contains(":"),
              !path.contains("//"),
              !path.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }) else {
            throw TandyError.message("Небезопасный путь в архиве: \(path.prefix(80))")
        }
    }

    /// Validates the complete directory first, rejects symlinks, then enforces
    /// actual streamed output limits and CRC before retaining any extracted tree.
    static func extract(_ url: URL, to root: URL) throws {
        let fm = FileManager.default
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= maxArchive else { throw TandyError.message("Размер пакета должен быть от 1 байта до 64 МБ.") }
        let archive = try Archive(url: url, accessMode: .read)
        var names = Set<String>(), total: UInt64 = 0, count = 0
        for entry in archive {
            try validatePath(entry.path)
            count += 1
            let key = entry.path.precomposedStringWithCanonicalMapping.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard count <= 3000, names.insert(key).inserted, entry.type != .symlink else {
                throw TandyError.message("В архиве слишком много файлов, повторяющиеся пути или символические ссылки.")
            }
            guard entry.uncompressedSize <= 64 * 1024 * 1024,
                  entry.uncompressedSize / max(entry.compressedSize, 1) <= 250 else {
                throw TandyError.message("Превышен допустимый объём распаковки.")
            }
            total += entry.uncompressedSize
            guard total <= UInt64(maxExpanded) else { throw TandyError.message("Превышен допустимый объём распаковки.") }
        }
        guard count > 0 else { throw TandyError.message("Архив пуст.") }
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        do {
            // Canonicalize the existing extraction directory once. On Apple
            // platforms temporary-directory aliases (e.g. /var and /private/var)
            // must use the same representation on both sides of the boundary.
            let extractionRoot = root.resolvingSymlinksInPath().standardizedFileURL
            let rootComponents = extractionRoot.pathComponents
            var actualTotal = 0
            for entry in archive {
                let destination = extractionRoot.appendingPathComponent(entry.path)
                    .standardizedFileURL.resolvingSymlinksInPath()
                let components = destination.pathComponents
                guard components.count > rootComponents.count,
                      Array(components.prefix(rootComponents.count)) == rootComponents else {
                    throw TandyError.message("Путь выходит за пределы пакета: \(entry.path.prefix(80))")
                }
                if entry.type == .directory {
                    try fm.createDirectory(at: destination, withIntermediateDirectories: true)
                } else {
                    try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    guard fm.createFile(atPath: destination.path, contents: nil) else { throw TandyError.message("Не удалось создать файл пакета.") }
                    let handle = try FileHandle(forWritingTo: destination)
                    defer { try? handle.close() }
                    var actual = 0
                    let crc = try archive.extract(entry, bufferSize: 65536, consumer: { chunk in
                        actual += chunk.count; actualTotal += chunk.count
                        guard actual <= 64 * 1024 * 1024, actualTotal <= maxExpanded else { throw TandyError.message("Превышен лимит распаковки.") }
                        try handle.write(contentsOf: chunk)
                    })
                    guard crc == entry.checksum, UInt64(actual) == entry.uncompressedSize else { throw TandyError.message("Повреждённый файл в пакете: \(entry.path)") }
                }
            }
        } catch { try? fm.removeItem(at: root); throw error }
    }
}
