# Glide for Windows

This is the Windows build of Glide, the best open-source alternative to Skydive for Mac and Windows.

Glide listens, looks at the screen, and clicks, types, and opens apps with your own Gemini key. The same Glide app is available for Mac and Windows.

## Install

Download [GlideSetup.exe](https://github.com/swastikswarn/glide/releases/latest/download/GlideSetup.exe) from the latest release. That file is the installer package. It installs Glide into `C:\Program Files\Glide` and adds a Start menu shortcut. The Windows release is published and working.

To remove Glide later, use **Uninstall Glide** in the Start menu, or Windows Settings > Apps.

## Build the installer on Windows

You need the .NET 8 SDK.

```powershell
powershell -File windows\build_installer.ps1
```

That writes `windows\GlideSetup.exe`. Run that installer package to put Glide in Program Files. Do not copy `Glide.exe` by itself.

## Tests

```powershell
dotnet test windows\tests\Glide.Windows.Tests\Glide.Windows.Tests.csproj -c Release
```

## First launch

1. Paste your Gemini API key.
2. Allow the microphone if Windows asks.
3. When the bar says Listening, speak.

`Ctrl+Shift+Space` opens the text box. Esc stops the current task. After you press Stop, say “Hey Glide” to start again.

The API key is stored with Windows DPAPI for the current user. Wake-word recognition stays on this PC.
