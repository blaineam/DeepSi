# Looks and packs

What DeepSi gives away, what it sells, and what has to happen on the Mac before it goes on sale.

## Free and paid

| | Before (1.3.3, on sale) | With looks and packs |
| --- | --- | --- |
| Live depth view, depth photos, gallery | free | free |
| Blue, Green, Red | free | free |
| Nine more themes | free | DeepSi Pro |
| Depth video | free | DeepSi Pro |
| Shortcuts: Make Video, Set Setting | free | DeepSi Pro |
| Shortcuts: Get Latest Captures, Get Setting | free | free |
| Heat, dual tone, own colors | not there | one pack each |

Anyone whose first install was a build below `ProAccess.firstPaidBuild` (20) keeps DeepSi Pro at no cost. They do not get the
three packs, which are new. The packs never depend on Pro, and Pro never depends on a pack.

## Products (App Store Connect, non-consumable, no Family Sharing change)

| Product ID | Price | Display name | Description |
| --- | --- | --- | --- |
| `com.blainemiller.Deepsi.pro` | $3.99 | DeepSi Pro | Depth video and nine more color themes. |
| `com.blainemiller.Deepsi.pack.heat` | $1.99 | Heat Vision | Eight thermal scope looks for depth. |
| `com.blainemiller.Deepsi.pack.duo` | $1.99 | Dual Tone | Eight two-color looks, and mix your own. |
| `com.blainemiller.Deepsi.pack.tint` | $1.99 | Custom Tints | Pick any color you want and keep it. |
| `com.blainemiller.Deepsi.suite.ultimate.lifetime` | $499.99 | Ultimate Lifetime | Sold from 1.4.1 on, on its own screen (`UltimateView.swift`). |

Submit Ultimate Lifetime together with 1.4.1 or later, never before: 1.4.0 has no screen that sells it. Its review screenshot is
`screenshots/review/iphone-6.9-ultimate.png`.

Review screenshot for the first four: `screenshots/review/iphone-6.9-store.png` (the capture script writes it).

Heat looks color distance, not temperature. The app, the store text and the review notes all say so, because a "thermal"
claim the hardware can't meet is a rejection.

## On the Mac, in order

1. **Build number.** Every free build that ever shipped or will ship (1.3.4 included) must be below 20, and the first paid
   build must be 20 or higher. If a free build reaches 20, raise `firstPaidBuild`. The project is set
   to 1.4.0 (20); Xcode Cloud numbers its own builds, so check that its next number is 20 or higher too.
2. **Tests.** `./run_tests.sh`, then `node ../../_shared/soren/soren.mjs run Deepsi unit`, `ui`, `ui-ipad`, `l10n` and
   `coverage`. None of the looks, store or gallery code has been compiled by Xcode yet; it was type checked against stand-ins.
3. **On a real iPhone with LiDAR.** Try a locked look, press the shutter while trying it, mix a tint and a dual tone, record,
   open the gallery. Also check whether the live view looks squeezed from side to side: `DepthView` stretches the 240x320 map to
   fill the screen, while previews and store pictures crop it.
4. **Screenshots.** `./Tools/capture_screenshots.sh`, then `MONKR_DIR=<Monkr checkout> node Tools/frame_store_shots.mjs`.
   Look at every framed picture, then upload with
   `node ../../_shared/screenshots/asc-screenshots.mjs --images screenshots/<device>/<locale>/framed --display-type <type> --locale <locale>`
   where type is `APP_IPHONE_65` or `APP_IPAD_PRO_3GEN_129`.
5. **Products.** Create the four above with the review screenshot and the 9 languages, and attach them to the version: first
   purchases must go in together with an app version.
6. **TestFlight.** TestFlight reports the original version as "1.0", which never counts as an earlier install, so testers see
   the locked app. Purchases there are free.
7. **Store text.** `rocket meta Deepsi` after the version exists. The descriptions already say what is free and what is not.

## Miller Suite

Members get Pro and all three packs (`SuiteMembership.swift`). DeepSi sells one Suite product itself, Ultimate Lifetime, and hands
the purchase to the other apps through the shared keychain group. The Suite's subscriptions are not sold in DeepSi.

## Where things are

- `Deepsi/Looks/ColorRamp.swift`: colors are mixed in Oklab so blends stay clean instead of passing through brown or grey.
- `Deepsi/Looks/DepthLook.swift`: every look, which unlock it belongs to, and the swipe order.
- `Deepsi/Looks/LookSession.swift`: the current look and the one being tried.
- `Deepsi/Utilities/ProStore.swift`: what is owned, prices, buying and restoring.
- `Tools/LidarSim`: the simulated scans. Nobody was scanned for them.
