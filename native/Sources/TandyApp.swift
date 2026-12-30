import SwiftUI
import UniformTypeIdentifiers
import WebKit

@main struct TandyApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(model)
                .onOpenURL { model.importPackage($0) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        TabView {
            CatalogView().tabItem { Label("Обои", systemImage: "square.grid.2x2") }
            LibraryView().tabItem { Label("Библиотека", systemImage: "square.stack") }
            ClockSettingsView().tabItem { Label("Часы", systemImage: "clock") }
            AccessView().tabItem { Label("Доступ", systemImage: "iphone.badge.checkmark") }
        }
        .tint(.indigo)
        .alert("Перезапустить PosterBoard", isPresented: $model.showPosterBoardReload) {
            Button("Позже", role: .cancel) {}
            Button("Открыть PosterBoard") { model.openPosterBoard() }
        } message: {
            Text("Откроется системное окно PosterBoard. Затем откройте переключатель приложений и смахните его карточку вверх. После этого заново откройте «Настройки → Обои → Добавить новые обои». Само открытие окна ещё не завершает обновление.")
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                if let busy = model.busy { HStack { ProgressView(); Text(busy).font(.subheadline) }.padding().frame(maxWidth: .infinity).background(.regularMaterial) }
                if let error = model.error { notice(error, color: .red) }
                else if let message = model.message { notice(message, color: .primary) }
            }
        }
    }
    private func notice(_ text: String, color: Color) -> some View {
        HStack(alignment: .top) {
            Text(text).font(.footnote).foregroundStyle(color).textSelection(.enabled)
            Spacer(minLength: 4)
            Button { model.error = nil; model.message = nil } label: { Image(systemName: "xmark.circle.fill").padding(8) }
                .accessibilityLabel("Закрыть сообщение")
        }.padding().background(.regularMaterial)
    }
}

struct CatalogView: View {
    @EnvironmentObject var model: AppModel
    @State private var query = ""
    @State private var category = "all"
    @State private var onlyFavorites = false
    var filtered: [Wallpaper] {
        model.wallpapers.filter {
            (category == "all" || $0.category == category) && (!onlyFavorites || model.favorites.contains($0.id)) &&
            (query.isEmpty || $0.matchesQuery.localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ваш экран.\nВаш характер.").font(.largeTitle.bold())
                        Text("Системные пакеты Cowabunga").foregroundStyle(.secondary)
                    }.padding(.top)
                    Picker("Категория", selection: $category) {
                        Text("Все").tag("all"); Text("Сообщество").tag("custom"); Text("Apple").tag("apple"); Text("Шаблоны").tag("template")
                    }.pickerStyle(.segmented)
                    Toggle("Только избранное", isOn: $onlyFavorites)
                    Text("\(filtered.count) пакетов").font(.subheadline).foregroundStyle(.secondary)
                    if filtered.isEmpty {
                        ContentUnavailableView("Ничего не найдено", systemImage: "magnifyingglass", description: Text("Измените запрос или категорию."))
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 24) {
                        ForEach(filtered) { item in
                            NavigationLink { WallpaperDetail(item: item) } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    AsyncImage(url: URL(string: item.previewUrl)) { phase in
                                        if let image = phase.image { image.resizable().scaledToFill() }
                                        else if phase.error != nil { Image(systemName: "photo").foregroundStyle(.secondary) }
                                        else { ProgressView() }
                                    }.frame(height: 265).frame(maxWidth: .infinity).background(Color(.secondarySystemGroupedBackground)).clipShape(RoundedRectangle(cornerRadius: 22))
                                    Text(item.name).font(.headline).foregroundStyle(.primary).lineLimit(2)
                                    Text(item.author.isEmpty ? (item.category == "apple" ? "Apple" : "Cowabunga") : item.author)
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                    Link("Открыть Cowabunga", destination: URL(string: "https://cowabun.ga/wallpapers")!).font(.footnote)
                }.padding(.horizontal)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tandy")
            .searchable(text: $query, prompt: "Название или автор")
            .toolbar { Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Обновить каталог").disabled(model.busy != nil) }
        }
    }
}

struct WallpaperDetail: View {
    @EnvironmentObject var model: AppModel
    let item: Wallpaper
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let url = URL(string: item.previewUrl) {
                    AnimatedPreview(url: url).frame(height: 470).clipShape(RoundedRectangle(cornerRadius: 28))
                }
                Text(item.name).font(.title.bold())
                if !item.author.isEmpty { Text(item.author).foregroundStyle(.secondary) }
                if !item.description.isEmpty { Text(item.description).textSelection(.enabled) }
                if item.isTemplate {
                    Text("Это шаблон .batter для редактора. Он не устанавливается в iOS как пакет .tendies.").font(.callout).foregroundStyle(.secondary)
                    Link("Открыть CAPlayground", destination: URL(string: "https://caplayground.vercel.app/")!)
                } else {
                    Button { model.download(item) } label: {
                        Label("Скачать в библиотеку", systemImage: "arrow.down.circle").frame(maxWidth: .infinity).padding(6)
                    }.buttonStyle(.borderedProminent).disabled(model.busy != nil)
                    Text("После скачивания откройте пакет в «Библиотеке» и выберите установку в системные обои. GIF показывает внешний вид; поведение в iOS зависит от пакета.").font(.footnote).foregroundStyle(.secondary)
                }
            }.padding()
        }
        .navigationTitle("Обои").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button { model.toggleFavorite(item.id) } label: { Image(systemName: model.favorites.contains(item.id) ? "heart.fill" : "heart") }.accessibilityLabel(model.favorites.contains(item.id) ? "Убрать из избранного" : "В избранное") }
    }
}

