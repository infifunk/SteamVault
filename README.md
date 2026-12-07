# SteamVault

SteamVault is an iOS-native **Steam library content installer/downloader**. It does not emulate Windows, launch games, or require JIT.

## Current implementation

- Steam QR sign-in and account/password sign-in with Steam Guard support.
- Passwords are submitted directly to Steam and are not saved.
- Steam refresh/access tokens are stored in the iOS Keychain under a SteamVault-specific service.
- Native Steam CM session, owned package/license retrieval, and PICS app metadata.
- The library UI lists all playable apps returned by the signed-in account's Steam licenses; it is not restricted to a hardcoded game list.
- Owned DLC is associated with each game through Steam's parent, list-of-DLC, and depot metadata. Individual owned DLC with a separate game depot can be enabled or disabled per game, and the choices persist on the device. DLC with no separate game depot is shown as having no separate download.
- The depot planner includes or excludes depots tagged for selected DLC App IDs (dlcappid), while Steam's own license and depot-key checks remain authoritative.
- Depot manifests, depot keys, chunk download, decryption/decompression, integrity checks, retries, and resumable chunk journals.
- Files are stored under the app's Documents/Downloads folder, visible in Files.

## Important content-selection behavior

Steam DLC is not always a separate file payload. When Steam publishes a depot tagged for a DLC App ID, the DLC checkbox controls whether that depot is included. Some DLC only unlocks content already present in a base-game depot; that content cannot be removed as a separate download because Steam does not publish a separate DLC depot for it. DLC whose files exist only in the DLC app's own product-info depot list is downloaded as its own Steam app package, using its own install directory and app manifest. Unlock-only DLC with no separate payload is shown as having no files.

The current depot target is **Windows content**. The library can display owned apps that do not publish a supported Windows depot, but their download action is disabled. A future platform selector is needed for macOS/Linux-only depots.

A successful GitHub Actions build proves compilation and packaging only. It does not prove live Steam authentication or a completed real download. Those must be verified with the user's own Steam account and device.

## Project principles

- No JIT, emulator, game execution, or PC requirement.
- Steam authentication is performed directly by the app.
- Never share Steam passwords, Steam Guard codes, refresh tokens, or access tokens in chat or source control.
- Store tokens in Keychain; never log credentials or authentication payloads.
- Download only content Steam authorizes for the signed-in account.
- Keep App IDs, DLC App IDs, and Depot IDs as distinct identifiers.
- Downloads are resumable and files are checked against Steam's manifest.
- The optional local-PC peer transfer path is disabled; SteamVault uses Steam's content servers.

## Build

The repository uses XcodeGen. On macOS with Xcode and XcodeGen:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project SteamVault.xcodeproj -scheme SteamVault -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

GitHub Actions also creates an unsigned device archive and packages it as the SteamVault-nightly IPA artifact. The IPA must be signed for installation.

## Steam implementation and licensing

Native Steam authentication/session/library/depot components are derived from the SwiftSteam implementation in [willfaust/Madeira](https://github.com/willfaust/Madeira), which credits Jfishin and 125hz. Original SPDX and copyright notices are retained. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [LICENSE](LICENSE), and [LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md). The bundled educational Zstandard decoder retains its BSD-3-Clause notice in [LICENSES/ZSTD-BSD.txt](LICENSES/ZSTD-BSD.txt).

SteamVault is distributed under GPL-3.0-or-later for the combined derivative implementation. SteamVault is independent and is not affiliated with Valve. Steam and game trademarks and content belong to their respective owners.