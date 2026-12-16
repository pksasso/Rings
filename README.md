<div align="center">

<img src="docs/icon.png" width="128" alt="Rings app icon">

# Rings

**Your Claude usage in the macOS menu bar, as two rings.**

[Download](https://github.com/pksasso/Rings/releases) · [Português](README.pt-BR.md)

<img src="docs/menu-bar.png" width="620" alt="The Rings icon in four styles, on dark and light backgrounds: default, near the limit, monochrome, and with the time beside the rings">

</div>

## What it shows

- **Outer ring:** your weekly limit.
- **Inner ring:** your current 5-hour window.
- **Center:** the hour when the current window resets.

A ring turns orange at 75% and red at 90%. Click the icon for exact percentages and a countdown.

<div align="center">
<img src="docs/panel.png" width="280" alt="The Rings panel, with the 5-hour window at 42%, the week at 18%, and the next reset at 17:00">
&nbsp;&nbsp;
<img src="docs/settings.png" width="330" alt="The appearance tab in Settings, with a live preview, time toggles and color pickers">
</div>

<p align="center"><sub>Images use sample data.</sub></p>

## Features

- **Native and light:** written in Swift, with no dependencies. It sits idle between readings and stops when the display sleeps.
- **Customizable:** colors, ring thickness and order, a monochrome style, and the reset time inside or beside the rings.
- **Token statistics:** charts of your Claude Code usage by day, week, month or year, split by model, token type and project.
- **No tokens used:** checking your usage doesn't count against your limits.
- **No credentials read:** Rings asks the `claude` command you already have installed.

The app's interface is currently in Portuguese only.

## Install

You need macOS 14 or later and [Claude Code](https://claude.com/claude-code) installed and signed in with a Claude subscription.

1. Download the `.zip` from [Releases](https://github.com/pksasso/Rings/releases), open it, and drag **Rings** to Applications.
2. Open the app. macOS blocks it because it isn't notarized by Apple.
3. Go to **System Settings › Privacy & Security** and click **Open Anyway**. You only need to do this once.

To start Rings with your Mac, click the rings, then the gear, choose **Ajustes…** (Settings), and turn on **Abrir ao iniciar o Mac**.

## Build from source

You need Xcode.

```sh
./build.sh           # builds build/Rings.app
./build.sh install   # also copies it to ~/Applications and opens it
./build.sh release   # builds a universal .zip for Apple silicon and Intel
```

Run the tests, or regenerate the images on this page:

```sh
swift test
RENDER_DIR="$PWD/docs" swift test
```

## How it works

Rings runs `claude -p /usage` every 5 minutes, right after each reset, and when you open the panel. You can change the interval in Settings. In Low Power Mode it's at least 15 minutes.

The `usage_report` field it reads is undocumented, so a future version of Claude Code could change it. If the rings stop updating, start with `UsageParser` in [`Usage.swift`](Sources/Rings/Usage.swift).

The statistics come from the session logs Claude Code keeps on your Mac, in `~/.claude/projects`, and are read only while the window is open. Hourly totals are saved in `~/Library/Application Support/Rings/tokens.json`, so they remain after Claude Code deletes old sessions. Usage on claude.ai and other devices isn't included.

## License

[MIT](LICENSE). Rings is an independent project, not affiliated with or endorsed by Anthropic.