struct AnimatedPreview: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false; view.backgroundColor = .black; view.scrollView.isScrollEnabled = false
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        guard Catalog.allowed(url), view.accessibilityIdentifier != url.absoluteString else { return }
        view.accessibilityIdentifier = url.absoluteString
        let escaped = url.absoluteString.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "<", with: "&lt;")
        view.loadHTMLString("""
        <meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https:; style-src 'unsafe-inline';"><style>body{margin:0;background:#000;height:100vh;display:flex;justify-content:center}img{max-width:100%;height:100%;object-fit:contain}</style><img alt="Предпросмотр обоев" src="\(escaped)">
        """, baseURL: nil)
    }
}

struct LibraryView: View {
    @EnvironmentObject var model: AppModel
    @State private var importer = false
    @State private var install: LocalPackage?
    @State private var preview: LocalPackage?
    @State private var removeInstalled: PosterStore.InstalledWallpaper?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { importer = true } label: { Label("Импортировать .tendies", systemImage: "folder.badge.plus") }.disabled(model.busy != nil)
                }
                Section("Сохранённые пакеты") {
                    if model.packages.isEmpty { Text("Импортируйте пакет из «Файлов» или скачайте из каталога.").foregroundStyle(.secondary) }
                    ForEach(model.packages) { package in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(package.name).font(.headline)
                            Text(ByteCountFormatter.string(fromByteCount: Int64(package.bytes), countStyle: .file)).font(.caption).foregroundStyle(.secondary)
                            HStack {
                                Button("Установить в iOS") { install = package }.buttonStyle(.borderedProminent)
                                Button { preview = package } label: { Image(systemName: "doc.text.magnifyingglass") }.buttonStyle(.bordered).accessibilityLabel("Посмотреть содержимое пакета")
                                ShareLink(item: package.url) { Image(systemName: "square.and.arrow.up") }.buttonStyle(.bordered).accessibilityLabel("Экспортировать пакет")
                            }.disabled(model.busy != nil)
                        }.padding(.vertical, 6)
                        .swipeActions { Button("Удалить копию", role: .destructive) { model.perform("Удаление локальной копии") { try PackageLibrary.remove(package) } } }
                    }
                }
                Section("Установлено через Tandy") {
                    if model.installed.isEmpty { Text("Системные обои ещё не устанавливались через Tandy.").foregroundStyle(.secondary) }
                    ForEach(model.installed) { item in
                        HStack {
                            VStack(alignment: .leading) { Text(item.name); Text(item.date, style: .date).font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Button(role: .destructive) { removeInstalled = item } label: { Image(systemName: "trash") }.accessibilityLabel("Удалить \(item.name) из системной коллекции")
                        }
                    }
                }
            }
            .navigationTitle("Библиотека")
            .sheet(item: $preview) { PackagePreviewView(package: $0) }
            .fileImporter(isPresented: $importer, allowedContentTypes: [.data, .archive], allowsMultipleSelection: false) { result in
                switch result { case .success(let urls): if let url = urls.first { model.importPackage(url) }; case .failure(let error): model.error = error.localizedDescription }
            }
            .alert("Установить системные обои?", isPresented: Binding(get: { install != nil }, set: { if !$0 { install = nil } })) {
                Button("Отмена", role: .cancel) { install = nil }
                Button("Установить") { if let package = install { model.apply(package) }; install = nil }
            } message: { Text("Пакет будет записан в коллекцию PosterBoard. При замене Tandy сохранит резервную копию и проверит запись. Сброс и восстановление устройства не используются. На вашем устройстве этот механизм ещё не проверен.") }
            .alert("Удалить из системной коллекции?", isPresented: Binding(get: { removeInstalled != nil }, set: { if !$0 { removeInstalled = nil } })) {
                Button("Отмена", role: .cancel) { removeInstalled = nil }
                Button("Удалить", role: .destructive) {
                    if let item = removeInstalled { model.perform("Удаление системного пакета") { try await SystemWorker.shared.remove(item); model.requestPosterBoardReload("Пакет удалён из коллекции.") } }
                    removeInstalled = nil
                }
            } message: { Text("Удаляется только пакет из журнала Tandy. Перед удалением будет сохранена резервная копия. Сначала выберите другие обои, если этот пакет сейчас активен.") }
        }
    }
}

