import UIKit

/// Hands Spotlight routes to the device list, and holds one until the list exists.
@MainActor
final class DeviceRouter {

    static let shared = DeviceRouter()

    weak var deviceList: DeviceListViewController? {
        didSet { flush() }
    }
    private var pending: SpotlightRoute?

    func open(_ route: SpotlightRoute) {
        pending = route
        flush()
    }

    private func flush() {
        guard let deviceList, let route = pending else { return }
        pending = nil
        deviceList.open(route)
    }
}
