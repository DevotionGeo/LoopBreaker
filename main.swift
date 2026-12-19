import Cocoa
import UserNotifications
import os.log

enum BrowserTarget {
    case chrome
    case safari

    var displayName: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .safari: return "Safari"
        }
    }

    var shortName: String {
        switch self {
        case .chrome: return "Chrome"
        case .safari: return "Safari"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .chrome: return "com.google.Chrome"
        case .safari: return "com.apple.Safari"
        }
    }
}

enum VideoSite: String, CaseIterable {
    case youtube
    case instagram
    case tiktok
    case facebook

    var displayName: String {
        switch self {
        case .youtube: return "YouTube"
        case .instagram: return "Instagram"
        case .tiktok: return "TikTok"
        case .facebook: return "Facebook"
        }
    }

    var menuTitle: String {
        switch self {
        case .youtube: return "YouTube (Videos & Shorts)"
        case .instagram: return "Instagram (Reels & Videos)"
        case .tiktok: return "TikTok"
        case .facebook: return "Facebook (Reels & Videos)"
        }
    }

    var defaultsKey: String {
        switch self {
        case .youtube: return "LoopBreakerTrackYouTube"
        case .instagram: return "LoopBreakerTrackInstagram"
        case .tiktok: return "LoopBreakerTrackTikTok"
        case .facebook: return "LoopBreakerTrackFacebook"
        }
    }

    var urlPatterns: [String] {
        switch self {
        case .youtube: return ["youtube.com/", "youtu.be/"]
        case .instagram: return ["instagram.com/"]
        case .tiktok: return ["tiktok.com/"]
        case .facebook: return ["facebook.com/", "fb.watch/"]
        }
    }
}

enum BrowserCheckStatus: Equatable {
    case ready
    case notRunning
    case noWebTab
    case automationDenied
    case jsFromAppleEventsDisabled
    case otherError(String)
}

class OverlayPanel: NSPanel {
    var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onDismiss?()
    }
}

class SetupAssistantWindowController: NSWindowController {
    private let browser: BrowserTarget
    private let verifyHandler: (@escaping (BrowserCheckStatus) -> Void) -> Void
    private var pollTimer: Timer?

    private var statusLabel: NSTextField!
    private var instructionsLabel: NSTextField!
    private var primaryButton: NSButton!
    private var settingsButton: NSButton!
    private var checkButton: NSButton!
    private var closeButton: NSButton!

    init(browser: BrowserTarget, verifyHandler: @escaping (@escaping (BrowserCheckStatus) -> Void) -> Void) {
        self.browser = browser
        self.verifyHandler = verifyHandler

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 470, height: 270),
            styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "\(browser.displayName) Setup"
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.center()

