import Cocoa
import UserNotifications

class OverlayPanel: NSPanel {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onDismiss?()
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var setLimitMenuItem: NSMenuItem!
    private var timer: Timer?
    private var overlayPanels: [OverlayPanel] = []

    private let limitMinutesKey = "VLCInterrupterLimitMinutes"
    private let defaultLimitMinutes = 5
    private let nagIntervalSeconds = 30   // Repeat reminder if user resumes VLC without resetting

    private var limitMinutes: Int {
        get {
            let saved = UserDefaults.standard.integer(forKey: limitMinutesKey)
            return saved > 0 ? saved : defaultLimitMinutes
        }
        set {
            let clamped = max(1, newValue)
            UserDefaults.standard.set(clamped, forKey: limitMinutesKey)
        }
    }

    private var limitSeconds: Int {
        return limitMinutes * 60
    }

    private var playedSeconds = 0
    private var limitReached = false
    private var nagCounter = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupNotifications()
        setupMenuBar()
        startMonitoring()
    }

    // MARK: - System Notifications (Backup)

    private func setupNotifications() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error = error {
                print("Notification permission error: \(error.localizedDescription)")
            }
        }
    }

    private func sendSystemNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    // MARK: - Full-Screen Overlay Notification

    private func showOverlay(message: String) {
        // Pause VLC immediately when the overlay is triggered
        pauseVLC()

        // Avoid stacking duplicate overlays if already visible
        if !overlayPanels.isEmpty { return }

        NSSound(named: NSSound.Name("Glass"))?.play()

        for screen in NSScreen.screens {
            let frame = screen.frame
            let panel = OverlayPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )

            panel.setFrame(frame, display: true)
            panel.level = .screenSaver
            panel.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .stationary,
                .ignoresCycle
            ]
            panel.isOpaque = false
            panel.backgroundColor = NSColor(white: 0.05, alpha: 0.78)
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isFloatingPanel = true
            panel.worksWhenModal = true
            panel.alphaValue = 0.0
            panel.onDismiss = { [weak self] in
                self?.dismissOverlay()
            }

            let container = NSView(frame: NSRect(origin: .zero, size: frame.size))
            container.wantsLayer = true

            // Centered notification card
            let cardWidth: CGFloat = 460
            let cardHeight: CGFloat = 240
            let cardRect = NSRect(
                x: (frame.size.width - cardWidth) / 2,
                y: (frame.size.height - cardHeight) / 2,
                width: cardWidth,
                height: cardHeight
            )

            let card = NSView(frame: cardRect)
            card.wantsLayer = true
            card.layer?.backgroundColor = NSColor(white: 0.14, alpha: 0.96).cgColor
            card.layer?.cornerRadius = 18
            card.layer?.borderWidth = 1
            card.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
            card.layer?.shadowColor = NSColor.black.cgColor
            card.layer?.shadowOpacity = 0.45
            card.layer?.shadowRadius = 24
            card.layer?.shadowOffset = CGSize(width: 0, height: -6)

            // Title label
            let titleLabel = NSTextField(labelWithString: "Go back to work")
            titleLabel.font = NSFont.systemFont(ofSize: 28, weight: .bold)
            titleLabel.textColor = .white
            titleLabel.alignment = .center
            titleLabel.frame = NSRect(x: 24, y: cardHeight - 76, width: cardWidth - 48, height: 36)
            card.addSubview(titleLabel)

            // Body message
            let bodyLabel = NSTextField(wrappingLabelWithString: message)
            bodyLabel.font = NSFont.systemFont(ofSize: 15, weight: .regular)
            bodyLabel.textColor = NSColor.white.withAlphaComponent(0.85)
            bodyLabel.alignment = .center
            bodyLabel.frame = NSRect(x: 32, y: 84, width: cardWidth - 64, height: 68)
            card.addSubview(bodyLabel)

            // Dismiss button
            let dismissButton = NSButton(title: "Dismiss", target: self, action: #selector(dismissOverlay))
            dismissButton.bezelStyle = .rounded
            dismissButton.controlSize = .large
            dismissButton.keyEquivalent = "\r"
            let btnWidth: CGFloat = 140
            let btnHeight: CGFloat = 36
            dismissButton.frame = NSRect(
                x: (cardWidth - btnWidth) / 2,
                y: 26,
                width: btnWidth,
                height: btnHeight
            )
            card.addSubview(dismissButton)

            container.addSubview(card)
            panel.contentView = container
            panel.orderFrontRegardless()

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                panel.animator().alphaValue = 1.0
            }

            overlayPanels.append(panel)
        }
    }

    @objc private func dismissOverlay() {
        for panel in overlayPanels {
            panel.orderOut(nil)
            panel.close()
        }
        overlayPanels.removeAll()
        nagCounter = 0
    }

    // MARK: - Menu Bar UI

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()

        statusMenuItem = NSMenuItem(title: "VLC Paused/Idle (0:00 / \(limitMinutes):00)", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(NSMenuItem.separator())

        let resetItem = NSMenuItem(title: "Reset Timer", action: #selector(resetTimer), keyEquivalent: "r")
        resetItem.target = self
        menu.addItem(resetItem)

        setLimitMenuItem = NSMenuItem(title: "Set Time Limit... (\(limitMinutes) min)", action: #selector(promptForTimeLimit), keyEquivalent: "t")
        setLimitMenuItem.target = self
        menu.addItem(setLimitMenuItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit VLC Interrupter", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateMenuBarTitle(isPlaying: false)
    }

    private func updateMenuBarTitle(isPlaying: Bool) {
        let remaining = max(0, limitSeconds - playedSeconds)
        let remMin = remaining / 60
        let remSec = remaining % 60
        let remainingText = String(format: "%d:%02d", remMin, remSec)

        let playedMin = playedSeconds / 60
        let playedSec = playedSeconds % 60
        let playedText = String(format: "%d:%02d", playedMin, playedSec)
        let limitText = "\(limitMinutes):00"

        setLimitMenuItem.title = "Set Time Limit... (\(limitMinutes) min)"

        if limitReached {
            statusItem.button?.title = "⚠️ Reset VLC"
            statusMenuItem.title = "Time's up! Do your work & click Reset."
        } else if isPlaying {
            statusItem.button?.title = "▶︎ \(remainingText)"
            statusMenuItem.title = "VLC Playing (\(playedText) / \(limitText))"
        } else {
            statusItem.button?.title = "⏸ \(remainingText)"
            statusMenuItem.title = "VLC Paused/Idle (\(playedText) / \(limitText))"
        }
    }

    // MARK: - VLC Monitoring & Control

    private func startMonitoring() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func isVLCRunning() -> Bool {
        return NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "org.videolan.vlc"
        }
    }

    private func isVLCPlaying() -> Bool {
        guard isVLCRunning() else { return false }

        let scriptSource = """
        tell application "VLC"
            return playing
        end tell
        """
        var error: NSDictionary?
        if let script = NSAppleScript(source: scriptSource) {
            let result = script.executeAndReturnError(&error)
            if error == nil {
                return result.booleanValue
            }
        }
        return false
    }

    private func pauseVLC() {
        guard isVLCRunning() else { return }

        // In VLC's AppleScript dictionary, `play` toggles play/pause.
        // Checking `if playing` ensures we only pause and never unpause.
        let scriptSource = """
        tell application "VLC"
            if playing then
                play
            end if
        end tell
        """
        var error: NSDictionary?
        if let script = NSAppleScript(source: scriptSource) {
            script.executeAndReturnError(&error)
        }
    }

    private func tick() {
        let playing = isVLCPlaying()

        if limitReached {
            if playing && overlayPanels.isEmpty {
                nagCounter += 1
                if nagCounter >= nagIntervalSeconds {
                    nagCounter = 0
                    let msg = "VLC has been paused again. Do your work, then click Reset Timer in the menu bar before watching again."
                    showOverlay(message: msg)
                    sendSystemNotification(title: "Go back to work", body: msg)
                }
            }
            updateMenuBarTitle(isPlaying: playing)
            return
        }

        if playing {
            playedSeconds += 1
            if playedSeconds >= limitSeconds {
                limitReached = true
                nagCounter = 0
                let unit = limitMinutes == 1 ? "minute" : "minutes"
                let msg = "Your \(limitMinutes)-\(unit) watch limit has ended and VLC has been paused. Do your work, then click Reset Timer in the menu bar when you're ready again."
                showOverlay(message: msg)
                sendSystemNotification(title: "Go back to work", body: msg)
            }
        }

        updateMenuBarTitle(isPlaying: playing)
    }

    // MARK: - Actions

    @objc private func promptForTimeLimit() {
        dismissOverlay()
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "Set VLC Time Limit"
        alert.informativeText = "Enter the watch limit in minutes (default is 5):"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        input.stringValue = "\(limitMinutes)"
        input.placeholderString = "Minutes (e.g. 5)"
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        if alert.runModal() == .alertFirstButtonReturn {
            let trimmed = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if let minutes = Int(trimmed), minutes >= 1 {
                limitMinutes = minutes
                if playedSeconds < limitSeconds {
                    limitReached = false
                    nagCounter = 0
                }
                updateMenuBarTitle(isPlaying: isVLCPlaying())
            } else {
                let errorAlert = NSAlert()
                errorAlert.messageText = "Invalid Number"
                errorAlert.informativeText = "Please enter a whole number of minutes (1 or greater)."
                errorAlert.alertStyle = .warning
                errorAlert.addButton(withTitle: "OK")
                errorAlert.runModal()
            }
        }
    }

    @objc private func resetTimer() {
        playedSeconds = 0
        limitReached = false
        nagCounter = 0
        dismissOverlay()
        updateMenuBarTitle(isPlaying: isVLCPlaying())
    }

    @objc private func quitApp() {
        dismissOverlay()
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
