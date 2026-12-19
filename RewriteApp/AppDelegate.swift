import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    /// Pinned-mode plumbing: reacts to the composer's pin button, and settles the
    /// panel (snap to an edge, or spring back under the icon) after a drag.
    private var pinCancellable: AnyCancellable?
    private var settleTimer: Timer?
    private var isProgrammaticMove = false
    /// Cursor offset inside the panel at the start of an explicit drag.
    private var dragGrab: NSPoint?
    private var welcomeWindow: NSWindow?
    /// The standalone ChatGPT-style window (opened on demand). Kept alive across
    /// close so its conversation state persists; only nilled on quit.
    private var mainWindow: NSWindow?
    private var clickMonitor: Any?
    private let hotKey = HotKeyManager()

    /// The SwiftUI content is hosted ONCE and reused, so hiding/showing the glass
    /// panel preserves all in-progress state (conversation, draft, dictation).
    private var contentVC: FirstMouseHostingController<PopoverView>!
    /// The ONE quick surface: a borderless, fully transparent floating panel under
    /// the menu-bar icon. There is no popover chrome and no window background —
    /// only the SwiftUI glass elements render. (This replaced NSPopover when the
    /// popover went background-less; NSPopover always paints its own frame.)
    private var glassPanel: FloatingPanel?
    /// Live dictation must survive clicks into other apps, so while it's on we
    /// skip the auto-close paths (outside click / app deactivation).
    private var voiceActive = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        pinCancellable = SurfaceLayout.shared.$isPinned
            .dropFirst().removeDuplicates()
            .sink { [weak self] pinned in DispatchQueue.main.async { self?.pinChanged(pinned) } }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: "Rewrite")
            button.action = #selector(statusButtonClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        // First-mouse hosting so a single click registers even when the agent
        // app's panel isn't the key window (fixes "click twice to act").
        contentVC = FirstMouseHostingController(rootView: PopoverView())
        ClipboardStore.shared.start()

        registerHotKeys()
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(registerHotKeys), name: .hotKeysChanged, object: nil)
        nc.addObserver(self, selector: #selector(appResignedActive),
                       name: NSApplication.didResignActiveNotification, object: nil)
        // Voice-persistence signals from the SwiftUI content.
        nc.addObserver(self, selector: #selector(voiceStarted), name: .rewriteVoiceActivated, object: nil)
        nc.addObserver(self, selector: #selector(voiceEnded), name: .rewriteVoiceEnded, object: nil)
        nc.addObserver(self, selector: #selector(closeWindow), name: .rewriteCloseWindow, object: nil)
        nc.addObserver(self, selector: #selector(panelDragChanged), name: .rewritePanelDragChanged, object: nil)

        _ = AppUpdater.shared   // starts Sparkle + scheduled checks

        if !UserDefaults.standard.bool(forKey: "didOnboard") {
            UserDefaults.standard.set(true, forKey: "didOnboard")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.showWelcome() }
        }

        // Launch like a normal app: open the main window (Dock icon + Cmd-Tab).
        // The menu-bar ✦ stays for the quick popover + the in-place hotkey.
        showMainWindow()
    }

    /// Relaunching from Launchpad/Finder/Spotlight (or clicking the Dock icon)
    /// reopens the window even after we've dropped back to a menu-bar agent.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    @objc private func showWelcome() {
        if let w = welcomeWindow { w.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true); return }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.center()
        window.contentViewController = NSHostingController(rootView: WelcomeView(onClose: { [weak self] in
            self?.welcomeWindow?.close()
        }))
        welcomeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func registerHotKeys() {
        let s = AppSettings.shared
        let pop = HotKeyCombo.byID(s.popoverHotKeyID)
        let inPlace = HotKeyCombo.byID(s.inPlaceHotKeyID)
        hotKey.setBindings([
            .init(id: 1, keyCode: pop.keyCode, modifiers: pop.modifiers) { [weak self] in
                self?.togglePopover(nil)
            },
            .init(id: 2, keyCode: inPlace.keyCode, modifiers: inPlace.modifiers) { [weak self] in
                self?.rewriteSelectionInPlace()
            }
        ])
    }

    @objc private func statusButtonClicked() {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if isRightClick {
            showStatusMenu()
        } else {
            togglePopover(nil)
        }
    }

    private func showStatusMenu() {
        guard let button = statusItem.button else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Rewrite", action: #selector(togglePopover(_:)), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open in Window", action: #selector(showMainWindow), keyEquivalent: "n").target = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Welcome / Help", action: #selector(showWelcome), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "").target = self
        menu.addItem(withTitle: "About Rewrite", action: #selector(showAbout), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Rewrite", action: #selector(quit), keyEquivalent: "q").target = self
        let origin = NSPoint(x: 0, y: button.bounds.height + 5)
        menu.popUp(positioning: nil, at: origin, in: button)
    }

    @objc private func checkForUpdates() {
        AppUpdater.shared.checkForUpdates()
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let credits = NSAttributedString(
            string: "A private writing assistant in your menu bar.",
            attributes: [.font: NSFont.systemFont(ofSize: 11)]
        )
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Rewrite",
            .applicationVersion: version,
            .credits: credits,
            NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2026 Rewrite"
        ])
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: - Standalone ChatGPT-style window

    /// Opens (or focuses) the full app window. The app stays a menu-bar agent
    /// (LSUIElement / .accessory) the whole time — promoting it to a .regular Dock
    /// app made it own a Space, which yanked the menu-bar popover to the desktop
    /// instead of floating it over your current app. The window still opens and
    /// focuses fine as an accessory window.
    @objc func showMainWindow() {
        if let w = mainWindow {
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1000, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = "Rewrite"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false

        // Host the SwiftUI content and STOP it from driving the window size —
        // NSHostingController otherwise overrides the min/max we set (that's why the
        // width cap wasn't sticking).
        let hosting = NSHostingController(rootView: MainWindowView())
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.delegate = self

        // Like System Settings: capped width (can't be dragged wider, so the content
        // layout stays controlled) but freely resizable taller. Set AFTER the content
        // controller so they stick.
        window.minSize = NSSize(width: 820, height: 480)
        window.maxSize = NSSize(width: 1040, height: CGFloat.greatestFiniteMagnitude)
        window.setContentSize(NSSize(width: 1000, height: 680))
        window.center()
        window.setFrameAutosaveName("RewriteMainWindow")   // remembers size

        // A frame saved before the cap (or restored too wide) — clamp it now.
        if window.frame.width > Self.maxWindowWidth {
            var f = window.frame
            f.size.width = Self.maxWindowWidth
            window.setFrame(f, display: false)
        }

        mainWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Hard cap on the main window's width (System-Settings style: no wider, any taller).
    private static let maxWindowWidth: CGFloat = 1040

    /// Bulletproof width cap: clamp every resize (maxSize alone was being overridden
    /// by the SwiftUI hosting controller). Height is unconstrained here.
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === mainWindow else { return frameSize }
        return NSSize(width: min(frameSize.width, Self.maxWindowWidth), height: frameSize.height)
    }


    @objc func togglePopover(_ sender: Any?) {
        if let panel = glassPanel, panel.isVisible { hideGlassPanel() } else { showGlassPanel() }
    }

    /// The size of the invisible panel. Wider/taller than the content column so
    /// element shadows and glows render inside the window instead of clipping at
    /// its edges; content hangs from the top (right under the icon).
    private static let panelSize = NSSize(width: 424, height: 700)

    /// Shows the background-less quick surface: a transparent, borderless panel
    /// anchored under the menu-bar icon. Only the SwiftUI glass elements draw.
    private func showGlassPanel() {
        let panel: FloatingPanel
        if let existing = glassPanel {
            panel = existing
        } else {
            panel = FloatingPanel(
                contentRect: NSRect(origin: .zero, size: Self.panelSize),
                styleMask: [.borderless],
                backing: .buffered, defer: false)
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.hidesOnDeactivate = false
            panel.isMovableByWindowBackground = true
            // No window shadow: the window is invisible — each glass element
            // draws its own shadow instead.
            panel.hasShadow = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.isReleasedWhenClosed = false
            // The floating glass keeps ONE identity — smoked dark glass with light
            // text, like the reference. Materials/glass follow the WINDOW's
            // appearance (not the pixels behind them), so forcing dark makes the
            // elements read grey over a white page and near-black over a dark one —
            // never washed out light-on-light.
            panel.appearance = NSAppearance(named: .darkAqua)
            panel.contentViewController = contentVC
            panel.delegate = self   // windowDidMove → snap / spring back after a drag
            glassPanel = panel
        }

        // Position only when (re)opening, not when it's already up: under the icon
        // normally, or back where it was left when pinned.
        if !panel.isVisible {
            let frame = SurfaceLayout.shared.isPinned ? (restoredPinnedFrame() ?? anchoredPanelFrame())
                                                      : anchoredPanelFrame()
            if !SurfaceLayout.shared.isPinned { SurfaceLayout.shared.bottomAnchored = false }
            moveProgrammatically(panel, to: frame, animate: false)
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        // Re-run clipboard auto-fill + What's New on every show (orderOut doesn't
        // re-fire SwiftUI's .onAppear).
        DispatchQueue.main.async { NotificationCenter.default.post(name: .rewritePanelWillShow, object: nil) }

        // A global monitor fires for clicks that land in another app or the desktop
        // (never inside our own panel), so this closes on "click outside" — except
        // while dictation is live, which must survive clicking around.
        if clickMonitor == nil {
            clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                // Pinned (or dictating): it stays up while you work in another app.
                guard let self, !self.voiceActive, !SurfaceLayout.shared.isPinned else { return }
                self.hideGlassPanel()
            }
        }
    }

    private func hideGlassPanel() {
        if let monitor = clickMonitor { NSEvent.removeMonitor(monitor); clickMonitor = nil }
        // If dictation is live, end it cleanly so the mic is released.
        if voiceActive { NotificationCenter.default.post(name: .rewriteForceExitVoice, object: nil) }
        voiceActive = false
        glassPanel?.orderOut(nil)
    }

    /// The panel frame tucked under the menu-bar icon (centered on it, clamped to
    /// the screen), like the popover used to sit.
    private func anchoredPanelFrame() -> NSRect {
        let size = Self.panelSize
        guard let button = statusItem.button, let bwin = button.window else {
            let vis = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            return NSRect(x: vis.midX - size.width / 2, y: vis.maxY - size.height - 8,
                          width: size.width, height: size.height)
        }
        let bframe = bwin.convertToScreen(button.convert(button.bounds, to: nil))
        var x = bframe.midX - size.width / 2
        if let vis = (bwin.screen ?? NSScreen.main)?.visibleFrame {
            x = min(max(x, vis.minX + 8), vis.maxX - size.width - 8)
        }
        let y = bframe.minY - size.height - 6
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Closes the quick surface on app deactivation — except while dictation is
    /// live, which is exactly when the user is off in another app talking.
    @objc private func appResignedActive() {
        if !voiceActive && !SurfaceLayout.shared.isPinned { hideGlassPanel() }
    }

    // MARK: - Pinned mode: snap to any screen edge

    /// Gutters between the invisible panel's edge and its visible content
    /// (PopoverView pads 22pt horizontally and 14pt at the anchored end), and
    /// the gap kept between the content and the screen edge.
    private static let gutterX: CGFloat = 22
    private static let gutterY: CGFloat = 14
    private static let edgeMargin: CGFloat = 10

    private func moveProgrammatically(_ panel: NSWindow, to frame: NSRect, animate: Bool) {
        isProgrammaticMove = true
        panel.setFrame(frame, display: true, animate: animate)
        isProgrammaticMove = false
    }

    /// Fires while the user drags the panel (it's movable by any visible piece).
    /// Wait for the mouse to come up, then settle.
    func windowDidMove(_ notification: Notification) {
        guard let panel = notification.object as? NSWindow, panel === glassPanel, !isProgrammaticMove else { return }
        settleTimer?.invalidate()
        settleTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] t in
            guard NSEvent.pressedMouseButtons & 0x1 == 0 else { return }
            t.invalidate()
            self?.settleAfterDrag()
        }
    }

    /// Pinned: snap to the edge nearest where you let go. Not pinned: spring back
    /// under the menu-bar icon (the pop-out always lives there).
    /// Explicit drag from the content (tab bar / composer). Most visible pieces
    /// handle the mouse themselves, so "move by background" alone can't be relied
    /// on. Follows the cursor; windowDidMove then settles it on mouse-up.
    @objc private func panelDragChanged() {
        guard let panel = glassPanel, panel.isVisible else { return }
        let m = NSEvent.mouseLocation
        if dragGrab == nil { dragGrab = NSPoint(x: m.x - panel.frame.minX, y: m.y - panel.frame.minY) }
        guard let g = dragGrab else { return }
        panel.setFrameOrigin(NSPoint(x: m.x - g.x, y: m.y - g.y))
    }

    private func settleAfterDrag() {
        dragGrab = nil
        guard let panel = glassPanel, panel.isVisible else { return }
        if SurfaceLayout.shared.isPinned {
            snapToNearestEdge(releasePoint: NSEvent.mouseLocation)
        } else {
            moveProgrammatically(panel, to: anchoredPanelFrame(), animate: true)
        }
    }

    private func snapToNearestEdge(releasePoint p: NSPoint) {
        guard let panel = glassPanel else { return }
        let screen = NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? panel.screen ?? NSScreen.main
        guard let vis = screen?.visibleFrame else { return }
        let layout = SurfaceLayout.shared
        let m = Self.edgeMargin, gx = Self.gutterX, gy = Self.gutterY
        var f = panel.frame
        let size = f.size

        let distances: [(SurfaceLayout.Edge, CGFloat)] = [
            (.left, p.x - vis.minX), (.right, vis.maxX - p.x),
            (.top, vis.maxY - p.y), (.bottom, p.y - vis.minY),
        ]
        let edge = distances.min { $0.1 < $1.1 }?.0 ?? .top

        // Keep the visible content inside the screen horizontally.
        let minX = vis.minX + m - gx, maxX = vis.maxX - m - size.width + gx
        f.origin.x = min(max(f.origin.x, minX), maxX)

        // Where the content's top sits now (when bottom-anchored we only know the
        // release point, which is on the content).
        var contentTop = layout.bottomAnchored ? p.y + 40 : f.maxY - gy
        contentTop = min(max(contentTop, vis.minY + 260), vis.maxY - m)

        switch edge {
        case .left:   f.origin.x = minX
        case .right:  f.origin.x = maxX
        case .top:    contentTop = vis.maxY - m
        case .bottom: break
        }
        if edge == .bottom {
            layout.bottomAnchored = true            // stack hugs the bottom; grows upward
            f.origin.y = vis.minY + m - gy
        } else {
            layout.bottomAnchored = false
            f.origin.y = contentTop + gy - size.height
        }
        moveProgrammatically(panel, to: f, animate: true)
        UserDefaults.standard.set(NSStringFromPoint(f.origin), forKey: "surfacePinnedOrigin")
        UserDefaults.standard.set(edge.rawValue, forKey: "surfacePinnedEdge")
    }

    /// The last pinned spot, if it's still on a connected screen.
    private func restoredPinnedFrame() -> NSRect? {
        guard let s = UserDefaults.standard.string(forKey: "surfacePinnedOrigin") else { return nil }
        let f = NSRect(origin: NSPointFromString(s), size: Self.panelSize)
        guard NSScreen.screens.contains(where: { $0.visibleFrame.intersects(f.insetBy(dx: 60, dy: 60)) }) else { return nil }
        SurfaceLayout.shared.bottomAnchored = UserDefaults.standard.string(forKey: "surfacePinnedEdge") == SurfaceLayout.Edge.bottom.rawValue
        return f
    }

    /// The composer's pin button: pinning snaps it to the nearest edge right
    /// where it is; unpinning sends it back under the menu-bar icon.
    private func pinChanged(_ pinned: Bool) {
        guard let panel = glassPanel, panel.isVisible else { return }
        if pinned {
            snapToNearestEdge(releasePoint: NSPoint(x: panel.frame.midX, y: panel.frame.maxY - Self.gutterY - 40))
        } else {
            SurfaceLayout.shared.bottomAnchored = false
            UserDefaults.standard.removeObject(forKey: "surfacePinnedOrigin")
            UserDefaults.standard.removeObject(forKey: "surfacePinnedEdge")
            moveProgrammatically(panel, to: anchoredPanelFrame(), animate: true)
        }
    }

    // MARK: - Content signals

    @objc private func voiceStarted() { voiceActive = true }
    @objc private func voiceEnded() { voiceActive = false }

    /// The ✕ / Esc from the content: dismiss the quick surface.
    @objc private func closeWindow() { hideGlassPanel() }

    /// Menu-bar "Settings…": make sure the quick surface is showing, then switch
    /// it to the Settings panel.
    @objc private func openSettings() {
        showGlassPanel()
        // async so the content's .onReceive is subscribed before the post (on a
        // first open the panel's SwiftUI tree may not be committed yet).
        DispatchQueue.main.async { NotificationCenter.default.post(name: .rewriteShowSettings, object: nil) }
    }

    // MARK: - Rewrite selection in place (anywhere)

    private func rewriteSelectionInPlace() {
        guard TextReplacementService.ensureTrusted(prompt: true) else {
            // The system prompt (deep-link to Accessibility settings) was shown.
            return
        }
        let settings = AppSettings.shared
        let action = settings.defaultInPlaceAction
        let provider = settings.makeProvider()

        Task.detached {
            let originalClipboard = TextReplacementService.clipboardString
            guard let selection = TextReplacementService.copySelection(),
                  !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                await MainActor.run {
                    self.showError("Couldn't read any selected text. Select some text first, then press the hotkey.")
                }
                return
            }
            do {
                let raw = try await provider.stream(text: RewriteAction.wrap(selection),
                                                    systemPrompt: action.systemPrompt,
                                                    onDelta: { _ in })
                let result = RewriteAction.clean(raw)
                TextReplacementService.paste(result)
                try? await Task.sleep(nanoseconds: 400_000_000)
                TextReplacementService.restoreClipboard(originalClipboard)
                await MainActor.run {
                    settings.addHistory(actionLabel: "\(action.label) (in place)",
                                        input: selection, output: result, mode: .rewrite)
                }
            } catch {
                TextReplacementService.restoreClipboard(originalClipboard)
                await MainActor.run { self.showError("Rewrite failed: \(error.localizedDescription)") }
            }
        }
    }

    @MainActor
    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Rewrite"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}

