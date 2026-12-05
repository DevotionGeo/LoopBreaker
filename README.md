# LoopBreaker

**LoopBreaker** is a lightweight, native macOS menu bar app that breaks video and short-form distraction loops by limiting how long you watch **VLC**, **YouTube (Videos & Shorts)**, **Instagram (Reels & Videos)**, **TikTok**, and **Facebook (Reels & Videos)** in Chrome or Safari before getting back to work.

## Purpose

It is easy to take a quick video or Reels break while waiting on builds or AI coding agents and lose track of time. LoopBreaker acts as a deliberate checkpoint:

1. It tracks only **active playback time** in VLC and enabled browser video sites (YouTube, Instagram, TikTok, and Facebook). Pausing or closing the player pauses the countdown without resetting it.
2. When your watch limit is reached (default: **5 minutes**), it **automatically pauses playback**, dims your entire screen—even over full-screen video—and displays a centered **"Go back to work"** alert.
3. To clear the alert state, dismiss the overlay, do your work, and manually click **Reset Timer** in the menu bar before watching again.
4. If you dismiss the overlay and resume watching without resetting, playback is automatically paused again and the full-screen reminder reappears after 30 seconds.

## Features

* **Multi-Platform Tracking & Auto-Pause:** Monitors VLC plus **YouTube (Videos & Shorts)**, **Instagram (Reels & Videos)**, **TikTok**, and **Facebook (Reels & Videos)** across **Google Chrome** and **Safari**, pausing every playing `<video>` when time is up.
* **Per-Site Controls:** Toggle individual platforms on or off anytime under **Tracked Sites** in the menu bar.
* **Above Full-Screen Overlay:** Uses a screen-saver-level floating overlay across all displays and Spaces so it appears above full-screen videos and dims everything behind it.
* **Built-In Browser Setup Assistant:** Automatically detects missing **Allow JavaScript from Apple Events** toggles or macOS **Automation** permissions, guides you to the exact menu path, and auto-verifies in real time.
* **Custom Time Limit:** Defaults to 5 minutes, and can be changed anytime from the menu bar (**Set Time Limit...** / `⌘T`). Your preferences are saved automatically.
* **Smooth Real-Time Countdown:** Disables macOS App Nap and decouples the 1-second menu bar countdown from 2-second non-blocking background polling so the clock ticks smoothly without freezing the UI.
* **Zero Background Overhead:** Never launches VLC, Chrome, or Safari if they are closed.

## Requirements

* macOS with **VLC** (`org.videolan.vlc`), **Google Chrome**, and/or **Safari**
* **Xcode Command Line Tools** (`xcode-select --install`) to compile the Swift source

## Build & Install

From the project folder:

```bash
chmod +x build.sh
./build.sh
rm -rf "/Applications/LoopBreaker.app"
cp -R "LoopBreaker.app" "/Applications/"
open "/Applications/LoopBreaker.app"
```

## Permissions & Browser Setup

* **Automation:** macOS will ask for permission to control **VLC** (and **Google Chrome** / **Safari** when browser monitoring is enabled).
* **Notifications:** Used as a secondary system notification alongside the full-screen overlay.
* **Google Chrome & Safari:** Both browsers require enabling **Allow JavaScript from Apple Events** once per profile. When you toggle Chrome or Safari monitoring on, LoopBreaker automatically checks the setting and opens a guided Setup Assistant if it is turned off.

## Menu Bar Controls

| Menu Item | Shortcut | Description |
| :--- | :--- | :--- |
| **Reset Timer** | `⌘R` | Resets elapsed watch time to `0:00` and clears the alert state |
| **Set Time Limit...** | `⌘T` | Sets a custom watch limit in whole minutes (default: `5`) |
| **Monitor Videos in Chrome** | — | Toggles tracking and auto-pausing supported video sites in Google Chrome |
| **Monitor Videos in Safari** | — | Toggles tracking and auto-pausing supported video sites in Safari |
| **Tracked Sites ▸** | — | Individually enable/disable YouTube, Instagram, TikTok, and Facebook |
| **Quit LoopBreaker** | `⌘Q` | Exits the menu bar app |
