import AppKit
import SwiftUI
import Combine

enum NotchState {
    case collapsed
    case peeking     // hovered, not committed
    case expanded    // clicked open
}

final class NotchViewModel: ObservableObject {
    @Published var state: NotchState = .collapsed
    @Published var geometry: NotchGeometry

    /// A transient volume popout, shown regardless of the click/hover state —
    /// real system volume keys work whether or not your cursor is anywhere
    /// near the notch, so this can't be driven by the same state machine as
    /// collapsed/peeking/expanded. It's suppressed while you're already
    /// interacting with the island (peeking or expanded) so it never fights
    /// with whatever you're already looking at.
    @Published var volumeHUD: SystemVolume.Reading?

    /// A transient deadline popout — set whenever a school deadline (from a
    /// calendar subscribed to in Calendar, e.g. a ManageBac export) enters
    /// the 24-hour lookahead window. Same reasoning as the other HUDs: this
    /// fires on its own schedule, not tied to hover/click, so it can't live
    /// in the collapsed/peeking/expanded state machine.
    @Published var deadlineHUD: CalendarDeadlines.Deadline?

    /// A file the user dropped onto the island to hold temporarily —
    /// intentionally an exception to the "collapsed stays bare" rule the
    /// rest of this file follows: media, volume, and charging are all
    /// ambient noise the person didn't ask to see, but a staged file is
    /// something they deliberately put there to retrieve later, so it stays
    /// visible until they take it back or drop a replacement.
    @Published var stagedFiles: [URL] = []

    /// Most files the shelf holds at once — dropping more pushes the oldest
    /// out. Every file on it has its own icon (see `ShelfLayout`).
    static let maxStagedFiles = 30

    var shelf: ShelfLayout { ShelfLayout(count: stagedFiles.count) }

    /// The shelf file under the pointer, whose name is showing.
    @Published var hoveredFile: Int?

    /// True while a pop-up has taken the closed island's place.
    var isShowingPopup: Bool {
        volumeHUD != nil || chordHUD != nil || deadlineHUD != nil || joinHUD != nil || mailHUD != nil
            || downloadHUD != nil || confirmationHUD != nil || eyeBreakHUDEndsAt != nil
    }

    var isShowingShelf: Bool {
        !stagedFiles.isEmpty && (state == .peeking || (state == .collapsed && !isShowingPopup))
    }

    /// The shelf file at a point on the screen.
    func stagedFile(at point: NSPoint) -> Int? {
        let rect = islandScreenRect
        guard isShowingShelf, rect.insetBy(dx: 0, dy: -2).contains(point) else { return nil }
        return shelf.index(at: (point.x - rect.minX) / compactScale, width: rect.width / compactScale)
    }

    /// Adds dropped files to the shelf (newest last), ignoring duplicates.
    func stage(_ urls: [URL]) {
        for url in urls where !stagedFiles.contains(url) {
            stagedFiles.append(url)
        }
        if stagedFiles.count > Self.maxStagedFiles {
            stagedFiles.removeFirst(stagedFiles.count - Self.maxStagedFiles)
        }
    }

    /// The 20-20-20 eye-break reminder — when it ends, so the HUD can count
    /// down the seconds. nil when not showing.
    @Published var eyeBreakHUDEndsAt: Date?

    /// "Join" pop-up for a call that's about to start (tap to join).
    @Published var joinHUD: CalendarDeadlines.Deadline?

    /// Pages the island shows, in order (Settings can hide some).
    var visiblePages: [Int] { SillSettings.shared.visiblePages }

    /// Which page the expanded panel is showing: 0 = media, 1 = status
    /// (battery/time + top assignments, merged), 2 = timer, 3 = utility
    /// (clipboard history + quick note, merged). Consolidated from an
    /// earlier 6-page layout (each of those four concepts once had its own
    /// page) specifically to cut down how many pages there were to swipe
    /// through. Meaningless outside `.expanded` — always reset to 0
    /// whenever the island is (re-)opened, so it never surprises you by
    /// opening on the page you happened to leave it on last time.
    @Published var expandedPage: Int = 0

