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