        super.init(window: panel)
        buildUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func buildUI() {
        guard let contentView = window?.contentView else { return }
        let width = contentView.bounds.width
        let height = contentView.bounds.height

        let titleLabel = NSTextField(labelWithString: "Enable Video Monitoring in \(browser.shortName)")
        titleLabel.font = NSFont.systemFont(ofSize: 16, weight: .bold)
        titleLabel.frame = NSRect(x: 20, y: height - 42, width: width - 40, height: 24)
        contentView.addSubview(titleLabel)

        statusLabel = NSTextField(labelWithString: "Checking \(browser.shortName)...")
        statusLabel.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        statusLabel.textColor = .systemOrange
        statusLabel.frame = NSRect(x: 20, y: height - 68, width: width - 40, height: 20)
        contentView.addSubview(statusLabel)

        instructionsLabel = NSTextField(wrappingLabelWithString: defaultInstructions())
        instructionsLabel.font = NSFont.systemFont(ofSize: 13)
        instructionsLabel.textColor = .labelColor
        instructionsLabel.frame = NSRect(x: 20, y: 66, width: width - 40, height: 122)
        contentView.addSubview(instructionsLabel)

        primaryButton = NSButton(title: "Open \(browser.shortName)", target: self, action: #selector(openBrowser))
        primaryButton.bezelStyle = .rounded
        primaryButton.frame = NSRect(x: 20, y: 18, width: 125, height: 32)
        contentView.addSubview(primaryButton)

        settingsButton = NSButton(title: "Automation Settings", target: self, action: #selector(openAutomationSettings))
        settingsButton.bezelStyle = .rounded
        settingsButton.frame = NSRect(x: 152, y: 18, width: 152, height: 32)
        settingsButton.isHidden = true
        contentView.addSubview(settingsButton)

        checkButton = NSButton(title: "Check Now", target: self, action: #selector(runCheck))
        checkButton.bezelStyle = .rounded
        checkButton.frame = NSRect(x: width - 196, y: 18, width: 96, height: 32)
        contentView.addSubview(checkButton)

        closeButton = NSButton(title: "Close", target: self, action: #selector(closeAssistant))
        closeButton.bezelStyle = .rounded
        closeButton.frame = NSRect(x: width - 92, y: 18, width: 72, height: 32)
        contentView.addSubview(closeButton)
    }

    private func defaultInstructions() -> String {
        switch browser {
        case .chrome:
            return """
            Google Chrome requires a one-time menu toggle before LoopBreaker can detect or pause YouTube, Instagram, TikTok, and Facebook videos:

            1. Click "Open Chrome" below.
            2. In Chrome's top menu bar, click:
               View → Developer → Allow JavaScript from Apple Events
            3. This window will verify automatically once enabled.
            """
        case .safari:
            return """
            Safari requires a one-time Developer setting before LoopBreaker can detect or pause YouTube, Instagram, TikTok, and Facebook videos:

            1. Click "Open Safari" below and open Safari → Settings → Advanced.
            2. Check "Show features for web developers".
            3. In Safari's top menu bar, click:
               Develop → Allow JavaScript from Apple Events
            4. This window will verify automatically once enabled.
            """
        }
    }

    func present(initialStatus: BrowserCheckStatus? = nil) {
        if let status = initialStatus {
            apply(status: status)
        }
        window?.orderFrontRegardless()
        startAutoCheck()
    }

    private func startAutoCheck() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.runCheck()
        }
        if let timer = pollTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func stopAutoCheck() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    @objc private func runCheck() {
        verifyHandler { [weak self] status in
            DispatchQueue.main.async {
                self?.apply(status: status)
            }
        }
    }

    private func apply(status: BrowserCheckStatus) {
        switch status {
        case .ready:
            stopAutoCheck()
            statusLabel.stringValue = "✓ Connected! Video monitoring in \(browser.shortName) is active."
            statusLabel.textColor = .systemGreen
            instructionsLabel.stringValue = "Everything is set up properly. LoopBreaker can now track and auto-pause YouTube, Instagram Reels, TikTok, and Facebook videos in \(browser.displayName)."
            settingsButton.isHidden = true
            checkButton.isHidden = true
            closeButton.title = "Done"
            closeButton.keyEquivalent = "\r"

        case .jsFromAppleEventsDisabled:
            statusLabel.stringValue = "Action needed: \"Allow JavaScript from Apple Events\" is OFF"
            statusLabel.textColor = .systemOrange
            instructionsLabel.stringValue = defaultInstructions()
            settingsButton.isHidden = true
            checkButton.isHidden = false
            closeButton.title = "Close"

        case .automationDenied:
            statusLabel.stringValue = "Action needed: macOS Automation permission denied"
            statusLabel.textColor = .systemRed
            instructionsLabel.stringValue = """
            macOS blocked LoopBreaker from communicating with \(browser.displayName).

            1. Click "Automation Settings" below.
            2. Expand "LoopBreaker" and enable \(browser.displayName).
            3. Click "Check Now" to verify.
            """
            settingsButton.isHidden = false
            checkButton.isHidden = false
            closeButton.title = "Close"

        case .notRunning:
            statusLabel.stringValue = "Waiting: \(browser.displayName) is not open"
            statusLabel.textColor = .systemOrange
            instructionsLabel.stringValue = """
            Click "Open \(browser.shortName)" below to launch \(browser.displayName) and verify that "Allow JavaScript from Apple Events" is enabled.

            \(browser == .chrome ? "Menu path: View → Developer → Allow JavaScript from Apple Events" : "Menu path: Develop → Allow JavaScript from Apple Events")
            """
            settingsButton.isHidden = true
            checkButton.isHidden = false
            closeButton.title = "Close"

        case .noWebTab:
            statusLabel.stringValue = "Waiting: Open any webpage (e.g. YouTube) in \(browser.shortName)"
            statusLabel.textColor = .systemOrange
            instructionsLabel.stringValue = """
            Open any normal webpage (such as youtube.com) in \(browser.displayName) so LoopBreaker can verify JavaScript access.

            Make sure \(browser == .chrome ? "View → Developer → Allow JavaScript from Apple Events" : "Develop → Allow JavaScript from Apple Events") is checked.
            """
            settingsButton.isHidden = true
            checkButton.isHidden = false
            closeButton.title = "Close"

        case .otherError(let message):
            statusLabel.stringValue = "Could not verify \(browser.shortName)"
            statusLabel.textColor = .systemOrange
            instructionsLabel.stringValue = """
            \(defaultInstructions())

            Last error: \(message)
            """
            settingsButton.isHidden = true
            checkButton.isHidden = false
            closeButton.title = "Close"
        }
    }

    @objc private func openBrowser() {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleIdentifier) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config) { [weak self] _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    self?.runCheck()
                }
            }
        }
    }

    @objc private func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func closeAssistant() {
        stopAutoCheck()
        close()
    }
}

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let logger = OSLog(subsystem: "com.local.loopbreaker", category: "monitor")
    private let aryPlusBundleID = "com.release.arylive"

    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var setLimitMenuItem: NSMenuItem!
    private var aryPlusMenuItem: NSMenuItem!
    private var chromeMenuItem: NSMenuItem!
    private var safariMenuItem: NSMenuItem!
    private var siteMenuItems: [VideoSite: NSMenuItem] = [:]

    private var uiTimer: Timer?
    private var pollTimer: Timer?
    private var activityToken: NSObjectProtocol?
    private var overlayPanels: [OverlayPanel] = []
    private var setupAssistant: SetupAssistantWindowController?

    // Dedicated serial background queue so AppleScript/JXA NEVER blocks the main UI thread
    private let mediaQueue = DispatchQueue(label: "com.local.loopbreaker.media", qos: .utility)
    private var isPolling = false
    private var currentActiveSource: String? = nil
    private var lastErrorMessage: String? = nil
    private var promptedChromeSetupThisSession = false
    private var promptedSafariSetupThisSession = false

    private let limitMinutesKey = "LoopBreakerLimitMinutes"
    private let monitorARYPlusKey = "LoopBreakerMonitorARYPlus"
    private let monitorChromeKey = "LoopBreakerMonitorChrome"
    private let monitorSafariKey = "LoopBreakerMonitorSafari"
    private let defaultLimitMinutes = 5
    private let nagIntervalSeconds = 30   // Repeat reminder if user resumes playback without resetting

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

    private var monitorARYPlus: Bool {
        get {
            if UserDefaults.standard.object(forKey: monitorARYPlusKey) == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: monitorARYPlusKey)
        }
        set { UserDefaults.standard.set(newValue, forKey: monitorARYPlusKey) }
    }

    private var monitorChrome: Bool {
        get { UserDefaults.standard.bool(forKey: monitorChromeKey) }
        set { UserDefaults.standard.set(newValue, forKey: monitorChromeKey) }
    }

    private var monitorSafari: Bool {
        get { UserDefaults.standard.bool(forKey: monitorSafariKey) }
        set { UserDefaults.standard.set(newValue, forKey: monitorSafariKey) }
    }

    private func isSiteEnabled(_ site: VideoSite) -> Bool {
        if UserDefaults.standard.object(forKey: site.defaultsKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: site.defaultsKey)
    }

    private func setSiteEnabled(_ site: VideoSite, enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: site.defaultsKey)
    }

    private func enabledSites() -> [VideoSite] {
        return VideoSite.allCases.filter { isSiteEnabled($0) }
    }

    private var limitSeconds: Int {
        return limitMinutes * 60
    }

    private var playedSeconds = 0
    private var limitReached = false
    private var nagCounter = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Prevent macOS App Nap from throttling the 1-second menu bar countdown
        activityToken = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep],
            reason: "Keep menu bar countdown timer updating smoothly every second"
        )
        setupNotifications()
        setupMenuBar()
        startMonitoring()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let token = activityToken {
            ProcessInfo.processInfo.endActivity(token)
            activityToken = nil
        }
    }

    // MARK: - System Notifications (Backup)

    private func setupNotifications() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, error in
            if let error = error {
                os_log("Notification permission error: %{public}@", log: self.logger, type: .error, error.localizedDescription)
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
        // Pause VLC, ARY PLUS, and monitored browser video tabs asynchronously off the main thread
        pauseAllMediaAsync()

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

        statusMenuItem = NSMenuItem(title: "Paused/Idle (0:00 / \(limitMinutes):00)", action: nil, keyEquivalent: "")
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

        aryPlusMenuItem = NSMenuItem(title: "Monitor ARY PLUS App", action: #selector(toggleARYPlusMonitoring), keyEquivalent: "")
        aryPlusMenuItem.target = self
        aryPlusMenuItem.state = monitorARYPlus ? .on : .off
        menu.addItem(aryPlusMenuItem)

        chromeMenuItem = NSMenuItem(title: "Monitor Videos in Chrome", action: #selector(toggleChromeMonitoring), keyEquivalent: "")
        chromeMenuItem.target = self
        chromeMenuItem.state = monitorChrome ? .on : .off
        menu.addItem(chromeMenuItem)

        safariMenuItem = NSMenuItem(title: "Monitor Videos in Safari", action: #selector(toggleSafariMonitoring), keyEquivalent: "")
        safariMenuItem.target = self
        safariMenuItem.state = monitorSafari ? .on : .off
        menu.addItem(safariMenuItem)

        let sitesParentItem = NSMenuItem(title: "Tracked Sites", action: nil, keyEquivalent: "")
        let sitesSubmenu = NSMenu(title: "Tracked Sites")
        for site in VideoSite.allCases {
            let item = NSMenuItem(title: site.menuTitle, action: #selector(toggleTrackedSite(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = site.rawValue
            item.state = isSiteEnabled(site) ? .on : .off
            sitesSubmenu.addItem(item)
            siteMenuItems[site] = item
        }
        sitesParentItem.submenu = sitesSubmenu
        menu.addItem(sitesParentItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit LoopBreaker", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateMenuBarTitle(activeSource: nil)
    }

    private func updateMenuBarTitle(activeSource: String?) {
        let remaining = max(0, limitSeconds - playedSeconds)
        let remMin = remaining / 60
        let remSec = remaining % 60
        let remainingText = String(format: "%d:%02d", remMin, remSec)

        let playedMin = playedSeconds / 60
        let playedSec = playedSeconds % 60
        let playedText = String(format: "%d:%02d", playedMin, playedSec)
        let limitText = "\(limitMinutes):00"

        setLimitMenuItem.title = "Set Time Limit... (\(limitMinutes) min)"
        aryPlusMenuItem.state = monitorARYPlus ? .on : .off
        chromeMenuItem.state = monitorChrome ? .on : .off
        safariMenuItem.state = monitorSafari ? .on : .off
        for site in VideoSite.allCases {
            siteMenuItems[site]?.state = isSiteEnabled(site) ? .on : .off
        }

        if limitReached {
            statusItem.button?.title = "⚠️ Reset Timer"
            statusMenuItem.title = "Time's up! Do your work & click Reset."
        } else if let source = activeSource {
            statusItem.button?.title = "▶︎ \(remainingText)"
            statusMenuItem.title = "\(source) Playing (\(playedText) / \(limitText))"
        } else {
            statusItem.button?.title = "⏸ \(remainingText)"
            statusMenuItem.title = "Paused/Idle (\(playedText) / \(limitText))"
        }
    }

    // MARK: - Media Monitoring & Control (Decoupled 1s UI + 2s Background Polling)

    private func startMonitoring() {
        // 1-second smooth UI countdown timer on the main thread
        let uiT = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.uiTick()
        }
        uiT.tolerance = 0.05
        RunLoop.main.add(uiT, forMode: .common)
        uiTimer = uiT

        // 2-second non-blocking background poll for VLC/ARY PLUS/Chrome/Safari playback state
        let pollT = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.pollPlaybackState()
        }
        pollT.tolerance = 0.2
        RunLoop.main.add(pollT, forMode: .common)
        pollTimer = pollT

        // Run an initial check right away
        pollPlaybackState()
    }

    private func runningBundleIDs() -> Set<String> {
        return Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
    }

    private func runAppleScript(_ source: String) -> (descriptor: NSAppleEventDescriptor?, errorNumber: Int?, errorMessage: String?) {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            return (nil, nil, "Failed to initialize AppleScript")
        }
        let result = script.executeAndReturnError(&error)
        if let error = error {
            let num = error[NSAppleScript.errorNumber] as? Int
            let msg = (error[NSAppleScript.errorMessage] as? String) ?? error.description
            if msg != lastErrorMessage {
                lastErrorMessage = msg
                os_log("AppleScript error (%{public}d): %{public}@", log: logger, type: .info, num ?? 0, msg)
            }
            return (nil, num, msg)
        }
        return (result, nil, nil)
    }

    // Runs JXA via Apple's system /usr/bin/osascript binary (required for MediaRemote access on macOS 15.4+)
    private func runJXA(_ script: String, timeoutSeconds: TimeInterval = 2.0) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            semaphore.signal()
        }

        do {
            try process.run()
        } catch {
            os_log("JXA launch error: %{public}@", log: logger, type: .error, error.localizedDescription)
            return nil
        }

        if semaphore.wait(timeout: .now() + timeoutSeconds) == .timedOut {
            process.terminate()
            os_log("JXA call timed out after %.1fs", log: logger, type: .info, timeoutSeconds)
            return nil
        }

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        if process.terminationStatus != 0 {
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !errText.isEmpty && errText != lastErrorMessage {
                lastErrorMessage = errText
                os_log("JXA error (%{public}d): %{public}@", log: logger, type: .info, process.terminationStatus, errText)
            }
            return nil
        }

        return String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Builds an AppleScript snippet that maps URL variable `u` to `siteName` (or "") for enabled sites
    private func appleScriptSiteMatcher(for sites: [VideoSite]) -> String {
        guard !sites.isEmpty else { return "set siteName to \"\"" }
        var lines: [String] = ["set siteName to \"\""]
        for (idx, site) in sites.enumerated() {
            let conditions = site.urlPatterns.map { "u contains \"\($0)\"" }.joined(separator: " or ")
            let prefix = (idx == 0) ? "if" : "else if"
            lines.append("\(prefix) \(conditions) then")
            lines.append("    set siteName to \"\(site.displayName)\"")
        }
        lines.append("end if")
        return lines.joined(separator: "\n")
    }

    // MARK: - Browser Verification & Setup Assistant

    private func verifyBrowserAccess(for browser: BrowserTarget, completion: @escaping (BrowserCheckStatus) -> Void) {
        let running = runningBundleIDs().contains(browser.bundleIdentifier)
        if !running {
            completion(.notRunning)
            return
        }

        mediaQueue.async { [weak self] in
            guard let self = self else { return }

            let script: String
            switch browser {
            case .chrome:
                script = """
                with timeout of 2 seconds
                    tell application "Google Chrome"
                        if (count of windows) is 0 then return "NO_WINDOWS"
                        set targetTab to missing value
                        repeat with w in windows
                            repeat with t in tabs of w
                                try
                                    set u to URL of t
                                    if u is not missing value and (u starts with "http://" or u starts with "https://") then
                                        set targetTab to t
                                        exit repeat
                                    end if
                                end try
                            end repeat
                            if targetTab is not missing value then exit repeat
                        end repeat
                        if targetTab is missing value then
                            set targetTab to active tab of front window
                        end if
                        execute targetTab javascript "1"
                        return "OK"
                    end tell
                end timeout
                """
            case .safari:
                script = """
                with timeout of 2 seconds
                    tell application "Safari"
                        if (count of windows) is 0 then return "NO_WINDOWS"
                        set targetTab to missing value
                        repeat with w in windows
                            repeat with t in tabs of w
                                try
                                    set u to URL of t
                                    if u is not missing value and (u starts with "http://" or u starts with "https://") then
                                        set targetTab to t
                                        exit repeat
                                    end if
                                end try
                            end repeat
                            if targetTab is not missing value then exit repeat
                        end repeat
                        if targetTab is missing value then return "NO_WEB_TAB"
                        do JavaScript "1" in targetTab
                        return "OK"
                    end tell
                end timeout
                """
            }

            let res = self.runAppleScript(script)
            let status = self.classifyBrowserCheck(result: res)
            completion(status)
        }
    }

    private func classifyBrowserCheck(result: (descriptor: NSAppleEventDescriptor?, errorNumber: Int?, errorMessage: String?)) -> BrowserCheckStatus {
        if let str = result.descriptor?.stringValue {
            if str == "OK" { return .ready }
            if str == "NO_WINDOWS" || str == "NO_WEB_TAB" { return .noWebTab }
        }

        if result.errorNumber == -1743 {
            return .automationDenied
        }

        if let msg = result.errorMessage {
            let lower = msg.lowercased()
            if lower.contains("apple events") || lower.contains("turned off") || lower.contains("develop") {
                return .jsFromAppleEventsDisabled
            }
            if lower.contains("chrome://") || lower.contains("cannot access") {
                // Chrome only reaches URL restriction checks if Apple Events JS is already enabled
                return .ready
            }
            return .otherError(msg)
        }

        return .otherError("Unknown verification error.")
    }

    private func presentSetupAssistantIfNeeded(for browser: BrowserTarget, status: BrowserCheckStatus) {
        guard status != .ready else { return }
        setupAssistant?.close()
        let assistant = SetupAssistantWindowController(browser: browser) { [weak self] completion in
            self?.verifyBrowserAccess(for: browser, completion: completion)
        }
        setupAssistant = assistant
        assistant.present(initialStatus: status)
    }

    // MARK: - Playback Checks & Pause

    private func checkVLCPlaying() -> Bool {
        let script = """
        with timeout of 2 seconds
            tell application "VLC"
                return playing
            end tell
        end timeout
        """
        return runAppleScript(script).descriptor?.booleanValue ?? false
    }

    private func pauseVLC() {
        let script = """
        with timeout of 2 seconds
            tell application "VLC"
                if playing then
                    play
                end if
            end tell
        end timeout
        """
        _ = runAppleScript(script)
    }

    private func checkARYPlusPlaying() -> Bool {
        let jxa = """
        (() => {
            try {
                ObjC.import("Foundation");
                const loaded = $.NSBundle.bundleWithPath("/System/Library/PrivateFrameworks/MediaRemote.framework/").load;
                if (!loaded) return JSON.stringify({ ok: false, err: "load_failed" });
                const req = $.NSClassFromString("MRNowPlayingRequest");
                if (!req) return JSON.stringify({ ok: false, err: "no_req" });
                let bid = "";
                try {
                    const path = req.localNowPlayingPlayerPath;
                    const client = path ? path.client : null;
                    if (client && client.bundleIdentifier) {
                        bid = String(ObjC.unwrap(client.bundleIdentifier) || "");
                    }
                } catch (_) {}
                if (bid !== "\(aryPlusBundleID)") {
                    return JSON.stringify({ ok: true, bid, isPlaying: false });
                }
                let rawIsPlaying = null;
                let rate = null;
                try {
                    const v = req.localIsPlaying;
                    if (typeof v === "boolean") rawIsPlaying = v;
                    else if (typeof v === "number") rawIsPlaying = v !== 0;
                } catch (_) {}
                try {
                    const item = req.localNowPlayingItem;
                    const info = item ? item.nowPlayingInfo : null;
                    if (info) {
                        const r = info.valueForKey("kMRMediaRemoteNowPlayingInfoPlaybackRate");
                        if (r !== null && r !== undefined) {
                            const n = Number(ObjC.unwrap(r));
                            if (!Number.isNaN(n)) rate = n;
                        }
                    }
                } catch (_) {}
                let isPlaying = false;
                if (rawIsPlaying !== null) {
                    isPlaying = rawIsPlaying;
                } else if (rate !== null) {
                    isPlaying = rate > 0;
                }
                return JSON.stringify({ ok: true, bid, isPlaying, rawIsPlaying, rate });
            } catch (e) {
                return JSON.stringify({ ok: false, err: String(e) });
            }
        })();
        """

        guard let output = runJXA(jxa, timeoutSeconds: 2.0),
              let data = output.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }

        if let ok = obj["ok"] as? Bool, !ok {
            let errMsg = "ARY PLUS MediaRemote check failed: \(obj["err"] ?? "unknown")"
            if errMsg != lastErrorMessage {
                lastErrorMessage = errMsg
                os_log("%{public}@", log: logger, type: .info, errMsg)
            }
            return false
        }

        return (obj["isPlaying"] as? Bool) ?? false
    }

    private func pauseARYPlus() {
        let jxa = """
        (() => {
            try {
                ObjC.import("Foundation");
                const loaded = $.NSBundle.bundleWithPath("/System/Library/PrivateFrameworks/MediaRemote.framework/").load;
                if (!loaded) return JSON.stringify({ ok: false, err: "load_failed" });
                const req = $.NSClassFromString("MRNowPlayingRequest");
                if (!req) return JSON.stringify({ ok: false, err: "no_req" });
                let bid = "";
                try {
                    const path = req.localNowPlayingPlayerPath;
                    const client = path ? path.client : null;
                    if (client && client.bundleIdentifier) {
                        bid = String(ObjC.unwrap(client.bundleIdentifier) || "");
                    }
                } catch (_) {}
                if (bid !== "\(aryPlusBundleID)") {
                    return JSON.stringify({ ok: false, err: "not_active", bid });
                }
                ObjC.bindFunction("MRMediaRemoteSendCommand", ["bool", ["int", "id"]]);
                const sent = $.MRMediaRemoteSendCommand(1, $.NSDictionary.dictionary);
                return JSON.stringify({ ok: true, sent: Boolean(sent), bid });
            } catch (e) {
                return JSON.stringify({ ok: false, err: String(e) });
            }
        })();
        """
        if let output = runJXA(jxa, timeoutSeconds: 2.0) {
            os_log("ARY PLUS pause result: %{public}@", log: logger, type: .info, output)
        }
    }

    private let jsCheckPlaying = "Array.from(document.querySelectorAll('video')).some(v => !v.paused && !v.ended && v.readyState > 2)"
    private let jsPauseAll = "document.querySelectorAll('video').forEach(v => { try { v.pause(); } catch(e) {} })"

    private func checkChromePlaying(sites: [VideoSite]) -> (siteName: String?, setupStatus: BrowserCheckStatus?) {
        guard !sites.isEmpty else { return (nil, nil) }
        let matcher = appleScriptSiteMatcher(for: sites)

        let script = """
        with timeout of 2 seconds
            tell application "Google Chrome"
                if (count of windows) is 0 then return "NONE"
                set allURLs to URL of tabs of windows
                repeat with wIdx from 1 to count of allURLs
                    set winURLs to item wIdx of allURLs
                    repeat with tIdx from 1 to count of winURLs
                        set u to item tIdx of winURLs
                        if u is not missing value then
                            \(matcher)
                            if siteName is not "" then
                                set targetTab to tab tIdx of window wIdx
                                if loading of targetTab is false then
                                    try
                                        set isPlaying to execute targetTab javascript "\(jsCheckPlaying)"
                                        if isPlaying is true then return "PLAYING:" & siteName
                                    on error errMsg number errNum
                                        if errMsg contains "Apple Events" or errMsg contains "turned off" then
                                            return "JS_DISABLED"
                                        end if
                                    end try
                                end if
                            end if
                        end if
                    end repeat
                end repeat
                return "NONE"
            end tell
        end timeout
        """
        let res = runAppleScript(script)
        if res.errorNumber == -1743 {
            return (nil, .automationDenied)
        }
        if let str = res.descriptor?.stringValue {
            if str.hasPrefix("PLAYING:") {
                return (String(str.dropFirst("PLAYING:".count)), nil)
            }
            if str == "JS_DISABLED" {
                return (nil, .jsFromAppleEventsDisabled)
            }
        }
        return (nil, nil)
    }

    private func pauseChrome(sites: [VideoSite]) {
        guard !sites.isEmpty else { return }
        let matcher = appleScriptSiteMatcher(for: sites)

        let script = """
        with timeout of 2 seconds
            tell application "Google Chrome"
                if (count of windows) is 0 then return
                set allURLs to URL of tabs of windows
                repeat with wIdx from 1 to count of allURLs
                    set winURLs to item wIdx of allURLs
                    repeat with tIdx from 1 to count of winURLs
                        try
                            set u to item tIdx of winURLs
                            if u is not missing value then
                                \(matcher)
                                if siteName is not "" then
                                    set targetTab to tab tIdx of window wIdx
                                    if loading of targetTab is false then
                                        execute targetTab javascript "\(jsPauseAll)"
                                    end if
                                end if
                            end if
                        end try
                    end repeat
                end repeat
            end tell
        end timeout
        """
        _ = runAppleScript(script)
    }

    private func checkSafariPlaying(sites: [VideoSite]) -> (siteName: String?, setupStatus: BrowserCheckStatus?) {
        guard !sites.isEmpty else { return (nil, nil) }
        let matcher = appleScriptSiteMatcher(for: sites)

        let script = """
        with timeout of 2 seconds
            tell application "Safari"
                if (count of windows) is 0 then return "NONE"
                set allURLs to URL of tabs of windows
                repeat with wIdx from 1 to count of allURLs
                    set winURLs to item wIdx of allURLs
                    repeat with tIdx from 1 to count of winURLs
                        set u to item tIdx of winURLs
                        if u is not missing value then
                            \(matcher)
                            if siteName is not "" then
                                set targetTab to tab tIdx of window wIdx
                                try
                                    set isPlaying to do JavaScript "\(jsCheckPlaying)" in targetTab
                                    if isPlaying is true then return "PLAYING:" & siteName
                                on error errMsg number errNum
                                    if errMsg contains "Apple Events" or errMsg contains "Develop" then
                                        return "JS_DISABLED"
                                    end if
                                end try
                            end if
                        end if
                    end repeat
                end repeat
                return "NONE"
            end tell
        end timeout
        """
        let res = runAppleScript(script)
        if res.errorNumber == -1743 {
            return (nil, .automationDenied)
        }
        if let str = res.descriptor?.stringValue {
            if str.hasPrefix("PLAYING:") {
                return (String(str.dropFirst("PLAYING:".count)), nil)
            }
            if str == "JS_DISABLED" {
                return (nil, .jsFromAppleEventsDisabled)
            }
        }
        return (nil, nil)
    }

    private func pauseSafari(sites: [VideoSite]) {
        guard !sites.isEmpty else { return }
        let matcher = appleScriptSiteMatcher(for: sites)

        let script = """
        with timeout of 2 seconds
            tell application "Safari"
                if (count of windows) is 0 then return
                set allURLs to URL of tabs of windows
                repeat with wIdx from 1 to count of allURLs
                    set winURLs to item wIdx of allURLs
                    repeat with tIdx from 1 to count of winURLs
                        try
                            set u to item tIdx of winURLs
                            if u is not missing value then
                                \(matcher)
                                if siteName is not "" then
                                    set targetTab to tab tIdx of window wIdx
                                    do JavaScript "\(jsPauseAll)" in targetTab
                                end if
                            end if
                        end try
                    end repeat
                end repeat
            end tell
        end timeout
        """
        _ = runAppleScript(script)
    }

    private func pauseAllMediaAsync() {
        let running = runningBundleIDs()
        let activeSites = enabledSites()
        let shouldPauseVLC = running.contains("org.videolan.vlc")
        let shouldPauseARYPlus = monitorARYPlus && running.contains(aryPlusBundleID)
        let shouldPauseChrome = monitorChrome && !activeSites.isEmpty && running.contains("com.google.Chrome")
        let shouldPauseSafari = monitorSafari && !activeSites.isEmpty && running.contains("com.apple.Safari")

        mediaQueue.async { [weak self] in
            guard let self = self else { return }
            if shouldPauseVLC { self.pauseVLC() }
            if shouldPauseARYPlus { self.pauseARYPlus() }
            if shouldPauseChrome { self.pauseChrome(sites: activeSites) }
            if shouldPauseSafari { self.pauseSafari(sites: activeSites) }
        }
    }

    private func pollPlaybackState() {
        guard !isPolling else { return }

        let running = runningBundleIDs()
        let activeSites = enabledSites()
        let checkVLC = running.contains("org.videolan.vlc")
        let checkARYPlus = monitorARYPlus && running.contains(aryPlusBundleID)
        let checkChrome = monitorChrome && !activeSites.isEmpty && running.contains("com.google.Chrome")
        let checkSafari = monitorSafari && !activeSites.isEmpty && running.contains("com.apple.Safari")

        if !checkVLC && !checkARYPlus && !checkChrome && !checkSafari {
            currentActiveSource = nil
            return
        }

        isPolling = true
        mediaQueue.async { [weak self] in
            guard let self = self else { return }

            var source: String? = nil
            var chromeIssue: BrowserCheckStatus? = nil
            var safariIssue: BrowserCheckStatus? = nil

            if checkVLC && self.checkVLCPlaying() {
                source = "VLC"
            }

            if source == nil && checkARYPlus && self.checkARYPlusPlaying() {
                source = "ARY PLUS"
            }

            if source == nil && checkChrome {
                let res = self.checkChromePlaying(sites: activeSites)
                if let siteName = res.siteName {
                    source = "\(siteName) (Chrome)"
                } else if let issue = res.setupStatus {
                    chromeIssue = issue
                }
            }

            if source == nil && checkSafari {
                let res = self.checkSafariPlaying(sites: activeSites)
                if let siteName = res.siteName {
                    source = "\(siteName) (Safari)"
                } else if let issue = res.setupStatus {
                    safariIssue = issue
                }
            }

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.isPolling = false
                self.currentActiveSource = source

                if let issue = chromeIssue, !self.promptedChromeSetupThisSession {
                    self.promptedChromeSetupThisSession = true
                    self.presentSetupAssistantIfNeeded(for: .chrome, status: issue)
                } else if let issue = safariIssue, !self.promptedSafariSetupThisSession {
                    self.promptedSafariSetupThisSession = true
                    self.presentSetupAssistantIfNeeded(for: .safari, status: issue)
                }
            }
        }
    }

    private func uiTick() {
        let playing = (currentActiveSource != nil)

        if limitReached {
            if playing && overlayPanels.isEmpty {
                nagCounter += 1
                if nagCounter >= nagIntervalSeconds {
                    nagCounter = 0
                    let msg = "Playback has been paused again. Do your work, then click Reset Timer in the menu bar before watching again."
                    showOverlay(message: msg)
                    sendSystemNotification(title: "Go back to work", body: msg)
                }
            }
            updateMenuBarTitle(activeSource: currentActiveSource)
            return
        }

        if playing {
            playedSeconds += 1
            if playedSeconds >= limitSeconds {
                limitReached = true
                nagCounter = 0
                let unit = limitMinutes == 1 ? "minute" : "minutes"
                let msg = "Your \(limitMinutes)-\(unit) watch limit has ended and playback has been paused. Do your work, then click Reset Timer in the menu bar when you're ready again."
                showOverlay(message: msg)
                sendSystemNotification(title: "Go back to work", body: msg)
            }
        }

        updateMenuBarTitle(activeSource: currentActiveSource)
    }

    // MARK: - Actions

    @objc private func toggleARYPlusMonitoring() {
        monitorARYPlus.toggle()
        updateMenuBarTitle(activeSource: currentActiveSource)
        pollPlaybackState()
    }

    @objc private func toggleChromeMonitoring() {
        monitorChrome.toggle()
        updateMenuBarTitle(activeSource: currentActiveSource)

        if monitorChrome {
            promptedChromeSetupThisSession = false
            verifyBrowserAccess(for: .chrome) { [weak self] status in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if status != .ready {
                        self.promptedChromeSetupThisSession = true
                        self.presentSetupAssistantIfNeeded(for: .chrome, status: status)
                    } else {
                        self.pollPlaybackState()
                    }
                }
            }
        }
    }

    @objc private func toggleSafariMonitoring() {
        monitorSafari.toggle()
        updateMenuBarTitle(activeSource: currentActiveSource)

        if monitorSafari {
            promptedSafariSetupThisSession = false
            verifyBrowserAccess(for: .safari) { [weak self] status in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if status != .ready {
                        self.promptedSafariSetupThisSession = true
                        self.presentSetupAssistantIfNeeded(for: .safari, status: status)
                    } else {
                        self.pollPlaybackState()
                    }
                }
            }
        }
    }

    @objc private func toggleTrackedSite(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let site = VideoSite(rawValue: raw) else { return }
        let nextState = !isSiteEnabled(site)
        setSiteEnabled(site, enabled: nextState)
        updateMenuBarTitle(activeSource: currentActiveSource)
        pollPlaybackState()
    }

    @objc private func promptForTimeLimit() {
        dismissOverlay()
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "Set Watch Time Limit"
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
                updateMenuBarTitle(activeSource: currentActiveSource)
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
        updateMenuBarTitle(activeSource: currentActiveSource)
    }

    @objc private func quitApp() {
        dismissOverlay()
        setupAssistant?.close()
        NSApplication.shared.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