    let media = MediaController()
    let battery = BatteryMonitor()
    let calendarDeadlines = CalendarDeadlines()
    let pomodoro = PomodoroTimer()
    let clipboardHistory = ClipboardHistory()
    let quickNote = QuickNote()
    let mailChecker = MailChecker()
    let systemMonitor = SystemMonitor()
    let downloadsWatcher = DownloadsWatcher()
    let studioTempo = StudioTempo()
    let midi = MIDIChordMonitor()

    /// Live chord from the MIDI keyboard, shown on the closed island while
    /// notes are held (and briefly after).
    struct ChordReading: Equatable {
        var chord: String
        var notes: String
    }
    @Published var chordHUD: ChordReading?

    /// A transient popout announcing new mail — fires on the checker's own
    /// schedule, same reasoning as the other HUDs.
    @Published var mailHUD: Int?

    /// A transient popout announcing a new file in ~/Downloads — same
    /// reasoning as the mail HUD, but carries the file's URL rather than a
    /// count, since tapping it reveals that specific file in Finder.
    @Published var downloadHUD: URL?

    /// A brief "action confirmed" popout — a starting icon that morphs into
    /// a green checkmark, the Face-ID-style "pending → accepted" language
    /// applied to things Sill genuinely has: a clipboard copy, a file
    /// getting staged. Unlike every other HUD here, this one is set
    /// directly by the view in response to a direct user action (tapping a
    /// button, dropping a file) rather than by a background monitor the
    /// controller owns — there's no polling involved, the view already
    /// knows the moment it happens.
    struct ConfirmationEvent: Hashable {
        var icon: String
        var label: String
        /// false = an "in progress" notice ("Working") that shouldn't turn
        /// into a green tick.
        var confirms: Bool = true
    }
    @Published var confirmationHUD: ConfirmationEvent?

    private var cancellables = Set<AnyCancellable>()

