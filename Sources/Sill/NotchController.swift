import AppKit
import Combine
import SwiftUI

/// A container that only accepts clicks inside the island silhouette. Without
/// it, the invisible canvas swallows every click near the top of the
/// screen — including your menu bar.
///
/// This wraps the hosting view rather than subclassing `NSHostingView`. Apple
/// documents `NSHostingView` as a class but does not commit to it being `open`,
/// and its initialisers are `required`; subclassing it is a bet on an
/// unpublished detail. `NSView` is unambiguously subclassable, so the container
/// takes the override and the hosting view stays stock.
final class PassthroughContainerView: NSView {
    /// Clickable region in SCREEN coordinates.
    ///
    /// Deliberately not window coordinates: `hitTest(_:)` receives its point in
    /// the *superview's* space, and for a window's contentView that superview is
    /// a private frame view whose flippedness is not contractual. Comparing
    /// against the global pointer position sidesteps the question entirely.
    var interactiveScreenRect: NSRect = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard interactiveScreenRect.contains(NSEvent.mouseLocation) else { return nil }
        return super.hitTest(point)
    }
}

final class NotchPanel: NSPanel {
    /// Must be true, or SwiftUI's Buttons never see a click. A panel with
    /// .nonactivatingPanel becomes key *without* activating the app, so this
    /// does not steal focus from whatever you were doing.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// Near a screen edge part of the (invisible) canvas is off screen;
    /// AppKit must not "helpfully" push it back.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Lets the very first click work while another app is in front. Without
/// it macOS 26 spends that click on giving the panel focus.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchController {
    private var panel: NotchPanel?
    private var container: PassthroughContainerView?
    private var viewModel: NotchViewModel?
    private var hoverTimer: Timer?
    private var collapseWorkItem: DispatchWorkItem?
    private var scrollMonitor: Any?
    private var scrollAccumulatorY: CGFloat = 0
    private var scrollAccumulatorX: CGFloat = 0
    private var lastScrollGestureAt: Date = .distantPast
    private var lastPageSwitchAt: Date = .distantPast
    private let systemVolume = SystemVolume()
    private var volumeHideWorkItem: DispatchWorkItem?
    private var deadlineHideWorkItem: DispatchWorkItem?
    private var mailHideWorkItem: DispatchWorkItem?
    private var downloadHideWorkItem: DispatchWorkItem?
    private var eyeBreakHideWorkItem: DispatchWorkItem?
    private var joinHideWorkItem: DispatchWorkItem?
    private var chordHideWorkItem: DispatchWorkItem?
    private let reminderCard = ReminderCardController()
    private var reminderTimer: Timer?
    /// Active-use seconds counted toward the next reminder ("only while
    /// working" mode).
    private var reminderActiveSeconds: TimeInterval = 0
    private let eyeBreaks = EyeBreakMonitor()
    private var settingsObservers = Set<AnyCancellable>()
    /// True while hidden because something is full screen.
    private var hiddenForFullScreen = false
    private var fullScreenTimer: Timer?
    /// Counts hover ticks, to run the slower "which display is the pointer
    /// on" check every 10th tick (twice a second) instead of 20 times.
    private var hoverTickCount = 0
    private var settings: SillSettings { .shared }
    /// Distant past whenever no force-expand grace period is active — see
    /// `tickHover`'s `.expanded` case. Shared across every trigger that
    /// force-opens the panel outside the normal click/hover flow —
    /// `handlePhaseChanged`, `handleChargingChanged`, and
    /// `handleBatteryThreshold` — rather than each keeping its own
    /// separate timestamp, since they all need the exact same protection:
    /// the very next hover tick (50ms later) seeing the cursor outside
    /// `detectionRect` and immediately undoing the force-open before it was
    /// ever seen.
    private var forcedExpandUntil: Date = .distantPast

    /// A press on the island that may turn into a move or a resize.
    private struct Drag {
        enum Kind { case move, resize(ResizeEdges) }
        var kind: Kind
        var startMouse: NSPoint
        var startRect: NSRect
        var active = false
    }
    private var drag: Drag?
    private var dragMonitor: Any?
    private var releasedTicks = 0
    private var lastScrollEventAt: TimeInterval = 0
    private let snapPreview = SnapPreview()
    /// The side the panel will cover if it's let go now.
    private var snapTarget: FreePlacement.Side?
    /// A click that ended a drag must not also open or close the island.
    private var ignoreTapUntil: Date = .distantPast
    private var showingResizeCursor = false

    func start() {
        let geometry = NotchGeometry.current()
        let viewModel = NotchViewModel(geometry: geometry)
        self.viewModel = viewModel

        buildPanel(geometry: geometry, viewModel: viewModel)
        viewModel.media.start()
        viewModel.battery.start()
        viewModel.clipboardHistory.start()
        // CPU/RAM only appear on the open panel, so they're only measured
        // while it's open (see setState).
        startHoverTracking()
        startScrollTracking()
        startDragTracking()
        startVolumeTracking()
        startChargingTracking()
        startBatteryThresholdTracking()
        startDeadlineTracking()
        startPomodoroTracking()
        startMailTracking()
        startDownloadsTracking()
        startEyeBreakTracking()
        startSleepTracking()
        startDisplayTracking()
        startMIDITracking()
        startReminderTracking()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    func toggle() {
        guard let viewModel, Date() > ignoreTapUntil else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            setState(viewModel.state == .expanded ? .collapsed : .expanded)
        }
    }

