# Contributing to Spotlit

Thanks for helping improve Spotlit. This guide explains how to report problems, propose changes and get a pull request merged.

## Reporting bugs

Open an issue and include:

- What you did, what you expected and what happened
- The search text, if the bug is about search results or highlighting
- The algorithm selected in the floating button
- Xcode version, iOS version, and simulator or device model
- Screenshots or logs, if they help

For Spotlight problems, also say whether the build was signed with a development team. Unsigned builds are never indexed.

## Suggesting features

Open an issue describing the problem the feature solves before writing code. Changes to the matching rules should update the [problem statement](docs/search/problem-statement.html) too.

## Development setup

1. Fork the repository and clone your fork.
2. Open `DeviceSearch.xcodeproj` in Xcode 27 or later.
3. In **Signing & Capabilities**, choose your own team. Do not commit your team ID or a changed bundle identifier.
4. Build and run the **DeviceSearch** scheme on an iOS 26.6 or later simulator.

## Making changes

- Create a branch from `main` with a short descriptive name, for example `fix/room-highlight` or `feature/new-algorithm`.
- Keep each pull request focused on one change.
- Follow the existing style: UIKit with programmatic layout, Swift API Design Guidelines, and doc comments on public types and methods.
- New files must be added to the Xcode project so they build.

### Search algorithms

Every algorithm implements `DeviceSearching` and must return exactly the same devices and highlight ranges as the others for any query. To add one:

1. Add a type in `DeviceSearch/Search/Algorithms/` that conforms to `DeviceSearching`.
2. Add a case to `SearchAlgorithm` with a title, a one-line summary and its factory.
3. Check its results against Brute Force on queries that use names, rooms, types, aliases, joined words (`bedroom`) and several words at once.
4. Describe its cost per keystroke in the pull request.

### Spotlight

- Change `schemaVersion` in `SpotlightIndexer` whenever the indexed items change shape, so existing installs re-index.
- Test Spotlight changes on a signed build, from the Home Screen search, and include screenshots in the pull request.

## Pull requests

Before opening a pull request:

- [ ] The project builds without new warnings.
- [ ] Search results match across all five algorithms for the queries you touched.
- [ ] Documentation in `docs/` and the README is updated if behaviour changed.

Describe what changed and why, link the related issue, and add screenshots for UI or Spotlight changes. A maintainer will review it; please respond to review comments with new commits rather than force-pushing.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
