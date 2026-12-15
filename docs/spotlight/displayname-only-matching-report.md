# Core Spotlight only matches displayName on iOS 17 and later

Dec 15, 2026 · @Ksypinro

Since iOS 17, Home Screen Spotlight matches third-party app content only on `displayName` (and in some reports `title`). `keywords`, `alternateNames`, `contentDescription` and `textContent` are stored, and some are even shown in results, but searching for their words finds nothing.

We reproduced this in DeviceSearch on iOS 27: a room or type that appears only outside `displayName` returns 0 results. At least eight Apple Developer Forums threads report the same problem from August 2023 to October 2026, with nine Feedback Assistant reports cited. Several say it worked on iOS 16.

The evidence strongly suggests an iOS-side regression, not an app bug. An Apple DTS engineer said engineering needed to investigate and routed the report. Apple has not publicly confirmed a bug, documented the change, or shipped a fix.

## Our reproduction

In the DeviceSearch app on the iOS 27 simulator, Home Screen Spotlight matched only the words in `displayName`. Every other field was indexed successfully, and several were shown in results, but none made an item match.

**Setup.** 500 smart-home devices indexed with Core Spotlight in a named index (`CSSearchableIndex(name: "Devices")`), content type `.item`, on an iPhone 17 Pro simulator running iOS 27, signed build. Indexing reported success for all 500 items (`add-update-items:500 success`).

**Item layout tested** (example device Sonos Move, room Rooftop Garden, type Speaker):

| Field | Value | Shown in the result | Matched a query |
| --- | --- | --- | --- |
| `displayName` | Sonos Move | Yes, bold first line | Yes |
| `title` | Sonos Move · Rooftop Garden · Speaker | No | No |
| `contentDescription` | Sonos Move · Rooftop Garden · Speaker | Yes, second line | No |
| `alternateNames` | Rooftop Garden, Speaker, Sonos Move · Rooftop Garden · Speaker | First entry only, grey third line | No |
| `keywords` | room, type and name words | No | No |

**Queries and results.** Spotlight's own log (`L1 complete`) gives the number of DeviceSearch items returned for each query.

| Query | Words it needs | With room and type in `displayName` (earlier test) | With name-only `displayName`: DeviceSearch items returned |
| --- | --- | --- | --- |
| sonos | name | Found | 5 |
| thermostat | type | 3 thermostats | 1 (only Eco Thermostat, whose name contains the word) |
| Rooftop Garden | room | The room's devices | 0 |
| garden sonos | room + name | Sonos Move | 0 |

The words "Rooftop Garden" and "Speaker" were visible on screen under the result, in `contentDescription` and `alternateNames`, yet a search for them returned nothing.

**Earlier probes in the same project** gave the same result:

- Default index and named index: no difference in matching.
- Content types `.item` and `.content`: no difference.
- Unique nonsense tokens placed only in `title`, `contentDescription`, `keywords`, `textContent`, `alternateNames` or `containerTitle` never matched; the same token in `displayName` matched at once.
- App Intents `IndexedEntity` (`indexAppEntities`) behaved the same: name-only matching.
- When `displayName` held "Name · Room · Type", every query above returned the expected devices, so the index, signing and the device data are all working.

## What Apple's documentation says

Apple's documentation never says which attributes system Spotlight matches against, so nothing in it tells developers that only `displayName` is searched.

| Attribute | Apple's description | Says it is searched by Spotlight? |
| --- | --- | --- |
| [`displayName`](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/displayname) | The item's name, suitable to display in the user interface | No |
| [`title`](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/title) | The title of the item, such as a document title or email subject | No |
| [`alternateNames`](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/alternatenames) | Localized strings that are alternate display names for the item | No |
| [`keywords`](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/keywords) | Keywords associated with the item, such as work or birthday | No |
| [`contentDescription`](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/contentdescription) | A description of the item's content | No |

