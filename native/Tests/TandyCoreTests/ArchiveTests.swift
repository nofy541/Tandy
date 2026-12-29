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
