# IoT Device Spotlight Search — Step-by-Step Implementation

Dec 8, 2026 · @Ksypinro

## Summary

Index one Core Spotlight item per device into a named, protected index right after the startup fetch, and put the device name, room and type into the only two fields Home Screen Spotlight reliably matches: `displayName` and `title`.

- **Where to index.** `CSSearchableIndex(name: "Devices", protectionClass: .completeUntilFirstUserAuthentication)`, plus a small manifest file and a device snapshot in your App Group container.
- **How combinations match.** `displayName` is the readable result name, such as "Daikin AC · Living Room". `title` is a search string holding the name, room, type label, short type and a few synonyms, so "bedroom light" or "living room ac" hits one item.
- **Why those two fields.** Since iOS 17, developers measure that system Spotlight surfaces third-party items only on `title` and `displayName` matches; `keywords` and `textContent` still work for in-app queries.
- **How it stays fresh.** Every source of change (startup fetch, push, background refresh, a rename in the app) calls one `sync(catalog)`. It fingerprints each device, diffs against the manifest and writes only the changes in one batch with client state.
- **Room renames and language changes** are covered because the room name and type labels are part of each fingerprint; a mapping-schema or locale change forces a full rebuild.
- **Removals.** Deleted device: delete its item. Home left: delete its domain. Sign-out: delete everything.
- **System rebuilds.** An index delegate and a Core Spotlight index extension rebuild from the App Group snapshot.
- **Limits to design around.** Results appear only after more than three typed characters, so "AC" alone will not surface; items expire unless you set `expirationDate`; and in-app search should parse combinations itself.

## At a glance

*Diagram: Every change goes through one diff-based sync (Device Spotlight indexing · inputs, sync, index, tap path)*

The startup fetch, every later change and every system rebuild request call the same `sync`, which chooses a full rebuild or a small batch; taps come back through the coordinator.

## Step 1 — Model the searchable device

Convert API records into a small, stable search snapshot first; Spotlight items, fingerprints and in-app matching are all derived from it, so the mapping lives in one place.

| Field | Source | Rule |
| --- | --- | --- |
| Device ID | Server | Stable across launches and devices; becomes the item identifier `device.<id>` |
| Home ID | Server | Becomes the domain `home.<homeID>`, so one call removes a whole home |
| Device name | User-defined | Indexed exactly as the person wrote it |
| Room ID and name | Server | Name as the person wrote it; ID used for filters and routing |
| Type | Server raw value | Mapped to a `DeviceKind` with a label, an optional short label and synonyms |

### Search vocabulary

People search with words your data does not contain ("lamp" for a light, "lounge" for a living room). A small, localised vocabulary closes that gap.

| Type | Label | Short label | Synonyms |
| --- | --- | --- | --- |
| `light` | Light | none | Lamp, Bulb |
| `ac` | Air conditioner | AC | Aircon, Cooler |
| `sensor` | Sensor | none | Detector |
| `tv` | Television | TV | Screen |
| `plug` | Smart plug | none | Outlet, Socket |

Room aliases only help for common room names (Living room: Lounge, Sitting room; Bathroom: Washroom); custom room names get none. Keep every word in a String Catalog so each language gets its own vocabulary.

```swift
struct DeviceRecord: Sendable, Hashable {
    let id: String
    let homeID: String
    let name: String          // "Daikin"
    let roomID: String?
    let typeRaw: String       // "ac", "light", "sensor"
}

struct RoomRecord: Sendable, Hashable {
    let id: String
    let homeID: String
    let name: String          // "Living Room"
}

struct DeviceCatalog: Sendable {
    let devices: [DeviceRecord]
    let rooms: [String: RoomRecord]   // keyed by room ID
}

enum DeviceKind: String, CaseIterable, Sendable {
    case light, ac, sensor, tv, plug, other

    init(raw: String) { self = DeviceKind(rawValue: raw.lowercased()) ?? .other }

    var label: String {
        switch self {
        case .light: String(localized: "Light")
        case .ac: String(localized: "Air conditioner")
        case .sensor: String(localized: "Sensor")
        case .tv: String(localized: "Television")
        case .plug: String(localized: "Smart plug")
        case .other: String(localized: "Device")
        }
    }

    var shortLabel: String? {
        switch self {
        case .ac: String(localized: "AC")
        case .tv: String(localized: "TV")
        default: nil
        }
    }

    var synonyms: [String] {
        switch self {
        case .light: [String(localized: "Lamp"), String(localized: "Bulb")]
        case .ac: [String(localized: "Aircon"), String(localized: "Cooler")]
        case .sensor: [String(localized: "Detector")]
        case .tv: [String(localized: "Screen")]
        case .plug: [String(localized: "Outlet"), String(localized: "Socket")]
        case .other: []
        }
    }

    /// Every word that means this type, used for name checks and query parsing.
    var matchWords: [String] { ([label, shortLabel].compactMap { $0 } + synonyms).map { $0.lowercased() } }
}

enum RoomAliases {
    static let common: [String: [String]] = [
        "living room": [String(localized: "Lounge"), String(localized: "Sitting room")],
        "bathroom": [String(localized: "Washroom")],
        "hallway": [String(localized: "Corridor")]
    ]

    static func aliases(for roomName: String) -> [String] {
        common[roomName.lowercased().trimmingCharacters(in: .whitespaces)] ?? []
    }
}
```

## Step 2 — Where to index

Write items to one named Core Spotlight index, and keep the bookkeeping (a manifest and a device snapshot) in your App Group so the index extension can rebuild without launching the app.

