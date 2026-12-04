# VLC Interrupter

**VLC Interrupter** is a lightweight, native macOS menu bar app that helps you stay focused by limiting how long you watch videos in VLC before getting back to work.

## Purpose

It is easy to take a quick video break in VLC and accidentally lose track of time. VLC Interrupter acts as a deliberate checkpoint:

1. It tracks only **active playback time** in VLC (pausing or closing VLC pauses the countdown without resetting it).
2. When your watch limit is reached (default: **5 minutes**), it **automatically pauses VLC**, greys out your entire screen—even over full-screen VLC—and displays a centered **"Go back to work"** alert.
3. To clear the alert state, you dismiss the overlay, do your work, and manually click **Reset Timer** in the menu bar before watching again.
4. If you dismiss the overlay and resume VLC without resetting, VLC is automatically paused again and the full-screen reminder reappears after 30 seconds.

## Features

* **Auto-Pause VLC:** Automatically pauses VLC the moment the overlay notification appears.
* **Above Full-Screen Overlay:** Uses a screen-saver-level floating overlay across all displays and Spaces so it appears above full-screen VLC videos and dims everything behind it.
* **Custom Time Limit:** Defaults to 5 minutes, and can be changed anytime from the menu bar (**Set Time Limit...** / `⌘T`). Your preference is saved automatically.
* **Live Menu Bar Countdown:** Displays remaining watch time (`▶︎ 4:32` while playing, `⏸ 4:32` while paused/idle, `⚠️ Reset VLC` once time is up).
* **Zero Background Overhead:** Does not launch VLC if it is closed; checks playback state once per second only when VLC is running.

## Requirements

* macOS with **VLC** installed (`org.videolan.vlc`)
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

## Permissions

On first run, macOS will ask for:

* **Automation (VLC):** Required so VLC Interrupter can check whether VLC is playing and pause it when time is up.
* **Notifications:** Used as a secondary system notification alongside the full-screen overlay.

## Menu Bar Controls

| Menu Item | Shortcut | Description |
| :--- | :--- | :--- |
| **Reset Timer** | `⌘R` | Resets elapsed watch time to `0:00` and clears the alert state |
| **Set Time Limit...** | `⌘T` | Sets a custom watch limit in whole minutes (default: `5`) |
| **Quit VLC Interrupter** | `⌘Q` | Exits the menu bar app |
