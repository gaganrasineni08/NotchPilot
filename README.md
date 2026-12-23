<div align="center">

<img src="docs/icon.png" width="128" alt="NotchPilot icon">

# NotchPilot

**The black gap at the top of your MacBook, finally doing something.**

Music with synced lyrics, timers, files, calendar, clipboard and Claude Code approvals,<br>
all in one sheet of Liquid Glass that opens when you point at the notch.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-native-F05138?logo=swift&logoColor=white)
![Dependencies](https://img.shields.io/badge/dependencies-none-2ea44f)
![Tracking](https://img.shields.io/badge/tracking-none-2ea44f)

<img src="docs/demo.webp" width="100%" alt="NotchPilot opening from the notch and moving between Home, Music, Weather, System, the drop shelf and a Claude Code request">

[**Install**](#install) · [**Tabs**](#fourteen-tabs) · [**Drop files**](#drop-anything-on-it) · [**Claude Code**](#approve-claude-code-from-the-notch) · [**Privacy**](#privacy)

</div>

---

## Install

Open **Terminal**, paste this line and press Return:

```bash
git clone https://github.com/gaganrasineni08/NotchPilot.git && cd NotchPilot && ./install.sh
```

It builds the app on your Mac in about a minute, puts it in Applications and opens it. Then move the pointer to your notch.

> [!NOTE]
> You need macOS 14 or later and Apple's free Command Line Tools, but not Xcode. If the tools are missing, your Mac offers to install them. When that has finished, run the line above again, or just `./install.sh` if the `NotchPilot` folder already exists.

| | |
|---|---|
| **Update** | `git pull && ./install.sh` inside the `NotchPilot` folder. Your settings stay. |
| **Start with your Mac** | Settings → General → *Open NotchPilot at login* |
| **Uninstall** | Disconnect Claude Code in Settings if you connected it, quit NotchPilot, then drag it from Applications to the Trash. |

Real Liquid Glass needs macOS 26 or later and Command Line Tools 26 or later. Without them you get a frosted look instead. No notch? NotchPilot becomes a pill at the top of the screen.

NotchPilot is built and tested on macOS 27 with an Apple silicon MacBook. Other setups should work, but haven't been tried yet.

## It works while it's closed

What's going on sits quietly on both sides of the notch.

<img src="docs/live.webp" width="100%" alt="The closed notch showing music, a focus session, a countdown, reading aloud, volume, charging, headphones and a reminder">

## Fourteen tabs

<img src="docs/hero.webp" width="100%" alt="NotchPilot open on a MacBook screen">

### Music

A turntable that spins with your song, in the colours of its cover. Lyrics follow along line by line, and clicking a line jumps to it. Works with Apple Music and Spotify.

<img src="docs/music.webp" width="100%" alt="Music tab with a glass turntable, player controls and synced lyrics">

### System

How hard your Mac is working: every core, memory, graphics, battery, storage, network and the apps using the most.

<img src="docs/stats.webp" width="100%" alt="System tab with live processor, memory, graphics, battery, storage and network readings">

### Timers

Drag a dial to set a focus session, wind up a countdown, or start the stopwatch. The time left stays beside the notch.

<img src="docs/pomodoro.webp" width="100%" alt="Timers tab with focus, countdown and stopwatch dials">

### Calendar

Your day on a departures board. **Join** a Meet, Zoom, Teams, Webex or FaceTime call in one click, or type "Dentist Friday 4pm" to add an event.

<img src="docs/calendar.webp" width="100%" alt="Calendar tab with a flip date, month view and departures board">

### And the rest

<table>
<tr>
<td width="50%"><img src="docs/home.webp" alt="Home tab"><br><b>Home</b><br>The things you check most, side by side. You choose the cards.</td>
<td width="50%"><img src="docs/weather.webp" alt="Weather tab"><br><b>Weather</b><br>A sky that matches the one outside, the hours ahead and the week.</td>
</tr>
<tr>
<td><img src="docs/tray.webp" alt="Tray tab"><br><b>Tray</b><br>Park files here and drag them out later, or AirDrop them.</td>
<td><img src="docs/converter.webp" alt="Convert tab"><br><b>Convert</b><br>Pictures, video, PDFs, documents and sound, converted on your Mac.</td>
</tr>
<tr>
<td><img src="docs/text.webp" alt="Text tab"><br><b>Text</b><br>Paste text and have it read aloud, cleaned up or rewritten.</td>
<td><img src="docs/clipboard.webp" alt="Clipboard tab"><br><b>Clipboard</b><br>What you copied, searchable and pinnable. Skips password managers.</td>
</tr>
<tr>
<td><img src="docs/todos.webp" alt="To-dos tab"><br><b>To-dos</b><br>Glass notes. Write "Call Mom at 5pm" and it reminds you.</td>
<td><img src="docs/camera.webp" alt="Mirror tab"><br><b>Mirror</b><br>Check your face, light and microphone before a call.</td>
</tr>
<tr>
<td><img src="docs/tools.webp" alt="Tools tab"><br><b>Tools</b><br>Keep awake, colour picker, QR codes, a calculator that knows units and currencies, and more.</td>
<td><img src="docs/agents.webp" alt="Agents tab"><br><b>Agents</b><br>What Claude Code and Codex have been up to.</td>
</tr>
</table>

## Drop anything on it

Start dragging a file and the notch lights up. Drop it on what you want done.

<img src="docs/drop.webp" width="100%" alt="Drop shelf with Tray, AirDrop, Convert, Copy Text, Remove Background and Compress">

Dragged text gets its own choices: read it aloud, rewrite it, or turn it into a to-do, a QR code or a note.

<details>
<summary><b>Everything the converter can do</b></summary>

<br>

| From | To |
|---|---|
| Pictures | PNG, JPG, HEIC, TIFF, PDF |
| Video | MP4, MOV, GIF, M4A |
| PDF | TXT, or a PNG or JPG of each page |
| Text, Markdown, RTF, HTML | PDF, TXT |
| Sound | M4A |

</details>

## Approve Claude Code from the notch

When Claude Code wants to run something, the notch turns amber and shows you the exact command. Allow it, deny it, or answer in the terminal as usual.

<img src="docs/request.webp" width="100%" alt="A Claude Code permission request with large Allow and Deny buttons">

Turn it on in **Settings → AI agents → Connect Claude Code**. This adds small scripts to `~/.notchpilot/` and hooks to `~/.claude/settings.json`, after saving a backup of that file. If NotchPilot isn't running, Claude Code asks in the terminal as before.

For Codex, add the line that Settings shows you to `~/.codex/config.toml`, and its finished turns appear too.

## Make it yours

- **Three materials:** Liquid Glass with a see-through slider, Notch Black, or Tinted Frost
- **Size, corners, accent colour** and three kinds of motion
- **Tabs and Home cards:** switch them off or change their order
- **Quiet when you want it:** choose what may appear beside the closed notch

| Keys | |
|---|---|
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>N</kbd> | Open or close from anywhere (you can change it) |
| <kbd>←</kbd> <kbd>→</kbd> or <kbd>1</kbd>–<kbd>9</kbd> | Switch tabs |
| <kbd>esc</kbd> | Close |

## Privacy

No account, no analytics, no tracking. Files, clipboard, calendar and camera stay on your Mac, and rewriting uses Apple's on-device model. These are the only things sent out:

| What for | Goes to | What is sent |
|---|---|---|
| Lyrics | lrclib.net | Title, artist, album and length of the song |
| Missing covers | itunes.apple.com | Title and artist, only if the player has no cover |
| Spotify covers | i.scdn.co | The cover address Spotify gives |
| Weather | open-meteo.com | Your chosen city, or your position rounded to about 1 km |
| Exchange rates | frankfurter.dev | A request for today's rates, once you type a currency |

You can switch off lyrics and missing covers in Settings.

<details>
<summary><b>What macOS may ask you</b></summary>

<br>

Every one is optional. Say no and only that feature stays empty.

| Permission | Why |
|---|---|
| Control Music and Spotify | To see what plays and press play for you |
| Calendars | To show your events and add new ones |
| Camera | For the mirror, only while it is open |
| Location | Only when you press *Use where I am now* in weather |
| Notifications | For timers and reminders |
| Desktop and Downloads | To notice new screenshots and finished downloads |

macOS may ask again after an update, because the app is built on your Mac rather than signed with an Apple developer certificate.

</details>

## For developers

NotchPilot is plain Swift, SwiftUI and AppKit, with no packages and no Xcode project.

```bash
./build.sh          # release build in build/NotchPilot.app
./build.sh debug    # adds demo data and screenshot tools
```

<details>
<summary><b>Control it from scripts, Shortcuts or Raycast</b></summary>

<br>

NotchPilot listens on your own Mac only, at `127.0.0.1:47823`.

| Address | What it does |
|---|---|
| `/open` or `/open/<tab>` | Opens the island and keeps it open |
| `/close` | Closes it |
| `/settings/<page>` | Opens a Settings page |
| `/health` | Says whether NotchPilot is running |

```bash
curl -s http://127.0.0.1:47823/open/music
```

Tabs: `home` `music` `calendar` `weather` `tray` `converter` `text` `clipboard` `pomodoro` `todos` `camera` `agents` `stats` `tools`

</details>

<details>
<summary><b>Where things are</b></summary>

<br>

| Path | |
|---|---|
| `Sources/NotchPilot/NotchController.swift` | The window, hovering, dragging and live activities |
| `Sources/NotchPilot/NotchViews.swift` | The shape, the glass and the open and closed island |
| `Sources/NotchPilot/Modules/` | The tabs and what they run on |
| `Sources/NotchPilot/Effects.swift` | Animations that run on the graphics chip |
| `Sources/NotchPilot/SettingsView.swift` | The settings window |
| `Tools/make-icon.swift` | Draws the app icon |

</details>

---

<div align="center">
<sub>Pictures use made-up demo data. The song, cover and lyrics were invented for NotchPilot.<br>
Not affiliated with Apple, Spotify, Anthropic or OpenAI.</sub>
</div>