    func diagnostics() -> String {
        guard let viewModel else { return "Sill: not started" }
        let g = viewModel.geometry
        let np = viewModel.media.nowPlaying
        return """
        Sill diagnostics
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        screens: \(NSScreen.screens.count)
        screen frame: \(NSStringFromRect(g.screenFrame))
        hardware notch: \(g.hasHardwareNotch)
        notch size: \(g.notchSize.width) x \(g.notchSize.height)
        island rect: \(NSStringFromRect(viewModel.islandScreenRect))
        state: \(viewModel.state)
        panel level: \(panel?.level.rawValue ?? -1)
        ignores mouse events: \(panel?.ignoresMouseEvents.description ?? "n/a")  (should read true whenever the cursor is away from the island — if this is stuck false, the panel is blocking clicks across its whole canvas)
        now playing: \(np.map { "\($0.app) — \($0.title) — \($0.artist) — playing=\($0.isPlaying)" } ?? "none")
        artwork loaded: \(viewModel.media.artwork != nil)
        media error: \(viewModel.media.lastError ?? "none")
        battery: \(viewModel.battery.percentage.map(String.init) ?? "n/a")
        swipe accumulator: x=\(scrollAccumulatorX) y=\(scrollAccumulatorY) (either crosses ±36 to trigger; whichever's larger wins — Y is expand/collapse, X is page switch while expanded)
        expanded page: \(viewModel.expandedPage) (0 = media, 1 = status, 2 = timer, 3 = utility) — visible pages: \(viewModel.visiblePages)
        staged files: \(viewModel.stagedFiles.count)
        login item: \(LoginItem.status.rawValue) (0 not registered, 1 enabled, 2 needs approval, 3 not found) — in Applications: \(LoginItem.isInApplicationsFolder)
        eye breaks: \(settings.eyeBreaks ? "on" : "off"), haptics: \(settings.haptics ? "on" : "off")
        display mode: \(settings.displayMode) (0 built-in, 1 main, 2 pointer) — hide in full screen: \(settings.hideInFullScreen), hidden now: \(hiddenForFullScreen)
        keep awake: \(KeepAwake.shared.statusText ?? "off") — background paused (screen asleep/locked): \(backgroundPaused)
        next event: \(viewModel.calendarDeadlines.nextEvent.map { "\($0.title) — meeting link: \($0.meetingURL != nil)" } ?? "none")
        look: glow \(settings.glowEnabled ? "on" : "off"), colour \(settings.glowColor), panel \(viewModel.panel.size) at text scale \(viewModel.panel.scale), moved: \(g.free.map { "\($0)" } ?? "no")
        volume HUD: \(viewModel.volumeHUD.map { "value=\($0.value) muted=\($0.muted)" } ?? "hidden")
        battery.isCharging: \(viewModel.battery.isCharging)
        deadline HUD: \(viewModel.deadlineHUD.map { "showing (\($0.title))" } ?? "hidden") — Calendar access denied: \(viewModel.calendarDeadlines.authorizationDenied), Reminders access denied: \(viewModel.calendarDeadlines.remindersAuthorizationDenied), next deadline: \(viewModel.calendarDeadlines.nextDeadline?.title ?? "none"), upcoming count: \(viewModel.calendarDeadlines.upcoming.count)
        mail HUD: \(viewModel.mailHUD.map { "showing (\($0))" } ?? "hidden") — unread: \(viewModel.mailChecker.unreadCount.map(String.init) ?? "unknown"), last error: \(viewModel.mailChecker.lastError ?? "none")
        download HUD: \(viewModel.downloadHUD.map { "showing (\($0.lastPathComponent))" } ?? "hidden") — most recent: \(viewModel.downloadsWatcher.newestFile?.lastPathComponent ?? "none")
        CPU: \(viewModel.systemMonitor.cpuUsagePercent.map { "\($0)%" } ?? "unknown"), memory: \(viewModel.systemMonitor.memoryUsagePercent.map { "\($0)%" } ?? "unknown")
        battery health: \(viewModel.battery.maxCapacityPercent.map { "\($0)%" } ?? "unknown"), cycle count: \(viewModel.battery.cycleCount.map(String.init) ?? "unknown")
        clipboard history: \(viewModel.clipboardHistory.items.count) item(s)
        quick note length: \(viewModel.quickNote.text.count) character(s)
        pomodoro: preset=\(viewModel.pomodoro.activePreset.name) running=\(viewModel.pomodoro.isRunning) phase=\(viewModel.pomodoro.phase.label) remaining=\(Int(viewModel.pomodoro.remaining))s presets=\(viewModel.pomodoro.presets.count)
        forced-expand grace active: \(Date() < forcedExpandUntil) (shared across a Pomodoro phase completing, a charging change, and a battery threshold — see `forcedExpandUntil`)
        """
    }

    // MARK: - Panel

    private func buildPanel(geometry: NotchGeometry, viewModel: NotchViewModel) {
        let rect = geometry.canvas, size = rect.size

        let panel = NotchPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // The island is always dark, so its text fields and menus must be
        // too, also when the Mac is in Light mode.
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.hasShadow = false
        panel.isMovable = false
        // NSPanel defaults this to true — leave it and the island vanishes the
        // moment another app comes forward, which is always.
        panel.hidesOnDeactivate = false
        // Starts OUT of the event stream entirely. Overriding hitTest on our own
        // content view (below) only controls which of *our* subviews claim a
        // click — it does not make the window transparent to clicks from the
        // WindowServer's point of view. Since this panel sits above the menu
        // bar and covers a wide invisible canvas, leaving ignoresMouseEvents
        // false here means EVERY click across that canvas — including on the
        // real menu bar underneath — gets swallowed by this window, whether or
        // not anything inside claims it. tickHover() below is what actually
        // grants and revokes click acceptance, based on where the cursor is.
        panel.ignoresMouseEvents = true
        // Needed for SwiftUI's .onHover inside a window that is rarely key.
        panel.acceptsMouseMovedEvents = true
        // One level above the menu bar itself, so the island can draw over it.
        // NSWindow.Level.mainMenu is the exact AppKit constant for the menu bar
        // (raw value 24) — no need to round-trip through CGWindowLevelForKey.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let root = NotchView(viewModel: viewModel, onTap: { [weak self] in self?.toggle() })
        let host = FirstClickHostingView(rootView: root)
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]

        let container = PassthroughContainerView(frame: NSRect(origin: .zero, size: size))
        container.addSubview(host)
        panel.contentView = container

