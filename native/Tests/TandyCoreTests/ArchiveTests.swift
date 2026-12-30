import XCTest
import ZIPFoundation
#if canImport(TandyCore)
@testable import TandyCore
#else
@testable import Tandy
#endif

final class ArchiveTests: XCTestCase {
    func testTraversalRejected() throws {
        for path in ["../escape", "/absolute", "dir/../escape", "C:/escape", "a\\escape", "a\0b", "a/./b", "a//b", "."] {
            XCTAssertThrowsError(try SafeArchive.validatePath(path), path)
        }
        for path in ["descriptors/A/versions/0/contents/a.png", "пакет/обои.gif"] { XCTAssertNoThrow(try SafeArchive.validatePath(path)) }
    }
    func testArchiveRoundTripAndDuplicateRejection() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let zip = root.appendingPathComponent("test.tendies")
        let archive = try Archive(url: zip, accessMode: .create)
        let bytes = Data("wallpaper".utf8)
        try archive.addEntry(with: "descriptor/versions/0/resource.txt", type: .file, uncompressedSize: Int64(bytes.count), provider: { position, size in bytes.subdata(in: Int(position)..<min(Int(position) + size, bytes.count)) })
        let out = root.appendingPathComponent("out")
        try SafeArchive.extract(zip, to: out)
        XCTAssertEqual(try Data(contentsOf: out.appendingPathComponent("descriptor/versions/0/resource.txt")), bytes)
        try archive.addEntry(with: "DESCRIPTOR/versions/0/resource.txt", type: .file, uncompressedSize: Int64(bytes.count), provider: { position, size in bytes.subdata(in: Int(position)..<min(Int(position) + size, bytes.count)) })
        XCTAssertThrowsError(try SafeArchive.extract(zip, to: root.appendingPathComponent("bad")))
    }
    func testCatalogRejectsForeignDownloadHost() throws {
        let good = Data(#"[{"id":1,"name":"Example","url":"wallpapers/custom/a.tendies","preview":"previews/a.gif"}]"#.utf8)
        let item = try XCTUnwrap(Catalog.parse(good, category: "custom").first)
        XCTAssertEqual(item.id, "custom:1")
        XCTAssertTrue(item.downloadUrl.hasPrefix(Catalog.base.absoluteString))
        let bad = Data(#"[{"id":1,"name":"Example","url":"https://example.com/a.tendies","preview":"previews/a.gif"}]"#.utf8)
        XCTAssertThrowsError(try Catalog.parse(bad, category: "custom"))
        XCTAssertFalse(Catalog.allowed(URL(string: "http://raw.githubusercontent.com/a")!))
    }

    func testExtractionThroughTemporaryDirectoryAlias() throws {
        let fm = FileManager.default
        let parent = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: parent) }
        let real = parent.appendingPathComponent("real directory")
        try fm.createDirectory(at: real, withIntermediateDirectories: false)
        let alias = parent.appendingPathComponent("alias")
        try fm.createSymbolicLink(at: alias, withDestinationURL: real)
        let zip = parent.appendingPathComponent("test.tendies")
        let archive = try Archive(url: zip, accessMode: .create)
        let bytes = Data("wallpaper".utf8)
        // Explicit directory entries and URL-sensitive names occur in real packages.
        try archive.addEntry(with: "обои 100%/", type: .directory, uncompressedSize: Int64(0), provider: { _, _ in Data() })
        let path = "обои 100%/versions/0/image #1.txt"
        try archive.addEntry(with: path, type: .file, uncompressedSize: Int64(bytes.count), provider: { position, size in
            bytes.subdata(in: Int(position)..<min(Int(position) + size, bytes.count))
        })
        for base in [real, alias] {
            let output = base.appendingPathComponent(UUID().uuidString, isDirectory: true)
            try SafeArchive.extract(zip, to: output)
            XCTAssertEqual(try Data(contentsOf: output.appendingPathComponent(path)), bytes)
        }
    }

    func testSymlinkRejectedBeforeWriting() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let zip = root.appendingPathComponent("link.tendies")
        let archive = try Archive(url: zip, accessMode: .create)
        let target = Data("../../outside".utf8)
        try archive.addEntry(with: "link", type: .symlink, uncompressedSize: Int64(target.count), provider: { position, size in
            target.subdata(in: Int(position)..<min(Int(position) + size, target.count))
        })
        let output = root.appendingPathComponent("out")
        XCTAssertThrowsError(try SafeArchive.extract(zip, to: output))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }
}
