# Cliamp Deck

A compact [Omarchy](https://omarchy.org) bar icon with a full dropdown control panel and browser for **Internet Radio**, **Spotify**, and **YouTube Music**, powered by [cliamp](https://cliamp.stream) v2's remote IPC API.

![Cliamp Deck preview](preview.png)

## Why

The default media bar widget takes up wide bar space and only offers basic play/pause/skip. **Cliamp Deck** sits as a single `23×22` music note icon on your bar and opens a keyboard-friendly dropdown panel where you can browse, search, favorite, and control playback across all three sources without opening a terminal.

## Features

- **Compact bar footprint:** Single theme-aware Nerd Font icon (`󰎇`)—left-click opens the dropdown, right-click toggles play/pause.
- **Full playback controls:** Play/pause, previous, next, stop, scrub bar (for seekable tracks), shuffle, repeat, favorite (`♥`), and volume slider (`-40 dB` to `0 dB`; right-click slider to reset to `0 dB`).
- **Internet Radio discovery:** Browse your local/pinned regions, favorites, and Radio Browser's 58,000+ station catalog, use configurable one-click discovery chips, or search stations by name/city/genre.
- **Spotify browsing & search:** Browse *Your Music* and your Spotify playlists, drill into tracks (or click inline `▶` to start a playlist immediately), and search Spotify tracks and albums.
- **YouTube Music browsing & search:** Browse *Liked Music* and your playlists, and search YouTube Music tracks and live streams.
- **Live Queue tab:** View, filter, and jump to any track or station in the active playback queue.
- **Event-driven (zero polling):** Subscribes to `cliamp remote events runtime.state runtime.playlist` so the bar icon and panel stay in sync with minimal overhead.

## Requirements

- [Omarchy](https://omarchy.org) with plugin-capable shell (`omarchy plugin`)
- [`cliamp`](https://cliamp.stream) **v2.5.0+** on `PATH` (uses IPC v2: `cliamp remote`)
- For YouTube Music playback: `yt-dlp` and `ffmpeg` (plus `python-secretstorage` if using Chromium/Chrome cookies with GNOME Keyring)
- For Spotify playback: Spotify Premium account configured in `~/.config/cliamp/config.toml`

## Install

1. Install and enable the plugin:
   ```bash
   omarchy plugin add https://github.com/dcoffline/omarchy-cliamp-deck --enable
   omarchy bar put io.github.dcoffline.cliamp-deck --section right
   ```

2. Configure your providers in `cliamp` (once):
   ```bash
   cliamp setup
   ```
   *(For Spotify, setting your own `client_id` from the Spotify Developer Dashboard avoids global rate limits. For YouTube Music with Chrome/Chromium on GNOME Keyring, set `cookies_from = "chrome+gnomekeyring"` or `"chromium+gnomekeyring"` and install `python-secretstorage`.)*

3. Enable the headless `cliamp` daemon so music keeps playing without a terminal open:
   ```bash
   install -Dm644 ~/.config/omarchy/plugins/io.github.dcoffline.cliamp-deck/cliamp-daemon.service ~/.local/share/systemd/user/cliamp-daemon.service
   systemctl --user daemon-reload
   systemctl --user enable --now cliamp-daemon.service
   ```

## Usage

- **Left-click bar icon:** Toggle the dropdown panel
- **Right-click bar icon:** Play / pause immediately
- **Search field:** Type a query and press `Enter` to search the active provider (`Queue` filters live as you type); press `Esc` to close the panel
- **IPC / keybinding:** Bind any Hyprland key to:
  ```bash
  omarchy-shell io.github.dcoffline.cliamp-deck toggle
  ```

## Settings

Configure via Omarchy bar settings or `omarchy bar set`:

| Setting | Default | Description |
| --- | --- | --- |
| `radioPresets` | `"Jazz, Lofi, Rock, Electronic, News"` | Comma-separated quick-search chips shown on the Radio tab (up to 8) |
| `cliampPath` | `""` | Custom path to `cliamp` binary (empty uses `PATH`) |

Example:
```bash
omarchy bar set io.github.dcoffline.cliamp-deck radioPresets "Austin, Jazz, Lofi, Rock, News"
```

## Development & Tests

```bash
omarchy plugin validate .
node tests/model.test.js
omarchy agent look plugin .
```

## Removal

```bash
systemctl --user disable --now cliamp-daemon.service
rm -f ~/.local/share/systemd/user/cliamp-daemon.service
systemctl --user daemon-reload
omarchy plugin remove io.github.dcoffline.cliamp-deck
```

## License

MIT
