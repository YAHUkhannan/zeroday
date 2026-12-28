# Release notes

## v1.3.13 — 2026-12-29

- GET GAME no longer waits for a desktop notification to finish. Without a
  notification service, as in Gaming Mode, that wait could leave the button stuck.
- When a missing key blocks an install or update, ZeroDay names the game once,
  checks the key list every hour and retries when the key appears. Games that
  were paused or uninstalled are left alone.
- Ticket and key servers that keep timing out or report being down are skipped
  for five minutes. A key server outage no longer marks keys as missing for the
  rest of the session.

The offline native-client checks pass on all four supported Steam builds. Run
live in Desktop Mode on build **1792618285**; the Gaming Mode button fix has only
been tested offline.

## v1.3.12 — 2026-12-29

- Added support for Steam build **1797911173**, the current Steam Deck stable
  client. The library is unchanged from v1.3.11, so existing installs that
  already work do not need this update.

Build **1797911173** passed the offline native-client checks, and every hooked
function matches build **1797451042**. It has not been run live.

## v1.3.11 — 2026-12-21

- Added support for Steam build **1797451042**, the current Steam Deck stable
  client. Six signatures no longer matched it. The replacements resolve to the
  same functions on all three supported builds.
- Fixed the license flags on added games. ZeroDay marked them as a pending gift
  instead of a permanent license.

Validated live on build **1792618285**: all 41 hooks placed, and added games and
DLC still present. Builds **1794536281** and **1797451042** passed the offline
native-client checks but have not been run live with this release. All
regression suites passed, plus the glibc-baseline check.

## v1.3.10 — 2026-12-07

- GET GAME titles now download their DLC content. ZeroDay unlocked DLC only
  inside a running game, so Steam never counted it as owned and installed only
  the base game. The Long Dark had no WINTERMUTE story mode and no Tales from
  the Far Territory. ZeroDay now marks each DLC that has downloadable files as
  owned, so Steam fetches it with the game.
- A DLC is added only when a decryption key exists for every depot it would
  download. One missing key fails the whole game update in Steam, so those DLC
  are left out and logged until a key appears.
- The AppIds blacklist or whitelist still applies to each DLC.

Expect one-time updates after installing: every GET GAME title with DLC
content downloads it once.

Validated live on build **1792618285**: all 41 hooks placed, 254 DLC added
across 38 games, and The Long Dark and Dishonored installed with their DLC
depots. Build **1794536281** passed the offline native-client checks. All
regression suites passed, plus the glibc-baseline check.

## v1.3.9 — 2026-12-07

Required on stock SteamOS. Earlier releases did not load there at all.

- Fixed ZeroDay never starting on stock SteamOS. The library required glibc
  2.44 and a recent C++ runtime, newer than SteamOS ships. When the library
  could not load, Steam started without it and gave no error. No log file was
  written, so it looked as if only GET GAME was missing. ZeroDay now bundles its
  C++ runtime and needs glibc 2.36 or newer.
- Added `tools/diagnose.sh`, a one-command report for troubleshooting a user's
  Deck. It is read-only and sends an encrypted report to the developer.

Validated on build **1792618285**: the library loaded with all 41 hooks placed,
and GET GAME attached to the store. Build **1794536281** passed the offline
native-client checks. A stock SteamOS 3.9.5 report confirmed the load failure
this release fixes. The new library has not yet run on SteamOS itself. All
regression suites passed, plus a new check of the library's glibc requirement.

## v1.3.8 — 2026-12-07

Required for GET GAME on a stock or factory-reset Steam Deck.

- Fixed GET GAME and the library Remove/Remuvo entries never appearing unless
  something else, such as Decky Loader, had already turned on Steam's store
  debugger. Steam only opens it when `.cef-enable-remote-debugging` exists in
  its folder. ZeroDay now creates that file when Steam starts, before Steam
  launches its web helper. The earlier approach added a debugger flag when the
  web helper was launched, but Steam starts it in a way ZeroDay cannot see.

Validated on build **1792618285** by deleting the file and restarting Steam:
ZeroDay recreated it before the web helper started, all 41 hooks were placed,
and GET GAME appeared on a Gaming Mode store page. Build **1794536281** reads
the same file and passed the offline native-client checks, but has not been
run live. All regression suites passed.

## v1.3.7 — 2026-12-07

Recommended for everyone. Required for Steam Decks on Valve's current client.

- Added support for Steam build **1794536281**, the current Steam Deck stable
  client. The installer previously refused it as unsupported. That build moves
  fields in Steam's internal network packet, so ZeroDay's replies no longer
  depend on per-build offsets there. Decks already on build 1792618285 are not
  updated.
