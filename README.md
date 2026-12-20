# NotchPilot

A native macOS app that turns your MacBook's notch into a Dynamic Island: a Home dashboard, music with synced lyrics, focus timers, a text tool that reads aloud, weather, a file tray with AirDrop and a file converter, a camera mirror, calendar join buttons, clipboard history, quick tools, and Claude Code approvals, all in a dark Liquid Glass design with a settings window to customize it.

Hover over the notch (or click it) to open the island. It springs open, then its content fades in; a floating tab bar sits underneath. While it's closed, live activities appear on both sides of the notch: the song playing, a focus or countdown timer, a stopwatch, read-aloud, your next meeting, volume changes, new screenshots, charging, and agent requests.

## Features

| Tab | What it does |
|---|---|
| **Home** | A dashboard of widgets side by side: now playing, the focus timer, sound (volume and output device), CPU and battery, weather, and the week with your next event. Pick widgets in Settings → Home. |
| **Music** | Now playing for Apple Music and Spotify: artwork, play/pause/skip, seek bar and **synced lyrics** (from [LRCLIB](https://lrclib.net)). Tap a lyric line to jump to it. |
| **Calendar** | Your next events with **Join** buttons for Google Meet, Zoom, Teams, Webex and FaceTime. The notch shows "in 3m" before a meeting starts. |
| **Tray** | Drag files onto the notch to park them, then drag them out anywhere later. Drop zone to **AirDrop** files straight away, plus a share button. |
| **Converter** | Drop a file and convert it: images → PNG/JPG/HEIC/TIFF/PDF, PDF → TXT/PNG/JPG pages, text/Markdown/RTF/HTML → PDF/TXT, video → MP4/MOV/M4A/GIF, audio → M4A. |
| **Clipboard** | Searchable clipboard history with pinning. Skips password-manager copies and stays in memory only. |
| **Weather** | Current conditions, the next 10 hours and the week for a city you choose (from [Open-Meteo](https://open-meteo.com), no key needed). °C or °F. |
| **Text** | Paste any text and **read it aloud** (pause, stop, speed, voice), see word and reading-time counts, apply 16 transforms (case, trim, sort, dedupe, slug, Base64, URL encode, pretty JSON, strip Markdown…), and on macOS 26 use on-device AI to summarize, fix grammar, shorten, rewrite, translate or draft a reply. |
| **Timers** | Focus/break Pomodoro with a drag ruler to set minutes, a countdown timer with presets, and a stopwatch with laps. All show a countdown beside the notch. |
| **To-dos** | A quick to-do list saved between launches. |
| **Mirror** | A mirrored camera preview. The camera runs only while the tab is open. |
| **AI Agents** | Approve or deny **Claude Code** tool calls from the notch (Allow / Deny / Always allow / Ask in terminal), and get "finished" alerts from Claude Code and the **Codex CLI**. |
| **System** | CPU (with a sparkline), memory, disk and battery. |
| **Tools** | Keep Awake (timed), Colour Picker with history, Dark Mode toggle, hide desktop icons, screenshot, speak the clipboard, sleep display, lock screen. |

Also included: a volume HUD in the notch, new screenshots dropped into the Tray automatically, an optional Downloads watcher, dark mode, three animation styles (bouncy, smooth, snappy), a charging and low-battery flash, trackpad haptics, Liquid Glass / Notch Black / Tinted Frost styles, accent colours, adjustable size and corner radius, module on/off switches and drag-to-reorder, hover delay, launch at login, and hide in full screen.

## Requirements

- A Mac with macOS 14 or later (Liquid Glass needs macOS 26 or later; older versions get a frosted material). It works without a notch too, as a pill at the top of the screen.
- Xcode **or** just the Command Line Tools (`xcode-select --install`).

## Build and run

```bash
./build.sh            # release build → build/NotchPilot.app
open build/NotchPilot.app
```

To keep it around, move `build/NotchPilot.app` into `/Applications` and turn on **Launch at login** in Settings.

## Connecting Claude Code

Open **Settings → AI Agents → Connect Claude Code**. This writes small hook scripts to `~/.notchpilot/` and adds `PermissionRequest`, `Stop` and `Notification` hooks to `~/.claude/settings.json` (keeping a `.notchpilot.bak` backup). When NotchPilot isn't running, the hooks print nothing and Claude Code asks in the terminal as usual.

For Codex, add the line shown in Settings to `~/.codex/config.toml`:

```toml
notify = ["/Users/<you>/.notchpilot/codex-notify.sh"]
```

## Automation

NotchPilot listens on `127.0.0.1:47823` (loopback only):

| Request | Effect |
|---|---|
| `GET /open` or `/open/<tab>` | Open (and pin) the island, e.g. `/open/pomodoro` |
| `GET /close` | Close it |
| `GET /health` | Status check |

Use these from Shortcuts, Raycast or scripts, e.g. `curl -s localhost:47823/open/calendar`.

## Permissions

NotchPilot asks for each permission only when the feature that needs it is used:
Automation (Music/Spotify, System Events for the Dark Mode and Lock tools), Calendars, Camera (Mirror tab), Notifications, and Desktop/Downloads folder access for the screenshot and download watchers.

## Project layout

```
Sources/NotchPilot/
  main.swift            app entry and menu bar item
  NotchController.swift notch panel, hover/drag detection, live activities
  NotchViews.swift      notch shape, collapsed and expanded views
  Settings.swift        user settings (UserDefaults)
  SettingsView.swift    settings window
  Local.swift           @Local property wrapper (stands in for @State) and helpers
  Modules/              Home, Music, Timers, Productivity (Pomodoro store, To-dos), Files (Tray,
                        Clipboard), Converter, TextTool, Weather, Tools (sound, keep awake,
                        watchers), System (Camera, Calendar, Battery, Stats), Agents
```
