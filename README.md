<p align="center">
  <img src="docs/assets/readme-hero.png" alt="Glide for Mac and Windows: the best open-source alternative to Skydive">
</p>

<p align="center">
  <img src="docs/assets/icon.png" width="88" alt="Glide app icon">
</p>

<h1 align="center">Glide</h1>

<p align="center">
  <strong>Say it. Glide does it.</strong><br>
  The best open-source alternative to Skydive, for Mac and Windows.
</p>

<p align="center">
  <a href="https://swastikswarn.github.io/glide/"><img src="https://img.shields.io/badge/Landing%20page-0b1224?style=for-the-badge" alt="Landing page"></a>
  <a href="https://github.com/swastikswarn/glide/releases/latest/download/Glide.dmg"><img src="https://img.shields.io/badge/Download-Mac-3d8fff?style=for-the-badge" alt="Download Glide for Mac"></a>
  <a href="https://github.com/swastikswarn/glide/releases/latest/download/GlideSetup.exe"><img src="https://img.shields.io/badge/Download-Windows-7d5cff?style=for-the-badge" alt="Download Glide for Windows"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-111827?style=for-the-badge" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/Mac%20%2B%20Windows-111827?style=for-the-badge" alt="Mac and Windows">
</p>

Glide is the best open-source alternative to Skydive. It is a working voice agent for Mac and Windows. Talk or type, and Glide looks at the screen, then clicks, types, scrolls, and opens apps. You bring your own Gemini API key. There is no Glide subscription.

Download Glide for Mac as `Glide.dmg`, or for Windows as `GlideSetup.exe`. The Windows installer puts Glide in `C:\Program Files\Glide`.

<p align="center">
  <img src="docs/assets/hud.png" width="420" alt="Glide listening bar">
</p>

## What you can ask

- “Open Safari.” or “Open Chrome.”
- “What is on my screen?”
- “Click the search field and type this.”
- Or type the request instead of talking.

While Glide is working, a pointer follows the action. Press Esc to stop the current task. On a Mac, moving the mouse also stops it.

## Requirements

| | Mac | Windows |
| --- | --- | --- |
| System | macOS 14 or later | Windows 10 or later |
| Key | A [Gemini API key](https://aistudio.google.com/apikey) | A [Gemini API key](https://aistudio.google.com/apikey) |
| Access | Microphone, Accessibility, and Screen Recording | Microphone |

## Install on Mac

1. Download [Glide.dmg](https://github.com/swastikswarn/glide/releases/latest/download/Glide.dmg).
2. Open the disk image and drag **Glide** into **Applications**.
3. Launch Glide from Applications. It lives in the menu bar.

The disk image is signed and notarized.

## Install on Windows

1. Download [GlideSetup.exe](https://github.com/swastikswarn/glide/releases/latest/download/GlideSetup.exe).
2. Run the installer package and approve the admin prompt.
3. Click **Install**. Glide is installed in `C:\Program Files\Glide`.
4. Open Glide from the Start menu.

The Windows release is published, working, and ready to use. To remove it later, use **Uninstall Glide** in the Start menu.

<p align="center">
  <img src="docs/assets/dmg.png" alt="Glide disk image with the app and Applications folder" width="720">
</p>

## First launch

1. Paste your Gemini API key and press Continue. On a Mac the key stays in the Keychain. On Windows it stays on the PC, protected for the current user.
2. Allow the permissions Glide asks for. On a Mac those are Microphone, Accessibility, and Screen Recording. On Windows, allow the microphone.
3. On a Mac, after you turn on Screen Recording, quit and reopen Glide.
4. When the bar says **Listening**, say what you want.

<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/meet-glide.png" alt="Meet Glide window asking for a Gemini API key" width="360"><br>
      <sub>Paste your own Gemini key</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/permissions.png" alt="Glide permissions window" width="360"><br>
      <sub>Allow permissions on Mac and Windows</sub>
    </td>
  </tr>
</table>

If a Mac permission switch is already on, but Glide still cannot hear, see, or control the Mac, macOS is holding an approval for an older copy. In the Glide permissions window, choose **Repair stuck permissions**, then allow the three permissions again.

## Everyday use

| Action | Mac | Windows |
| --- | --- | --- |
| Talk | Wait until the bar says Listening, then speak | Wait until the bar says Listening, then speak |
| Type a request | `⌥⇧Space` | `Ctrl+Shift+Space` |
| Mute or unmute | Mic button on the listening bar | Mic button on the listening bar |
| Stop the current task | Esc, or move the mouse | Esc |
| Open settings | Menu bar icon | Tray icon |
| Wake Glide by name | Say “Hey Glide” while it is disconnected | Say “Hey Glide” while it is disconnected |
| Quit | Menu bar panel, then Quit | Tray menu, then Quit |

Speech recognition for “Hey Glide” stays on the computer.

## Privacy

- Your Gemini key stays on this computer: Keychain on a Mac, and Windows protection for the current user on a PC.
- Glide uses that key to reach the Gemini Live API (`gemini-4-live`).
- Screen, microphone, and control access are used only so Glide can hear you, see the screen, and carry out the request.
- Glide does not need a ChatGPT or Glide account.

## Build from source

### Mac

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

### Windows

You need the [.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0).

```powershell
powershell -File windows\build_installer.ps1
```

That writes `windows\GlideSetup.exe`, the Windows installer package.

## Project layout

| Path | What it is |
| --- | --- |
| `Sources/Glide/` | The Mac app |
| `windows/` | The Windows app and installer |
| `docs/` | Built landing page for Mac and Windows |
| `landing/` | Landing page source |
| `Tests/` | Mac unit tests |
| `windows/tests/` | Windows unit tests |
| `scripts/` | Mac build, icon, and notarization scripts |

Preview the landing page locally:

```bash
cd landing
npm install
npm run dev
```

Build the landing page into `docs/`:

```bash
cd landing
npm install
npm run build
python3 -m http.server --directory docs 8080
```

## Tests

```bash
swift test
dotnet test windows/tests/Glide.Windows.Tests/Glide.Windows.Tests.csproj -c Release
```

## License

MIT. See [LICENSE](LICENSE).
