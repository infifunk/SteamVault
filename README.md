# SteamVault

<p align="center">
  <strong>An iOS-native Steam library content downloader.</strong><br>
  Browse your Steam library, select supported DLC, and download Steam-authorized game files directly to your iPhone or iPad.
</p>

<p align="center">
  <a href="https://github.com/infifunk/SteamVault/releases/latest">Latest Release</a> ·
  <a href="https://infifunk.github.io/SteamVault/">Website</a> ·
  <a href="https://github.com/infifunk/SteamVault/issues">Report an Issue</a>
</p>

> **SteamVault downloads game files. It does not run PC games, emulate Windows, or use JIT.** Downloaded files are stored on your iOS device for access through the Files app or export.

## Current release

**Version:** 0.2.14

- [Download SteamVault 0.2.14 IPA](https://github.com/infifunk/SteamVault/releases/download/v0.2.14/SteamVault-0.2.14.ipa)
- [View release notes](https://github.com/infifunk/SteamVault/releases/tag/v0.2.14)
- [View all releases](https://github.com/infifunk/SteamVault/releases)

The published IPA is **unsigned**. Sign it with a compatible signing method before installing it on a device. The GitHub Actions workflow also creates a temporary build artifact; the public release asset above is the recommended download.

## Features

### Steam account and library
- Sign in using Steam QR authentication or account/password authentication.
- Supports Steam Guard during sign-in.
- Passwords are submitted to Steam and are not saved by SteamVault.
- Steam access and refresh tokens are stored in the iOS Keychain.
- Displays the signed-in Steam profile avatar in the account screen and account button.
- Retrieves the signed-in account's Steam licenses, owned packages, and app metadata.
- Shows the playable apps returned by the account's Steam licenses rather than using a hardcoded game list.

### Game and DLC downloads
- Browse game details and owned DLC.
- Enable or disable supported owned DLC for an individual game.
- Plans depot downloads using Steam app, DLC, depot, manifest, license, and depot-key information.
- Downloads depot content with chunk handling, decryption/decompression, integrity checks, retries, and resumable chunk journals.
- Shows download progress, transferred size, speed, current file, and estimated remaining time.
- Pause and resume downloads, and retry a failed download.
- Saves downloaded files under **On My iPhone/iPad → SteamVault → Downloads**.

### DLC behavior
Steam does not always publish DLC as a separate file payload:

- When a game depot is tagged for a DLC App ID, the DLC selection controls whether that depot is included.
- Some DLC only unlocks content already contained in a base-game depot. That content cannot be separated into its own download when Steam does not publish a separate depot.
- DLC whose files are published through its own app depots is handled as its own Steam app package.
- Unlock-only DLC with no separate downloadable payload is identified as having no separate files.

Steam's own account licenses and depot-key checks remain authoritative. Selecting DLC does not grant ownership or bypass Steam access checks.

### Downloads and background activity
- A Downloads screen displays the active or most recent download, progress, status, and available pause/resume actions.
- Download work is connected to iOS background execution.
- On iOS 26 and later, SteamVault requests Apple's continued-processing task for an active user-started download.
- On earlier supported iOS versions, SteamVault uses a compatibility audio-session path while a download is active. iOS may still interrupt or terminate background work.
- Download completion or interruption can produce a local notification when the app was backgrounded.
- Download progress can appear in a Live Activity on the Lock Screen and Dynamic Island when supported and enabled by iOS.

**LiveContainer note:** Live Activities are currently not working when SteamVault is run inside LiveContainer. This is an environment limitation currently known for the app; do not assume the Dynamic Island/Lock Screen activity will appear in LC. Normal device installation should be tested separately.

Background execution is managed by iOS and is not a guarantee that every download will continue indefinitely while the app is suspended.

### Storage and file export
- Storage breakdown for downloaded game files, caches, and other app data.
- Browse downloaded game folders and files.
- Search files and folders, and sort by name, size, or file type.
- Select a game folder and export it as a ZIP archive.
- Export progress includes phase, percentage, and processed-file count.
- Export history records the exported folder, file count, size, and verification status.
- ZIP exports are checked with SHA-256 and CRC32 before they are shared.
- Remove only downloaded game files while keeping account and preferences.
- Reset app state to remove game files, caches, saved Steam credentials, and preferences while leaving the app installed.

### ZIP Validator
The ZIP Validator reads a selected game ZIP **in place**; it does not extract, repair, or modify the archive.

It performs two separate comparisons:

1. **Installed-file comparison** — compares the ZIP contents with the corresponding game files in SteamVault Storage.
2. **Steam manifest comparison** — checks the ZIP against Steam depot manifest records.

Reports include expected, matched, missing, corrupted/different, and unexpected file totals. Progress shows the current file and completed-file count while each comparison runs. The two comparison results are reported independently, so an incomplete Steam-manifest check does not overwrite the installed-file comparison result.

### Settings and diagnostics
- The **Account** section appears at the top of Settings. It shows the Steam profile avatar, account name, connection status, and a Sign out action when connected. When disconnected, it directs users to sign in from the login page.
- **Appearance & Themes** groups the UI preference, system appearance, and visual theme controls.
- Choose **Old UI** (bottom tab navigation) or **New UI** (compact page-menu navigation).
- Choose Light, Dark, or System appearance.
- Choose Steam, Xbox, or the animated PlayStation 3 Amethyst visual theme.
- The optional, draggable **Debug Menu** can be enabled from Settings and remains available across screens.
- The Debug Menu reports live process CPU usage, physical memory usage, and the device thermal state, refreshing approximately once per second.
- Thermal-state labels use SteamVault's presentation: **Nominal** (green), **Warm** (yellow), and **Hot** (red).
- Optional diagnostic logging is disabled by default.
- Separate exportable logs are available for Steam login, game downloads, game exports, and SteamVault app events.
- Crash-log reporting is available when a crash report is produced.

Diagnostic logs do not record passwords or authentication tokens. Logging can be enabled or disabled in Settings, and logs can be reviewed, exported, or cleared from the app.

## Platform support and limitations

- **Minimum deployment target:** iOS 17.0.
- **Current depot target:** Windows game content.
- Owned apps without a supported Windows depot may appear in the library, but their download action is unavailable.
- macOS/Linux depot selection is not currently implemented.
- SteamVault is a content downloader and file manager; it does not launch the downloaded games or convert them into native iOS apps.
- A successful CI build verifies compilation and packaging, not a successful sign-in or completed download. Those require testing on a device with a Steam account that owns the selected content.

## Installation

1. Download the [latest IPA](https://github.com/infifunk/SteamVault/releases/latest).
2. Sign the unsigned IPA using a signing method compatible with your device.
3. Install it on your iPhone or iPad.
4. Open SteamVault and sign in to Steam.
5. Select a supported game, review its available DLC, and start the download.

Downloaded files are available in the Files app under **On My iPhone/iPad → SteamVault → Downloads**.

## Build from source

SteamVault uses XcodeGen to generate its Xcode project.

### Requirements
- macOS
- Xcode
- XcodeGen
- iOS 17.0 SDK or later

### Generate and build

```sh
brew install xcodegen
xcodegen generate

xcodebuild \
  -project SteamVault.xcodeproj \
  -scheme SteamVault \
  -sdk iphonesimulator \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build
```

To create an unsigned device archive:

```sh
xcodebuild \
  -project SteamVault.xcodeproj \
  -scheme SteamVault \
  -sdk iphoneos \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath SteamVault.xcarchive \
  CODE_SIGNING_ALLOWED=NO \
  archive
```

### GitHub Actions

The **iOS Build** workflow is manually triggered from the Actions tab. It generates the Xcode project, builds the simulator target, archives the iOS device app without signing, packages an IPA, and uploads the IPA as a workflow artifact. Workflow artifacts are retained for one day; use the public Releases page for the published version.

A separate **Recover Release Source** workflow can restore the repository source from a selected release tag. Source recovery and IPA building are separate operations.

## Security and project principles

- Steam authentication is performed directly by the app.
- Never share Steam passwords, Steam Guard codes, refresh tokens, or access tokens.
- Credentials and tokens must not be committed to source control or included in diagnostic logs.
- Tokens are stored in the iOS Keychain.
- Downloads are limited by the signed-in account's Steam entitlements and Steam's depot authorization.
- App IDs, DLC App IDs, and Depot IDs are distinct identifiers.
- Downloads use Steam content servers; the optional local-PC peer-transfer path is disabled.

## Project name and branding

Forks and modifications are permitted under GPL-3.0-or-later, but the SteamVault name, logo, app icon, and official identity are reserved for identifying the upstream project. Independent forks should use their own name and branding and must not imply official status or endorsement. See [TRADEMARKS.md](TRADEMARKS.md) for the full policy.

## Steam implementation and licensing

Native Steam authentication, session, library, and depot components are derived from the SwiftSteam implementation in [willfaust/Madeira](https://github.com/willfaust/Madeira), which credits Jfishin and 125hz. Original SPDX and copyright notices are retained.

See:
- [LICENSE](LICENSE)
- [LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md)
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
- [Zstandard BSD notice](LICENSES/ZSTD-BSD.txt)

SteamVault is distributed under **GPL-3.0-or-later** for the combined derivative implementation. SteamVault is an independent project and is not affiliated with Valve. Steam and game trademarks and content belong to their respective owners.
