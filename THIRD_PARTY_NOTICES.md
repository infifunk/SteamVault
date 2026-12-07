# Third-party notices

## Native Steam protocol implementation

SteamVault's native Steam authentication, session, library and VDF parsing components in
`Sources/SteamVault/SteamCore/` are derived from the SwiftSteam implementation in
[willfaust/Madeira](https://github.com/willfaust/Madeira), which credits Jfishin and 125hz.
The copied source files retain their SPDX and copyright headers. They are distributed
under GPL-3.0-or-later, with the Madeira Converter Exception where stated in the source.
The SteamVault token store uses its own Keychain service identifier.

Relevant upstream documentation:
- [Steam sign-in](https://github.com/willfaust/Madeira/blob/main/docs/STEAM_SIGNIN.md)
- [Steam library](https://github.com/willfaust/Madeira/blob/main/docs/STEAM_LIBRARY.md)
- [Licensing audit](https://github.com/willfaust/Madeira/blob/main/THIRD-PARTY-NOTICES.md)

The upstream provenance documentation records Jfishin's permission to use the Steam
module in Madeira. SteamVault preserves the upstream attribution and license notices.
This notice is not legal advice.

## Apple system frameworks

Foundation, SwiftUI, UIKit, Security, CoreImage, and OSLog are supplied by Apple and
remain subject to Apple's applicable platform terms.

## Steam and game content

SteamVault is not affiliated with Valve. Steam, Fallout, and Fallout 4 are trademarks
or property of their respective owners. SteamVault does not include game content,
Steam credentials, or Valve binaries.
