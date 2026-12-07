# SteamVault

SteamVault is an iOS-first **Steam game content downloader**. It is not a Windows emulator and does not execute downloaded games.

The initial use case is downloading game files that the signed-in Steam account is authorized to access, starting with Fallout 3 and Fallout 4, so those files can be used in separate preservation, compatibility, or native-port research.

## Current status

**v0.1 scaffold — UI and architecture only.** The current app displays a clearly labelled demo library. It does not yet authenticate with Steam, retrieve ownership, request depot keys, or download game content. Do not enter Steam credentials into this prototype.

## Project principles

- No JIT and no game execution.
- Authenticate directly with Steam; never send passwords or Steam Guard codes to a third-party service.
- Keep session secrets in the iOS Keychain, never in source control or logs.
- Download only content the account is authorized to access.
- Verify manifests/chunks and preserve Steam's directory layout.
- Make downloads resumable and exportable through the Files app.
- Clearly disclose iOS background-transfer limitations and required storage.

## Technical direction

- SwiftUI for the native iOS app.
- A small, isolated Steam protocol adapter based on SteamKit2 research.
- Evaluate the feasibility of compiling the required SteamKit functionality for iOS before committing to a .NET integration. Native AOT support in a library does **not** automatically mean the complete library can be linked into an iOS app.
- Keep download orchestration separate from UI and separate from any future game runtime.

SteamKit2: https://github.com/SteamRE/SteamKit  
DepotDownloader (reference implementation; review its GPL-2.0 license before reusing code): https://github.com/SteamRE/DepotDownloader

## Build

The repository includes an XcodeGen project specification. On macOS with Xcode and XcodeGen installed:

```sh
brew install xcodegen
xcodegen generate
xcodebuild -project SteamVault.xcodeproj -scheme SteamVault -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

The GitHub Actions workflow performs a simulator build. It does not produce a signed IPA.

## Roadmap

1. Native app shell and demo library.
2. Steam authentication feasibility spike, including Steam Guard and secure session storage.
3. Retrieve account-owned app information and resolve app/depot metadata.
4. Manifest and authorized depot-key handling.
5. Chunk download, decryption/decompression, integrity verification, retries and resume.
6. Storage management and Files export.
7. Device testing and signed IPA packaging.

## Licensing

SteamVault is an independent project and is not affiliated with Valve. Steam trademarks and game content belong to their respective owners. Review Steam's applicable terms and the licenses of all dependencies before distributing the app or downloader functionality.