/// Notifications the SwiftUI content sends to the host (AppDelegate) to drive
/// tear-off and dictation persistence.
extension Notification.Name {
    static let rewriteVoiceActivated   = Notification.Name("RewriteVoiceActivated")
    static let rewriteVoiceEnded       = Notification.Name("RewriteVoiceEnded")
    static let rewritePanelWillShow    = Notification.Name("RewritePanelWillShow")
    static let rewritePanelDragChanged = Notification.Name("RewritePanelDragChanged")
    static let rewriteCloseWindow       = Notification.Name("RewriteCloseWindow")
    static let rewriteShowSettings      = Notification.Name("RewriteShowSettings")
    static let rewriteForceExitVoice    = Notification.Name("RewriteForceExitVoice")
}

/// Quick-surface state shared by the host and the SwiftUI content: whether it's
/// pinned (stays up, snaps to an edge) and whether it's anchored to the bottom
/// edge (so the stack hugs the bottom and grows upward).
final class SurfaceLayout: ObservableObject {
    static let shared = SurfaceLayout()
    enum Edge: String { case left, right, top, bottom }

    @Published var isPinned: Bool {
        didSet { UserDefaults.standard.set(isPinned, forKey: "surfacePinned") }
    }
    @Published var bottomAnchored = false

    private init() { isPinned = UserDefaults.standard.bool(forKey: "surfacePinned") }
}

/// Borderless panel that can still become key for the composer + dictation, used
/// for the torn-off / voice window.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// NSHostingView that accepts the first mouse click. In a menu-bar agent app the
/// popover window often isn't key, so without this the first click on any control
/// is consumed just to activate the window ("click twice to act").
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @MainActor required init(rootView: Content) { super.init(rootView: rootView) }
    @MainActor required init?(coder: NSCoder) { super.init(coder: coder) }
}

final class FirstMouseHostingController<Content: View>: NSHostingController<Content> {
    override func loadView() { view = FirstMouseHostingView(rootView: rootView) }
}
