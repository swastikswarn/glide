<p align="center">
  <img src="docs/assets/readme-hero.png" alt="Glide landing page: Say it. Glide does it.">
</p>

<p align="center">
  <img src="docs/assets/icon.png" width="88" alt="Glide app icon">
</p>

<h1 align="center">Glide</h1>

<p align="center">
  <strong>Say it. Glide does it.</strong><br>
  An open-source voice agent for Mac.
</p>

<p align="center">
  <a href="https://swastikswarn.github.io/glide/"><img src="https://img.shields.io/badge/Landing%20page-0b1224?style=for-the-badge" alt="Landing page"></a>
  <a href="https://github.com/swastikswarn/glide/releases/latest"><img src="https://img.shields.io/badge/Download-Glide.dmg-3d8fff?style=for-the-badge" alt="Download Glide.dmg"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-7d5cff?style=for-the-badge" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111827?style=for-the-badge" alt="macOS 14 or later">
</p>

Glide listens, looks at your screen, and carries out the request. It can open apps, click, type, scroll, drag, and use shortcuts. You bring your own Gemini API key. There is no Glide subscription.

<p align="center">
  <img src="docs/assets/hud.png" width="420" alt="Glide listening bar">
</p>

## What you can ask

- “Open Safari.”
- “What is on my screen?”
- “Click the search field and type this.”
- Or press `⌥⇧Space` and type the request instead.

While Glide is working, a pointer follows the action. Press Esc, or move the mouse, to stop the current task.

## Requirements

- macOS 14 or later
- A [Gemini API key](https://aistudio.google.com/apikey)
- Microphone, Accessibility, and Screen Recording permission

## Install

1. Download [Glide.dmg](https://github.com/swastikswarn/glide/releases/latest).
2. Open the disk image and drag **Glide** into **Applications**.
3. Launch Glide from Applications. It lives in the menu bar.

The disk image is signed and notarized.

## Windows

The Windows app lives in [`windows/`](windows/). Clone this repo on a Windows PC, install the [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0), then run:

```powershell
dotnet publish windows\src\Glide.Windows\Glide.Windows.csproj -c Release -r win-x64 --self-contained true -o windows\dist
```

Open `windows\dist\Glide.exe`. Keep the whole `dist` folder together.

<p align="center">
  <img src="docs/assets/dmg.png" alt="Glide disk image with the app and Applications folder" width="720">
</p>

## First launch

1. Paste your Gemini API key and press Continue. Glide stores the key in your Keychain.
2. Allow Microphone, Accessibility, and Screen Recording.
3. After you turn on Screen Recording, quit and reopen Glide.
4. When the bar says **Listening**, say what you want.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/meet-glide.png" alt="Meet Glide window asking for a Gemini API key" width="360"><br>
      <sub>Paste your own Gemini key</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/permissions.png" alt="Glide permissions window" width="360"><br>
      <sub>Allow the three Mac permissions</sub>
    </td>
  </tr>
</table>

If a permission switch is already on, but Glide still cannot hear, see, or control the Mac, macOS is holding an approval for an older copy. In the Glide permissions window, choose **Repair stuck permissions**, then allow the three permissions again.

## Everyday use

| Action | How |
| --- | --- |
| Talk | Wait until the bar says Listening, then speak |
| Type a request | `⌥⇧Space` |
| Mute or unmute | Mic button on the listening bar |
| Stop the current task | Esc, or move the mouse |
| Open settings | Menu bar icon |
| Wake Glide by name | Say “Hey Glide” while it is disconnected |
| Quit | Menu bar panel, then Quit |

Speech recognition for “Hey Glide” stays on your Mac.

## Privacy

- Your Gemini key stays in the Keychain on this Mac.
- Glide uses that key to reach the Gemini Live API (`gemini-4-live`).
- Screen, microphone, and Accessibility access are used only so Glide can hear you, see the screen, and carry out the request.
- Glide does not need a ChatGPT or Glide account.

## Build from source

You need Xcode command line tools and Swift 5.9 or later.

```bash
git clone https://github.com/swastikswarn/glide.git
cd glide
chmod +x scripts/build_app.sh scripts/run_dev.sh scripts/build_dmg.sh
./scripts/run_dev.sh
```

To build a disk image:

```bash
./scripts/build_dmg.sh
```

The image is written to `build/Glide.dmg`. Signing uses a Developer ID Application certificate when one is available.

## Project layout

| Path | What it is |
| --- | --- |
| `Sources/Glide/` | The Mac app |
| `Tests/` | Unit tests |
| `scripts/` | Build, icon, and notarization scripts |
| `docs/` | Landing page and download image |

Preview the landing page locally:

```bash
python3 -m http.server --directory docs 8080
```

## Tests

```bash
swift test
```

## License

MIT. See [LICENSE](LICENSE).

<p align="center">
  <sub>Space photographs on the landing page: Orion Nebula and Pillars of Creation, NASA, ESA, and the Hubble Heritage Team.</sub>
</p>
