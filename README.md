# Nubi for iPhone

The iPhone companion of [Nubi](https://github.com/hitraj2003/nubi-notch), the notch for Claude Code and Codex on Windows. It connects to Nubi on your PC over an encrypted line (iroh). SwiftUI, iOS 17.5 or newer.

Early version: it needs Nubi 0.1.9 or newer on the PC, and it is not in the App Store.

## Build

The app is a Swift package built with [xtool](https://xtool.sh), also on Linux or in Ubuntu on Windows:

```
xtool dev build --ipa
```

`build.sh` does this in Ubuntu on WSL, as root. `build.sh install` also puts the app on a connected iPhone; it uses scripts of nubi-notch, so clone this repository as `phone/ios` inside a clone of nubi-notch for that. In Nubi on the PC, open Settings, Connections, Phone, and scan the code.

`shots.py` takes pictures of the app on an iPhone. Set `NUBI_BUNDLE_ID` to the id the app was installed with.

The messages between phone and PC are described in [phone-messages.md](https://github.com/hitraj2003/nubi-notch/blob/main/docs/phone-messages.md).

## Licence

MIT, see `LICENSE`. The fonts JetBrains Mono and Geist (here as Nubi Figures) are under the SIL Open Font License 1.1, see `licenses/`.