The [class overview](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset) tells developers to fill in as much information as possible, and says a search can match items whose attributes match specific values. Apple's guide [Adding your app's content to Spotlight indexes](https://developer.apple.com/documentation/corespotlight/adding-your-app-s-content-to-spotlight-indexes) likewise shows keywords and descriptions being set. A developer following this guidance would expect `keywords`, `alternateNames` and `contentDescription` to help users find items. On iOS 17 and later they do not.

## Reports from other developers

At least eight Apple Developer Forums threads, from August 2023 to October 2026, report the same behaviour, and developers cite nine Feedback Assistant reports. Three threads say the same code worked on iOS 16 or earlier.

| Thread (opened) | iOS | What the developers report | Apple's response and bug reports |
| --- | --- | --- | --- |
| [818717: Spotlight only shows app-indexed keywords after 4+ characters — intended behavior or bug?](https://developer.apple.com/forums/thread/818717) (Mar 2026) | 17.x, 18.x | `keywords` show up only after more than three characters are typed; worked with fewer before iOS 17 | No reply; 618 views |
| [788966: Core Spotlight searching only for title](https://developer.apple.com/forums/thread/788966) (Jun 2025) | Not stated | Items found only through the title; never through `contentDescription` or `textContent` | No reply |
| [781872: Problems encountered during the development of Core Spotlight](https://developer.apple.com/forums/thread/781872) (Apr 2025) | 16 worked; 17 and 18 broken | Only `displayName` matches; `keywords` never match; four consecutive characters needed | Apple DTS engineer: engineering teams need to investigate; later said the bug was routed to the right team. FB17330079, FB17408320 |
| [782218: Core Spotlight requires four consecutive characters; only title or displayName can be indexed](https://developer.apple.com/forums/thread/782218) (Apr 2025) | 16 worked; 17 and 18 broken | Only `title` and `displayName` match; `keywords` do not. A reply in Oct 2026 says it still happens | No Apple reply |
| [776611: AppIntents + CSSearchableItemAttributeSet: only displayName indexed?](https://developer.apple.com/forums/thread/776611) (Mar 2025) | 18, 18.4, 26 | `textContent` not found by Spotlight, with App Intents entities or plain `indexSearchableItems`. Still broken on 18.4 (Apr 2025) and 26 (Oct 2025) | Apple DTS engineer suggested a content type, then asked for a bug report. FB16995719. The content type change did not help |
| [778102: Spotlight search by keywords set up in NSUserActivity doesn't work](https://developer.apple.com/forums/thread/778102) (Mar 2025) | Earlier versions worked; 18 broken | `NSUserActivity` keywords no longer match; putting each keyword in `displayName` works but shows duplicates | Apple DTS engineer said `displayName` is not meant for that and suggested `kMDItemKeywords` in Info.plist (app-level keywords, not per item). FB17023996 |
| [737150: iOS 17 Xcode 15 Core Spotlight doesn't work](https://developer.apple.com/forums/thread/737150) (Sep 2023) | 17 | Items with `title`, `displayName`, `contentDescription` and `keywords` set still not found; a Sep 2024 reply says search fails on iOS 17 and later | No Apple reply |
| [734996: iOS Spotlight indexing seems to be broken on iOS 17?](https://developer.apple.com/forums/thread/734996) (Aug 2023) | 17, 17.1 | Only `displayName` is searchable; `keywords`, `alternateNames` and several other attributes are not. Items with only `title` set disappeared from Spotlight | No Apple reply; 16 replies, 8,000 views, 13 participants. FB12555541, FB13205932, FB13262028, FB13265642, 16260629 (Jan 2025). Accepted workaround: set `displayName` = `title` |

An older article, [Showcasing Core Data in Applications with Spotlight](https://fatbobman.com/en/posts/spotlight/) (fatbobman, Sep 2021), already noted that Spotlight's fuzzy matching works only on `displayName`, not `contentDescription`. Since iOS 17 the restriction covers exact word matches as well.

## Why this points to iOS, not our code

The evidence places the fault in how iOS Spotlight matches app content, not in how apps index it.

1. **The data reaches Spotlight.** Spotlight displays `contentDescription` and the first `alternateNames` entry under our results, so it has stored those words. It still does not match a query against them.
2. **Moving the same words into `displayName` makes them match at once.** Nothing else changes: same index, same signing, same items. Indexing works; only the fields Spotlight searches are limited.
3. **It is a change in behaviour, not a setup mistake.** Developers in [781872](https://developer.apple.com/forums/thread/781872), [782218](https://developer.apple.com/forums/thread/782218) and [778102](https://developer.apple.com/forums/thread/778102) say the same code matched on iOS 16 or earlier. The change came with iOS 17, and Apple published no documentation or release note announcing it.
4. **Many unrelated apps hit it through three different APIs**: `CSSearchableItem`, App Intents `IndexedEntity` and `NSUserActivity`. A shared cause in the system is far more likely than the same mistake in every app.
5. **Apple's own engineers treat it as something to investigate.** In [781872](https://developer.apple.com/forums/thread/781872) an Apple DTS engineer said engineering teams need to investigate and later that the report was routed to the right team. In [776611](https://developer.apple.com/forums/thread/776611) DTS asked for a bug report with a sample project.
6. **It has lasted for more than three years**: reported on iOS 17 (Aug 2023), 18.4 (Apr 2025) and 26 (Oct 2025), still reported in Oct 2026, and reproduced by us on iOS 27.

## What is not confirmed

Apple has not publicly called this a bug, and it has not said it is intended. The case above rests on developer reports, DTS replies and our tests.

- **No public Apple statement or fix.** None of the forum threads has an Apple answer that names the cause, and no release note mentions it. The nine Feedback Assistant reports are not public, so their status is unknown.
- **It could be a deliberate ranking change.** Apple may have narrowed matching on purpose, for relevance or speed. [818717](https://developer.apple.com/forums/thread/818717) asks exactly this about the four-character rule, with no answer. In [778102](https://developer.apple.com/forums/thread/778102), DTS pointed to app-level `kMDItemKeywords` instead of per-item keywords, which may hint at intended use.
- **Our test ran on the simulator.** We tested on an iOS 27 simulator, not a physical iPhone. The forum reports describe the same behaviour on real apps, so a device is unlikely to differ, but we have not checked one.

## Workarounds and recommendation for DeviceSearch

Putting the room and type in `displayName` is the only option that makes room and type searches work today without extra signing requirements. We recommend it, plus a Feedback Assistant report.

| Option | Room and type searchable from the Home Screen? | Cost | Tested |
| --- | --- | --- | --- |
| `displayName` = "Sonos Move · Rooftop Garden · Speaker" | Yes | Longer name in results | Yes, all four queries pass |
| `displayName` = "Sonos Move"; room and type in `contentDescription` and `alternateNames` | No | None; cleanest look | Yes, room and type queries return 0 |
| App Shortcut with an `AppEnum` parameter (one case per room or type) | Yes, through the hidden subtitle | Needs a team-signed build; finds rooms and types, not single devices | Yes, with a team-signed copy |
| "Search in App" link, handled by the app's own search | Only after a tap, and only when Spotlight already shows a DeviceSearch result | None; already built | Yes |

Next steps:

- [ ] Set `displayName` to "Name · Room · Type" and keep a short "Room · Type" `contentDescription` as the subtitle
- [ ] File a Feedback Assistant report with a small sample project, citing FB12555541, FB17330079 and FB16995719
- [ ] Re-test the name-only layout on each new iOS release and switch back if other fields start matching

## References

All pages below were opened and read for this report.

**Apple documentation**

- [CSSearchableItemAttributeSet](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset)
- [displayName](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/displayname)
- [title](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/title)
- [alternateNames](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/alternatenames)
- [keywords](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/keywords)
- [contentDescription](https://developer.apple.com/documentation/corespotlight/cssearchableitemattributeset/contentdescription)
- [Adding your app's content to Spotlight indexes](https://developer.apple.com/documentation/corespotlight/adding-your-app-s-content-to-spotlight-indexes)

**Apple Developer Forums threads**

- [818717: iOS 17+: Spotlight only shows app-indexed keywords after 4+ characters — intended behavior or bug?](https://developer.apple.com/forums/thread/818717)
- [788966: Core Spotlight searching only for title](https://developer.apple.com/forums/thread/788966)
- [781872: There were problems encountered during the development of Core Spotlight](https://developer.apple.com/forums/thread/781872)
- [782218: In Core Spotlight, it requires four consecutive characters to index the content; only through title or displayName can the content be indexed](https://developer.apple.com/forums/thread/782218)
- [776611: AppIntents + CSSearchableItemAttributeSet: only displayName indexed?](https://developer.apple.com/forums/thread/776611)
- [778102: Spotlight search by keywords setuped in NSUserActivity doesn't work](https://developer.apple.com/forums/thread/778102)
- [737150: ios17 Xcode15 Core Spotlight doesn't work](https://developer.apple.com/forums/thread/737150)
- [734996: iOS Spotlight indexing seems to be broken on iOS 17?](https://developer.apple.com/forums/thread/734996) ([page 2](https://developer.apple.com/forums/thread/734996?page=2))

**Articles**

- [Showcasing Core Data in Applications with Spotlight](https://fatbobman.com/en/posts/spotlight/) (fatbobman, Sep 2021)

**Also checked, not used as evidence**

- [What's new in CoreSpotlight — iOS & macOS 27 SDK](https://miniswift.run/whats-new/corespotlight/): lists new in-app search APIs and no change to Home Screen matching
- [767355: Is semantic search working with CSUserQuery?](https://developer.apple.com/forums/thread/767355): about in-app semantic search on macOS 15.1, not Home Screen Spotlight

**Feedback Assistant reports cited in the threads:** FB12555541, FB13205932, FB13262028, FB13265642, 16260629, FB16995719, FB17023996, FB17330079, FB17408320.
