# Glide for Windows

This is the Windows build of Glide.

Glide listens, looks at the screen, and clicks, types, and opens apps with your own Gemini key.

## Build on Windows

You need the .NET 8 SDK.

```powershell
dotnet publish windows\src\Glide.Windows\Glide.Windows.csproj -c Release -r win-x64 --self-contained true -o windows\dist
```

Then copy the whole `windows\dist` folder to the Windows PC and run `Glide.exe` or `Start Glide.bat`. Do not copy `Glide.exe` by itself. `Glide.exe` does not open on a Mac.

## First launch

1. Paste your Gemini API key.
2. Allow the microphone if Windows asks.
3. When the bar says Listening, speak.

`Ctrl+Shift+Space` opens the text box. Esc stops the current task.

The API key is stored with Windows DPAPI for the current user.
