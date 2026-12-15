import UIKit

/// The app's only screen: a searchable list of devices, matched by name, room or type.
/// A floating button chooses which search algorithm runs.
final class DeviceListViewController: UIViewController {

    private let database: DatabaseManager
    private let aliases: [String: [String]]
    private var algorithm: SearchAlgorithm
    private var searcher: DeviceSearching

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let searchController = UISearchController(searchResultsController: nil)
    private let algorithmButton = UIButton(type: .system)
    private let emptyLabel = UILabel()

    private var allDevices: [DeviceListItem] = []
    private var results: [DeviceSearchResult] = []
    /// The trimmed search text the list currently shows.
    private var currentQuery = ""
    private var currentGroup: SpotlightGroup?
    /// A Spotlight request that arrived before the list was ready.
    private var pendingRoute: SpotlightRoute?
    private var hasLoadedDevices = false

    init(database: DatabaseManager, aliases: [String: [String]], algorithm: SearchAlgorithm = .precomputed) {
        self.database = database
        self.aliases = aliases
        self.algorithm = algorithm
        self.searcher = algorithm.makeSearcher(aliases: aliases)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "Devices"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .always

        setUpSearch()
        setUpTableView()
        setUpAlgorithmButton()
        loadDevices()
    }

    // MARK: - Setup

    private func setUpSearch() {
        searchController.delegate = self
        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = "Search by name, room or type"
        searchController.searchBar.autocapitalizationType = .none
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        definesPresentationContext = true
    }

    private func setUpTableView() {
        tableView.dataSource = self
        tableView.register(DeviceCell.self, forCellReuseIdentifier: DeviceCell.reuseIdentifier)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 90
        tableView.keyboardDismissMode = .onDrag
        // Room for the floating button below the last row.
        tableView.contentInset.bottom = 72
        tableView.verticalScrollIndicatorInsets.bottom = 72
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.font = .preferredFont(forTextStyle: .body)
    }

    private func setUpAlgorithmButton() {
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        configuration.image = UIImage(systemName: "cpu")
        configuration.imagePadding = 8
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)
        algorithmButton.configuration = configuration
        algorithmButton.showsMenuAsPrimaryAction = true
        // The menu opens upwards; keep the options in the order they are declared.
        algorithmButton.preferredMenuElementOrder = .fixed

        algorithmButton.layer.shadowColor = UIColor.black.cgColor
        algorithmButton.layer.shadowOpacity = 0.25
        algorithmButton.layer.shadowRadius = 8
        algorithmButton.layer.shadowOffset = CGSize(width: 0, height: 4)

        algorithmButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(algorithmButton)

        // The keyboard layout guide keeps the button above the keyboard and the bottom bars.
        NSLayoutConstraint.activate([
            algorithmButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            algorithmButton.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor, constant: -12),
        ])

        updateAlgorithmButton()
    }

    private func updateAlgorithmButton() {
        algorithmButton.configuration?.title = algorithm.title
        algorithmButton.accessibilityLabel = "Search algorithm: \(algorithm.title)"
        algorithmButton.menu = UIMenu(
            title: "Search algorithm",
            options: .singleSelection,
            children: SearchAlgorithm.allCases.map { option in
                UIAction(
                    title: option.title,
                    subtitle: option.summary,
                    state: option == algorithm ? .on : .off
                ) { [weak self] _ in
                    self?.select(option)
                }
            }
        )
    }

    private func select(_ option: SearchAlgorithm) {
        guard option != algorithm else { return }
        algorithm = option
        searcher = option.makeSearcher(aliases: aliases)
        updateAlgorithmButton()
        applySearch()
    }

    // MARK: - Spotlight

    /// Shows what the user picked in Spotlight. Waits for the devices to load if they have not yet.
    func open(_ route: SpotlightRoute) {
        pendingRoute = route
        openPendingRoute()
    }

    private func openPendingRoute() {
        guard isViewLoaded, hasLoadedDevices, let route = pendingRoute else { return }
        // Dismissing a filtered search can restore the table's old scroll position.
        // Reveal the selected device once the transition has finished.
        if case .device = route, searchController.isActive {
            searchController.isActive = false
            return
        }
        pendingRoute = nil

        switch route {
        case .search(let query):
            searchController.isActive = true
            setQuery(query)
        case .group(let group):
            guard let member = allDevices.first(where: group.contains) else { return }
            let token = UISearchToken(icon: nil, text: group.name(for: member))
            token.representedObject = group
            searchController.isActive = true
            setQuery("", tokens: [token])
        case .device(let id):
            setQuery("")
            DispatchQueue.main.async { [weak self] in self?.reveal(id) }
        }
    }

    private func setQuery(_ query: String, tokens: [UISearchToken] = []) {
        searchController.searchBar.text = query
        searchController.searchBar.searchTextField.tokens = tokens
        currentQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        currentGroup = tokens.first?.representedObject as? SpotlightGroup
        applySearch()
    }

    /// Scrolls to the device and marks its row for a moment.
    private func reveal(_ id: UUID) {
        guard let row = results.firstIndex(where: { $0.device.device.id == id }) else { return }
        let indexPath = IndexPath(row: row, section: 0)
        // A long jump uses estimated heights. Lay out those rows before centering the selection.
        tableView.scrollToRow(at: indexPath, at: .middle, animated: false)
        tableView.layoutIfNeeded()
        tableView.selectRow(at: indexPath, animated: false, scrollPosition: .middle)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.tableView.deselectRow(at: indexPath, animated: true)
        }
    }

    // MARK: - Loading and searching

    private func loadDevices() {
        database.loadAllDevices { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let items):
                self.allDevices = items
                self.hasLoadedDevices = true
                self.applySearch()
                SpotlightIndexer(aliases: self.aliases).index(items)
                self.openPendingRoute()
            case .failure(let error):
                self.showError(error)
            }
        }
    }

    /// Runs the current query over all devices and refreshes the list.
    private func applySearch() {
        let devices = currentGroup.map { allDevices.filter($0.contains) } ?? allDevices
        results = searcher.search(devices: devices, query: currentQuery)
        tableView.reloadData()
        updateEmptyState()
    }

    private func updateEmptyState() {
        guard results.isEmpty else {
            tableView.backgroundView = nil
            return
        }
        emptyLabel.text = currentQuery.isEmpty
            ? "No devices"
            : "No devices match \u{201C}\(currentQuery)\u{201D}"
        tableView.backgroundView = emptyLabel
    }

    private func showError(_ error: Error) {
        let alert = UIAlertController(title: "Could not load devices", message: error.localizedDescription, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITableViewDataSource

extension DeviceListViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        results.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: DeviceCell.reuseIdentifier, for: indexPath)
        if let deviceCell = cell as? DeviceCell {
            deviceCell.configure(with: results[indexPath.row])
        }
        return cell
    }
}

// MARK: - Search controller

extension DeviceListViewController: UISearchResultsUpdating, UISearchControllerDelegate {

    func didDismissSearchController(_ searchController: UISearchController) {
        openPendingRoute()
    }

    func updateSearchResults(for searchController: UISearchController) {
        let query = (searchController.searchBar.text ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let token = searchController.searchBar.searchTextField.tokens.first
        let group = token?.representedObject as? SpotlightGroup
        guard query != currentQuery || group != currentGroup else { return }
        currentQuery = query
        currentGroup = group
        applySearch()
    }
}
