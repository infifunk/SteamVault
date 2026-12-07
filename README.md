# SteamVault

SteamVault is an iOS-native **Steam game content downloader**. It does not emulate Windows, launch games, or require JIT.

The first supported targets are Fallout 4 (App ID 377160) and Fallout 3 (App ID 22300). The intended output is the original Steam game files for separate preservation and native-port research.

## Current implementation status

**Native Steam account and library milestone.**
- Steam QR sign-in and account/password sign-in with Steam Guard support.
- Password is submitted directly to Steam for authentication; it is not saved.
- Steam refresh/access tokens are stored in the iOS Keychain using a SteamVault-specific service name.
- Native Steam CM session and owned package/license list retrieval.
- Steam PICS app metadata retrieval, including the account's owned DLC app records.
- Fallout 4's listed DLC and account-owned DLC are displayed separately from the base game.

**Not implemented yet:** depot download orchestration, depot key/manifest retrieval, chunk download/decryption, resume journals, integrity verification, storage sizing, and Files export. The current build must not be described as a working game downloader until those pieces are integrated and tested against Steam.

## Project principles

- No JIT, emulator, game execution, or PC requirement.
- Steam authentication is performed directly by the app.
- Never share Steam passwords, Steam Guard codes, refresh tokens, or access tokens in chat or source control.
- Store tokens in Keychain; never log credentials or authentication payloads.
- Download only content Steam authorizes for the signed-in account.
- Keep App IDs, DLC App IDs, and Depot IDs as distinct identifiers. A DLC app can share base-game depots or have separate DLC depots.
- Downloads will be resumable, verified, and exportable through Files.
- iOS background-transfer limits and free-space requirements must be shown clearly.

## Build

The repository uses XcodeGen. On macOS with Xcode and XcodeGen:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project SteamVault.xcodeproj -scheme SteamVault -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

GitHub Actions builds the unsigned iOS Simulator target. A simulator build is not a signed device IPA and does not prove live Steam authentication or downloading works.

## Steam implementation and licensing

The native Steam authentication/session/library/VDF components are derived from the SwiftSteam code in [willfaust/Madeira](https://github.com/willfaust/Madeira), which credits Jfishin and 125hz. Original SPDX and copyright notices are retained in source files. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [LICENSE](LICENSE), and [LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md).

SteamVault is distributed under GPL-3.0-or-later for the combined derivative implementation. SteamVault is independent and is not affiliated with Valve. Steam and Fallout trademarks and game content belong to their respective owners.

## Roadmap

1. Native Steam authentication and account-owned library — implemented in this milestone; live account verification still required.
2. Fallout 4 base-game and owned-DLC depot selection.
3. Depot keys, manifest request codes, Steam content server discovery.
4. Chunk download, decryption/decompression, SHA-1 verification, retry and resume.
5. Download queue, pause/resume, storage management, and Files export.
6. Device testing and signed IPA packaging.