- Fixed download-code lookups failing with `curl 10`, which stopped games from
  downloading with `Failed to get manifest request code`. After Steam opened an
  outside program, such as the file manager, it could collect ZeroDay's helper
  process before ZeroDay read its result. Helpers now run where Steam cannot
  collect them.
- GET GAME now appears on store pages in Gaming Mode, above Purchase Options.
  The D-pad cannot select it; use the touchscreen or trackpad.

Steam signatures, interface bindings, packet layout and 25 hook install/remove
checks passed offline against both builds. Live use is validated on build
**1792618285** only, with all 41 hooks placed and downloads resuming after the
lookup fix. Build 1794536281 has not been run live. Upstream changes up to
2026-12-02 were reviewed; their x86-64 signatures already match ZeroDay's. The
upstream changes not taken were the start-up move into `CreateInterface`, the
ticket cache format change, the removal of `library-inject`, and the new
CD-key hook. The 32-bit achievement-upgrade suite was not run.

## v1.3.6 — 2026-11-10

Recommended for everyone on v1.3.5.

- Fixed v1.3.5 removing DLC and linked-content depots from added games. The
  retail filter now judges only depots that Steam lists as the game's own, so
  DLC depots, depots borrowed from another app, and `AdditionalDepots` entries
  are left alone. Internal debug and development depots are still excluded.
- Fixed DLC depot manifests failing with `Access Denied` for added games, which
  left affected titles stuck on `Update Required`.
- The depot filter now prepares once per depot list instead of once per depot,
  re-reads a Steam cache file only when that file changed, and parses about
  three times faster.
- Repeated log lines on the depot-list path are written only when the result
  changes.

Validated against Steam build **1792618285** with all 41 hooks placed. Across a
129-game library no installed depot is excluded, and the nine known debug depots
remain filtered. A previously stuck DLC update check completed, and the GET GAME
button was confirmed on a live store page. Package-0, GET GAME, ownership,
manifest, retail-depot, native-client, subscription, helper, cloud, and
installer regressions passed. The 32-bit achievement-upgrade suite was not run.

## v1.3.5 — 2026-11-09

- Fixed `Content Encrypted` and `Missing decryption key` failures when installing
  or updating games added through `AdditionalPackageApps`.
- Steam's local retail package data now excludes internal debug and development
  depots while preserving shared Steamworks dependencies.
- Explicit `InjectedDepots` remain available, and games without reliable local
  package data continue unchanged rather than risking an incomplete install.

Validated against Steam build **1792618285** with all 41 hooks placed. Previously
failing updates for Slay the Princess, PATAPON 1+2 REPLAY, and Trails in the Sky
SC completed successfully, and Slay the Princess launched through Steam after
updating. Package-0, GET GAME, ownership, manifest, native-client, subscription,
achievement, helper, installer, and installer-UI regressions passed.

## v1.3.4 — 2026-11-09

- Fresh configurations now use `DisableUpdates: no`, allowing Steam to update
  `AdditionalPackageApps` normally.
- Clarified that `DisableUpdates: yes` intentionally blocks updates for added apps.
- Added an installer regression check for the update-enabled default.

Existing configurations remain user-controlled and are not overwritten by the
installer. If an existing config contains `DisableUpdates: yes`, change it to
`DisableUpdates: no` to enable updates.

## v1.3.3 — 2026-11-09

- GET GAME performs one name-only store lookup and no longer discovers unused package IDs.
- REMOVE GAME no longer requires a network lookup.
- Config reloads refresh package apps, depots and licenses only when those sections change.
- Package-0 app merging is deterministic and uses linear duplicate detection.
- Large app/depot lists are logged as summaries instead of one line per entry.
- Corrected legacy `AdditionalPackages` change detection.

Validated against Steam build **1792618285** with all 41 hooks placed. An
unchanged live config reload caused no license rebuild or package rewrite. The
package-0, GET GAME, ownership, manifest, native-client, update/launch,
subscription, achievement and helper regression suites passed.

## v1.3.2 — 2026-11-08

- GET GAME now adds titles through Steam package 0 instead of injecting store-package licenses.
- Added `AdditionalPackageApps` for Steam library, download, update and launch integration.
- Genuine family-shared ownership is preserved instead of being replaced by added-app ownership.
- Existing ticket, depot-key, manifest, achievement and store-menu systems remain in place.

Validated against Steam build **1792618285** with all 41 hooks placed. Package-0,
ownership, manifest, native client, update/launch binding, subscription and
achievement regressions passed.

## v1.3.1 — 2026-11-02

- Fixed helper hangs and output capture issues.
- Improved file watching and plugin reload recovery.
- Fixed numeric parsing and logging issues.

Update using the release installer. Existing settings are preserved.
