import Foundation
import Combine
import Darwin

@MainActor final class ClockConnection: ObservableObject {
    @Published var connected = false
    @Published var checking = false
    private var token: Int32 = 0
    init() {
        notify_register_dispatch("app.tandy.clock.pong", &token, .main) { [weak self] _ in
            self?.connected = true; self?.checking = false
        }
    }
    deinit { notify_cancel(token) }
    func probe() {
        connected = false; checking = true
        notify_post("app.tandy.clock.ping")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.checking = false }
    }
    /// Settings are applied only after a live handshake with the system module.
    func apply(seconds: Bool, animated: Bool, height: Double, offset: Double, enabled: Bool) async throws {
        guard connected else { throw TandyError.message("Модуль часов не отвечает из SpringBoard. Установка IPA сама по себе не загружает системный модуль.") }
        let values: [String: Any] = ["enabled": enabled, "seconds": seconds, "animated": animated, "height": height, "offset": offset]
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
        try await SystemWorker.shared.clockSettings(data)
        notify_post("app.tandy.clock.reload")
    }
}