struct ClockSettingsView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var connection = ClockConnection()
    @AppStorage("clock.seconds") private var seconds = true
    @AppStorage("clock.animated") private var animated = true
    @AppStorage("clock.height") private var height = 92.0
    @AppStorage("clock.offset") private var offset = 0.0
    @State private var confirm = false
    @State private var restore = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Системный модуль") {
                    Label(connection.connected ? "Модуль отвечает из SpringBoard" : "Модуль не подключён", systemImage: connection.connected ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(connection.connected ? .green : .secondary)
                    Button(connection.checking ? "Проверяем…" : "Проверить подключение") { connection.probe() }.disabled(connection.checking)
                    if !connection.connected {
                        Text("На обычной iOS 27.3 способ загрузки модуля в SpringBoard пока не реализован. Установка Tandy IPA это ограничение не снимает. Настройки ниже сохраняются локально, но не заменяют системные часы.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Аниме-часы") {
                    Toggle("Секунды", isOn: $seconds)
                    Toggle("Анимация персонажей", isOn: $animated)
                    VStack(alignment: .leading) { Text("Высота цифр: \(Int(height)) pt"); Slider(value: $height, in: 40...180, step: 1) }
                    VStack(alignment: .leading) { Text("Сдвиг по вертикали: \(Int(offset)) pt"); Slider(value: $offset, in: -100...100, step: 1) }
                    Text("Время берётся из системного календаря. Шесть цифр отображают HH:MM:SS. При энергосбережении персонажи используют неподвижные кадры.").font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Применить к системным часам") { restore = false; confirm = true }.disabled(!connection.connected || model.busy != nil)
                    Button("Вернуть штатные часы") { restore = true; confirm = true }.disabled(!connection.connected || model.busy != nil)
                }
            }.navigationTitle("Часы")
            .onAppear { connection.probe() }
            .alert("Изменить системные часы?", isPresented: $confirm) {
                Button("Отмена", role: .cancel) {}
                Button("Применить") {
                    model.perform("Настройка системных часов") {
                        try await connection.apply(seconds: seconds, animated: animated, height: height, offset: offset, enabled: !restore)
                        model.message = "Настройки записаны и отправлены загруженному модулю. Проверьте экран блокировки."
                    }
                }
            } message: { Text("Текущие настройки будут сохранены в резервную копию. Изменения передаются только модулю, который ответил на проверку связи.") }
        }
    }
}

