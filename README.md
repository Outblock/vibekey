<p align="center">
  <img src="docs/icon.png" width="128" alt="VibeKey icon">
</p>

<h1 align="center">VibeKey</h1>

<p align="center">
  Turn the button on your wireless mic into any keyboard shortcut — vibe code without touching the keyboard.
  <br>
  <b>English</b> · <a href="README.zh-CN.md">中文</a>
</p>

<p align="center">
  <img src="docs/screenshot-dark.png" width="720" alt="VibeKey">
</p>

## Why

Coding by voice is great until you have to reach for the keyboard to start dictation. Many wireless mic receivers (e.g. the DJI Mic receiver) have a button, but macOS only treats it as a media key — volume up, play/pause.

VibeKey grabs that button and sends the shortcut you actually want instead: start your voice input method, toggle push-to-talk, submit a prompt, anything.

## Features

- **Learn any button** — click *Add Button*, press the button on your device, done.
- **Any shortcut** — key combos (`⌃⌥Space`, `⌘↩`…) or a lone modifier such as **Right ⌥** or **fn**, which many dictation tools use.
- **Gestures** — one button, several shortcuts: *Tap*, *Double* tap, *Long* press (0.5 s), *Hold*, which keeps the key down while you hold the button (push-to-talk), or *Toggle*, where one press holds the key down and the next releases it. Add the same button again to give it another gesture.
- **Keypads too** — small Bluetooth or USB keypads and page turners work as well as media buttons.
- **Replaces the original action** — the mapped button no longer changes your volume. Unmapped media buttons on the same device keep working.
- **Stays out of the way** — no menu bar icon by default, launches at login, opens its window when you launch it again.

<p align="center">
  <img src="docs/screenshot-learning.png" width="45%" alt="Learning a button">
  &nbsp;
  <img src="docs/screenshot-light.png" width="45%" alt="Light mode">
</p>

## Install

Requires macOS 14 or later.

**Download:** grab `VibeKey.dmg` from [Releases](../../releases), open it, and drag VibeKey into Applications. The app is signed with Developer ID and notarized by Apple.

**Build from source:**

```bash
git clone https://github.com/Outblock/vibekey.git
cd vibekey
./build.sh --install    # builds, signs, copies to /Applications and launches
```

To package a DMG yourself: `./build.sh && scripts/make-dmg.sh` → `dist/VibeKey.dmg`. Set `NOTARY_KEY`, `NOTARY_KEY_ID` and `NOTARY_ISSUER` (an App Store Connect API key) to notarize it too.

`build.sh` signs with the first *Developer ID Application* identity in your keychain, then *Apple Development*, else ad-hoc. Set `SIGN_IDENTITY` to choose one. A stable signature keeps the permissions below across rebuilds.

## Usage

1. Open VibeKey and grant the two permissions it asks for:
   - **Input Monitoring** — to read the button on your device
   - **Accessibility** — to send the keyboard shortcut
2. Click **Add Button**, then press the button on your mic receiver.
3. Click **Set Shortcut** and press the keys you want (or a single modifier like Right ⌥).
4. Choose **Tap**, **Double**, **Long**, **Hold** or **Toggle**. To put another gesture on the same button, click **Add Button** and press it again.

To bring the window back later, launch VibeKey again from Spotlight or Launchpad.

## How it works

- Uses `IOHIDManager` to watch HID devices on the Consumer Control (media keys), Telephony and Keyboard usage pages.
- Devices with an active mapping are opened with `kIOHIDOptionsTypeSeizeDevice`, so macOS stops acting on their buttons; unmapped media keys are re-sent to the system. macOS doesn't let apps seize keyboards, so on a keypad VibeKey only listens and the key's own action still reaches the system: set the keypad to a key that does nothing on its own.
- Shortcuts are synthesized with `CGEvent`. Modifier-only shortcuts are posted as `flagsChanged` events, including the left/right device bits so apps can tell **Right ⌥** from Left ⌥.

Troubleshooting log: `~/Library/Logs/VibeKey.log`.

## Tested with

- DJI Mic receiver (shows up as *Wireless Mic Rx*, reports its button as *Volume +*). Holding the button sends nothing, and the power button isn't reported to the Mac, so use *Tap* or *Toggle*.
- HanLinYue Free3 page turner (*HanLinYue Free3* over USB, *Free3-P* over Bluetooth). Over Bluetooth it sends modifier keys (⌘ ⌥ ⌃) as a ~60 ms tap however long you hold them, so *Hold* can't work. For WeChat voice input, set a key to **R-Alt** in the HanLinYue app: press once to start dictation, press any key to stop. It reports itself as an Apple keyboard over Bluetooth, so F-keys act as media keys, and it doesn't send Menu.

Other receivers, presenters, and headsets that send media keys should work too. PRs and device reports welcome.

## Credits

Inspired by [VIBE FAST](https://github.com/fantasea-code/vibefast), the Windows tool that does the same with AutoHotkey.

DJI is a trademark of its owner; this project is not affiliated with DJI.

## License

[MIT](LICENSE)
