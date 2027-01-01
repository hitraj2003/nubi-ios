# Nubi for iPhone

The iPhone companion of [Nubi](https://github.com/hitraj2003/nubi-notch), the notch for Claude Code and Codex on Windows. It connects to Nubi on your PC over an encrypted line (iroh). SwiftUI, iOS 17.5 or newer.

Early version: it needs Nubi 0.1.9 or newer on the PC, and it is not in the App Store.

## Install

You need a computer, a cable and an Apple ID. The `.ipa` is not signed: the program you install it with signs it with your own Apple ID.

**With Sideloadly (Windows or Mac)**

1. Install [Sideloadly](https://sideloadly.io). On Windows it also needs iTunes and iCloud from Apple's website, not from the Microsoft Store.
2. Download `nubi-ios-0.1.ipa` from the [latest release](https://github.com/hitraj2003/nubi-ios/releases/latest).
3. Connect the iPhone, drop the file into Sideloadly, enter your Apple ID and press Start.
4. On the iPhone, turn on Settings > Privacy & Security > Developer Mode. If iOS does not trust the app yet, allow it in Settings > General > VPN & Device Management.

**With xtool (Linux, or Ubuntu on Windows)**

Sign in once with `xtool auth`, then `xtool install nubi-ios-0.1.ipa`.

With a free Apple ID the app opens for 7 days. Then install it again the same way, over the old one. Apple allows 3 such apps at a time. With a paid developer account it is a year.

Then open Nubi's settings on the PC (0.1.9 or newer), go to Connections, turn on Phone, press **Show the code** and scan it.

## Build

The app is a Swift package built with [xtool](https://xtool.sh), also on Linux or in Ubuntu on Windows:

```
xtool dev build --ipa -c release
```

`build.sh` does this in Ubuntu on WSL, as root. `build.sh install` also puts the app on a connected iPhone; it uses scripts of nubi-notch, so clone this repository as `phone/ios` inside a clone of nubi-notch for that. In Nubi on the PC, open Settings, Connections, Phone, and scan the code.

`shots.py` takes pictures of the app on an iPhone. Set `NUBI_BUNDLE_ID` to the id the app was installed with.

The messages between phone and PC are described in [phone-messages.md](https://github.com/hitraj2003/nubi-notch/blob/main/docs/phone-messages.md).

## Licence

MIT, see `LICENSE`. The fonts JetBrains Mono and Geist (here as Nubi Figures) are under the SIL Open Font License 1.1, see `licenses/`.