struct AccessView: View {
    @EnvironmentObject var model: AppModel
    @State private var folderPicker = false
    @State private var refreshConfirmation = false
    @State private var restoration: PosterStore.Restoration?
    var body: some View {
        NavigationStack {
            Form {
                Section("Применение обоев") {
                    Text("iOS \(UIDevice.current.systemVersion)")
                    Label(model.accessReady ? "Контейнер PosterBoard найден" : "Доступ ещё не проверен", systemImage: model.accessReady ? "checkmark.circle" : "questionmark.circle")
                    Button("Проверить доступ") { model.checkAccess() }.disabled(model.busy != nil)
                    Button("Выбрать папку на iPhone") { folderPicker = true }.disabled(model.busy != nil)
                    Text("Попробуйте автоматическую проверку. Если она не сработала, выберите папку в «Файлы → На iPhone». Для некоторых способов подписи требуется App Group. Отсутствие доступа будет показано как ошибка, а не как успешная установка.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("После установки") {
                    Text("Откройте «Настройки → Обои → Добавить новые обои» или удерживайте экран блокировки. Найдите пакет в «Коллекциях» / «Специально для вашего iPhone» и добавьте его.")
                    Button("Обновить галерею обоев") { refreshConfirmation = true }.disabled(model.busy != nil)
                    Button("Открыть PosterBoard для перезапуска") { model.showPosterBoardReload = true }.disabled(model.busy != nil)
                    Text("После установки откройте PosterBoard и смахните его карточку вверх из переключателя приложений. Затем заново откройте системный выбор обоев. Очистка кэша отдельной кнопкой не заменяет этот шаг.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Вернуть исходное состояние") {
                    Button("Вернуть обои как до Tandy", role: .destructive) {
                        model.perform("Подготовка возврата обоев") { restoration = try await SystemWorker.shared.restorationPlan() }
                    }.disabled(model.busy != nil)
                    Text("Возврат использует исходные копии перед первым изменением каждого пакета. Сначала выберите штатные обои, если сейчас активен пакет Tandy. Локальная библиотека сохранится.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Данные") {
                    Text("Пакетов в каталоге: \(model.wallpapers.count)")
                    Button("Обновить каталог Cowabunga") { model.refresh() }.disabled(model.busy != nil)
                    Text("Импортированные пакеты и резервные копии доступны в «Файлы → На iPhone → Tandy». Выполните возврат обоев до удаления приложения: удаление Tandy уничтожает эти локальные копии.").font(.footnote).foregroundStyle(.secondary)
                    if let log = model.logs.last { Text(log).font(.caption).textSelection(.enabled) }
                    ShareLink(item: model.logs.joined(separator: "\n")) { Label("Экспортировать журнал сеанса", systemImage: "square.and.arrow.up") }
                }
                Section("Проект") {
                    Link("Исходный код и состояние поддержки", destination: URL(string: "https://github.com/nofy541/Tandy")!)
                    Text("Нативное приложение с установщиком обоев. Совместимость системной записи с вашим iPhone требует проверки на устройстве. Загрузка модуля часов на stock iOS 27.3 остаётся нерешённой.").font(.footnote).foregroundStyle(.secondary)
                }
            }.navigationTitle("Доступ")
            .fileImporter(isPresented: $folderPicker, allowedContentTypes: [.folder]) { result in
                switch result {
                case .success(let url): model.perform("Настройка доступа") { try await SystemWorker.shared.carrier(url); model.message = "Папка сохранена. Теперь нажмите «Проверить доступ»." }
                case .failure(let error): model.error = error.localizedDescription
                }
            }
            .alert("Обновить системную галерею?", isPresented: $refreshConfirmation) {
                Button("Отмена", role: .cancel) {}
                Button("Обновить") { model.perform("Обновление галереи") { try await SystemWorker.shared.refreshGallery(); model.requestPosterBoardReload("Кэш галереи обновлён.") } }
            } message: { Text("Tandy сохранит резервную копию настроек PosterBoard и очистит временный кэш. Существующие системные коллекции не удаляются.") }
            .alert("Вернуть обои как до Tandy?", isPresented: Binding(get: { restoration != nil }, set: { if !$0 { restoration = nil } })) {
                Button("Отмена", role: .cancel) { restoration = nil }
                Button("Вернуть", role: .destructive) {
                    if let plan = restoration {
                        model.perform("Возврат исходных обоев") {
                            try await SystemWorker.shared.restoreWallpapers(plan)
                            model.requestPosterBoardReload("Исходное состояние файлов обоев восстановлено. Библиотека и резервные копии сохранены.")
                        }
                    }
                    restoration = nil
                }
            } message: {
                if let plan = restoration {
                    Text("Убрать пакетов: \(plan.removeCount). Восстановить из исходных копий: \(plan.restoreCount). \(plan.gallery ? "Настройки галереи также будут восстановлены." : "") Перед возвратом Tandy сохранит текущее состояние для отката при ошибке.")
                }
            }
        }
    }
}