        self.panel = panel
        self.container = container
        panel.orderFrontRegardless()
        updateInteractiveRect()
        Log.debug("panel at \(NSStringFromRect(rect)) level \(panel.level.rawValue)")
    }

    /// Puts the island (and the window it lives in) somewhere, together.
    private func place(_ geometry: NotchGeometry) {
        guard let viewModel, let panel else { return }
        viewModel.geometry = geometry
        panel.setFrame(geometry.canvas, display: true)
        updateInteractiveRect()
    }

    func returnToNotch() {
        FreePlacement.clearSaved()
        screensChanged()
    }

    @objc private func screensChanged() {
        drag = nil
        offerSnap(nil)
        // Leave the panel closed while moving it between displays.
        if viewModel?.state != .collapsed { animate { setState(.collapsed) } }
        let geometry = NotchGeometry.current()
        place(geometry)
        Log.debug("screens changed; notch \(geometry.notchSize)")
    }

    // MARK: - State

    private func setState(_ new: NotchState) {
        guard let viewModel, viewModel.state != new else { return }
        // Always reopen on the media page — remembering the last-viewed page
        // across an open/close cycle would mean occasionally landing on the
        // battery page with no idea why.
        if new == .expanded {
            // First VISIBLE page — media unless it's been hidden in Settings.
            viewModel.expandedPage = viewModel.visiblePages.first ?? 0
            Haptics.tick()
        }
        viewModel.state = new

        // Only measure/poll what's visible: fast music updates and CPU/RAM
        // while the island is open, slow or nothing while it's closed.
        viewModel.media.setFastPolling(new != .collapsed)
        if new == .expanded {
            viewModel.systemMonitor.start()
        } else if new == .collapsed {
            viewModel.systemMonitor.stop()
        }

        if new == .collapsed {
            // Shrink the click target only once the spring has settled, or the
            // pointer falls through the island while it is still visibly there.
            collapseWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.updateInteractiveRect() }
            collapseWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.42, execute: work)
        } else {
            // Grow it immediately, for the mirror-image reason.
            collapseWorkItem?.cancel()
            collapseWorkItem = nil
            updateInteractiveRect()
        }
    }

    private func updateInteractiveRect() {
        guard let viewModel, let container else { return }
        container.interactiveScreenRect = viewModel.islandScreenRect.insetBy(dx: -14, dy: -2)
    }

    // MARK: - Hover

    /// Polling `NSEvent.mouseLocation` at 20 Hz instead of installing a global
    /// mouse-moved monitor: no permissions required, and it keeps working while
    /// another app is frontmost.
    private func startHoverTracking() {
        let t = Timer(timeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            self?.tickHover()
        }
        RunLoop.main.add(t, forMode: .common)
        hoverTimer = t
    }

    private func tickHover() {
        guard let viewModel, let panel, !hiddenForFullScreen else { return }
        // Mid-press: stay put and keep receiving the mouse.
        if drag != nil {
            // Safety net, in case the mouse-up never reached us.
            // (Not at once: this can run just before a mouse-up that's
            // already on its way, which must still be seen as a drag's.)
            releasedTicks = NSEvent.pressedMouseButtons & 1 == 0 ? releasedTicks + 1 : 0
            if releasedTicks > 6 { endDrag() }
            return
        }
        releasedTicks = 0
        let mouse = NSEvent.mouseLocation

        // "Follow the pointer" display mode: move the island to the display
        // the pointer is on — only while it's closed, so it never jumps
        // away from under you mid-use.
        hoverTickCount += 1
        if hoverTickCount % 10 == 0,
           settings.displayMode == SillSettings.DisplayMode.pointer.rawValue,
           viewModel.state == .collapsed,
           let screen = NotchGeometry.screenUnderPointer(),
           screen.frame != viewModel.geometry.screenFrame {
            screensChanged()
            return
        }

        // Detection rect for state transitions, computed once so both the
        // transition logic below and the click-acceptance gate agree on it.
        let detectionRect: NSRect
        switch viewModel.state {
        case .collapsed:
            // The *collapsed* rect explicitly, not currentSize — currentSize
            // happens to equal it in this branch, but that's coincidence, and a
            // future reorder of these cases would silently break it.
            detectionRect = viewModel.screenRect(for: viewModel.compact(viewModel.collapsedSize))
                .insetBy(dx: viewModel.geometry.isFree ? -5 : -26, dy: -6)
        case .peeking:
            detectionRect = viewModel.hoverScreenRect
        case .expanded:
            // Generous margin so you can overshoot the play button without the
            // panel slamming shut mid-click.
            let slack: CGFloat = viewModel.side != nil ? 7 : (viewModel.geometry.isFree ? 34 : 60)
            detectionRect = viewModel.islandScreenRect.insetBy(dx: -slack, dy: -slack)
        }
        updateResizeHint(mouse)

        let hovered = viewModel.stagedFile(at: mouse)
        if viewModel.hoveredFile != hovered {
            withAnimation(.easeOut(duration: 0.12)) { viewModel.hoveredFile = hovered }
        }

        // The actual click-through mechanism. Overriding hitTest on our content
        // view only decides which of OUR subviews claim a click within this
        // window — it does not make the window transparent to clicks at the
        // WindowServer level. With ignoresMouseEvents left false, this panel
        // would swallow every click across its whole canvas, including on the
        // real menu bar underneath, whether or not anything inside claims it.
        // NSEvent.mouseLocation is a global read independent of this flag, so
        // toggling it here doesn't blind the hover logic below.
        panel.ignoresMouseEvents = !detectionRect.contains(mouse)

        switch viewModel.state {
        case .collapsed:
            if detectionRect.contains(mouse) { animate { setState(.peeking) } }
            // Collapsed no longer varies with media — this is just cheap upkeep
            // in case the underlying screen geometry changed.
            updateInteractiveRect()

        case .peeking:
            if !detectionRect.contains(mouse) { animate { setState(.collapsed) } }

        case .expanded:
            // Right after a force-open (a Pomodoro phase completing, a
            // charging change, a battery threshold), the cursor is almost
            // certainly nowhere near the island — none of these have
            // anything to do with where your mouse happens to be. Without
            // this, the very next tick (50ms later) would see the cursor
            // outside detectionRect and immediately collapse the panel
            // again, undoing the force-open before you ever saw it.
            if Date() < forcedExpandUntil { return }
            // Covering a side it behaves like a window: it stays until
            // you close it.
            if viewModel.side != nil { return }
            if !detectionRect.contains(mouse) { animate { setState(.collapsed) } }
        }
    }

    private func animate(_ body: () -> Void) {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            body()
        }
    }

    // MARK: - Moving and resizing

    /// Watches presses on our own window before SwiftUI sees them. A press
    /// only becomes a drag after 5pt of movement; until then it's left
    /// alone, so clicks on the island work as before.
    private func startDragTracking() {
        dragMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            guard let self, let panel = self.panel, event.window === panel else { return event }
            switch event.type {
            case .leftMouseDown:
                // Focus first, so this click counts (see FirstClickHostingView).
                if !panel.isKeyWindow { panel.makeKey() }
                self.releasedTicks = 0
                self.drag = self.dragStarting(at: NSEvent.mouseLocation)
                // Pulling an edge is never also a click on what's under it.
                if case .resize = self.drag?.kind { return nil }
                return event
            case .leftMouseDragged:
                return self.continueDrag(to: NSEvent.mouseLocation) ? nil : event
            case .leftMouseUp:
                guard let drag = self.drag else { return event }
                self.endDrag()
                if case .resize = drag.kind { return nil }
                guard drag.active else { return event }
                // Release far outside, so a button that travelled along
                // under the pointer doesn't count this as a click.
                return NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -10_000, y: -10_000),
                                          modifierFlags: event.modifierFlags, timestamp: event.timestamp,
                                          windowNumber: event.windowNumber, context: nil,
                                          eventNumber: event.eventNumber, clickCount: 0, pressure: 0)
            default:
                return event
            }
        }
    }

    private func dragStarting(at mouse: NSPoint) -> Drag? {
        guard let viewModel else { return nil }
        let rect = viewModel.islandScreenRect
        guard rect.insetBy(dx: -7, dy: -7).contains(mouse) else { return nil }
        guard viewModel.state == .expanded else {
            // Files on the shelf are dragged out, not the island.
            if viewModel.stagedFile(at: mouse) != nil { return nil }
            return Drag(kind: .move, startMouse: mouse, startRect: rect)
        }
        let edges = ResizeEdges.at(mouse, in: rect, docked: !viewModel.geometry.isFree, side: viewModel.side)
        if !edges.isEmpty { return Drag(kind: .resize(edges), startMouse: mouse, startRect: rect) }
        // The open panel moves by the strip along its top.
        if mouse.y > rect.maxY - viewModel.panelTopInset { return Drag(kind: .move, startMouse: mouse, startRect: rect) }
        return nil
    }

    /// Returns true while the event belongs to a move or resize.
    private func continueDrag(to mouse: NSPoint) -> Bool {
        guard let viewModel, var drag else { return false }
        let dx = mouse.x - drag.startMouse.x, dy = mouse.y - drag.startMouse.y
        if !drag.active {
            guard hypot(dx, dy) > 5 else { return false }
            drag.active = true
            viewModel.hoveredFile = nil
            Haptics.tick()
        }
        self.drag = drag

        switch drag.kind {
        case .move:
            // Pulled off a side it was covering: back to its own size, with
            // its bar under the pointer.
            if viewModel.state == .expanded, viewModel.side != nil,
               let screen = NotchGeometry.screenUnderPointer() {
                let area = FreePlacement.area(of: screen), size = viewModel.freestandingPanel.size
                let rect = NSRect(x: mouse.x - size.width / 2, y: mouse.y + 8 - size.height, width: size.width, height: size.height)
                self.drag?.startMouse = mouse
                self.drag?.startRect = rect
                animate { place(NotchGeometry.free(FreePlacement(rect: rect, in: area), on: screen, roomy: true)) }
                return true
            }
            // The display under the pointer, so it can be carried across.
            guard let screen = NotchGeometry.screenUnderPointer() else { return true }
            let area = FreePlacement.area(of: screen)
            var target = drag.startRect.offsetBy(dx: dx, dy: dy)
            if viewModel.state != .expanded {
                // Leaving the notch the island turns into a smaller pill;
                // keep the pointer on it wherever it was grabbed.
                let wasFree = viewModel.geometry.isFree
                if !wasFree { place(NotchGeometry.free(FreePlacement(rect: target, in: area), on: screen, roomy: true)) }
                let size = viewModel.currentSize
                let grab = drag.startMouse.x - drag.startRect.midX
                let limit = size.width / 2 - 10
                let offset = min(max(grab, -limit), limit)
                target = NSRect(x: mouse.x - offset - size.width / 2,
                                y: target.midY - size.height / 2,
                                width: size.width, height: size.height)
            }
            place(NotchGeometry.free(FreePlacement(rect: target, in: area), on: screen, roomy: true))
            // An open panel pushed against a side offers to cover it.
            var side: FreePlacement.Side?
            if viewModel.state == .expanded {
                if mouse.x < screen.frame.minX + 14 { side = .left }
                if mouse.x > screen.frame.maxX - 14 { side = .right }
            }
            offerSnap(side)
        case .resize(let edges):
            resize(edges, from: drag.startRect, dx: dx, dy: dy)
        }
        return true
    }

    private func resize(_ edges: ResizeEdges, from start: NSRect, dx: CGFloat, dy: CGFloat) {
        guard let viewModel else { return }
        if let side = viewModel.side,
           let screen = NSScreen.screens.first(where: { $0.frame == viewModel.geometry.screenFrame }), let free = viewModel.geometry.free {
            let room = viewModel.geometry.tileArea.width - 16
            settings.sideWidth = Double(min(max(start.width + (side == .left ? dx : -dx), 324), room * 0.8) / room)
            place(NotchGeometry.free(free, on: screen, roomy: true))
            return
        }
        // At the notch the panel stays centred, so both sides move.
        let sides: CGFloat = viewModel.geometry.isFree ? 1 : 2
        var width = start.width, height = start.height
        if edges.contains(.left) { width -= dx * sides }
        if edges.contains(.right) { width += dx * sides }
        if edges.contains(.top) { height += dy }
        if edges.contains(.bottom) { height -= dy }
        let size = PanelLayout(width: width, height: height, screen: viewModel.geometry.isFree ? viewModel.geometry.freeArea.size : viewModel.geometry.screenFrame.size,
                               notch: viewModel.geometry.isFree ? nil : viewModel.geometry.notchSize.height + 2).size
        settings.setPanelSize(size)

        if viewModel.geometry.isFree,
           let screen = NSScreen.screens.first(where: { $0.frame == viewModel.geometry.screenFrame }) {
            // The opposite edge stays where it is.
            let rect = NSRect(x: edges.contains(.left) ? start.maxX - size.width : (edges.contains(.right) ? start.minX : start.midX - size.width / 2),
                              y: edges.contains(.top) ? start.minY : start.maxY - size.height,
                              width: size.width, height: size.height)
            place(NotchGeometry.free(FreePlacement(rect: rect, in: viewModel.geometry.freeArea), on: screen, roomy: true))
            // Stretched large at a side of the screen: offer to cover it.
            let now = viewModel.islandScreenRect, room = viewModel.geometry.tileArea
            var side: FreePlacement.Side?
            if now.height > room.height * 0.7 || now.width > room.width * 0.42 {
                let left = now.minX - room.minX, right = room.maxX - now.maxX
                if min(left, right) < 26 { side = left <= right ? .left : .right }
            }
            offerSnap(side)
        }
        updateInteractiveRect()
    }

    /// Shows (or removes) the highlighted area the panel would drop into.
    private func offerSnap(_ side: FreePlacement.Side?) {
        guard let viewModel, let panel, side != snapTarget else { return }
        snapTarget = side
        if let side {
            snapPreview.show(viewModel.geometry.tile(side, fraction: 0.5), from: viewModel.islandScreenRect, below: panel.level)
            Haptics.tick()
        } else {
            snapPreview.hide()
        }
    }

    /// Covers a side of the screen. The pill it closes into waits at that
    /// edge, level with the pointer.
    private func snap(to side: FreePlacement.Side, on screen: NSScreen) {
        guard let viewModel else { return }
        let area = FreePlacement.area(of: screen), size = viewModel.compact(viewModel.collapsedSize)
        let y = min(max(NSEvent.mouseLocation.y, area.minY + area.height * 0.15), area.maxY - area.height * 0.15)
        var placement = FreePlacement(rect: NSRect(x: side == .left ? area.minX : area.maxX - size.width, y: y - size.height / 2,
                                                   width: size.width, height: size.height), in: area)
        placement.side = side
        settings.sideWidth = 0.5
        placement.save(on: screen)
        animate { place(NotchGeometry.free(placement, on: screen)) }
        Haptics.tick()
        Log.debug("covers the \(side.rawValue) side")
    }

    private func endDrag() {
        guard let viewModel, let drag else { return }
        self.drag = nil
        let target = snapTarget
        snapTarget = nil
        snapPreview.hide()
        guard drag.active else { return }
        ignoreTapUntil = Date().addingTimeInterval(0.25)
        // A moment's grace, so the panel doesn't snap shut on release.
        forcedExpandUntil = Date().addingTimeInterval(0.6)
        guard let free = viewModel.geometry.free,
              let screen = NSScreen.screens.first(where: { $0.frame == viewModel.geometry.screenFrame }) else { return }

        if let target {
            // It got big only to get here; coming off again it should be
            // the size it was.
            if case .resize = drag.kind { settings.setPanelSize(drag.startRect.size) }
            snap(to: target, on: screen)
            return
        }

        // Dropped on the notch: back home.
        if case .move = drag.kind {
            let home = NotchGeometry.atNotch(of: screen)
            let mouse = NSEvent.mouseLocation
            if abs(mouse.x - home.notchCenterX) < home.notchSize.width / 2 + 40,
               mouse.y > screen.frame.maxY - home.notchSize.height - 24 {
                FreePlacement.clearSaved()
                Haptics.tick()
                animate { place(home) }
                return
            }
        }
        // Let go against a side of the screen, the closed pill sits right at
        // that edge rather than where the middle of the island happened to be.
        var home = free
        if free.side == nil {
            let rect = viewModel.islandScreenRect, area = viewModel.geometry.freeArea
            let half = viewModel.compact(viewModel.collapsedSize).width / 2 + FreePlacement.margin
            if rect.minX - area.minX < 12 { home.centerX = area.minX + half }
            else if area.maxX - rect.maxX < 12 { home.centerX = area.maxX - half }
        }
        home.save(on: screen)
        place(NotchGeometry.free(home, on: screen))
        Log.debug("moved to \(free)")
    }

    private func updateResizeHint(_ mouse: NSPoint) {
        guard let viewModel else { return }
        let edges = viewModel.state == .expanded
            ? ResizeEdges.at(mouse, in: viewModel.islandScreenRect, docked: !viewModel.geometry.isFree, side: viewModel.side) : []
        if viewModel.resizeEdges != edges { viewModel.resizeEdges = edges }
        if !edges.isEmpty {
            edges.cursor.set()
            showingResizeCursor = true
        } else if showingResizeCursor {
            NSCursor.arrow.set()
            showingResizeCursor = false
        }
    }

    // MARK: - Scroll (swipe to expand/collapse)

    /// Two-finger swipe as an alternate way to open and close the island — the
    /// same "expand with a click or swipe" real Dynamic-Island-style notch
    /// apps offer. A local event monitor rather than overriding `scrollWheel`
    /// on the container view: SwiftUI's `NSHostingView` sits between the
    /// container and the cursor, and whether an unhandled scroll event climbs
    /// the responder chain back up to the container is an assumption I can't
    /// verify without a compiler. A local monitor sees the event regardless of
    /// which view in our own window would have received it, and only fires for
    /// events already being dispatched to one of our windows — which, thanks
    /// to `tickHover`'s `ignoresMouseEvents` toggle, only happens while the
    /// cursor is already over the island.
    private func startScrollTracking() {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event)
            return event
        }
    }

    private func handleScroll(_ event: NSEvent) {
        guard let viewModel else { return }

        // True for trackpad and Magic Mouse gestures, false for a physical
        // mouse wheel's notched clicks — a plain scroll wheel nudging the
        // island open by accident would be a strange surprise, so only the
        // "two-finger" gesture counts.
        guard event.hasPreciseScrollingDeltas else { return }

        // Momentum/inertial events — the trackpad's own "keep gliding after
        // you lift your fingers" effect, the same thing that makes a scroll
        // view coast to a stop instead of halting instantly. These carry
        // real, precise deltas and would otherwise accumulate exactly like
        // genuine touch input, which is what let a strong swipe's decaying
        // momentum tail keep crossing the threshold and firing MORE page
        // switches or expand/collapse well after fingers had actually left
        // the trackpad. Only active touch counts here.
        guard event.momentumPhase.isEmpty else { return }

        // A fresh gesture (fingers just touched the trackpad) restarts both
        // accumulators, so one continuous swipe can't rack up enough distance
        // in one direction, overshoot, and then also trigger the reverse.
        // A pause also starts a new swipe.
        let pause = event.timestamp - lastScrollEventAt
        lastScrollEventAt = event.timestamp
        if event.phase.contains(.began) || pause > 0.35 {
            scrollAccumulatorX = 0
            scrollAccumulatorY = 0
        }
        scrollAccumulatorX += event.scrollingDeltaX
        scrollAccumulatorY += event.scrollingDeltaY

        let threshold: CGFloat = 36

        // You always swipe AWAY from the edge the island sits at to open it,
        // and back towards that edge to close it: down from the notch, up
        // from the bottom, left from the right side, right from the left.
        // The other direction changes page.
        //
        // With natural scrolling (the default) a positive delta means the
        // fingers moved down, or right.
        let edge = viewModel.edge
        let away: CGFloat, along: CGFloat
        switch edge {
        case .top: (away, along) = (scrollAccumulatorY, scrollAccumulatorX)
        case .bottom: (away, along) = (-scrollAccumulatorY, scrollAccumulatorX)
        case .left: (away, along) = (scrollAccumulatorX, scrollAccumulatorY)
        case .right: (away, along) = (-scrollAccumulatorX, scrollAccumulatorY)
        }

        // Changing page. Only when this direction clearly dominates, so a
        // slightly slanted swipe can't do both, and never on a side panel,
        // which shows every page already.
        if viewModel.state == .expanded, viewModel.side == nil,
           abs(along) > threshold, abs(along) > abs(away),
           Date().timeIntervalSince(lastPageSwitchAt) > 0.5 {
            // Scrolling through a long note isn't a swipe.
            if edge.isSide, isOverScrollableText(event) { return }
            lastPageSwitchAt = Date()
            // Leftover drift from this same swipe must not close the panel.
            lastScrollGestureAt = Date()
            let direction = along > 0 ? -1 : 1
            scrollAccumulatorX = 0
            scrollAccumulatorY = 0
            // Steps through the VISIBLE pages only, in order, wrapping.
            let pages = viewModel.visiblePages
            guard pages.count > 1 else { return }
            let position = pages.firstIndex(of: viewModel.expandedPage) ?? 0
            viewModel.expandedPage = pages[(position + direction + pages.count) % pages.count]
            Haptics.tick()
            return
        }

        guard abs(away) > abs(along), abs(away) > threshold,
              Date().timeIntervalSince(lastScrollGestureAt) > 0.5 else { return }
        let open = viewModel.state == .expanded
        guard (away > 0) != open else { return }
        if open, !edge.isSide, isOverScrollableText(event) { return }
        lastScrollGestureAt = Date()
        lastPageSwitchAt = Date()
        scrollAccumulatorX = 0
        scrollAccumulatorY = 0
        // After closing by swipe the pointer is often no longer on the pill.
        animate { setState(open ? .collapsed : .expanded) }
    }

    /// Over text that has more lines than fit, so a swipe there scrolls it.
    private func isOverScrollableText(_ event: NSEvent) -> Bool {
        var view = panel?.contentView?.hitTest(event.locationInWindow)
        while let current = view {
            if let scroll = current as? NSScrollView, let content = scroll.documentView {
                return content.frame.height > scroll.contentSize.height + 1
            }
            view = current.superview
        }
        return false
    }

    // MARK: - Volume HUD

    private func startVolumeTracking() {
        systemVolume.onChange = { [weak self] reading in
            self?.handleVolumeChange(reading)
        }
        systemVolume.start()
    }

    private func handleVolumeChange(_ reading: SystemVolume.Reading) {
        guard let viewModel, settings.volumePopup else { return }

        animate { viewModel.volumeHUD = reading }
        updateInteractiveRect()

        // Auto-hide after macOS's own volume OSD duration, roughly — cancel
        // and reschedule on every change, so holding a volume key down keeps
        // it on screen instead of flickering closed mid-gesture.
        volumeHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.animate { self?.viewModel?.volumeHUD = nil }
            self?.updateInteractiveRect()
        }
        volumeHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: work)
    }

    // MARK: - Charging HUD

    private func startChargingTracking() {
        guard let viewModel else { return }
        viewModel.battery.onChargingChanged = { [weak self] _ in
            self?.forceExpandToStatusPage()
        }
    }

    // MARK: - Battery threshold HUD

    private func startBatteryThresholdTracking() {
        guard let viewModel else { return }
        viewModel.battery.onLowBattery = { [weak self] _ in
            self?.forceExpandToStatusPage()
        }
        viewModel.battery.onOptimalChargeReached = { [weak self] in
            self?.forceExpandToStatusPage()
        }
    }

    /// Replaces an earlier separate "status bubble" popup element entirely
    /// — requested as smoother and simpler than debugging that bubble's own
    /// animation further, on the reasoning that the panel's own expand
    /// already has a proven-smooth spring, while the bubble's untested
    /// gooey blur/contrast effect didn't. Exact same grace-period pattern
    /// as `handlePhaseChanged`: force `.expanded`, hold it open regardless
    /// of cursor position via `forcedExpandUntil`, then let the normal
    /// hover-based collapse logic in `tickHover` take back over once the
    /// grace period ends — which is what actually produces the "drops
    /// down automatically, then goes back on its own" behavior that was
    /// asked for, with no separate hide-timer of its own to manage.
    /// Targets the status page specifically (index 1) rather than a
    /// dedicated view of its own — it already shows the battery ring,
    /// percentage, and charging bolt, so there's nothing new to build here;
    /// a low-battery warning naturally reads as "battery page opened,
    /// number is red" without needing separate wording for the occasion.
    private func forceExpandToStatusPage() {
        guard let viewModel, settings.batteryPopup, settings.isPageVisible(1) else { return }
        // Don't cover half the screen to say this.
        if viewModel.side != nil {
            showNotice(icon: viewModel.battery.isCharging ? "bolt.fill" : "battery.25", label: viewModel.battery.percentage.map { "\($0)%" } ?? "Battery")
            return
        }
        // Shorter grace window than a Pomodoro phase completing (5s) —
        // these fire more often and matter less individually, so holding
        // the panel open just as long would be more intrusive than useful,
        // especially if several thresholds cross in quick succession
        // during a fast drain.
        forcedExpandUntil = Date().addingTimeInterval(3)
        animate {
            setState(.expanded)
            viewModel.expandedPage = 1
        }
    }

    /// A short notice on the closed island.
    private func showNotice(icon: String, label: String) {
        guard let viewModel else { return }
        let event = NotchViewModel.ConfirmationEvent(icon: icon, label: label, confirms: false)
        animate { viewModel.confirmationHUD = event }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard self?.viewModel?.confirmationHUD == event else { return }
            self?.animate { self?.viewModel?.confirmationHUD = nil }
        }
    }

    // MARK: - Deadline HUD

    private func startDeadlineTracking() {
        guard let viewModel else { return }
        // Both triggers show the same popup — the "something's coming up"
        // 24-hour notice and the "30 minutes left" reminder differ in when
        // they fire and what the relative-time text says, not in how
        // they're displayed. Two separate HUD styles felt like more
        // ceremony than the actual difference between them warranted.
        viewModel.calendarDeadlines.onNewDeadlineApproaching = { [weak self] deadline in
            self?.handleNewDeadline(deadline)
        }
        viewModel.calendarDeadlines.onDeadlineReminderDue = { [weak self] deadline in
            self?.handleNewDeadline(deadline)
        }
        viewModel.calendarDeadlines.onMeetingStarting = { [weak self] event in
            self?.handleMeetingStarting(event)
        }
        viewModel.calendarDeadlines.start()
    }

    // MARK: - Join HUD

    /// A call with a meeting link is about to start: a tappable pop-up
    /// (tap = join), held for 15 s, with a soft sound.
    private func handleMeetingStarting(_ event: CalendarDeadlines.Deadline) {
        guard let viewModel, settings.joinPopup else { return }
        NSSound(named: "Tink")?.play()
        animate { viewModel.joinHUD = event }
        updateInteractiveRect()
        joinHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.animate { self?.viewModel?.joinHUD = nil }
            self?.updateInteractiveRect()
        }
        joinHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
    }

    private func handleNewDeadline(_ deadline: CalendarDeadlines.Deadline) {
        guard let viewModel, settings.deadlinePopup else { return }

        animate { viewModel.deadlineHUD = deadline }
        updateInteractiveRect()

        // Longer than volume/charging (4s vs. 2s) — reading an assignment
        // title takes more than a glance at a percentage.
        deadlineHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.animate { self?.viewModel?.deadlineHUD = nil }
            self?.updateInteractiveRect()
        }
        deadlineHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }

    // MARK: - Mail HUD

    private func startMailTracking() {
        guard let viewModel else { return }
        viewModel.mailChecker.onNewMail = { [weak self] count in
            self?.handleNewMail(count)
        }
        viewModel.mailChecker.start()
    }

    private func handleNewMail(_ count: Int) {
        guard let viewModel, settings.mailPopup else { return }

        animate { viewModel.mailHUD = count }
        updateInteractiveRect()

        mailHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.animate { self?.viewModel?.mailHUD = nil }
            self?.updateInteractiveRect()
        }
        mailHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: work)
    }

    // MARK: - Downloads HUD

    private func startDownloadsTracking() {
        guard let viewModel else { return }
        viewModel.downloadsWatcher.onNewFile = { [weak self] url in
            self?.handleNewDownload(url)
        }
        viewModel.downloadsWatcher.start()
    }

    private func handleNewDownload(_ url: URL) {
        guard let viewModel, settings.downloadsPopup else { return }

        animate { viewModel.downloadHUD = url }
        updateInteractiveRect()

        downloadHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.animate { self?.viewModel?.downloadHUD = nil }
            self?.updateInteractiveRect()
        }
        downloadHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
    }

    // MARK: - Pomodoro HUD

    /// Only wires the phase-change callback — unlike the passive monitors
    /// (battery, calendar, volume) which start themselves immediately, the
    /// timer itself stays idle until the person presses Start on the timer
    /// page. There's nothing to observe until they've deliberately begun a
    /// session.
    private func startPomodoroTracking() {
        guard let viewModel else { return }
        viewModel.pomodoro.onPhaseChanged = { [weak self] in
            self?.handlePhaseChanged()
        }
    }

    private func handlePhaseChanged() {
        guard let viewModel else { return }

        // Audible completion signal — there was none before this; the force-
        // expand alone is easy to miss if you're not looking at the screen
        // at that exact moment. "Glass" is a fixed choice, not user
        // configurable — there's no settings UI in Sill to pick a different
        // one from, though `NSSound(named:)` accepts any of the standard
        // system alert sounds (Basso, Blow, Bottle, Frog, Funk, Glass, Hero,
        // Morse, Ping, Pop, Purr, Sosumi, Submarine, Tink) if this isn't the
        // one you'd want.
        NSSound(named: "Glass")?.play()

        // A timer break is a real rest — restart the eye-break clock.
        if viewModel.pomodoro.isBreakLike { eyeBreaks.reset() }

        // Opening the timer page is optional (Settings); the sound isn't.
        guard settings.timerPopup, settings.isPageVisible(2) else { return }
        if viewModel.side != nil { showNotice(icon: "timer", label: viewModel.pomodoro.phase.label); return }

        // Held open regardless of cursor position for 5 seconds — see the
        // grace-period check in tickHover's `.expanded` case for why this is
        // necessary rather than just calling setState(.expanded) alone.
        forcedExpandUntil = Date().addingTimeInterval(5)

        // setState(.expanded) MUST run before the explicit page assignment,
        // not after — setState resets expandedPage to 0 internally every
        // time it transitions to .expanded (see setState's own comment: "so
        // it never surprises you by opening on the page you happened to
        // leave it on last time"). Setting the page first and calling
        // setState second, as an earlier version of this did, meant that
        // reset silently overwrote the page assignment a moment later —
        // which is exactly why this was opening to the media page instead
        // of the timer page. Both mutations stay in the same animation
        // block regardless of order, so it slides smoothly to the timer
        // page whether the panel was collapsed, peeking, or already
        // expanded on a different page when the phase completed.
        animate {
            setState(.expanded)
            // Timer page moved from index 3 to index 2 when the page count
            // was consolidated from 6 down to 4 (media, status, timer,
            // utility) — this index needs to track that ordering.
            viewModel.expandedPage = 2
        }
    }

    // MARK: - Eye breaks (20-20-20)

    private func startEyeBreakTracking() {
        guard let viewModel else { return }
        eyeBreaks.shouldRemind = { [weak self] in
            guard let self, self.settings.eyeBreaks else { return false }
            // Already resting in a timer break — no need to nag.
            return !(viewModel.pomodoro.isRunning && viewModel.pomodoro.isBreakLike)
        }
        eyeBreaks.onBreakDue = { [weak self] in self?.handleEyeBreak() }
        eyeBreaks.start()
    }

    /// A quiet pop-up (no sound) that counts down 20 seconds. Like the other
    /// pop-ups it only shows on the collapsed island, so it never covers an
    /// open panel you're using.
    private func handleEyeBreak() {
        guard let viewModel else { return }
        animate { viewModel.eyeBreakHUDEndsAt = Date().addingTimeInterval(EyeBreakMonitor.breakSeconds) }
        updateInteractiveRect()

        eyeBreakHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.animate { self?.viewModel?.eyeBreakHUDEndsAt = nil }
            self?.updateInteractiveRect()
        }
        eyeBreakHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + EyeBreakMonitor.breakSeconds, execute: work)
    }

    // MARK: - Sleep / lock (battery)

    /// While the display is asleep or the Mac is locked / switched to
    /// another user, nothing Sill shows can be seen — so the background
    /// checks (music, clipboard, mail, calendar, eye breaks, the
    /// 20×-a-second pointer check) all pause, and pick up again on wake.
    /// The battery monitor keeps running: it's event-driven and cheap, and
    /// a charger plugged in while asleep should still be noticed.
    private var backgroundPaused = false

    private func startSleepTracking() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.pauseBackgroundWork()
            }
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.resumeBackgroundWork()
            }
        }
    }

    private func pauseBackgroundWork() {
        guard let viewModel, !backgroundPaused else { return }
        backgroundPaused = true
        Log.debug("screen asleep/locked — pausing background work")
        animate { setState(.collapsed) }
        hoverTimer?.invalidate()
        hoverTimer = nil
        fullScreenTimer?.invalidate()
        fullScreenTimer = nil
        viewModel.media.stop()
        viewModel.clipboardHistory.stop()
        viewModel.mailChecker.stop()
        viewModel.calendarDeadlines.stop()
        viewModel.systemMonitor.stop()
        eyeBreaks.stop()
        reminderTimer?.invalidate()
        reminderTimer = nil
    }

    private func resumeBackgroundWork() {
        guard let viewModel, backgroundPaused else { return }
        backgroundPaused = false
        Log.debug("screen awake — resuming background work")
        startHoverTracking()
        updateFullScreenWatching()
        viewModel.media.start()
        viewModel.clipboardHistory.start()
        viewModel.mailChecker.start()
        viewModel.calendarDeadlines.start()
        eyeBreaks.start()
        scheduleReminder()
    }

    // MARK: - Displays & full screen

    private func startDisplayTracking() {
        // Settings → Display changed: move now. (`$` publishes before the
        // value is stored, so act on the next run-loop turn.)
        settings.$displayMode.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.screensChanged() }
        }.store(in: &settingsObservers)
        settings.$panelWidth.merge(with: settings.$panelHeight).dropFirst(2).sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.drag == nil, self.viewModel?.geometry.isFree == true else { return }
                self.place(NotchGeometry.current())
            }
        }.store(in: &settingsObservers)
        settings.$hideInFullScreen.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateFullScreenWatching() }
        }.store(in: &settingsObservers)

        // Re-check immediately when switching Spaces or apps, plus a slow
        // timer for things like a video going full screen inside Safari.
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Space-switch animations take a moment to settle.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self?.checkFullScreen() }
            }
        }
        updateFullScreenWatching()
    }

    private func updateFullScreenWatching() {
        fullScreenTimer?.invalidate()
        fullScreenTimer = nil
        guard settings.hideInFullScreen else {
            setHiddenForFullScreen(false)
            return
        }
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.checkFullScreen() }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        fullScreenTimer = t
        checkFullScreen()
    }

    private func checkFullScreen() {
        guard settings.hideInFullScreen, !backgroundPaused,
              let screen = NotchGeometry.targetScreen() else { return }
        setHiddenForFullScreen(FullScreenDetector.isFullScreenAppShowing(on: screen))
    }

    private func setHiddenForFullScreen(_ hide: Bool) {
        guard let panel, hide != hiddenForFullScreen else { return }
        hiddenForFullScreen = hide
        if hide {
            animate { setState(.collapsed) }
            panel.ignoresMouseEvents = true
            panel.orderOut(nil)
        } else {
            panel.orderFrontRegardless()
        }
        Log.debug(hide ? "full screen detected — island hidden" : "island shown again")
    }

    // MARK: - MIDI chords

    private func startMIDITracking() {
        guard let viewModel else { return }
        viewModel.midi.onChange = { [weak self] notes in self?.handleMIDINotes(notes) }
        if settings.midiChords { viewModel.midi.start() }
        settings.$midiChords.dropFirst().sink { [weak self] on in
            guard let midi = self?.viewModel?.midi else { return }
            if on { midi.start() } else { midi.stop(); self?.hideChordHUD() }
        }.store(in: &settingsObservers)
    }

    /// While notes are held the closed island shows the chord; it stays
    /// 1.5 s after you let go so you can read what you just played.
    private func handleMIDINotes(_ notes: Set<Int>) {
        guard let viewModel, settings.midiChords else { return }
        chordHideWorkItem?.cancel()
        if notes.isEmpty {
            let work = DispatchWorkItem { [weak self] in self?.hideChordHUD() }
            chordHideWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
            return
        }
        let reading = NotchViewModel.ChordReading(
            chord: ChordNamer.name(for: notes) ?? "?",
            notes: ChordNamer.noteList(for: notes))
        if viewModel.chordHUD == nil {
            animate { viewModel.chordHUD = reading }
            updateInteractiveRect()
        } else {
            // Already showing: just update the text, no resize animation.
            viewModel.chordHUD = reading
        }
    }

    private func hideChordHUD() {
        guard viewModel?.chordHUD != nil else { return }
        animate { viewModel?.chordHUD = nil }
        updateInteractiveRect()
    }

    // MARK: - Personal reminder card

    private func startReminderTracking() {
        // Any change to the switch or interval restarts the count. (`$`
        // publishes before the value is stored, so act a moment later.)
        settings.$reminderEnabled.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.scheduleReminder() }
        }.store(in: &settingsObservers)
        settings.$reminderInterval.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.scheduleReminder() }
        }.store(in: &settingsObservers)
        settings.$reminderOnlyWhileWorking.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async { self?.scheduleReminder() }
        }.store(in: &settingsObservers)
        scheduleReminder()
    }

    /// Every N minutes from now (default 15). Restarted after waking.
    private func scheduleReminder() {
        reminderTimer?.invalidate()
        reminderTimer = nil
        guard settings.reminderEnabled, !backgroundPaused else {
            if !settings.reminderEnabled { reminderCard.dismiss() }
            return
        }
        let interval = TimeInterval(max(1, settings.reminderInterval) * 60)
        reminderActiveSeconds = 0
        let t: Timer
        if settings.reminderOnlyWhileWorking {
            // Same measure as eye breaks: a 30 s tick only counts if there
            // was keyboard/mouse/trackpad input in the last minute.
            let tick: TimeInterval = 30
            t = Timer(timeInterval: tick, repeats: true) { [weak self] _ in
                guard let self else { return }
                if EyeBreakMonitor.secondsSinceLastInput() < 60 {
                    self.reminderActiveSeconds += tick
                }
                guard self.reminderActiveSeconds >= interval else { return }
                self.reminderActiveSeconds = 0
                self.showReminder()
            }
        } else {
            t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.showReminder() }
        }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        reminderTimer = t
    }

    private func showReminder() {
        guard let viewModel, settings.reminderEnabled, !backgroundPaused else { return }
        reminderCard.show(points: settings.reminderPoints, below: viewModel.geometry)
    }

    /// "Show now" in Settings — a preview, without resetting the schedule.
    /// A Start project was launched by its shortcut (or Start Now) — the
    /// same icon-to-tick confirmation the clipboard uses. Project names can
    /// be any length and this HUD's label budget is ~100pt, so the label is
    /// always just "Started".
    func showStarted() {
        guard let viewModel else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            viewModel.confirmationHUD = NotchViewModel.ConfirmationEvent(icon: "play.fill", label: "Started")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak viewModel] in
            guard let viewModel, viewModel.confirmationHUD?.label == "Started" else { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.confirmationHUD = nil
            }
        }
    }

    func showReminderNow() {
        guard let viewModel else { return }
        reminderCard.show(points: settings.reminderPoints, below: viewModel.geometry)
    }
}

#if SILLTEST
extension NotchController {
    var testModel: NotchViewModel { viewModel! }
    var testPanel: NSPanel { panel! }
    func testReload() { screensChanged() }
}
extension NotchViewModel { func testFill() { calendarDeadlines.testFill() } }
#endif
