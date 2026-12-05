# VLC Interrupter

**VLC Interrupter** is a lightweight, native macOS menu bar app that helps you stay focused by limiting how long you watch videos in VLC—and optionally YouTube in Chrome or Safari—before getting back to work.

## Purpose

It is easy to take a quick video break while waiting on builds or AI coding agents and accidentally lose track of time. VLC Interrupter acts as a deliberate checkpoint:

1. It tracks only **active playback time** in VLC (and optionally YouTube tabs in Chrome/Safari). Pausing or closing the player pauses the countdown without resetting it.
2. When your watch limit is reached (default: **5 minutes**), it **automatically pauses playback**, greys out your entire screen—even over full-screen video—and displays a centered **"Go back to work"** alert.
3. To clear the alert state, you dismiss the overlay, do your work, and manually click **Reset Timer** in the menu bar before watching again.
4. If you dismiss the overlay and resume watching without resetting, playback is automatically paused again and the full-screen reminder reappears after 30 seconds.

## Features

* **Auto-Pause Playback:** Automatically pauses VLC (and monitored YouTube tabs in Chrome/Safari) the moment the overlay notification appears.
* **Above Full-Screen Overlay:** Uses a screen-saver-level floating overlay across all displays and Spaces so it appears above full-screen videos and dims everything behind it.
* **Optional YouTube Monitoring + Built-In Setup Assistant:** Toggle **Monitor YouTube in Chrome** and/or **Monitor YouTube in Safari** from the menu bar. If a browser setting or macOS Automation permission is missing, a floating Setup Assistant automatically detects it, brings the browser forward, and auto-verifies the moment you enable it.
* **Custom Time Limit:** Defaults to 5 minutes, and can be changed anytime from the menu bar (**Set Time Limit...** / `⌘T`). Your preferences are saved automatically.
* **Smooth Real-Time Countdown:** Disables macOS App Nap and decouples the 1-second menu bar countdown from 2-second background polling so the clock ticks smoothly without blocking the UI.
* **Zero Background Overhead:** Never launches VLC, Chrome, or Safari if they are closed.

## Requirements

* macOS with **VLC** installed (`org.videolan.vlc`), and optionally **Google Chrome** or **Safari**
* **Xcode Command Line Tools** (`xcode-select --install`) to compile the Swift source

## Build & Install

From the project folder:

```bash
chmod +x build.sh
./build.sh
rm -rf "/Applications/VLC Interrupter.app"
cp -R "VLC Interrupter.app" "/Applications/"
open "/Applications/VLC Interrupter.app"
```

## Permissions & Browser Setup

* **Automation:** macOS will ask for permission to control **VLC** (and **Google Chrome** / **Safari** if you enable YouTube monitoring).
* **Notifications:** Used as a secondary system notification alongside the full-screen overlay.
* **Google Chrome & Safari (YouTube monitoring):** Both browsers require enabling **Allow JavaScript from Apple Events** once for security reasons. When you toggle Chrome or Safari monitoring on, VLC Interrupter automatically checks the setting and opens a guided Setup Assistant if it is turned off.

## Menu Bar Controls

| Menu Item | Shortcut | Description |
| :--- | :--- | :--- |
| **Reset Timer** | `⌘R` | Resets elapsed watch time to `0:00` and clears the alert state |
| **Set Time Limit...** | `⌘T` | Sets a custom watch limit in whole minutes (default: `5`) |
| **Monitor YouTube in Chrome** | — | Toggles tracking and auto-pausing YouTube tabs in Google Chrome |
| **Monitor YouTube in Safari** | — | Toggles tracking and auto-pausing YouTube tabs in Safari |
| **Quit VLC Interrupter** | `⌘Q` | Exits the menu bar app |
