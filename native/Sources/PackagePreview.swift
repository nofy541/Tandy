import SwiftUI
import ImageIO

struct PackageResource: Identifiable {
    let id: String
    let bytes: Int
    let image: UIImage?
}

enum PackageInspector {
    static func resources(in package: LocalPackage) throws -> [PackageResource] {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try SafeArchive.extract(package.url, to: root)
        defer { try? fm.removeItem(at: root) }
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else {
            throw TandyError.message("Не удалось прочитать содержимое пакета.")
        }
        var resources: [PackageResource] = []
        var thumbnails = 0
        for case let file as URL in walker {
            let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true else { continue }
            let size = values.fileSize ?? 0
            var thumbnail: UIImage?
            if thumbnails < 12, size <= 12 * 1024 * 1024,
               ["png", "jpg", "jpeg", "heic", "gif", "webp"].contains(file.pathExtension.lowercased()),
               let source = CGImageSourceCreateWithURL(file as CFURL, nil),
               let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
               let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
               let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
               width.intValue > 0, height.intValue > 0, width.intValue <= 8192, height.intValue <= 8192,
               let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                   kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceCreateThumbnailWithTransform: true,
                   kCGImageSourceThumbnailMaxPixelSize: 512
               ] as CFDictionary) {
                thumbnail = UIImage(cgImage: image)
                thumbnails += 1
            }
            resources.append(PackageResource(id: String(file.path.dropFirst(root.path.count + 1)), bytes: size, image: thumbnail))
        }
        return resources.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
}

struct PackagePreviewView: View {
    let package: LocalPackage
    @Environment(\.dismiss) private var dismiss
    @State private var resources: [PackageResource] = []
    @State private var loading = true
    @State private var error: String?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(package.name).font(.headline)
                    Text("Ресурсы исходного пакета. Миниатюры показывают изображения и первые кадры GIF. Итоговый вид и анимацию собирает системный редактор обоев.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if loading { ProgressView("Чтение пакета…") }
                if let error { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                ForEach(resources.filter { $0.image != nil }) { resource in
                    VStack(alignment: .leading, spacing: 8) {
                        if let image = resource.image { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 320) }
                        Text(resource.id).font(.caption).textSelection(.enabled)
                    }
                }
                if !loading && error == nil {
                    Section("Файлы: \(resources.count)") {
                        ForEach(resources) { resource in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(resource.id).font(.caption).textSelection(.enabled)
                                Text(ByteCountFormatter.string(fromByteCount: Int64(resource.bytes), countStyle: .file)).font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Содержимое пакета").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Готово") { dismiss() } }
            .task {
                do { resources = try await SystemWorker.shared.run { try PackageInspector.resources(in: package) } }
                catch { self.error = error.localizedDescription }
                loading = false
            }
        }
    }
}
