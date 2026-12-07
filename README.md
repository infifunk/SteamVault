# SteamVault

SteamVault is an iOS-native **Steam game content downloader**. It does not emulate Windows, launch games, or require JIT.

Initial supported targets are Fallout 4 (App ID 377160) and Fallout 3 (App ID 22300). The goal is to download original Steam game files for separate preservation and native-port research.

## Current implementation status

**Native Steam account, library, and depot-download foundation.**
- Steam QR sign-in and account/password sign-in with Steam Guard support.
- Passwords are submitted directly to Steam and are not saved.
- Steam refresh/access tokens are stored in the iOS Keychain under a SteamVault-specific service.
- Native Steam CM session and owned package/license list retrieval.
- Steam PICS app metadata, including owned DLC app records.
- Base-game depot selection and Steam content download pipeline, including manifests, depot keys, chunk decryption/decompression, integrity checks, retries, and resumable chunk journals.
- Downloaded files are stored in the app's Documents/Downloads folder, visible in Files.

**Verification status:** GitHub Actions simulator compilation is the next check for this integration. A successful simulator build does not prove live Steam authentication or a real Fallout download. The first live test must be done with the user's own Steam account and device.

## Project principles

- No JIT, emulator, game execution, or PC requirement.
- Steam authentication is performed directly by the app.
- Never share Steam passwords, Steam Guard codes, refresh tokens, or access tokens in chat or source control.
- Store tokens in Keychain; never log credentials or authentication payloads.
- Download only content Steam authorizes for the signed-in account.
- Keep App IDs, DLC App IDs, and Depot IDs as distinct identifiers. DLC can share base-game depots or have separate DLC depots.
- Downloads are resumable and files are checked against Steam's manifest.
- The optional local-PC peer transfer path is disabled; SteamVault uses Steam's content servers.

## Build

The repository uses XcodeGen. On macOS with Xcode and XcodeGen:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project SteamVault.xcodeproj -scheme SteamVault -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

GitHub Actions builds an unsigned iOS Simulator target. A simulator build is not a signed device IPA.

## Steam implementation and licensing

Native Steam authentication/session/library/depot components are derived from the SwiftSteam implementation in [willfaust/Madeira](https://github.com/willfaust/Madeira), which credits Jfishin and 125hz. Original SPDX and copyright notices are retained. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [LICENSE](LICENSE), and [LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md). The bundled educational Zstandard decoder retains its BSD-3-Clause notice in [LICENSES/ZSTD-BSD.txt](LICENSES/ZSTD-BSD.txt).

SteamVault is distributed under GPL-3.0-or-later for the combined derivative implementation. SteamVault is independent and is not affiliated with Valve. Steam and Fallout trademarks and game content belong to their respective owners.

## Roadmap

1. Native Steam authentication and account-owned library.
2. Fallout 4 base-game and owned-DLC depot selection.
3. Depot keys, manifest request codes, Steam content server discovery.
4. Chunk download, decryption/decompression, SHA-1 verification, retry and resume.
5. Download queue, pause/resume, storage management, and Files export.
6. Live Steam account testing, device verification, and signed IPA packaging.
