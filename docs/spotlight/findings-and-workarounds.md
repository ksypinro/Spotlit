# DeviceSearch Spotlight findings and workaround

**Date:** 15 December 2026  
**Tested:** iOS 27.0, iPhone 17 Pro simulator

## Findings

DeviceSearch needs Spotlight to find a device by its device name, room name, or device type, while showing only the device name on an individual device result.

In our iOS 27 simulator checks, Home Screen Spotlight found individual devices by the words in `CSSearchableItemAttributeSet.displayName`. It did not reliably find an item using room or type words placed only in `title`, `keywords`, `alternateNames`, or `contentDescription`. Those fields can still describe an item or appear in a result, but their presence did not make those words reliably searchable in our checks.

This matches reports from developers on Apple’s forums across multiple iOS releases. An Apple Developer Technical Support engineer said Apple’s engineering team needed to investigate one report and later said it had been routed to the appropriate team. Apple has not publicly confirmed the cause, stated that the behavior is intentional, or documented a fix. Treat this as observed system behavior rather than a confirmed iOS bug. [Apple Developer Forums, thread 781872](https://developer.apple.com/forums/thread/781872), [thread 734996](https://developer.apple.com/forums/thread/734996)

Apple documents attributes such as `displayName`, `title`, and `keywords`, but does not promise which attributes Home Screen Spotlight will use to match a query. [Apple’s Core Spotlight indexing guide](https://developer.apple.com/documentation/corespotlight/adding-your-app-s-content-to-spotlight-indexes), [CSSearchableItemAttributeSet](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset)

## Workaround used in DeviceSearch

Index separate Spotlight entries for devices, rooms, and device types. Put each entry’s searchable name in its `displayName`.

- A device entry displays its device name, such as **Sonos Meadow**. Tapping it opens and highlights that device in the app.
- A room entry displays the room name and a result description such as **Room · 19 devices**. Tapping it opens the app with that room’s devices filtered.
- A device type entry displays the type name and a description such as **Device type · 51 devices**. Tapping it opens the app with matching devices filtered.

The app indexes the 500 device entries, 20 room entries, and 10 type entries separately. Stable room and type IDs route taps even when labels overlap or change. The index version was updated so the new entries are written when the app next runs.

## Simulator verification

On an iPhone 17 Pro simulator running iOS 27.0, I checked Home Screen Spotlight searches for **Sonos Meadow**, **Rooftop Garden**, **Television**, and **Smart Plug**. The first returned the device entry. The room and type searches returned their group entries, and tapping those opened the corresponding filtered list. A separate 500-device-list check confirmed that tapping a device result centers and briefly highlights its row.

Screenshots from the test are available for the [device result](images/device-name.png), [room result](images/rooftop-garden.png), [type result](images/television.png), and [filtered device list](images/television-list.png).

## Trade-offs and limits

- Finding a room or type takes one extra tap to open the filtered list.
- Spotlight controls how it ranks and presents app results. Results can vary with indexing state and system behavior.
- Verification was performed in the simulator. The workaround has not yet been checked on a physical iPhone.
- Launch the updated app once after installing it so it can refresh the Spotlight index.

## Other options considered

Putting the room and type into each device’s `displayName` made those words searchable in the earlier simulator checks, but also made every device result display the extra text. Keeping the device name alone in `displayName` and placing room and type only in other attributes preserved the clean label, but room-only and type-only searches did not reliably return the device entries. The separate group entries address both requirements while retaining a one-tap path from a group to its devices.

App Intents entities, `NSUserActivity` keywords, and Spotlight’s “Search in App” continuation do not provide the same direct, cleanly labeled per-device and per-group Home Screen results in the tested setup. “Search in App” remains useful when Spotlight offers that continuation, but it depends on Spotlight first surfacing the app result.

## References

- [Apple Developer Forums thread 781872](https://developer.apple.com/forums/thread/781872) discusses reports of `displayName` matching while other metadata is ignored and includes Apple DTS responses.
- [Apple Developer Forums thread 734996](https://developer.apple.com/forums/thread/734996) contains reports of similar Spotlight matching behavior beginning with iOS 17.
- [Apple Core Spotlight indexing guide](https://developer.apple.com/documentation/corespotlight/adding-your-app-s-content-to-spotlight-indexes) explains how to add searchable items and their metadata to an on-device index.
- [Apple CSSearchableItemAttributeSet documentation](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset) describes the item metadata fields.