| What | Where | Why |
| --- | --- | --- |
| Spotlight items | `CSSearchableIndex(name: "Devices", protectionClass: .completeUntilFirstUserAuthentication)` | Named indexes support batches and data protection; Apple says to use the default index only for prototyping ([Apple](https://developer.apple.com/documentation/corespotlight/adding-your-app-s-content-to-spotlight-indexes.md)) |
| Client state | Stored inside the index with each batch | Up to 250 bytes that tell you what the index believes it holds |
| Manifest (device ID to fingerprint) | JSON file in the App Group container | Per-device diffs without enumerating the index |
| Device snapshot | JSON file in the App Group container (or your shared store) | The index extension rebuilds from it while the app is closed |
| Indexing code | A Swift package shared by the app and the extension | One mapping and one writer for both processes |

The index itself lives in the system's on-device Spotlight store: private to the device, never sent to Apple and never synced to other devices. You never manage its files.

### Pick the protection class

| Option | Effect | Use when |
| --- | --- | --- |
| `.completeUntilFirstUserAuthentication` | Readable and writable after the first unlock since boot | Recommended: background refresh and pushes can update the index |
| `.complete` | Unreadable and unwritable while the device is locked | Names are sensitive; updates then wait until unlock |
| Default index | No batches, no protection | Prototypes only |

### Project setup

1. Add the **App Groups** capability with the same group to the app target (and the index extension in Step 7).
2. Core Spotlight needs no entitlement; link `CoreSpotlight` in the shared package.
3. Optional: add `CoreSpotlightContinuation` = YES to Info.plist to show **Search in App** under your results (Step 6).

```swift
enum SpotlightStorage {
    static let indexName = "Devices"
    static let appGroupID = "group.com.yourco.home"

    static var directory: URL {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)!
            .appending(path: "Spotlight", directoryHint: .isDirectory)
    }
    static var manifestURL: URL { directory.appending(path: "manifest.json") }
    static var snapshotURL: URL { directory.appending(path: "catalog.json") }

    static func makeIndex() -> CSSearchableIndex {
        CSSearchableIndex(name: indexName, protectionClass: .completeUntilFirstUserAuthentication)
    }
}
```

## Step 3 — Map a device to a searchable item

Combinations work when every word someone might type for a device (its name, room and type) sits in `title` or `displayName`, because those are the only fields Home Screen Spotlight reliably matches for third-party apps.

The evidence: in July 2026 one team measured on device that a word stored in `contentDescription`, `textContent` and `keywords` matched an in-app `CSSearchQuery` yet never surfaced in Home Screen search, while `title` matches did; it is tracked as Apple feedback FB17330079 ([PR write-up](https://github.com/Considus/Catchlight-iOS/pull/141), [forum](https://developer.apple.com/forums/thread/781872)). Spotlight shows `displayName` as the result name and `contentDescription` as the subtitle ([Kodeco](https://www.kodeco.com/26871651-set-up-core-spotlight-with-core-data-getting-started/page/2)), so `title` can carry extra search words. Check this on your iOS build; if `title` ever shows, make it equal to `displayName`.

### Field strategy

| Attribute | Content | Role |
| --- | --- | --- |
| `displayName` | Name, plus short type if the name lacks it, plus "· Room" if the name lacks it | Visible result name; matched |
| `title` | Name · room · type label · short type · up to 2 room aliases · up to 2 type synonyms, without repeats | Main matched string |
| `contentDescription` | Type label · room | Subtitle |
| `keywords` | Every token and synonym, lowercased | In-app queries; ready if Apple restores keyword matching |
| `textContent` | "Daikin, Air conditioner, in Living Room" | Semantic matching in in-app queries |
| `containerTitle`, `containerIdentifier` | Room name, room ID | Grouping and filters |
| Custom keys | `com_yourco_deviceType`, `com_yourco_roomID` | Exact in-app filters |
| `thumbnailData` | Small icon per device type | Result icon |
| `contentType` | `.content` | Required |
| Item `domainIdentifier` | `home.<homeID>` | Delete a whole home in one call |
| Item `expirationDate` | One year from now | Avoids the roughly one-month default expiry |

### Worked examples

| Name | Room | Type | `displayName` (shown) | `title` (matched) |
| --- | --- | --- | --- | --- |
| Ceiling Light | Bedroom | light | Ceiling Light · Bedroom | Ceiling Light · Bedroom · Lamp · Bulb |
| Daikin | Living Room | ac | Daikin AC · Living Room | Daikin · Living Room · Air conditioner · AC · Lounge · Sitting room · Aircon · Cooler |
| Motion | Hallway | sensor | Motion Sensor · Hallway | Motion · Hallway · Sensor · Corridor · Detector |
| Bedroom Lamp | Bedroom | light | Bedroom Lamp | Bedroom Lamp · Light · Bulb |

With these, "bedroom light" finds both bedroom lights, "living room ac" and "daikin aircon" find the AC, and "hallway" finds everything in the hallway. Keep `title` short (under about 100 characters); stuffing dozens of synonyms has unknown ranking effects.

### Code

```swift
import CoreSpotlight
import CryptoKit

struct DeviceSearchDocument: Sendable, Hashable {
    let deviceID: String
    let homeID: String
    let roomID: String?
    let roomName: String
    let kind: DeviceKind
    let displayName: String
    let searchTitle: String
    let subtitle: String
    let keywords: [String]
    let sentence: String

    /// Changes whenever anything written to Spotlight changes, including
    /// room renames and language changes (labels are already localised here).
    var fingerprint: String {
        let canonical = [deviceID, homeID, roomID ?? "", displayName, searchTitle,
                         subtitle, keywords.joined(separator: ","), sentence]
            .joined(separator: "|")
        return SHA256.hash(data: Data(canonical.utf8)).prefix(12)
            .map { String(format: "%02x", $0) }.joined()
    }
}

struct DeviceDocumentComposer: Sendable {
    func documents(for catalog: DeviceCatalog) -> [DeviceSearchDocument] {
        catalog.devices.map { compose($0, room: $0.roomID.flatMap { catalog.rooms[$0] }) }
    }

    func compose(_ device: DeviceRecord, room: RoomRecord?) -> DeviceSearchDocument {
        let kind = DeviceKind(raw: device.typeRaw)
        let roomName = room?.name ?? String(localized: "No room")
        let name = device.name.trimmingCharacters(in: .whitespacesAndNewlines)

        // Visible name: add the type only if the name doesn't say it, then the room.
        var visible = name
        if kind != .other, !name.containsAnyWord(kind.matchWords) {
            visible += " " + (kind.shortLabel ?? kind.label)
        }
        if !name.containsWords(of: roomName) { visible += " · " + roomName }

        // Matched title: every word someone might type, without repeats.
        var title = [name]
        func add(_ term: String?) {
            guard let term, !term.isEmpty,
                  !title.contains(where: { $0.containsWords(of: term) }) else { return }
            title.append(term)
        }
        add(roomName)
        add(kind == .other ? nil : kind.label)
        add(kind.shortLabel)
        RoomAliases.aliases(for: roomName).prefix(2).forEach { add($0) }
        kind.synonyms.prefix(2).forEach { add($0) }

        let keywords = Set(title.flatMap { $0.searchWords }).sorted()

        return DeviceSearchDocument(
            deviceID: device.id, homeID: device.homeID, roomID: device.roomID,
            roomName: roomName, kind: kind,
            displayName: visible,
            searchTitle: title.joined(separator: " · "),
            subtitle: "\(kind.label) · \(roomName)",
            keywords: keywords,
            sentence: String(localized: "\(name), \(kind.label), in \(roomName)"))
    }
}

enum SpotlightKeys {
    static var deviceType: CSCustomAttributeKey {
        CSCustomAttributeKey(keyName: "com_yourco_deviceType", searchable: true,
                             searchableByDefault: false, unique: false, multiValued: false)!
    }
    static var roomID: CSCustomAttributeKey {
        CSCustomAttributeKey(keyName: "com_yourco_roomID", searchable: true,
                             searchableByDefault: false, unique: false, multiValued: false)!
    }
}

extension DeviceSearchDocument {
    func searchableItem(icon: Data?) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.displayName = displayName          // shown as the result name
        attributes.title = searchTitle                // main matched string
        attributes.contentDescription = subtitle      // shown under the name
        attributes.keywords = keywords
        attributes.textContent = sentence
        attributes.containerTitle = roomName
        attributes.containerIdentifier = roomID
        attributes.thumbnailData = icon
        attributes.setValue(kind.rawValue as NSString, forCustomKey: SpotlightKeys.deviceType)
        if let roomID { attributes.setValue(roomID as NSString, forCustomKey: SpotlightKeys.roomID) }

        let item = CSSearchableItem(uniqueIdentifier: "device.\(deviceID)",
                                    domainIdentifier: "home.\(homeID)",
                                    attributeSet: attributes)
        item.expirationDate = .now.addingTimeInterval(365 * 24 * 60 * 60)
        return item
    }
}

extension String {
    /// Lowercased, diacritic-insensitive words; splits on spaces, punctuation and symbols.
    var searchWords: [String] {
        folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { $0.isWhitespace || $0.isPunctuation || $0.isSymbol }
            .map(String.init)
    }
    func containsWords(of phrase: String) -> Bool {
        let needed = Set(phrase.searchWords)
        return !needed.isEmpty && needed.isSubset(of: Set(searchWords))
    }
    func containsAnyWord(_ phrases: [String]) -> Bool { phrases.contains { containsWords(of: $0) } }
}
```

Render one small PNG per `DeviceKind` (for example an SF Symbol at about 60 points) once at startup in a KindIcons.png(for:) helper (used in later steps) and reuse it as `thumbnailData`.

## Step 4 — Index at startup

Run one diff-based sync right after the startup fetch, off the main thread: fingerprint every device, compare with the manifest, and write only additions, changes and removals in a single batch.

1. When the session is restored, start a `.utility` task so launch is never blocked.
2. Fetch all homes, rooms and devices (your existing startup fetch).
3. Save the catalogue snapshot to the App Group for the index extension.
4. Compose documents and fingerprints (Step 3).
5. Read the client state from the index and the manifest from disk.
6. Choose a **full rebuild** when there is no client state (new install or a reset index), the schema version changed, the manifest hash disagrees with the client state, or the last full rebuild is over 30 days old. Otherwise run an **incremental** batch.
7. Write one batch; save the manifest only after the batch succeeds.
8. If an incremental batch fails, for example because another writer moved the client state, fall back to one full rebuild.

A few hundred devices fit comfortably in one batch. With thousands, split the work into several batches of a few hundred items each.

```swift
struct IndexState: Codable, Equatable {
    var schemaVersion: Int
    var catalogHash: String
    var lastFullIndex: Date
}

extension IndexState {
    init?(data: Data?) {
        guard let data, !data.isEmpty,
              let state = try? PropertyListDecoder().decode(IndexState.self, from: data) else { return nil }
        self = state
    }
    func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(self)
        precondition(data.count <= 250, "Client state is limited to 250 bytes")
        return data
    }
}

struct IndexManifest: Codable {
    var catalogHash = ""
    var fingerprints: [String: String] = [:]      // device ID -> fingerprint
}

actor ManifestStore {
    func load() -> IndexManifest {
        guard let data = try? Data(contentsOf: SpotlightStorage.manifestURL),
              let manifest = try? JSONDecoder().decode(IndexManifest.self, from: data) else {
            return IndexManifest()
        }
        return manifest
    }
    func save(_ manifest: IndexManifest) throws {
        try FileManager.default.createDirectory(at: SpotlightStorage.directory,
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(manifest).write(to: SpotlightStorage.manifestURL, options: .atomic)
    }
    func reset() { try? FileManager.default.removeItem(at: SpotlightStorage.manifestURL) }
}

actor DeviceSpotlightIndexer {
    static let schemaVersion = 1                  // bump whenever the mapping changes
    private let index = SpotlightStorage.makeIndex()
    private let manifests = ManifestStore()
    private let composer = DeviceDocumentComposer()
    private let icon: @Sendable (DeviceKind) -> Data?

    init(icon: @escaping @Sendable (DeviceKind) -> Data?) { self.icon = icon }

    func attach(_ delegate: CSSearchableIndexDelegate) { index.indexDelegate = delegate }

    func sync(_ catalog: DeviceCatalog, forceFull: Bool = false) async throws {
        guard CSSearchableIndex.isIndexingAvailable() else { return }

        let docs = composer.documents(for: catalog)
        let fingerprints = Dictionary(docs.map { ($0.deviceID, $0.fingerprint) },
                                      uniquingKeysWith: { first, _ in first })
        let catalogHash = Self.hash(fingerprints)

        let lastData = try? await index.fetchLastClientState()
        let last = IndexState(data: lastData)
        let manifest = await manifests.load()

        guard !forceFull, let last,
              last.schemaVersion == Self.schemaVersion,
              last.catalogHash == manifest.catalogHash,
              Date.now.timeIntervalSince(last.lastFullIndex) < 30 * 86_400 else {
            try await rebuild(docs, catalogHash: catalogHash, fingerprints: fingerprints)
            return
        }

        let changed = docs.filter { manifest.fingerprints[$0.deviceID] != $0.fingerprint }
        let removed = Set(manifest.fingerprints.keys).subtracting(fingerprints.keys)
        guard !changed.isEmpty || !removed.isEmpty else { return }   // nothing to do

        var next = last
        next.catalogHash = catalogHash
        do {
            index.beginBatch()
            index.indexSearchableItems(changed.map { $0.searchableItem(icon: icon($0.kind)) },
                                       completionHandler: nil)
            index.deleteSearchableItems(withIdentifiers: removed.map { "device.\($0)" },
                                        completionHandler: nil)
            try await index.endIndexBatch(expectedClientState: lastData,
                                          newClientState: next.encoded())
            try await manifests.save(IndexManifest(catalogHash: catalogHash, fingerprints: fingerprints))
        } catch {
            try await rebuild(docs, catalogHash: catalogHash, fingerprints: fingerprints)
        }
    }

    func rebuild(_ docs: [DeviceSearchDocument], catalogHash: String,
                 fingerprints: [String: String]) async throws {
        try await index.deleteAllSearchableItems()
        let state = IndexState(schemaVersion: Self.schemaVersion,
                               catalogHash: catalogHash, lastFullIndex: .now)
        index.beginBatch()
        index.indexSearchableItems(docs.map { $0.searchableItem(icon: icon($0.kind)) },
                                   completionHandler: nil)
        try await index.endBatch(withClientState: state.encoded())
        try await manifests.save(IndexManifest(catalogHash: catalogHash, fingerprints: fingerprints))
    }

    static func hash(_ fingerprints: [String: String]) -> String {
        let joined = fingerprints.sorted { $0.key < $1.key }
            .map { "\($0.key):\($0.value)" }.joined(separator: "\n")
        return SHA256.hash(data: Data(joined.utf8)).prefix(16)
            .map { String(format: "%02x", $0) }.joined()
    }
}
```

Kick it off from your app coordinator once the session is ready (`DeviceRecord`, `RoomRecord` and `DeviceCatalog` also need `Codable` for the snapshot):

```swift
Task(priority: .utility) { [catalogService, spotlight] in
    do {
        let catalog = try await catalogService.fetchAll()     // your startup fetch
        try await CatalogSnapshot.save(catalog)              // App Group copy for the extension
        try await spotlight.sync(catalog)
    } catch {
        logger.error("Spotlight sync failed: \(error.localizedDescription)")
    }
}
```

## Step 5 — Keep it fresh after updates

Send every catalogue change through the same `sync(catalog)` call; because the room name and labels are inside each fingerprint, the diff works out what to rewrite, and you never hand-code per-event index logic.

| Event | How the app learns of it | Index action |
| --- | --- | --- |
| App launch | Startup fetch | `sync` (diff) |
| Device added, renamed, moved or retyped | API response, push, or in-app edit once the server confirms | `sync` upserts that device |
| Device removed | Same | `sync` deletes `device.<id>` |
| Room renamed | Same | `sync` upserts every device in that room, since the room is part of their `title` |
| Room deleted | Same | `sync` upserts its devices under "No room" |
| Change made on another phone or the web | Silent push, or a background refresh | Fetch, then `sync` |
| Phone language changed | Next sync | Labels change, so fingerprints change and `sync` rewrites the affected items |
| New app version changes the mapping | `schemaVersion` bump | Full rebuild |
| Home left or access revoked | API or push | `sync` drops its devices; call `removeHome` when they must go immediately |
| Sign-out or account switch | Auth layer | `removeEverything()` |
| On, off, brightness, temperature | Live state | Nothing; never index state |
| Device opened or controlled (optional) | App | Debounced `lastUsedDate` patch for ranking |
| System asks for a rebuild | Delegate or extension | Step 7 |

With optimistic updates, call `catalogDidChange` with server-confirmed state only, so a rejected rename never reaches Spotlight.

### Funnel every change into one call

```swift
@MainActor
final class SpotlightSyncController {
    private let indexer: DeviceSpotlightIndexer
    private var pending: Task<Void, Never>?

    init(indexer: DeviceSpotlightIndexer) { self.indexer = indexer }

    /// Call after every confirmed catalogue change. Bursts (a bulk room move) are coalesced.
    func catalogDidChange(_ catalog: DeviceCatalog) {
        pending?.cancel()
        pending = Task(priority: .utility) { [indexer] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            try? await CatalogSnapshot.save(catalog)
            try? await indexer.sync(catalog)
        }
    }

    func signedOut() async {
        pending?.cancel()
        await indexer.removeEverything()
    }
}
```

Add these members inside `DeviceSpotlightIndexer`:

```swift
func removeEverything() async {
    try? await index.deleteAllSearchableItems()
    await manifests.reset()                  // forces a full rebuild after the next sign-in
    try? CatalogSnapshot.clear()
}

func removeHome(_ homeID: String) async throws {
    try await index.deleteSearchableItems(withDomainIdentifiers: ["home.\(homeID)"])
}

/// Optional ranking signal; changes no fingerprinted field, so the diff ignores it.
func noteUsed(deviceID: String) async {
    let patch = CSSearchableItem(uniqueIdentifier: "device.\(deviceID)", domainIdentifier: nil,
                                 attributeSet: CSSearchableItemAttributeSet(contentType: .content))
    patch.attributeSet.lastUsedDate = .now
    patch.isUpdate = true
    try? await index.indexSearchableItems([patch])
}
```

### Catch changes made elsewhere

- **Silent push.** When your backend sends a content-available push for catalogue changes, fetch and call `catalogDidChange`.
- **Background refresh.** Add the Background fetch mode and the identifier to `BGTaskSchedulerPermittedIdentifiers`, then:

```swift
BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.yourco.home.spotlight-refresh",
                                using: nil) { task in
    let work = Task {
        do {
            let catalog = try await catalogService.fetchAll()
            try await CatalogSnapshot.save(catalog)
            try await spotlight.sync(catalog)
            task.setTaskCompleted(success: true)
        } catch {
            task.setTaskCompleted(success: false)
        }
    }
    task.expirationHandler = { work.cancel() }
    scheduleSpotlightRefresh()
}

func scheduleSpotlightRefresh() {
    let request = BGAppRefreshTaskRequest(identifier: "com.yourco.home.spotlight-refresh")
    request.earliestBeginDate = .now.addingTimeInterval(6 * 60 * 60)
    try? BGTaskScheduler.shared.submit(request)
}
```

The system decides when refreshes actually run, so treat them as a bonus; the startup sync remains the guarantee.

## Step 6 — Open the right screen when a result is tapped

A tap arrives as an `NSUserActivity` of type `CSSearchableItemActionType` whose `userInfo[CSSearchableItemActivityIdentifier]` is your `device.<id>`; parse it once into a route and hand it to the coordinator.

```swift
enum SpotlightRoute: Equatable {
    case device(id: String)
    case search(query: String)

    init?(activity: NSUserActivity) {
        switch activity.activityType {
        case CSSearchableItemActionType:
            guard let raw = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  raw.hasPrefix("device.") else { return nil }
            self = .device(id: String(raw.dropFirst("device.".count)))
        case CSQueryContinuationActionType:          // "Search in App"
            self = .search(query: activity.userInfo?[CSSearchQueryString] as? String ?? "")
        default:
            return nil
        }
    }
}
```

### Receive it

**SwiftUI**

```swift
RootView()
    .onContinueUserActivity(CSSearchableItemActionType) { activity in
        SpotlightRoute(activity: activity).map(appCoordinator.handle)
    }
    .onContinueUserActivity(CSQueryContinuationActionType) { activity in
        SpotlightRoute(activity: activity).map(appCoordinator.handle)
    }
```

**UIKit scenes.** A cold launch delivers the activity in `connectionOptions.userActivities`; a warm launch calls `scene(_:continue:)`. Handle both.

```swift
func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
           options connectionOptions: UIScene.ConnectionOptions) {
    // ... create the window and start AppCoordinator ...
    if let route = connectionOptions.userActivities.lazy
        .compactMap(SpotlightRoute.init(activity:)).first {
        appCoordinator.handle(route)
    }
}

func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    SpotlightRoute(activity: userActivity).map(appCoordinator.handle)
}
```

### Route it

```swift
extension AppCoordinator {
    func handle(_ route: SpotlightRoute) {
        guard session.isSignedIn else { pendingRoute = route; return }
        guard catalog.isLoaded else { pendingRoute = route; return }   // replay after load

        switch route {
        case .device(let id):
            guard let device = catalog.device(id: id) else {
                showToast(String(localized: "This device is no longer in your home"))
                spotlightSync.catalogDidChange(catalog.current)          // cleans the stale item
                return
            }
            homeCoordinator.switchToHome(device.homeID)
            homeCoordinator.showDevice(id)
        case .search(let query):
            searchCoordinator.start(prefilledQuery: query)
        }
    }
}
```

Three details matter: queue the route if the catalogue is still loading on a cold launch; switch to the device's home first in multi-home accounts; and treat an unknown ID as a stale result rather than an error. For broad queries such as "light", enable **Search in App** (`CoreSpotlightContinuation` in Info.plist) so people can continue into your full search screen.

## Step 7 — Let the system rebuild the index

When Spotlight migrates or recovers its store it asks your app to reindex everything or a list of identifiers; answer from the App Group snapshot, both in the running app (delegate) and while the app is closed (index extension) ([WWDC24 10131](https://developer.apple.com/videos/play/wwdc2024/10131/)).

### The snapshot the extension reads

```swift
enum CatalogSnapshot {
    static func save(_ catalog: DeviceCatalog) async throws {
        let data = try JSONEncoder().encode(catalog)
        try FileManager.default.createDirectory(at: SpotlightStorage.directory,
                                                withIntermediateDirectories: true)
        try data.write(to: SpotlightStorage.snapshotURL,
                       options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
    static func load() -> DeviceCatalog? {
        guard let data = try? Data(contentsOf: SpotlightStorage.snapshotURL) else { return nil }
        return try? JSONDecoder().decode(DeviceCatalog.self, from: data)
    }
    static func clear() throws {
        try FileManager.default.removeItem(at: SpotlightStorage.snapshotURL)
    }
}
```

### Reindex by identifier

Add inside `DeviceSpotlightIndexer`:

```swift
func reindex(identifiers: [String], from catalog: DeviceCatalog) async throws {
    let wanted = Set(identifiers.compactMap { $0.hasPrefix("device.") ? String($0.dropFirst(7)) : nil })
    let docs = composer.documents(for: catalog).filter { wanted.contains($0.deviceID) }
    try await index.indexSearchableItems(docs.map { $0.searchableItem(icon: icon($0.kind)) })

    let missing = wanted.subtracting(docs.map(\.deviceID))
    if !missing.isEmpty {
        try await index.deleteSearchableItems(withIdentifiers: missing.map { "device.\($0)" })
    }
}
```

### In-app delegate

```swift
final class DeviceIndexDelegate: NSObject, CSSearchableIndexDelegate {
    private let indexer: DeviceSpotlightIndexer
    init(indexer: DeviceSpotlightIndexer) { self.indexer = indexer }

    func searchableIndex(_ searchableIndex: CSSearchableIndex,
                         reindexAllSearchableItemsWithAcknowledgementHandler ack: @escaping () -> Void) {
        Task { [indexer] in
            if let catalog = CatalogSnapshot.load() { try? await indexer.sync(catalog, forceFull: true) }
            ack()                                   // always acknowledge
        }
    }

    func searchableIndex(_ searchableIndex: CSSearchableIndex,
                         reindexSearchableItemsWithIdentifiers identifiers: [String],
                         acknowledgementHandler ack: @escaping () -> Void) {
        Task { [indexer] in
            if let catalog = CatalogSnapshot.load() {
                try? await indexer.reindex(identifiers: identifiers, from: catalog)
            }
            ack()
        }
    }
}

// At startup — keep a strong reference, because indexDelegate is weak.
let indexer = DeviceSpotlightIndexer(icon: KindIcons.png(for:))
let indexDelegate = DeviceIndexDelegate(indexer: indexer)
await indexer.attach(indexDelegate)
```

### Index extension for when the app is closed

1. **File › New › Target**, choose the Core Spotlight Delegate extension template, and activate it.
2. Give it the same App Group and link the shared package.
3. Implement the subclass by reusing the same indexer, so mapping and fingerprints stay identical:

```swift
import CoreSpotlight

final class IndexRequestHandler: CSIndexExtensionRequestHandler {
    private let indexer = DeviceSpotlightIndexer(icon: KindIcons.png(for:))

    override func searchableIndex(_ searchableIndex: CSSearchableIndex,
                                  reindexAllSearchableItemsWithAcknowledgementHandler ack: @escaping () -> Void) {
        Task { [indexer] in
            if let catalog = CatalogSnapshot.load() { try? await indexer.sync(catalog, forceFull: true) }
            ack()
        }
    }

    override func searchableIndex(_ searchableIndex: CSSearchableIndex,
                                  reindexSearchableItemsWithIdentifiers identifiers: [String],
                                  acknowledgementHandler ack: @escaping () -> Void) {
        Task { [indexer] in
            if let catalog = CatalogSnapshot.load() {
                try? await indexer.reindex(identifiers: identifiers, from: catalog)
            }
            ack()
        }
    }
}
```

To debug, build the app with the extension, attach Xcode to the extension process, and trigger a request for your bundle ID with the `mdutil` command-line tool, as Apple demonstrates in WWDC24 session 10131. The snapshot can be up to one sync old; the next startup sync corrects any drift.

## Step 8 — In-app search with combination parsing

Inside your app you control matching, so parse each query into room, type and name terms and match them exactly; for a few hundred devices an in-memory matcher over the same documents is simpler and faster than querying the index, and it has no character threshold.

1. Fold case and diacritics, then split into words.
2. Find room phrases, longest first, so "living room" wins over a room called "Room"; aliases count.
3. Find type words: label, short label or synonym.
4. The leftover words are name terms, matched as word prefixes so results update as people type.
5. Run a second, name-only pass with all words and merge it after the structured results. It catches devices whose name contains a room or type word, such as a "Bedroom Lamp" that sits in the Living Room.

| Query | Room | Type | Name terms | Finds |
| --- | --- | --- | --- | --- |
| bedroom light | Bedroom | light | none | Every light in the bedroom |
| living room ac | Living Room | ac | none | Every AC in the living room |
| daikin aircon | none | ac | daikin | The Daikin AC |
| ceiling bedroom | Bedroom | none | ceiling | Ceiling Light |
| hallway | Hallway | none | none | Everything in the hallway |
| lamp | none | light | none | Every light (synonym) |
| liv | none | none | liv | Living Room devices (prefix) |

```swift
struct ParsedDeviceQuery: Equatable {
    var roomIDs: Set<String> = []
    var kinds: Set<DeviceKind> = []
    var nameTerms: [String] = []
}

struct DeviceQueryParser {
    func parse(_ text: String, rooms: [RoomRecord]) -> ParsedDeviceQuery {
        var words = text.searchWords
        var query = ParsedDeviceQuery()

        let roomPhrases = rooms
            .flatMap { room in ([room.name] + RoomAliases.aliases(for: room.name)).map { (room.id, $0.searchWords) } }
            .sorted { $0.1.count > $1.1.count }            // longest phrase first
        for (roomID, phrase) in roomPhrases {
            if words.removeSequence(phrase) { query.roomIDs.insert(roomID) }
        }
        for kind in DeviceKind.allCases {
            for phrase in kind.matchWords.map(\.searchWords) {
                if words.removeSequence(phrase) { query.kinds.insert(kind) }
            }
        }
        query.nameTerms = words
        return query
    }
}

struct DeviceMatcher {
    func search(_ text: String, in docs: [DeviceSearchDocument],
                rooms: [RoomRecord]) -> [DeviceSearchDocument] {
        guard !text.searchWords.isEmpty else { return [] }
        let structured = DeviceQueryParser().parse(text, rooms: rooms)
        let nameOnly = ParsedDeviceQuery(nameTerms: text.searchWords)

        var seen = Set<String>()
        return (docs.filter { matches($0, structured) } + docs.filter { matches($0, nameOnly) })
            .filter { seen.insert($0.deviceID).inserted }
    }

    private func matches(_ doc: DeviceSearchDocument, _ q: ParsedDeviceQuery) -> Bool {
        if !q.roomIDs.isEmpty, !q.roomIDs.contains(doc.roomID ?? "") { return false }
        if !q.kinds.isEmpty, !q.kinds.contains(doc.kind) { return false }
        let words = doc.searchTitle.searchWords
        return q.nameTerms.allSatisfy { term in words.contains { $0.hasPrefix(term) } }
    }
}

extension Array where Element == String {
    /// Removes the first run of consecutive words equal to `phrase`; returns true if found.
    mutating func removeSequence(_ phrase: [String]) -> Bool {
        guard !phrase.isEmpty, phrase.count <= count else { return false }
        for start in 0...(count - phrase.count)
        where Array(self[start..<start + phrase.count]) == phrase {
            removeSubrange(start..<start + phrase.count)
            return true
        }
        return false
    }
}
```

### Querying the index instead

Use the index when you also want Spotlight's suggestions and ranking. The same parse becomes a `CSSearchQuery` predicate ([query syntax](https://developer.apple.com/documentation/corespotlight/searching-for-information-in-your-app.md)); `containerIdentifier` is a built-in attribute, while filtering on a searchable custom key such as the device type is worth verifying on device.

```swift
func predicate(for q: ParsedDeviceQuery) -> String {
    func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
         .replacingOccurrences(of: "\"", with: "\\\"")
         .replacingOccurrences(of: "*", with: "\\*")
    }
    var clauses: [String] = []
    if !q.roomIDs.isEmpty {
        clauses.append("(" + q.roomIDs.map { "containerIdentifier == \"\(esc($0))\"" }
            .joined(separator: " || ") + ")")
    }
    if !q.kinds.isEmpty {
        clauses.append("(" + q.kinds.map { "com_yourco_deviceType == \"\($0.rawValue)\"" }
            .joined(separator: " || ") + ")")
    }
    for term in q.nameTerms {
        clauses.append("(title == \"\(esc(term))*\"cdw || keywords == \"\(esc(term))*\"cdw)")
    }
    return clauses.joined(separator: " && ")
}
```

If you later add on-device LLM re-ranking, this matcher is its candidate retrieval step: retrieve with the parser, then re-rank only sentence-like queries.

## Step 9 — Optional: App Intents entities for Siri and Shortcuts

Associate a `DeviceEntity` with each item you already index; Siri, Shortcuts and Spotlight on Mac then understand your devices without a second index ([Apple](https://developer.apple.com/documentation/appintents/making-app-entities-available-in-spotlight.md)).

- **Keep the Core Spotlight items as the source of truth** and call `associateAppEntity(_:priority:)` while building each item, so your `title` and `displayName` strategy stays intact.
- **If you index entities directly** with `indexAppEntities`, extend `defaultAttributeSet` rather than replacing it: one developer saw items vanish from Spotlight after supplying a custom `attributeSet`, and Apple pointed to `defaultAttributeSet` ([forum](https://developer.apple.com/forums/thread/768274)).
- **Add an `OpenIntent`** so Spotlight can open an entity, and App Shortcuts such as "Turn on {device}" backed by `suggestedEntities()`.
- **No home schema domain exists in iOS 27**, so Siri controls devices through your App Shortcuts phrases rather than a built-in home vocabulary.

```swift
import AppIntents
import CoreSpotlight

struct DeviceEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Device"
    static let defaultQuery = DeviceEntityQuery()   // entities(for:) and suggestedEntities() read your catalogue

    let id: String
    let name: String
    let roomName: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(roomName)")
    }
}

struct OpenDeviceIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Device"
    @Parameter(title: "Device") var target: DeviceEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AppCoordinator.shared.handle(.device(id: target.id))
        return .result()
    }
}

// In DeviceSearchDocument.searchableItem(icon:), before creating the item:
attributes.associateAppEntity(
    DeviceEntity(id: deviceID, name: displayName, roomName: roomName),
    priority: 1)
```

## Step 10 — Test plan

Test on a physical device with a seeded home (the four example devices from Step 3 plus a few dozen more), first in Home Screen Spotlight, then in your in-app search.

### Query matrix

| Query | Home Screen Spotlight should show | In-app search should show | What it proves |
| --- | --- | --- | --- |
| `daikin` | Daikin AC · Living Room | Same | Name match |
| `living room` | All living room devices | Same | Room match |
| `light` | Lights (a few, with Search in App) | All lights | Type match |
| `bedroom light` | Ceiling Light, Bedroom Lamp | Same | Room plus type |
| `light bedroom` | Same as above | Same | Word order does not matter |
| `ceiling bedroom` | Ceiling Light | Same | Name plus room |
| `daikin aircon` | Daikin AC | Same | Name plus type synonym |
| `lounge` | Living room devices | Same | Room alias |
| `ac` | Nothing (two characters) | Every AC | The more-than-three-character limit |
| `motion sensor hallway` | Motion Sensor · Hallway | Same | All three combined |

If a row fails in Home Screen Spotlight but passes in the app, the word is probably missing from `title` or `displayName`. A DEBUG screen that runs `CSSearchQuery` against `title`, `displayName` and `keywords` separately tells you whether the index can match the word or only the system declines to show it.

### Lifecycle checks

- [ ] First launch after install indexes every device; count them with a DEBUG query such as `displayName == "*"`.
- [ ] A second launch with no changes writes nothing (log the diff counts).
- [ ] Renaming a device: the new name is found and the old one is not.
- [ ] Renaming a room updates every device in it.
- [ ] Moving a device to another room changes its room match.
- [ ] Deleting a device removes it; tapping an old result shows the stale message.
- [ ] Leaving a home removes all of its devices.
- [ ] Signing out leaves no results; signing back in triggers a full rebuild.
- [ ] Switching the phone language relabels the types.
- [ ] Bumping `schemaVersion` triggers one full rebuild.
- [ ] A reindex request through `mdutil` rebuilds the index with the app closed.
- [ ] Tapping a result opens the device from a cold launch and from the background.
- [ ] A 500-device home: measure rebuild time and peak memory off the main thread.

## Pitfalls and platform limits

Most Spotlight bugs in this design come from four things: words outside `title` and `displayName`, missing expiry dates, a dropped delegate, and indexing state that changes by the second.

| Pitfall | Symptom | Fix |
| --- | --- | --- |
| Relying on `keywords` or `textContent` for Home Screen search | Rooms, types or synonyms never match on iOS 17 and later | Put them in `title`; keep the other fields for in-app search ([PR write-up](https://github.com/Considus/Catchlight-iOS/pull/141)) |
| Very short queries | "AC" or "TV" shows nothing | Results need more than three typed characters ([forum](https://developer.apple.com/forums/thread/818717)); long labels in `title`, short ones work in-app |
| No `expirationDate` | Devices vanish after about a month | Set a one-year expiry; the 30-day full refresh renews it ([forum](https://developer.apple.com/forums/thread/116086)) |
| Default index | No batches or data protection | Named index from Step 2 |
| Delegate held weakly | Rebuild requests never answered | Keep a strong reference; always call the acknowledgement handler |
| Two writers at once | Undefined behaviour or a failed batch | One actor per process; the expected client state rejects conflicting batches |
| Client state over 250 bytes | Batch fails | Binary plist and a truncated hash, guarded by a `precondition` |
| Indexing optimistic edits | A rejected rename appears in search | Sync from server-confirmed state only |
| Indexing on/off or temperature | Stale results and constant writes | Never index live state |
| Custom `attributeSet` on an `IndexedEntity` | Items disappear | Extend `defaultAttributeSet` ([forum](https://developer.apple.com/forums/thread/768274)) |
| Broad queries | Only a few devices show for "light" | Enable Search in App and continue in your own search |
| `.complete` protection | Background syncs fail while locked | `.completeUntilFirstUserAuthentication` unless names are sensitive |
| "Nothing shows at all" while testing | Index is fine | Check Settings › Siri › your app, where Show Content in Search must stay on |

Privacy note: device and room names appear to anyone using the unlocked phone. Offer a "Show devices in Spotlight" setting that calls `removeEverything()` when turned off, and never put lock, alarm or presence state in any field.

## Sources

Pages read in full:

- [Adding your app's content to Spotlight indexes](https://developer.apple.com/documentation/corespotlight/adding-your-app-s-content-to-spotlight-indexes.md) (Apple)
- [Searching for information in your app](https://developer.apple.com/documentation/corespotlight/searching-for-information-in-your-app.md) (Apple)
- [CSSearchableIndex](https://developer.apple.com/documentation/corespotlight/cssearchableindex.md) and [CSSearchableItemAttributeSet](https://developer.apple.com/tutorials/data/documentation/corespotlight/cssearchableitemattributeset.md) (Apple)
- [Making app entities available in Spotlight](https://developer.apple.com/documentation/appintents/making-app-entities-available-in-spotlight.md) (Apple)
- [WWDC24 10131: Support semantic search with Core Spotlight](https://developer.apple.com/videos/play/wwdc2024/10131/) (Apple)
- [Catchlight PR #141: measured Spotlight field matching](https://github.com/Considus/Catchlight-iOS/pull/141)

Also cited from search excerpts: forum threads [781872](https://developer.apple.com/forums/thread/781872), [818717](https://developer.apple.com/forums/thread/818717), [116086](https://developer.apple.com/forums/thread/116086) and [768274](https://developer.apple.com/forums/thread/768274); [Kodeco: Core Spotlight with Core Data](https://www.kodeco.com/26871651-set-up-core-spotlight-with-core-data-getting-started/page/2); [CSQueryContinuationActionType](https://developer.apple.com/documentation/corespotlight/csquerycontinuationactiontype.md); [App schema domains](https://developer.apple.com/tutorials/data/documentation/appintents/app-schema-domains.md).