    init(geometry: NotchGeometry) {
        self.geometry = geometry
        // Forward child changes so the SwiftUI view redraws on updates.
        media.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        battery.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        calendarDeadlines.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        pomodoro.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        clipboardHistory.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        quickNote.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        mailChecker.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        systemMonitor.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        downloadsWatcher.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        studioTempo.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        midi.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        // Settings changes (hidden pages, etc.) redraw the island too.
        SillSettings.shared.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    // MARK: - Sizing

    /// Idle size is the bare hardware notch, always — this used to widen when
    /// something was playing (an album-art thumbnail on the left, a meter on
    /// the right), but that made the resting state look permanently "on."
    /// Media now only shows once you hover (peek) or click/swipe (expanded);
    /// at rest this is pixel-identical to the stock, untouched notch. A
    /// staged file is the one deliberate exception — see `stagedFiles`.

    /// Second deliberate exception to bare-collapsed, alongside a staged
    /// file: a running focus session is something the person explicitly
    /// started and wants ambient visibility into, not noise they didn't ask
    /// for. Audited: 8pt padding + ~14pt icon on the left, 8pt padding +
    /// "24:59"-width text (~34pt at 10pt digits) on the right — 64pt
    /// minimum, so this carries ~20pt of real slack rather than shipping at
    /// the edge.
    private static let timerExtraWidth: CGFloat = 84

    /// Space in the middle of a full shelf, away from the notch, to grab
    /// the island by (everything else on it is a file).
    static let gripWidth: CGFloat = 26

    var collapsedSize: CGSize {
        let n = geometry.notchSize
        let extra: CGFloat
        if !stagedFiles.isEmpty {
            // Away from the notch the middle only holds the grip.
            let middle = geometry.isFree ? Self.gripWidth : n.width
            return CGSize(width: middle + shelf.side * 2, height: max(n.height, 30))
        } else if pomodoro.isRunning {
            extra = Self.timerExtraWidth
        } else {
            extra = 0
        }
        return CGSize(width: n.width + extra, height: max(n.height, 30))
    }

    /// Extra width on each side, split evenly, for the clock + battery pill
    /// shown on hover. Independent of collapsedSize on purpose — collapsed no
    /// longer has any media-driven extra to borrow from, so this has to carry
    /// its own budget: roughly 8pt padding + a four-character clock on the
    /// left, 8pt padding + the battery pill (icon, percentage, bolt icon when
    /// charging, and the little outline) on the right. 110 measured out to
    /// only ~3pt of slack in the worst case (charging, both padding
    /// estimates landing high) — raised to keep real margin against font
    /// metrics that render a touch wider than expected.
    private static let peekExtraWidth: CGFloat = 124

    var peekSize: CGSize {
        CGSize(width: stagedFiles.isEmpty ? geometry.notchSize.width + Self.peekExtraWidth : collapsedSize.width,
               height: collapsedSize.height + 4)
    }

    /// Budget for the volume icon (left) + level bar (right) — a touch wider
    /// than peek's clock+battery, since the bar wants real room to read as a
    /// level rather than a sliver.
    private static let volumeHUDExtraWidth: CGFloat = 100

    var volumeHUDSize: CGSize {
        CGSize(width: geometry.notchSize.width + Self.volumeHUDExtraWidth,
               height: collapsedSize.height + 4)
    }

    /// Wider than the other HUDs — a deadline title is arbitrary-length text
    /// ("IB History Internal Assessment Draft"), not a short fixed label
    /// like a percentage or a mute state, and needs real room before
    /// `.lineLimit(1)` starts truncating it into illegibility.
    private static let deadlineHUDExtraWidth: CGFloat = 160

    var deadlineHUDSize: CGSize {
        CGSize(width: geometry.notchSize.width + Self.deadlineHUDExtraWidth,
               height: collapsedSize.height + 4)
    }

    /// Same budget as volume/charging — "3 new emails" is short, fixed-shape
    /// text, not arbitrary length like a deadline title.
    var mailHUDSize: CGSize {
        CGSize(width: geometry.notchSize.width + Self.volumeHUDExtraWidth,
               height: collapsedSize.height + 4)
    }

    /// Wider than the fixed-label HUDs (volume, charging) since a
    /// filename is arbitrary text, not a short fixed phrase — same
    /// reasoning as `deadlineHUDSize`, which faces the identical problem
    /// with deadline titles.
    var downloadHUDSize: CGSize {
        CGSize(width: geometry.notchSize.width + Self.deadlineHUDExtraWidth,
               height: collapsedSize.height + 4)
    }

    /// Same budget as volume/charging/mail — "Copied" and "Staged" both
    /// audited at 31pt of slack against this 100pt budget before writing
    /// the content view. An earlier candidate, "File staged," would have
    /// overflowed by 1.5pt — the same class of mistake already caught once
    /// before with "80% Optimal" for the battery threshold HUD; checked
    /// the number again here rather than assuming a short-sounding label
    /// would fit.
    var confirmationHUDSize: CGSize {
        CGSize(width: geometry.notchSize.width + Self.volumeHUDExtraWidth,
               height: collapsedSize.height + 4)
    }

    /// The open panel at the size the user chose (see `PanelLayout`).
    var panel: PanelLayout {
        if let side { return PanelLayout(side: geometry.tile(side).size, pages: visiblePages.count) }
        return freestandingPanel
    }

    /// Set while the panel covers a side of the screen.
    var side: FreePlacement.Side? { geometry.free?.side }

    /// The edge the island opens away from.
    var edge: FreePlacement.Edge {
        guard let free = geometry.free else { return .top }
        return free.edge(of: screenRect(for: compact(collapsedSize)), in: geometry.freeArea)
    }

    var freestandingPanel: PanelLayout {
        PanelLayout(width: SillSettings.shared.panelWidth, height: SillSettings.shared.panelHeight,
                    screen: geometry.isFree ? geometry.freeArea.size : geometry.screenFrame.size,
                    notch: geometry.isFree ? nil : geometry.notchSize.height + 2)
    }

    var expandedSize: CGSize { panel.size }

    /// The closed pill follows the panel's text size — but only away from
    /// the notch, where it has no hardware to line up with.
    var compactScale: CGFloat { geometry.isFree ? min(freestandingPanel.scale, 1.5) : 1 }

    /// On-screen size of a closed/peek/pop-up size.
    func compact(_ size: CGSize) -> CGSize {
        CGSize(width: size.width * compactScale, height: size.height * compactScale)
    }

    /// Clear space at the top of the open panel: the notch, or the drag bar.
    var panelTopInset: CGFloat { geometry.isFree ? PanelLayout.dragBar * panel.scale : geometry.notchSize.height + 2 }

    /// Edges under the pointer (or being pulled), to highlight them.
    @Published var resizeEdges: ResizeEdges = []

    var currentSize: CGSize {
        // These HUDs only override the COLLAPSED size — if you're already
        // peeking or have the panel expanded, a volume/deadline/mail change
        // shouldn't resize whatever you're already looking at. Precedence
        // among them only matters in the rare case more than one fires at
        // once; arbitrary, but deterministic. Charging, battery threshold,
        // and Pomodoro phase-change events are deliberately NOT one of
        // these — they all force a real `.expanded` state instead (see
        // `NotchController.handleChargingChanged`, `handleBatteryThreshold`,
        // and `handlePhaseChanged`), since these are significant enough to
        // warrant showing the actual status/timer page, not just a small
        // collapsed-state popup.
        if state == .collapsed {
            if volumeHUD != nil { return compact(volumeHUDSize) }
            if chordHUD != nil { return compact(deadlineHUDSize) }
            if deadlineHUD != nil { return compact(deadlineHUDSize) }
            if joinHUD != nil { return compact(deadlineHUDSize) }
            if mailHUD != nil { return compact(mailHUDSize) }
            if downloadHUD != nil { return compact(downloadHUDSize) }
            if confirmationHUD != nil { return compact(confirmationHUDSize) }
            if eyeBreakHUDEndsAt != nil { return compact(deadlineHUDSize) }
        }
        switch state {
        case .collapsed: return compact(collapsedSize)
        case .peeking: return compact(peekSize)
        case .expanded: return expandedSize
        }
    }

    var cornerRadii: (top: CGFloat, bottom: CGFloat) {
        // Away from the notch: a full capsule when closed.
        if geometry.isFree { return (0, state == .expanded ? 22 : currentSize.height / 2) }
        if state == .collapsed,
           volumeHUD != nil || deadlineHUD != nil || mailHUD != nil
               || downloadHUD != nil || confirmationHUD != nil || eyeBreakHUDEndsAt != nil
               || joinHUD != nil || chordHUD != nil {
            return (9, 15)
        }
        switch state {
        case .collapsed: return (8, 13)
        case .peeking: return (9, 15)
        case .expanded: return (11, 22)
        }
    }

    // MARK: - Screen-space rects (global, bottom-left origin)

    func screenRect(for size: CGSize) -> NSRect {
        if let free = geometry.free { return free.rect(for: size, in: geometry.freeArea) }
        // Centred on the notch, not on the screen. Identical on a MacBook, but
        // correct if a display ever reports an off-centre camera housing.
        return NSRect(x: geometry.notchCenterX - size.width / 2,
               y: geometry.screenFrame.maxY - size.height,
               width: size.width,
               height: size.height)
    }

    var islandScreenRect: NSRect {
        if state == .expanded, let side { return geometry.tile(side) }
        return screenRect(for: currentSize)
    }

    /// Top-left corner of the island inside the canvas window.
    var islandOffset: CGPoint {
        let rect = islandScreenRect, canvas = geometry.canvas
        return CGPoint(x: rect.minX - canvas.minX, y: canvas.maxY - rect.maxY)
    }

    /// Generous target so you don't have to hit the notch pixel-perfectly.
    var hoverScreenRect: NSRect {
        islandScreenRect.insetBy(dx: geometry.isFree ? -5 : -26, dy: -6)
    }
}
