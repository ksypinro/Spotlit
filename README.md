# Spotlit

**Find any smart-home device as you type, inside the app and from iOS Spotlight.**

Spotlit is a UIKit iOS app that lists 500 smart-home devices and searches them by device name, room and type on every keystroke. Matches are highlighted in each row. Five interchangeable search algorithms run behind the same protocol, and a floating button switches between them live. The app also indexes devices, rooms and device types in Core Spotlight, so they can be found from the Home Screen.

<p align="center">
  <img src="docs/spotlight/images/television-list.png" width="260" alt="Device list filtered by the type Television">
  <img src="docs/spotlight/images/rooftop-garden.png" width="260" alt="Home Screen Spotlight showing the Rooftop Garden room">
</p>

## Features

- **Search by name, room and type, in any combination.** `garden sonos` finds the Sonos Move in the Rooftop Garden; `tv bedroom` finds the televisions in bedrooms.
- **Word-start matching.** A query word must start a word, and may run on into the next ones: `bedroom` matches "Master Bed Room", but `ing` never matches "Living".
- **Type aliases.** `tv` finds televisions, `aircon` finds air conditioners.
- **Highlighting.** Every result reports the matched ranges in its name, room and type, and the cell highlights them.
- **Five algorithms, one protocol.** Pick one from the floating button; results stay identical, only the work per keystroke changes.
- **Spotlight.** Devices, rooms and device types appear in Home Screen Spotlight. Tapping a device opens it in the list; tapping a room or type opens the filtered list. "Search in App" continues the query inside the app.
- **Local SQLite database** seeded with 500 devices, 20 rooms and 10 device types.

## Search algorithms

| Algorithm | Idea | Character checks per keystroke (500 devices) |
| --- | --- | --- |
| Brute Force | Normalizes every text on every keystroke | 42,395 |
| Precomputed Index | Builds an index string once, then scans all devices | 3,339 |
| Incremental | Re-checks only the devices that matched the previous keystroke | 318 |
| Suffix Array | Binary search over sorted word starts | 240 |
| Suffix Array Cursor | Narrows the suffix-array block one character at a time | 104 |

Figures come from the [editorial](docs/search/editorial.html), measured on a generated 500-device home over a 51-keystroke typing session. The full matching rules are in the [problem statement](docs/search/problem-statement.html).

## Requirements

- Xcode 27 or later
- iOS 26.6 or later (simulator or device)

## Getting started

```bash
git clone https://github.com/ksypinro/Spotlit.git
```

```bash
open Spotlit/DeviceSearch.xcodeproj
```

Choose the **DeviceSearch** scheme and an iPhone simulator, then press **Run**.

### Spotlight needs a signed build

Core Spotlight silently ignores items from unsigned builds (for example, builds made with `CODE_SIGNING_ALLOWED=NO`). In **Signing & Capabilities**, select your own development team; the bundle identifier is `com.example.DeviceSearch`, so change it if your team requires a unique one. Launch the app once to index, then pull down on the Home Screen and search for a device, room or type.

## Project structure

```
DeviceSearch/
├── Controllers/     Device list screen, search bar and algorithm picker
├── Database/        SQLite manager and seed data (500 devices, 20 rooms, 10 types)
├── Model/           Device, Room and DeviceType
├── Search/          DeviceSearching protocol, shared text rules and indexes
│   └── Algorithms/  The five search implementations
├── Spotlight/       Core Spotlight indexer, routing for Spotlight taps
└── Views/           Device cell with match highlighting
docs/
├── search/          Problem statement and editorial (interactive HTML)
└── spotlight/       Implementation guide, findings and research report
```

## Documentation

- [Problem statement](docs/search/problem-statement.html): the search rules and constraints
- [Editorial](docs/search/editorial.html): the five algorithms explained, with interactive demos and complexity analysis
- [Spotlight implementation guide](docs/spotlight/implementation-guide.md)
- [Spotlight findings and workarounds](docs/spotlight/findings-and-workarounds.md): why rooms and types are indexed as their own Spotlight entries
- [Core Spotlight only matches displayName on iOS 17 and later](docs/spotlight/displayname-only-matching-report.md): our reproduction plus developer reports and Apple forum threads

Download the HTML files and open them in a browser; GitHub shows their source rather than rendering them.

## A note on Spotlight matching

Since iOS 17, Home Screen Spotlight matches app items only on `displayName`. Words placed only in `keywords`, `alternateNames`, `contentDescription` or `textContent` are stored but not searched. Spotlit therefore gives each room and device type its own Spotlight entry, whose `displayName` is the room or type name. The [research report](docs/spotlight/displayname-only-matching-report.md) collects the evidence.

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening an issue or pull request.

## License

Spotlit is released under the [MIT License](LICENSE).
