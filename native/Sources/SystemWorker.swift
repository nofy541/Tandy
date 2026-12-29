import Foundation

/// A single background queue owns all access, archive and system-store work.
/// The vendored XPC transport has one pending reply slot and must not overlap.
final class SystemWorker: @unchecked Sendable {
    static let shared = SystemWorker()
    private let queue = DispatchQueue(label: "app.tandy.system", qos: .userInitiated)
    func run<T>(_ operation: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try operation() }) }
        }
    }
    func checkAccess() async throws -> String {
        try await run { try Hotd0g.prepare(); return try PosterStore.findContainer().lastPathComponent }
    }
    func carrier(_ url: URL) async throws { try await run { try Hotd0g.saveCarrier(url) } }
    func apply(_ package: LocalPackage) async throws -> Int {
        try await run {
            try Hotd0g.prepare()
            return try PosterStore.apply(at: [package.url]).written
        }
    }
    func remove(_ installed: PosterStore.InstalledWallpaper) async throws {
        try await run { try Hotd0g.prepare(); try PosterStore.remove(installed) }
    }
    func refreshGallery() async throws {
        try await run {
            try Hotd0g.prepare()
            try PosterStore.refreshGallery()
        }
    }
    func restorationPlan() async throws -> PosterStore.Restoration {
        try await run { try PosterStore.restorationPlan() }
    }
    func restoreWallpapers(_ plan: PosterStore.Restoration) async throws {
        try await run { try Hotd0g.prepare(); try PosterStore.restoreOriginalWallpapers(plan) }
    }
    func clockSettings(_ data: Data) async throws {
        try await run {
            try Hotd0g.prepare()
            let path = "/private/var/mobile/Library/Preferences/app.tandy.clock.plist"
            let original = try Hotd0g.readOptional(path)
            if let original {
                try FileManager.default.createDirectory(at: TandyPaths.backups, withIntermediateDirectories: true)
                try original.write(to: TandyPaths.backups.appendingPathComponent("clock-\(UUID().uuidString).plist"))
            }
            do {
                try Hotd0g.writeCreating(path, data)
                guard try Hotd0g.readOptional(path) == data else { throw TandyError.message("Не удалось проверить сохранение настроек часов.") }
            } catch {
                if let original { try Hotd0g.writeCreating(path, original) }
                else { try Hotd0g.remove(path) }
                throw error
            }
        }
    }
}
