import XCTest
#if canImport(TandyCore)
@testable import TandyCore
#else
@testable import Tandy
#endif

final class BaselineTests: XCTestCase {
    func testReapplyKeepsTheFirstCopyAfterReload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = root.appendingPathComponent("system-descriptor")
        try FileManager.default.createDirectory(at: original, withIntermediateDirectories: true)
        let file = original.appendingPathComponent("resource.txt")
        try Data("before Tandy".utf8).write(to: file)
        let store = WallpaperBaselineStore(root: root.appendingPathComponent("baseline"))
        let container = UUID(), id = UUID().uuidString, provider = "com.apple.WallpaperKit.CollectionsPoster"
        try store.captureDescriptor(containerID: container, version: 61, manifest: nil, provider: provider, id: id, source: original)
        try Data("after first apply".utf8).write(to: file)
        let reopened = WallpaperBaselineStore(root: store.root)
        try reopened.captureDescriptor(containerID: container, version: 61, manifest: Data("later".utf8), provider: provider, id: id, source: original)
        let state = try XCTUnwrap(reopened.load())
        XCTAssertEqual(state.descriptors.count, 1)
        XCTAssertNil(state.originalManifest)
        let entry = try XCTUnwrap(state.descriptors.first)
        XCTAssertEqual(try Data(contentsOf: reopened.backupURL(entry).appendingPathComponent("resource.txt")), Data("before Tandy".utf8))
        XCTAssertThrowsError(try reopened.captureGallery(containerID: UUID(), version: 61, manifest: nil, original: nil))
    }

    func testAbsentDescriptorAndGalleryStateArePreserved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = WallpaperBaselineStore(root: root)
        let container = UUID()
        try store.captureDescriptor(containerID: container, version: 61, manifest: nil,
                                    provider: "com.apple.Posters.CollectionsPosterApp", id: UUID().uuidString,
                                    source: root.appendingPathComponent("missing"))
        try store.captureGallery(containerID: container, version: 61, manifest: nil, original: nil)
        try store.captureGallery(containerID: container, version: 61, manifest: nil, original: Data("new preferences".utf8))
        let state = try XCTUnwrap(store.load())
        XCTAssertEqual(state.descriptors.first?.existed, false)
        XCTAssertEqual(state.gallery?.existed, false)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.galleryURL.path))
    }

    func testInvalidJournalCannotSupplyAPath() throws {
        let invalid = WallpaperBaseline(containerID: UUID(), storeVersion: 61, created: Date(), originalManifest: nil,
            descriptors: [.init(token: UUID(), provider: "../../Library", id: "../../escape", existed: true)])
        XCTAssertThrowsError(try invalid.validate())
    }
}
