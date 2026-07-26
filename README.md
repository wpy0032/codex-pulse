# Codex Pulse

Codex Pulse is a native macOS menu bar app for monitoring local Codex usage.

It reads Codex session files from `~/.codex/sessions`, shows your current rate-limit usage in the menu bar, and opens a compact widget-style dashboard with token statistics and activity history.

No API key is required. No network request is made by the app. Your usage data stays on your Mac.

## Features

- Menu bar usage indicator with a progress ring and percentage
- Compact macOS glass-style dashboard
- Current Codex quota window and reset time
- Token statistics:
  - total tokens
  - peak tokens
  - longest task duration
  - current streak
  - longest streak
- Token activity heatmap with daily, weekly, and cumulative views
- Multiple color themes
- Manual refresh and automatic refresh
- Launch at login toggle
- Local statistics cache for faster startup

## Requirements

- macOS 14 or later
- Xcode Command Line Tools
- Codex has been run locally at least once
- `~/.codex/sessions` contains Codex session `.jsonl` files

Install Xcode Command Line Tools if needed:

```bash
xcode-select --install
```

## Build And Run

Clone the repository:

```bash
git clone https://github.com/wpy0032/codex-pulse.git
cd codex-pulse
```

Build the app:

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

Open the app:

```bash
open "dist/Codex Pulse.app"
```

After launch, Codex Pulse appears in the macOS menu bar. Click the menu bar indicator to open the dashboard.

## How It Works

Codex writes local session logs under:

```text
~/.codex/sessions
```

Codex Pulse scans those `.jsonl` files and extracts `token_count` events. It uses them to show:

- latest rate-limit percentage
- quota reset time
- token totals
- daily token activity
- task duration and streak statistics

The app stores a small derived statistics cache under Application Support so the dashboard can show token statistics quickly on the next startup.

## Privacy

Codex Pulse is local-only:

- It does not use an API key.
- It does not call OpenAI APIs.
- It does not upload session logs.
- It reads only local Codex session files.

## Usage Tips

- Click the menu bar indicator to show or hide the dashboard.
- Click the refresh button to rescan the latest usage and rebuild token statistics.
- Use the color dots at the bottom to switch themes.
- Enable "Launch at Login" to keep it available after restart.
- Closing or quitting from the Dock hides the foreground window but keeps the menu bar app running.
- To fully quit the app, open the dashboard menu and choose "Quit Codex Pulse completely".

## Development

Run a release build:

```bash
swift build -c release
```

Package the `.app` bundle:

```bash
./scripts/build-app.sh
```

Project structure:

```text
App/                    App metadata and icon
Sources/CodexAmount/    Swift source files
scripts/                Build scripts
```

## Notes

The bundled app is ad-hoc signed for local use. If you distribute a downloadable release, sign and notarize it with your own Apple Developer account.

## License

MIT
