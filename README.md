<div align="center">

<img src=".github/assets/logo.png" width="72" alt="Nubi logo">

# Nubi for iPhone

**Your Claude Code and Codex agents, in your pocket.**

See what every agent on your PC is doing, approve commands, answer questions and check your usage limits
from your phone.

[![Latest release](https://img.shields.io/github/v/release/hitraj2003/nubi-ios?label=download&color=f5c842)](https://github.com/hitraj2003/nubi-ios/releases/latest)
[![iOS 17.5 or newer](https://img.shields.io/badge/iOS-17.5%2B-0a84ff)](#install)
[![Built with Swift](https://img.shields.io/badge/built%20with-Swift-f05138)](#build-from-source)
[![MIT license](https://img.shields.io/badge/license-MIT-34c759)](LICENSE)

[**Download for iPhone**](https://github.com/hitraj2003/nubi-ios/releases/latest) ·
[Install](#install) ·
[What it does](#what-it-does) ·
[Questions](#questions) ·
[Report a problem](https://github.com/hitraj2003/nubi-ios/issues/new)

<img src=".github/assets/agents.webp" width="190" alt="Agents page: two agents wait for an answer, two are working">
<img src=".github/assets/allow.webp" width="190" alt="A command of an agent, with Allow with Face ID and Deny">
<img src=".github/assets/controls.webp" width="190" alt="Controls page with music, volume, brightness and tiles such as Wi-Fi and dark mode">
<img src=".github/assets/music.webp" width="190" alt="Music page with the song that plays on the PC">

</div>

## The Nubi family

| | What it is | Get it |
|---|---|---|
| [**Nubi Notch**](https://github.com/hitraj2003/nubi-notch) | The app on your Windows PC. The phone apps need it. | [Download for Windows](https://github.com/hitraj2003/nubi-notch/releases/latest) |
| **Nubi for iPhone** | This app | [Download for iPhone](https://github.com/hitraj2003/nubi-ios/releases/latest) |
| [**Nubi for Android**](https://github.com/hitraj2003/nubi-android) | The same app for Android | [Download for Android](https://github.com/hitraj2003/nubi-android/releases/latest) |

## What is it?

[Nubi Notch](https://github.com/hitraj2003/nubi-notch) watches Claude Code and Codex on your Windows PC. This app
connects to it, so you can leave the desk while your agents work. It is free and open source, and there is no account.

This is an early version: expect rough edges.

## What it does

- **Answer agents**: allow or deny a command, pick an answer or type your own. Allowing always asks for Face ID, Touch ID or your passcode first.
- **Follow the work**: every agent on your PC, what it is doing now, and its full chat. Write to it, or stop it.
- **Start a task**: pick a folder and Claude or Codex, and say what to do. You choose the folders on the PC.
- **Check your limits**: how much of your Claude and Codex usage is gone.
- **Control the PC**: lock it, change volume and brightness, switch Wi-Fi, Bluetooth and dark mode, and control the music.
- **Carry things over**: the PC's clipboard, photos, files on the shelf, the note and the timer.
- **Use a real terminal** on the PC. This is off until you turn it on there.
- **Write the daily summary** of what your agents finished. A plain list also works without the PC.
- **Get told** when an agent needs you, is finished, or a limit is almost reached. iOS decides when a closed app may
  look, so this can come late. The free app ntfy makes it faster; it only learns that something happened.

More than one PC works too. Not ready yet: unlocking the PC from the phone, and keeping rules and skills the same on
several PCs. Both show in the sample data only.

## Install

The app is not in the App Store yet. You need iOS 17.5 or newer, and [Nubi Notch](https://github.com/hitraj2003/nubi-notch/releases/latest) 0.1.9 or newer on your Windows PC.

You need a computer, a cable and an Apple ID. The `.ipa` is not signed: the program you install it with signs it with your own Apple ID.

**With Sideloadly (Windows or Mac)**

1. Install [Sideloadly](https://sideloadly.io). On Windows it also needs iTunes and iCloud from Apple's website, not from the Microsoft Store.
2. Download `nubi-ios-0.1.ipa` from the [latest release](https://github.com/hitraj2003/nubi-ios/releases/latest).
3. Connect the iPhone, drop the file into Sideloadly, enter your Apple ID and press Start.
4. On the iPhone, turn on Settings > Privacy & Security > Developer Mode. If iOS does not trust the app yet, allow it in Settings > General > VPN & Device Management.

**With xtool (Linux, or Ubuntu on Windows)**

Sign in once with `xtool auth`, then `xtool install nubi-ios-0.1.ipa`.

With a free Apple ID the app opens for 7 days. Then install it again the same way, over the old one. Apple allows 3 such apps at a time. With a paid developer account it is a year.

**Connect it**

1. On the PC, open Nubi's settings, go to **Connections**, turn on **Phone** and press **Show the code**.
2. In the app, press **Scan the code**. You can also paste or type it.

No PC at hand? **Look around with samples** shows the app with made-up data.

## Questions

### Does it work away from home?

Yes. On the same Wi-Fi the phone talks to the PC directly. Elsewhere it goes over the internet.

### Who can see what I send?

Only your phone and your PC. The line between them is encrypted from end to end with [iroh](https://iroh.computer).
When the two cannot reach each other directly, iroh's relay servers pass the data on and cannot read it.
Nubi has no server of its own.

### What if I lose my phone?

On the PC, open Connections, then Phone, and press **Remove** beside it. It loses access at once. Until then nobody
can allow a command without Face ID, Touch ID or your passcode.

### Can I limit what the phone may do?

Yes, on the PC, in the same place. Allowing commands, starting agents and the terminal each have their own switch.

### How do I get updates?

The app looks on GitHub once a day and tells you. Install the new file over the old one, the same way as the first
time. You can turn this off in Settings.

### It does not connect. What now?

The PC must be awake, with Nubi 0.1.9 or newer open and Phone turned on. A sleeping PC cannot be woken from the phone.

## Build from source

The app is a Swift package built with [xtool](https://xtool.sh), also on Linux or in Ubuntu on Windows:

```
xtool dev build --ipa -c release
```

| File | What it does |
|---|---|
| `Sources/Nubi` | The app: SwiftUI |
| `build.sh` | Builds in Ubuntu on WSL, as root. `build.sh install` also puts it on a connected iPhone with scripts of nubi-notch: for that, clone this repository as `phone/ios` inside a clone of nubi-notch |
| `shots.py` | Takes pictures of a debug build on an iPhone. Set `NUBI_BUNDLE_ID` to the id the app was installed with |

The messages between phone and PC are described in
[phone-messages.md](https://github.com/hitraj2003/nubi-notch/blob/main/docs/phone-messages.md).

## License

Nubi is [MIT licensed](LICENSE). The fonts JetBrains Mono and Geist (here as Nubi Figures) are under the SIL Open
Font License 1.1, see [licenses](licenses). Claude is a trademark of Anthropic, and Codex and OpenAI are trademarks of
OpenAI. iPhone is a trademark of Apple Inc. Nubi is an independent project and is not made or endorsed by them.
