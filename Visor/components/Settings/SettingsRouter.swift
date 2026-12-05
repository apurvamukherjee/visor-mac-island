import Combine

/// Where Settings should land when something opens it: a `visor://settings`
/// link, a right-click on a part of the notch, or a search result.
@MainActor
final class SettingsRouter: ObservableObject {
    static let shared = SettingsRouter()

    struct Destination: Equatable {
        let pane: String
        let anchor: String?
        /// Repeated requests for the same row still scroll and highlight it.
        let serial: Int
    }

    @Published private(set) var destination: Destination?
    private var serial = 0

    private init() {}

    func go(pane: String, anchor: String? = nil) {
        serial += 1
        destination = Destination(pane: pane.lowercased(), anchor: anchor, serial: serial)
    }
}
