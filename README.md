# Glide

Glide is an open-source macOS voice agent. You talk or type, it sees the screen, and it clicks, types, scrolls, and opens apps through the Gemini Live API (`gemini-4-live`) with your own key.

Landing page: [swastikswarn.github.io/glide](https://swastikswarn.github.io/glide/)

Download: [Glide.dmg](https://github.com/swastikswarn/glide/releases/latest)

## What works

- Talk or type a request
- Open apps such as Terminal, Chrome, and Safari
- Click, type, scroll, drag, and use shortcuts
- A pointer overlay that follows the action
- Esc or moving the mouse stops the current task
- API key stored in the Keychain

## Install

1. Download [Glide.dmg](https://github.com/swastikswarn/glide/releases/latest) or from the [landing page](https://swastikswarn.github.io/glide/).
2. Open the disk image and drag Glide into Applications.
3. Launch Glide from Applications.

On first launch Glide asks for a Gemini API key, then Microphone, Accessibility, and Screen Recording. After granting Screen Recording, quit and reopen Glide.

If System Settings already shows those switches on, but Glide still asks and cannot hear, see, or click, macOS is holding an approval for an older signed copy. Use Repair stuck permissions in the Glide window, then allow the three permissions again.

`⌥⇧Space` opens the text box. The menu bar icon opens the panel.

## Build and run

```bash
chmod +x scripts/build_app.sh scripts/run_dev.sh scripts/build_dmg.sh
./scripts/run_dev.sh
```

A drag-to-Applications disk image is written to `build/Glide.dmg`:

```bash
./scripts/build_dmg.sh
```

The setup guide is the static site in `docs/`. Preview it locally with:

```bash
python3 -m http.server --directory docs 8080
```

GitHub Pages serves `docs/` from this repository, including `docs/Glide.dmg`.

## Tests

```bash
swift test
```

## License

MIT. See [LICENSE](LICENSE).
