import Foundation
import SwiftUI

@MainActor final class AppModel: ObservableObject {
    @Published var wallpapers: [Wallpaper] = []
    @Published var packages: [LocalPackage] = []
    @Published var installed: [PosterStore.InstalledWallpaper] = []
    @Published var favorites: Set<String>
    @Published var busy: String?
    @Published var message: String?
    @Published var error: String?
    @Published var accessReady = false
    @Published var showPosterBoardReload = false
    @Published var logs: [String] = []
    private let cache = TandyPaths.documents.appendingPathComponent("catalog.json")
    init() {
        favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
        let data = (try? Data(contentsOf: cache)) ?? Bundle.main.url(forResource: "catalog", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        wallpapers = data.flatMap { try? JSONDecoder().decode([Wallpaper].self, from: $0) } ?? []
        reloadLibrary()
    }
    func reloadLibrary() { packages = PackageLibrary.list(); installed = PosterStore.installedWallpapers() }
    func toggleFavorite(_ id: String) {
        if favorites.contains(id) { favorites.remove(id) } else { favorites.insert(id) }
        UserDefaults.standard.set(Array(favorites), forKey: "favorites")
    }
    func perform(_ label: String, _ operation: @escaping () async throws -> Void) {
        guard busy == nil else { return }; busy = label; error = nil; message = nil
        Task {
            defer { busy = nil; reloadLibrary() }
            do { try await operation(); logs.append("\(Date().formatted(date: .omitted, time: .standard)) · \(label): выполнено") }
            catch { self.error = error.localizedDescription; logs.append("\(label): \(error.localizedDescription)") }
        }
    }
    func refresh() {
        perform("Обновление каталога") {
            let rows = try await Catalog.refresh()
            try JSONEncoder().encode(rows).write(to: self.cache, options: .atomic)
            self.wallpapers = rows; self.message = "Каталог обновлён: \(rows.count) пакетов."
        }
    }
    func importPackage(_ url: URL) {
        perform("Импорт пакета") {
            let item = try await SystemWorker.shared.run { try PackageLibrary.importFile(url) }
            self.message = "«\(item.name)» добавлен в библиотеку. Откройте пакет для установки."
        }
    }
    func download(_ wallpaper: Wallpaper) {
        perform("Скачивание пакета") {
            let url = try await PackageLibrary.download(wallpaper)
            defer { try? FileManager.default.removeItem(at: url) }
            _ = try await SystemWorker.shared.run { try PackageLibrary.importFile(url, name: wallpaper.name) }
            self.message = "Пакет сохранён. Откройте «Библиотеку» для установки."
        }
    }
    func apply(_ package: LocalPackage) {
        perform("Установка системных обоев") {
            let count = try await SystemWorker.shared.apply(package)
            self.requestPosterBoardReload("Записано и проверено дескрипторов: \(count).")
        }
    }
    func requestPosterBoardReload(_ message: String) {
        self.message = message + " Откройте PosterBoard, смахните его карточку из переключателя приложений и заново откройте выбор обоев."
        showPosterBoardReload = true
    }
    func openPosterBoard() {
        guard busy == nil else { return }
        error = nil
        if TandyOpenPosterBoard() {
            message = "Запуск PosterBoard запрошен. Откройте переключатель приложений и смахните карточку PosterBoard вверх. Затем откройте «Настройки → Обои → Добавить новые обои» и выберите пакет в коллекциях."
            logs.append("PosterBoard: запрос открытия принят; закрытие карточки выполняется вручную.")
        } else {
            error = "iOS не разрешила открыть PosterBoard напрямую. В приложении «Команды» создайте команду с действием «Открыть приложение» → PosterBoard и запустите её. Затем смахните карточку PosterBoard из переключателя приложений. Если PosterBoard недоступен в списке, этот способ на вашей сборке iOS не подтверждён."
            logs.append("PosterBoard: прямое открытие отклонено или API недоступен.")
        }
    }
    func checkAccess() {
        perform("Проверка доступа") {
            self.accessReady = false
            _ = try await SystemWorker.shared.checkAccess()
            self.accessReady = true; self.message = "Контейнер PosterBoard найден. Это проверка чтения; запись проверяется при установке пакета."
        }
    }
}
