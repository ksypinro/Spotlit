import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = makeRootViewController()
        window.makeKeyAndVisible()
        self.window = window

        // Launched from a Spotlight result.
        connectionOptions.userActivities.forEach(open)
    }

    /// A Spotlight result was chosen while the app was already running.
    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        open(userActivity)
    }

    private func open(_ activity: NSUserActivity) {
        guard let route = SpotlightRoute(activity) else { return }
        DeviceRouter.shared.open(route)
    }

    /// Opens the database and shows the device list. If the database cannot be opened, shows the error instead.
    private func makeRootViewController() -> UIViewController {
        do {
            let database = try DatabaseManager()
            let list = DeviceListViewController(database: database, aliases: SeedData.typeAliases)
            DeviceRouter.shared.deviceList = list
            return UINavigationController(rootViewController: list)
        } catch {
            let controller = UIViewController()
            controller.view.backgroundColor = .systemBackground

            let label = UILabel()
            label.text = error.localizedDescription
            label.numberOfLines = 0
            label.textAlignment = .center
            label.translatesAutoresizingMaskIntoConstraints = false
            controller.view.addSubview(label)

            NSLayoutConstraint.activate([
                label.centerYAnchor.constraint(equalTo: controller.view.centerYAnchor),
                label.leadingAnchor.constraint(equalTo: controller.view.layoutMarginsGuide.leadingAnchor),
                label.trailingAnchor.constraint(equalTo: controller.view.layoutMarginsGuide.trailingAnchor),
            ])
            return controller
        }
    }
}
