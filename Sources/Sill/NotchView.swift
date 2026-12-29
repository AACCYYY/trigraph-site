import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct NotchView: View {
    @ObservedObject var viewModel: NotchViewModel
    var onTap: () -> Void
    @Environment(\.displayScale) private var displayScale
    /// Set on the copies of this view that lay out one page in a box.
    private var boxArea: CGSize?

    init(viewModel: NotchViewModel, onTap: @escaping () -> Void) {
        self.viewModel = viewModel
        self.onTap = onTap
    }

    /// Text typed into the Spotify search field on the media page.
    @State private var spotifySearchQuery: String = ""

    /// Studio page: what's typed into the note ↔ frequency box.
    @State private var pitchQuery: String = ""

    /// State for the inline "add custom timer" form on the timer page.
    @State private var isAddingCustomTimer: Bool = false
    @State private var customTimerName: String = ""
    @State private var customTimerMinutes: String = ""

    /// Which page dot the cursor is currently over, for the hover-expand
    /// effect — nil when not hovering any of them.
    @State private var hoveredDot: Int?

    /// Cancel/reschedule handle for the confirmation HUD's auto-hide —
    /// owned by the view itself, not the controller, since this HUD is
    /// triggered directly by a user action (tapping a button, dropping a
    /// file) rather than a background monitor the controller owns.
    @State private var confirmationHideWorkItem: DispatchWorkItem?

    /// Drives a brief scale-down-then-spring-back pulse whenever the page
    /// changes — an approximation of "fluid" motion, since real parallax
    /// isn't applicable to how paging actually works here: pages jump
    /// between discrete indices on a swipe or dot-tap, there's no
    /// continuously-tracked drag position to parallax during the way an
    /// iOS page control would have.
    @State private var pageTransitionPulse = false

    /// Physical position in the paging strip, which contains 6 slots, not
    /// 4 — a duplicate of the last page before page 0 and a duplicate of
    /// page 0 after the last page, bookending the four real ones. This is
    /// what lets a 0↔3 transition (previously an instant cut, to avoid
    /// animating a sweep across every page in between) travel just one
    /// page-width like every other transition instead: animate toward the
    /// visually-identical duplicate, then silently snap to the real page
    /// once settled. See the `onChange` handler in `expanded`.
    @State private var visualPageIndex: Int = 1

    private var size: CGSize { viewModel.currentSize }
    private var radii: (top: CGFloat, bottom: CGFloat) { viewModel.cornerRadii }

    private var isFree: Bool { viewModel.geometry.isFree }
    /// The closed island's size before `compactScale` magnifies it.
    private var compactSize: CGSize {
        CGSize(width: size.width / viewModel.compactScale, height: size.height / viewModel.compactScale)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            island.offset(x: viewModel.islandOffset.x, y: viewModel.islandOffset.y)
            fileNameTag
        }
        .frame(width: viewModel.geometry.canvas.width,
               height: viewModel.geometry.canvas.height,
               alignment: .topLeading)
        .ignoresSafeArea()
        // Applied once here rather than repeated on 15+ individual `Image`
        // calls throughout this file — `symbolRenderingMode` is an
        // environment value, cascading down the whole view tree the same
        // way `.font()` does, so setting a default at the top is both
        // lower-risk (one edit, not fifteen) and the more idiomatic
        // SwiftUI pattern than repeating the same modifier everywhere.
        // `.hierarchical` gives icons the same layered-opacity depth
        // Apple's own system icons mostly use by default (Control Center
        // toggles, Notification Center), rather than every icon in this
        // app being a flat, single-opacity fill. The confirmation HUD's
        // checkmark keeps its own explicit `.monochrome` (a success
        // checkmark reads more clearly as solid, matching how Apple's own
        // Touch ID/Wallet success indicators render) — a local
        // override that correctly takes precedence over this inherited
        // default, the same way a child's own `.font()` overrides one
        // set higher up.
        .symbolRenderingMode(.hierarchical)
    }

    private var island: some View {
        ZStack(alignment: .top) {
            NotchShape(topRadius: radii.top, bottomRadius: radii.bottom, floating: isFree)
                .fill(shapeBaseFill)
                .overlay {
                    // The colour layer — album art, battery status, or a
                    // running timer's tint — sits on top of the base fill
                    // rather than being the fill itself, so it can be a
                    // partly-transparent tint over real translucent
                    // material on the pages that have one, instead of a
                    // fully opaque colour replacing the material entirely.
                    NotchShape(topRadius: radii.top, bottomRadius: radii.bottom, floating: isFree)
                        .fill(shapeTintOverlay)
                }
                .overlay {
                    // A hairline along the lip. Pure black on a dark desktop
                    // reads as a hole; this gives the shape an edge.
                    NotchShape(topRadius: radii.top, bottomRadius: radii.bottom, floating: isFree)
                        .stroke(
                            LinearGradient(
                                colors: [.white.opacity(0.14), .white.opacity(0.03)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.8
                        )
                        .opacity(viewModel.state == .collapsed && !isFree ? 0 : 1)
                }
                .shadow(color: .black.opacity(viewModel.state == .expanded ? 0.55 : (isFree ? 0.3 : 0)),
                        radius: 16, y: 7)
                .background(glow)
                // Explicit, rather than relying on whatever ambient
                // withAnimation context happens to be active wherever the
                // controller mutates `state`/`expandedPage`. The shape is a
                // pure property interpolation (size, fill) with nothing to
                // build — it can start animating the instant the value
                // changes. `content`, when transitioning into `expanded`
                // specifically, has to construct the most complex view
                // subtree in this app for the first time (four full pages,
                // all instantiated simultaneously in the paging strip) —
                // real, measurable work that a simple shape doesn't have to
                // do, which is what let the background visually lead the
                // content by a beat even though both were nominally
                // triggered by the same state change. Tying the shape's own
                // animation explicitly to the same spring used everywhere
                // else, rather than trusting ambient propagation to keep
                // both perfectly synchronized, is the safest way to close
                // that gap without restructuring how content switches.
                .animation(.spring(response: 0.38, dampingFraction: 0.74), value: viewModel.state)
                .animation(.spring(response: 0.38, dampingFraction: 0.74), value: viewModel.expandedPage)

            content
                .frame(width: size.width, height: size.height)

            if viewModel.state == .expanded {
                ResizeHint(edges: viewModel.resizeEdges, radius: radii.bottom)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers)
        }
    }

    /// Plain black everywhere, except the media page specifically, which
    /// tints toward the current album art's colour — the iOS lock-screen
    /// effect, scoped to just that one page on request; battery and
    /// assignments keep the plain background unchanged. `AnyShapeStyle`
    /// type-erases the two cases (`Color` and `LinearGradient` don't share a
    /// concrete type) so `.fill()` can take either.
    /// Solid black everywhere except expanded, where it's real translucent
    /// material instead — the collapsed/peek states must stay pixel-identical
    /// to the bare hardware notch, so material never applies there under any
    /// circumstance. This is the one genuinely untested piece of this app's
    /// visual design: materials work by sampling whatever's behind the
    /// window, and this custom non-activating, always-on-top panel has
    /// already surprised expectations twice before (Menu's dropdown not
    /// respecting `.clipped()`, `TextField`'s `axis: .vertical` variant
    /// going unclickable) — kept isolated to these two computed properties
    /// specifically so reverting to solid colour, if this doesn't render
    /// well in practice, is a small, contained change.
    private var shapeBaseFill: AnyShapeStyle {
        viewModel.state == .expanded ? AnyShapeStyle(.ultraThinMaterial) : AnyShapeStyle(Color.black)
    }

    private var shapeTintOverlay: AnyShapeStyle {
        guard viewModel.state == .expanded else { return AnyShapeStyle(Color.clear) }

        // A baseline dark tint applies whenever no page-specific colour
        // does, so the material never reads as fully washed-out/transparent
        // on the pages or states without one — "frosted dark glass"
        // consistently, with colour layered on top only where a page has a
        // natural one to show.
        let baseline = AnyShapeStyle(Color.black.opacity(0.55))

        switch viewModel.expandedPage {
        case 0:
            if let averageColor = viewModel.media.artworkAverageColor {
                return AnyShapeStyle(albumGradient(from: averageColor))
            }
            return baseline
        case 1:
            // Reuses the shared batteryStatusColor function — the same one
            // driving the ring and percentage text — so this tint can't
            // visually disagree with what the page itself shows.
            return AnyShapeStyle(subtleTint(batteryStatusColor(percentage: viewModel.battery.percentage)))
        case 4:
            return AnyShapeStyle(subtleTint(.pink))
        case 2:
            // Only while actually running — an idle or paused timer falls
            // back to the plain baseline, matching how the collapsed badge
            // only shows for a running session too (see
            // NotchViewModel.timerExtraWidth).
            guard viewModel.pomodoro.isRunning else { return baseline }
            return AnyShapeStyle(subtleTint(viewModel.pomodoro.isBreakLike ? .green : .orange))
        default:
            return baseline
        }
    }

    /// A hint of colour over the material, not a replacement for it — much
    /// lower opacity than `albumGradient`, which is meant to actually read
    /// as "this album's colour" and mostly obscure the material underneath
    /// on the media page specifically (left as-is; that page's existing
    /// look was already working). Tuned lower here (0.65 vs album's ~0.9+)
    /// so the frosted material actually shows through on the pages that
    /// have one, rather than the tint just repainting over it opaquely.
    private func subtleTint(_ color: Color) -> LinearGradient {
        LinearGradient(
            colors: [color.opacity(0.25), Color.black.opacity(0.65)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Two-stop vertical gradient derived from one average colour — lighter
    /// and slightly desaturated at the top, darker and richer at the bottom,
    /// matching the lock-screen reference: same hue throughout, so it still
    /// reads as "this album's colour" rather than an arbitrary two-colour mix.
    private func albumGradient(from color: NSColor) -> LinearGradient {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        (color.usingColorSpace(.deviceRGB) ?? color)
            .getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        let top = Color(hue: hue, saturation: min(saturation * 0.8, 1), brightness: min(brightness * 1.3 + 0.15, 0.92))
        let bottom = Color(hue: hue, saturation: min(saturation * 1.2, 1), brightness: max(brightness * 0.5, 0.10))
        return LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }

    /// A dropped file is loaded async off an `NSItemProvider` — the only way
    /// the pasteboard hands over a file URL — then bounced back to the main
    /// thread before touching `viewModel`, since the load callback fires on
    /// an arbitrary queue. Returns `true` immediately to accept the drop
    /// visually; the load itself completing (or failing) happens a moment
    /// later.
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        // Every dropped file goes on the shelf, not just the first.
        let fileProviders = providers.filter { $0.canLoadObject(ofClass: URL.self) }
        guard !fileProviders.isEmpty else { return false }
        for provider in fileProviders { loadDroppedFile(provider) }
        return true
    }

    private func loadDroppedFile(_ provider: NSItemProvider) {
        // Captured explicitly: SwiftUI View structs are transient and
        // recreated often, but ObservedObject wraps a stable class reference
        // — capturing that directly, rather than letting the closure
        // implicitly capture the whole (possibly-stale-by-then) View struct,
        // is what actually matters for an escaping async callback like this.
        let viewModel = self.viewModel
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                    viewModel.stage([url])
                    viewModel.confirmationHUD = NotchViewModel.ConfirmationEvent(
                        icon: "tray.and.arrow.down.fill", label: "Staged"
                    )
                }
                // A standalone hide, not routed through showConfirmation()
                // — this closure only captures `viewModel`, not `self`
                // (deliberately, per the note above), and showConfirmation()
                // needs view-owned `@State` for proper cancel/reschedule
                // that isn't safely reachable from here. Accepts a small,
                // low-stakes trade-off: if a clipboard-copy confirmation
                // also fires while this timer is pending, the two hides
                // could race — acceptable for a brief, non-critical visual
                // confirmation, the same kind of minor redundancy already
                // accepted elsewhere in this app (see PomodoroTimer.pause()
                // sometimes re-sending "Sill Focus Off" when Focus is
                // already off).
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                        viewModel.confirmationHUD = nil
                    }
                }
            }
        }
    }

    /// Ambient glow behind the island: a soft, continuously moving "aurora" —
    /// a few overlapping blurred colour blobs that drift and rotate forever,
    /// similar in spirit to the swirling proximity light Apple shows during
    /// NameDrop/AirDrop, built from plain SwiftUI shapes and colour, not any
    /// system effect or private API. Present any time the island isn't fully
    /// collapsed, independent of whether anything's playing — the earlier
    /// version only showed up when album art existed, which on Music (no
    /// artwork URL in its scripting dictionary) or with nothing playing at
    /// all meant it rarely appeared. Deliberately NOT tinted by whatever's
    /// currently playing — an earlier version layered a blurred, saturated
    /// tint of the actual artwork on top for a bit of personalization, but
    /// that meant the glow's color changed with every track, which wasn't
    /// wanted; a slight, neutral prismatic shimmer (the reference point was
    /// the faint iridescent glare you see when two iPhones' Dynamic Islands
    /// touch for NameDrop) should look the same regardless of what's
    /// playing, not shift with the album.
    @ViewBuilder
    private var glow: some View {
        if viewModel.state != .collapsed && SillSettings.shared.glowEnabled {
            AuroraGlow(hue: SillSettings.shared.glowHue)
                .frame(width: size.width * 1.15, height: size.height * 1.8)
                .opacity(viewModel.state == .expanded ? 0.6 : 0.35)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.state == .expanded {
            Group {
                if viewModel.side != nil { everyPage } else { expanded }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: openingAnchor)))
        } else {
            compactContent
                .frame(width: compactSize.width, height: compactSize.height)
                .environment(\.displayScale, displayScale * max(1, viewModel.compactScale))
                .scaleEffect(viewModel.compactScale)
                .frame(width: size.width, height: size.height)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var compactContent: some View {
        if viewModel.state == .collapsed, let hud = viewModel.volumeHUD {
            volumeHUDContent(hud).transition(.opacity)
        } else if viewModel.state == .collapsed, let chord = viewModel.chordHUD {
            chordHUDContent(chord).transition(.opacity)
        } else if viewModel.state == .collapsed, let deadline = viewModel.deadlineHUD {
            deadlineHUDContent(deadline).transition(.opacity)
        } else if viewModel.state == .collapsed, let meeting = viewModel.joinHUD {
            joinHUDContent(meeting).transition(.opacity)
        } else if viewModel.state == .collapsed, viewModel.mailHUD != nil {
            mailHUDContent().transition(.opacity)
        } else if viewModel.state == .collapsed, let url = viewModel.downloadHUD {
            downloadHUDContent(url).transition(.opacity)
        } else if viewModel.state == .collapsed, let event = viewModel.confirmationHUD {
            confirmationHUDContent(event).transition(.opacity)
        } else if viewModel.state == .collapsed, let endsAt = viewModel.eyeBreakHUDEndsAt {
            eyeBreakHUDContent(endsAt).transition(.opacity)
        } else {
            compact.transition(.opacity)
        }
    }

    // MARK: - Compact

    private var compact: some View {
        HStack(spacing: 0) {
            if !viewModel.stagedFiles.isEmpty {
                stagedShelfBadge(viewModel.stagedFiles)
            } else if viewModel.pomodoro.isRunning {
                timerBadge
            } else if viewModel.state == .peeking {
                TimeReadout(style: .short)
                    .font(.system(size: 10, weight: .semibold, design: .default))
                    .foregroundStyle(.white.opacity(0.8))
                    .padding(.leading, 8)

                // The hardware notch is opaque; nothing may be drawn here.
                Spacer(minLength: viewModel.geometry.notchGap)

                BatteryPill(percentage: viewModel.battery.percentage,
                            charging: viewModel.battery.isCharging)
                    .padding(.trailing, 8)
            } else if isFree {
                // Away from the notch a blank pill would just be a black
                // blob on the desktop, so it shows the time.
                Spacer(minLength: 0)
                TimeReadout(style: .short)
                    .font(.system(size: 11, weight: .semibold, design: .default))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                // Collapsed (idle): intentionally blank. This used to widen and
                // show an album-art thumbnail plus a meter whenever something
                // was playing — pixel-identical to the bare hardware notch now,
                // so it doesn't look permanently "on." Media only shows up once
                // you hover (peek, above) or open the panel (expanded, below).
                Spacer(minLength: 0)
            }
        }
        .frame(height: compactSize.height, alignment: .center)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }

    /// A running focus session, visible whether collapsed or peeking — the
    /// second deliberate exception to bare-collapsed alongside a staged
    /// file (see `NotchViewModel.timerExtraWidth`). Updates every second on
    /// its own via `pomodoro`'s published `remaining`, forwarded through
    /// `NotchViewModel`'s objectWillChange — no separate TimelineView
    /// needed, since a real Timer is already driving the underlying model.
    private var timerBadge: some View {
        HStack(spacing: 0) {
            Image(systemName: viewModel.pomodoro.isBreakLike ? "cup.and.saucer.fill" : "brain.head.profile")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: viewModel.geometry.notchGap)

            Text(formattedTime(viewModel.pomodoro.remaining))
                .font(.system(size: 10, weight: .semibold, design: .default))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
                .padding(.trailing, 8)
        }
    }

    /// The file shelf: an icon for every file (drag it back out; right-click
    /// for Open / Show in Finder / Remove; point at it for its name) and a
    /// clear-all button. Shown in place of both the idle-blank and peek
    /// states, since files you put there on purpose take priority over
    /// ambient hover content.
    private func stagedShelfBadge(_ files: [URL]) -> some View {
        let shelf = viewModel.shelf
        let width = compactSize.width, middle = compactSize.height / 2
        return ZStack(alignment: .topLeading) {
            ForEach(Array(files.enumerated()), id: \.element) { index, url in
                stagedIcon(url, files: files, size: shelf.icon, hovered: viewModel.hoveredFile == index)
                    .position(x: shelf.centerX(index, width: width), y: middle)
            }

            if isFree {
                // Something to drag the island by.
                HStack(spacing: 3) {
                    ForEach(0..<2, id: \.self) { _ in
                        Capsule().fill(.white.opacity(0.3)).frame(width: 2, height: 12)
                    }
                }
                .position(x: width / 2, y: middle)
            }

            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    viewModel.stagedFiles.removeAll()
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: ShelfLayout.clearButton))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(files.count == 1 ? "Clear" : "Clear all \(files.count) files")
            .position(x: shelf.clearX(width: width), y: middle)
        }
        .frame(width: width, height: compactSize.height)
    }

    private func stagedIcon(_ url: URL, files: [URL], size: CGFloat, hovered: Bool) -> some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .frame(width: size, height: size)
            .scaleEffect(hovered ? 1.25 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: hovered)
            .accessibilityLabel(url.lastPathComponent)
            .onDrag {
                NSItemProvider(contentsOf: url) ?? NSItemProvider()
            }
            .contextMenu {
                Button("Open") { NSWorkspace.shared.open(url) }
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                Button("AirDrop…") { airDrop([url]) }
                if files.count > 1 {
                    Button("AirDrop All \(files.count) Files…") { airDrop(files) }
                }
                if FileConverter.kind(of: url) == .audio {
                    Button("Analyse (Loudness, BPM, Key)…") { analyseStaged(url) }
                }
                let conversions = FileConverter.conversions(for: url)
                if !conversions.isEmpty {
                    Menu("Convert") {
                        ForEach(conversions, id: \.self) { conversion in
                            Button(conversion.title) { convertStaged(url, conversion) }
                        }
                    }
                }
                let images = files.filter { FileConverter.kind(of: $0) == .image }
                if images.count > 1 {
                    Button("Combine \(images.count) Images into PDF") { combineStagedImages(images) }
                }
                Divider()
                Button("Remove from Shelf") { removeStaged(url) }
            }
    }

    /// The name of the shelf file under the pointer, right next to its icon.
    /// Drawn here because macOS doesn't show ordinary tooltips for an app
    /// that isn't in front, which Sill never is.
    @ViewBuilder
    private var fileNameTag: some View {
        if viewModel.isShowingShelf, let index = viewModel.hoveredFile, viewModel.stagedFiles.indices.contains(index) {
            let name = viewModel.stagedFiles[index].lastPathComponent
            let font = NSFont.systemFont(ofSize: 12, weight: .medium)
            let width = min(340, ceil((name as NSString).size(withAttributes: [.font: font]).width) + 24)
            let island = viewModel.islandOffset
            let icon = island.x + viewModel.shelf.centerX(index, width: compactSize.width) * viewModel.compactScale
            // Kept on the screen, for an island near its edge.
            let screen = viewModel.geometry.screenFrame, windowX = viewModel.geometry.canvas.minX
            let lowest = max(0, screen.minX - windowX) + 6 + width / 2
            let highest = min(viewModel.geometry.canvas.width, screen.maxX - windowX) - 6 - width / 2
            let above = viewModel.geometry.free?.growsUp ?? false
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 10)
                .frame(width: width, height: 24)
                .background(Capsule().fill(Color(white: 0.13)))
                .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 0.8))
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                .position(x: min(max(icon, lowest), highest),
                          y: above ? island.y - 18 : island.y + size.height + 18)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    /// Apple's own AirDrop sheet (the same one Finder's Share menu opens),
    /// via the public sharing-services API. Sill activates first so the
    /// sheet appears in front instead of behind the current app.
    private func airDrop(_ urls: [URL]) {
        guard let service = NSSharingService(named: .sendViaAirDrop),
              service.canPerform(withItems: urls) else {
            NSSound.beep()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }

    /// Runs a conversion; the result is added to the shelf (drag it out
    /// from there) and saved next to the original. Slow ones (video) show
    /// "Working" until they finish.
    private func convertStaged(_ url: URL, _ conversion: FileConverter.Conversion) {
        let viewModel = self.viewModel
        if conversion.isSlow {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.confirmationHUD = NotchViewModel.ConfirmationEvent(
                    icon: "hourglass", label: "Working", confirms: false)
            }
        }
        FileConverter.convert(url, conversion) { result in
            Self.finishConversion(result, viewModel: viewModel)
        }
    }

    /// Measures loudness / peak / BPM / key (AudioAnalyzer) and opens the
    /// results window; "Working" shows on the island meanwhile.
    private func analyseStaged(_ url: URL) {
        let viewModel = self.viewModel
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            viewModel.confirmationHUD = NotchViewModel.ConfirmationEvent(
                icon: "waveform", label: "Working", confirms: false)
        }
        AudioAnalyzer.analyze(url) { result in
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.confirmationHUD = nil
            }
            switch result {
            case .success(let analysis):
                AnalysisWindow.shared.show(analysis) { bpm in viewModel.studioTempo.set(bpm) }
            case .failure(let error):
                Log.debug("analysis failed: \(error.localizedDescription)")
                NSSound.beep()
            }
        }
    }

    private func combineStagedImages(_ images: [URL]) {
        let viewModel = self.viewModel
        FileConverter.combineImagesToPDF(images) { result in
            Self.finishConversion(result, viewModel: viewModel)
        }
    }

    /// Static so the async completion only captures the view model, not a
    /// (by then stale) copy of this view — same reasoning as the file drop.
    private static func finishConversion(_ result: Result<URL, Error>, viewModel: NotchViewModel) {
        switch result {
        case .success(let output):
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.stage([output])
                viewModel.confirmationHUD = NotchViewModel.ConfirmationEvent(icon: "doc.badge.gearshape", label: "Saved")
            }
        case .failure(let error):
            Log.debug("conversion failed: \(error.localizedDescription)")
            NSSound.beep()
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.confirmationHUD = nil
            }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            // Only hide our own "Saved", not a newer notice.
            guard viewModel.confirmationHUD?.label == "Saved" else { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.confirmationHUD = nil
            }
        }
    }

    private func removeStaged(_ url: URL) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            viewModel.stagedFiles.removeAll { $0 == url }
        }
    }

    // MARK: - Chord HUD

    /// Piano keys on the left; the chord name and its notes on the right —
    /// same layout and width as the deadline pop-up. Updates live as you
    /// play (the text changes without the island re-animating).
    private func chordHUDContent(_ reading: NotchViewModel.ChordReading) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "pianokeys")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.pink.opacity(0.9))
                .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: viewModel.geometry.notchGap)

            VStack(alignment: .trailing, spacing: 0) {
                Text(reading.chord)
                    .font(.system(size: 11, weight: .bold, design: .default))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(reading.notes)
                    .font(.system(size: 8, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            .padding(.trailing, 8)
        }
        .frame(height: compactSize.height, alignment: .center)
    }

    // MARK: - Join HUD

    /// A call is starting: video icon on the left, the event title and
    /// "Tap to join" on the right. The whole pop-up is the button.
    private func joinHUDContent(_ meeting: CalendarDeadlines.Deadline) -> some View {
        Button {
            if let url = meeting.meetingURL { NSWorkspace.shared.open(url) }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) { viewModel.joinHUD = nil }
        } label: {
            HStack(spacing: 0) {
                Image(systemName: "video.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.green.opacity(0.9))
                    .padding(.leading, 8)

                // The hardware notch is opaque; nothing may be drawn here.
                Spacer(minLength: viewModel.geometry.notchGap)

                VStack(alignment: .trailing, spacing: 0) {
                    Text(meeting.title)
                        .font(.system(size: 10, weight: .semibold, design: .default))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Tap to join")
                        .font(.system(size: 8, weight: .medium, design: .default))
                        .foregroundStyle(.green.opacity(0.85))
                        .lineLimit(1)
                }
                .padding(.trailing, 8)
            }
            .frame(height: compactSize.height, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle())
    }

    // MARK: - Eye-break HUD

    /// Same layout family as the deadline HUD (and the same width budget):
    /// an eye on the left, a two-line label on the right that counts the 20
    /// seconds down. "Eye break" (~50pt) and "Look far · 20s" (~62pt) both
    /// fit the ~72pt the right side has after padding.
    private func eyeBreakHUDContent(_ endsAt: Date) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "eye.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.teal.opacity(0.9))
                .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: viewModel.geometry.notchGap)

            TimelineView(.periodic(from: .now, by: 1)) { context in
                let secondsLeft = max(0, Int(endsAt.timeIntervalSince(context.date).rounded(.up)))
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Eye break")
                        .font(.system(size: 10, weight: .semibold, design: .default))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("Look far · \(secondsLeft)s")
                        .font(.system(size: 8, weight: .medium, design: .default))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
            }
            .padding(.trailing, 8)
        }
        .frame(height: compactSize.height, alignment: .center)
    }

    // MARK: - Volume HUD

    /// Icon + level bar straddling the notch, same split-by-notch layout as
    /// the peek clock/battery. Shown only while collapsed (see `content`
    /// above) — a volume change never interrupts an already-open panel.
    private func volumeHUDContent(_ hud: SystemVolume.Reading) -> some View {
        HStack(spacing: 0) {
            Image(systemName: hud.muted ? "speaker.slash.fill" : speakerSymbol(for: hud.value))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 14)
                .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: viewModel.geometry.notchGap)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16))
                    Capsule()
                        .fill(.white.opacity(hud.muted ? 0.3 : 0.85))
                        .frame(width: max(0, geo.size.width * CGFloat(hud.muted ? 0 : hud.value)))
                }
            }
            .frame(height: 3)
            .padding(.trailing, 8)
        }
        .frame(height: compactSize.height, alignment: .center)
    }

    private func speakerSymbol(for value: Float) -> String {
        switch value {
        case ..<0.01: return "speaker.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default: return "speaker.wave.3.fill"
        }
    }

    // MARK: - Deadline HUD

    /// Icon + title + relative due time, straddling the notch like the other
    /// HUDs. Wider budget than volume/charging (see `deadlineHUDSize`) since
    /// a deadline title is arbitrary text, not a short fixed label — still
    /// truncates with `.lineLimit(1)` for anything genuinely long, same
    /// trade-off already accepted for media titles elsewhere.
    private func deadlineHUDContent(_ deadline: CalendarDeadlines.Deadline) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.purple.opacity(0.9))
                .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: viewModel.geometry.notchGap)

            VStack(alignment: .trailing, spacing: 0) {
                Text(deadline.title)
                    .font(.system(size: 10, weight: .semibold, design: .default))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(relativeDue(deadline.dueDate))
                    .font(.system(size: 8, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            .padding(.trailing, 8)
        }
        .frame(height: compactSize.height, alignment: .center)
    }

    /// Icon + a short, fixed label — audited to fit the same budget as
    /// volume/charging (18pt of slack at "New mail," 8 characters). Doesn't
    /// embed the actual unread count in the HUD text itself, to stay safely
    /// within that budget without needing a wider one just for this.
    private func mailHUDContent() -> some View {
        HStack(spacing: 0) {
            Image(systemName: "envelope.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.blue.opacity(0.9))
                .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: viewModel.geometry.notchGap)

            Text("New mail")
                .font(.system(size: 10, weight: .semibold, design: .default))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.trailing, 8)
        }
        .frame(height: compactSize.height, alignment: .center)
    }

    /// Icon + filename straddling the notch, same layout family as the
    /// other HUDs — but tappable, unlike mail/volume/charging, since
    /// revealing the file in Finder is the whole point of seeing this.
    /// `PressScaleButtonStyle` for the tap feedback, matching every other
    /// tappable element in this app.
    private func downloadHUDContent(_ url: URL) -> some View {
        Button {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } label: {
            HStack(spacing: 0) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.cyan.opacity(0.9))
                    .padding(.leading, 8)

                // The hardware notch is opaque; nothing may be drawn here.
                Spacer(minLength: viewModel.geometry.notchGap)

                Text(url.lastPathComponent)
                    .font(.system(size: 10, weight: .semibold, design: .default))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.trailing, 8)
            }
            .frame(height: compactSize.height, alignment: .center)
        }
        .buttonStyle(PressScaleButtonStyle())
    }

    /// Delegates to a dedicated struct rather than building the view inline
    /// — the morph needs its own local `@State` to track whether it's
    /// shown the checkmark yet, and a plain function returning `some View`
    /// can't hold state the way a `View`-conforming struct can.
    private func confirmationHUDContent(_ event: NotchViewModel.ConfirmationEvent) -> some View {
        ConfirmationHUDBody(event: event, size: compactSize, notchWidth: viewModel.geometry.notchGap)
            // A new event (e.g. "Working" → "Saved") gets a fresh view, so
            // its icon-to-tick animation plays again.
            .id(event)
    }

    /// Triggers the confirmation HUD — mirrors the shape of
    /// `NotchController`'s HUD handlers (animate in, cancel/reschedule a
    /// hide timer) but lives here instead, since this fires from a direct
    /// user action the view already knows about, not a background monitor
    /// the controller polls. 2 seconds total: ~0.35s pending beat + ~0.3s
    /// morph animation, then long enough to actually register the
    /// checkmark before it goes away.
    private func showConfirmation(icon: String, label: String) {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
            viewModel.confirmationHUD = NotchViewModel.ConfirmationEvent(icon: icon, label: label)
        }
        confirmationHideWorkItem?.cancel()
        let work = DispatchWorkItem {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.74)) {
                viewModel.confirmationHUD = nil
            }
        }
        confirmationHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    /// Builds the combined system-status line from whatever's actually
    /// available — CPU and memory should always be available on any Mac,
    /// battery health only on one with a battery. `nil` only when none of
    /// the three have anything to report yet (e.g. right at launch, before
    /// the first read completes).
    private var systemStatusLine: String? {
        var parts: [String] = []
        if let cpu = viewModel.systemMonitor.cpuUsagePercent {
            parts.append("\(cpu)% CPU")
        }
        if let mem = viewModel.systemMonitor.memoryUsagePercent {
            parts.append("\(mem)% RAM")
        }
        if let health = viewModel.battery.maxCapacityPercent,
           let cycles = viewModel.battery.cycleCount {
            parts.append("\(health)% health (\(cycles) cycles)")
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    /// "Now: Physics until 10:45 · Next: Maths 11:00" — whichever halves
    /// exist. nil when nothing timed is on now or in the next 12 hours.
    /// Meeting link of the call on now, or of the next one if it starts
    /// within 10 minutes.
    private var joinableMeetingURL: URL? {
        let calendar = viewModel.calendarDeadlines
        if let current = calendar.currentEvent, let url = current.meetingURL { return url }
        if let next = calendar.nextEvent, let url = next.meetingURL,
           next.dueDate.timeIntervalSinceNow <= 10 * 60 { return url }
        return nil
    }

    private var nowNextLine: String? {
        let calendar = viewModel.calendarDeadlines
        let time = DateFormatter()
        time.dateStyle = .none
        time.timeStyle = .short
        var parts: [String] = []
        if let now = calendar.currentEvent {
            let until = now.endDate.map { " until \(time.string(from: $0))" } ?? ""
            parts.append("Now: \(now.title)\(until)")
        }
        if let next = calendar.nextEvent {
            parts.append("Next: \(next.title) \(time.string(from: next.dueDate))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func dayAbbreviation(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return formatter.string(from: date)
    }

    private func relativeDue(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return "Due " + formatter.localizedString(for: date, relativeTo: Date())
    }

    /// Opens Spotify itself with a search for whatever's been typed, via the
    /// `spotify:search:<query>` deep link. Spotify's local AppleScript
    /// dictionary can play a track it's already given a URI for, but has no
    /// search command at all — this is the only way to search without a full
    /// OAuth-based Web API integration (a Developer account, a browser login
    /// flow, stored/refreshed tokens, a results UI built from scratch). This
    /// hands off to Spotify's own window to show results; it doesn't bring
    /// them back into Sill.
    private func searchSpotify() {
        let trimmed = spotifySearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "spotify:search:\(encoded)") else { return }
        NSWorkspace.shared.open(url)
        spotifySearchQuery = ""
    }

    // MARK: - Expanded

    private var expanded: some View {
        let base = viewModel.panel.logical
        let scale = viewModel.panel.scale
        let pageWidth = base.width - 22
        // The pages actually shown (Settings can hide some), e.g. [0, 1, 2, 3, 4].
        let pages = viewModel.visiblePages
        // A circular strip: [last, pages…, first]. The duplicate pages at
        // either end are invisible bookkeeping until a wrap needs them:
        // going from the last page to the first animates one step forward
        // into the trailing duplicate, then silently snaps to the real
        // first page (and the mirror image going backwards), so every page
        // change is the same one-page slide.
        let strip = [pages[pages.count - 1]] + pages + [pages[0]]

        return VStack(spacing: 0) {
            // Keep the top strip clear of the physical notch. Divided by the
            // panel scale because the whole panel is scaled afterwards —
            // this way the gap is always exactly the notch height on screen.
            Spacer().frame(height: viewModel.panelTopInset / scale)
                .frame(maxWidth: .infinity)
                .overlay {
                    // The drag bar, for a panel that isn't at the notch.
                    if isFree {
                        Capsule().fill(.white.opacity(0.28)).frame(width: 34, height: 3.5).padding(.top, 3)
                    }
                }

            // At a side of the screen the pages run up and down, because
            // swiping sideways opens and closes the panel there.
            let vertical = viewModel.edge.isSide
            ZStack(alignment: .leading) {
                ForEach(Array(strip.enumerated()), id: \.offset) { slot, page in
                    pageView(page)
                        .frame(width: pageWidth, alignment: .leading)
                        // The rings' strokes reach 2pt past their frames.
                        .padding(.top, 2)
                        .frame(minHeight: pageArea.height)
                        .opacity(visualPageIndex == slot ? 1 : 0)
                        .allowsHitTesting(visualPageIndex == slot)
                        .offset(x: vertical ? 0 : CGFloat(slot - visualPageIndex) * pageWidth,
                                y: vertical ? CGFloat(slot - visualPageIndex) * pageArea.height : 0)
                }
            }
            .frame(width: pageWidth, alignment: .leading)
            .scaleEffect(pageTransitionPulse ? 0.97 : 1.0)
            .onAppear {
                visualPageIndex = (pages.firstIndex(of: viewModel.expandedPage) ?? 0) + 1
            }
            .onChange(of: viewModel.expandedPage) { newPage in
                // Older single-parameter onChange signature — the newer
                // two-parameter (oldValue, newValue) form only exists from
                // macOS 14, past this app's macOS 13 minimum.
                let pages = viewModel.visiblePages
                guard let position = pages.firstIndex(of: newPage) else { return }
                let count = pages.count
                let old = visualPageIndex
                let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)

                if count > 1 && old == count && position == 0 {
                    // Last → first: slide forward into the trailing
                    // duplicate (slot count + 1), then snap to the real
                    // first page (slot 1). (The previous version slid to
                    // slot 5 here — the slot it was already on — so this
                    // wrap never moved, it just jumped.)
                    withAnimation(spring) { visualPageIndex = count + 1 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.44) {
                        // A later page change already repositioned things.
                        guard viewModel.expandedPage == pages[0] else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { visualPageIndex = 1 }
                    }
                } else if count > 1 && old == 1 && position == count - 1 {
                    // First → last: slide back into the leading duplicate
                    // (slot 0), then snap to the real last page.
                    withAnimation(spring) { visualPageIndex = 0 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.44) {
                        guard viewModel.expandedPage == pages[count - 1] else { return }
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { visualPageIndex = count }
                    }
                } else {
                    withAnimation(spring) { visualPageIndex = position + 1 }
                }

                withAnimation(.spring(response: 0.15, dampingFraction: 0.5)) {
                    pageTransitionPulse = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.65)) {
                        pageTransitionPulse = false
                    }
                }
            }
            .clipped()
            .padding(.horizontal, 11)
            .padding(.bottom, 6)

            pageDots
                .padding(.bottom, 6)
        }
        .contentShape(Rectangle())
        // Laid out at the standard size, then scaled as a whole to the
        // chosen panel size (from the top-left, into an exactly-sized frame).
        .frame(width: base.width, height: base.height, alignment: .top)
        // Drawn at the resolution it will be shown at, so enlarged text
        // is sharp instead of a magnified small picture.
        .environment(\.displayScale, displayScale * max(1, scale))
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: base.width * scale, height: base.height * scale, alignment: .topLeading)
    }

    private var openingAnchor: UnitPoint {
        switch viewModel.edge {
        case .top: return .top
        case .bottom: return .bottom
        case .left: return .leading
        case .right: return .trailing
        }
    }

    /// The panel when it covers a side of the screen: every page at once,
    /// each in its own box. Spare height goes to the pages that can use it.
    private var everyPage: some View {
        let panel = viewModel.panel, logical = panel.logical
        let pages = viewModel.visiblePages
        let weights: [CGFloat] = [1.1, 1.4, 1.0, 1.8, 0.6]
        let total = pages.reduce(0) { $0 + weights[$1] }
        let spare = max(0, logical.height - PanelLayout.dragBar - 10 - CGFloat(pages.count) * PanelLayout.boxedPage)
        return VStack(spacing: 8) {
            ZStack {
                Capsule().fill(.white.opacity(0.28)).frame(width: 34, height: 3.5)
                HStack {
                    if viewModel.side == .left { Spacer() }
                    Button(action: onTap) {
                        Image(systemName: viewModel.side == .left ? "chevron.left" : "chevron.right")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 26, height: PanelLayout.dragBar)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel("Close")
                    if viewModel.side == .right { Spacer() }
                }
                .padding(.horizontal, 10)
            }
            .frame(height: PanelLayout.dragBar)

            ForEach(pages, id: \.self) { page in
                let height = 84 + spare * weights[page] / total
                let width = logical.width - 40
                boxed(page, in: CGSize(width: width, height: height))
                    .frame(width: width, height: height)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.055)))
            }
            Spacer(minLength: 0)
        }
        .frame(width: logical.width, height: logical.height, alignment: .top)
        .environment(\.displayScale, displayScale * max(1, panel.scale))
        .scaleEffect(panel.scale, anchor: .topLeading)
        .frame(width: panel.size.width, height: panel.size.height, alignment: .topLeading)
    }

    /// One page, laid out for a box of its own.
    private func boxed(_ page: Int, in area: CGSize) -> some View {
        var copy = self
        copy.boxArea = area
        return copy.pageView(page)
    }

    /// The room one page has, before `scale`: the panel minus the top
    /// inset, side and bottom padding, and the row of page dots.
    private var pageArea: CGSize {
        if let boxArea { return boxArea }
        let panel = viewModel.panel
        return CGSize(width: panel.logical.width - 22,
                      height: max(0, panel.logical.height - viewModel.panelTopInset / panel.scale - 27.5))
    }

    /// Height beyond what every page needs at the standard size. Pages
    /// spend this on showing more; at the standard size it's zero and
    /// they look exactly as they always did.
    private var spare: CGFloat { max(0, pageArea.height - 84) }
    /// The same for width.
    private var spareWidth: CGFloat { max(0, pageArea.width - 274) }

    @ViewBuilder
    private func pageView(_ page: Int) -> some View {
        switch page {
        case 0: mediaPage
        case 1: statusPage
        case 2: timerPage
        case 3: utilityPage
        case 4: studioPage
        default: mediaPage
        }
    }

    /// White normally; the glow colour when one is chosen in Settings.
    private var activeDotColor: Color {
        if let hue = SillSettings.shared.glowHue, SillSettings.shared.glowEnabled {
            return Color(hue: hue, saturation: 0.55, brightness: 1)
        }
        return Color.white.opacity(0.85)
    }

    private var pageDots: some View {
        HStack(spacing: 4) {
            ForEach(viewModel.visiblePages, id: \.self) { page in
                Circle()
                    .fill(viewModel.expandedPage == page ? activeDotColor : Color.white.opacity(0.25))
                    .frame(width: 3.5, height: 3.5)
                    // Purely visual — `.scaleEffect` doesn't change what
                    // space the view claims in layout, so this never
                    // touches the row's actual width (already audited at
                    // 74pt) regardless of hover state. Scales around the
                    // centre by default, growing from 3.5pt to ~6.3pt —
                    // comfortably inside the 6pt padding below on each
                    // side, so nothing renders clipped at the edge.
                    .scaleEffect(hoveredDot == page ? 1.8 : 1.0)
                    .shadow(color: .white.opacity(hoveredDot == page ? 0.6 : 0),
                           radius: hoveredDot == page ? 3 : 0)
                    // The visual dot is 3.5pt — nowhere near tappable on its
                    // own. This gives each one a real ~14pt square hit area
                    // without changing how the row itself looks or how much
                    // space it takes up. Fixed regardless of hover state —
                    // only the dot's rendering grows, not the tap target.
                    .padding(6)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        // Only clears the hover state if THIS dot was the
                        // one holding it — guards against a hover-exit on
                        // one dot firing after a hover-enter on its
                        // neighbour already claimed it, which could
                        // otherwise incorrectly clear the neighbour's state.
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                            hoveredDot = hovering ? page : (hoveredDot == page ? nil : hoveredDot)
                        }
                    }
                    .onTapGesture {
                        jumpToPage(page)
                    }
            }
        }
    }

    /// The circular strip in `expanded` (see `visualPageIndex`) handles
    /// smoothing for every transition now, including 0↔3, with the same
    /// one-page motion — this just sets the logical target.
    private func jumpToPage(_ page: Int) {
        guard page != viewModel.expandedPage else { return }
        viewModel.expandedPage = page
        Haptics.tick()
    }

    private var mediaPage: some View {
        // Tall and narrow: cover on top. Otherwise: cover on the left.
        let stacked = pageArea.height > 210 && pageArea.height > pageArea.width * 0.72
        let art = stacked ? min(pageArea.width * 0.8, pageArea.height - 134)
                          : min(46 + spare, pageArea.width * 0.45)
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .center, spacing: 12))
                             : AnyLayout(HStackLayout(alignment: .center, spacing: 8 + min(8, spare * 0.1)))
        let bigger = min(4, spare * 0.04)
        return layout {
            Artwork(image: viewModel.media.artwork,
                    seed: viewModel.media.nowPlaying?.title ?? "sill")
                .frame(width: art, height: art)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(.white.opacity(0.1), lineWidth: 0.8)
                }
                .shadow(color: .black.opacity(0.5), radius: 5, y: 3)

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.media.nowPlaying?.title ?? "Nothing playing")
                    .font(.system(size: 12 + bigger, weight: .semibold, design: .default))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(viewModel.media.nowPlaying?.artist ?? "Spotify or Music")
                    .font(.system(size: 10 + bigger * 0.6, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)

                Scrubber(viewModel: viewModel)
                    .frame(height: 6)
                    .padding(.top, 1 + bigger)

                HStack(spacing: 14 + bigger * 2) {
                    TransportButton(symbol: "backward.fill", size: 11 + bigger) { viewModel.media.previous() }
                    TransportButton(
                        symbol: (viewModel.media.nowPlaying?.isPlaying ?? false)
                            ? "pause.fill" : "play.fill",
                        size: 13 + bigger
                    ) { viewModel.media.playPause() }
                    TransportButton(symbol: "forward.fill", size: 11 + bigger) { viewModel.media.next() }
                }
                .padding(.top, 2)

                HStack(spacing: 4) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                    TextField("Search Spotify", text: $spotifySearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 9, weight: .medium, design: .default))
                        .foregroundStyle(.white)
                        .onSubmit { searchSpotify() }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(.white.opacity(0.08)))
                .padding(.top, 3 + bigger)
            }

            AudioOutputButton()
                .padding(.trailing, 2)
        }
        .frame(maxWidth: .infinity)
    }

    /// Battery and system facts — its own page rather than a squeezed corner
    /// on the media page. Rebuilt with explicit widths on both blocks rather
    /// than letting them size themselves intrinsically inside a Spacer-split
    /// row — the goal throughout `expanded` now is that nothing about this
    /// page's width is inferred anywhere in the chain.
    /// Second page: battery/time plus the nearest upcoming assignments,
    /// merged into one page rather than two separate ones — consolidated on
    /// request to cut down the number of pages to swipe through. Shows the
    /// top 2 deadlines rather than the original 3, the trade needed to keep
    /// real margin (22.5pt, verified before writing this) within the page's
    /// height budget once both pieces share one page.
    private var statusPage: some View {
        let grow = min(24, spare * 0.25, spareWidth / 3 + 14)
        let rows = 2 + Int((spare - grow) / 18)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 0) {
                HStack(spacing: 10) {
                    BatteryGauge(percentage: viewModel.battery.percentage,
                                charging: viewModel.battery.isCharging)
                        .frame(width: 40 + grow, height: 40 + grow)

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(viewModel.battery.percentage.map { "\($0)%" } ?? "—")
                            .font(.system(size: 18 + grow * 0.25, weight: .semibold, design: .default))
                            .foregroundStyle(batteryStatusColor(percentage: viewModel.battery.percentage))
                        if viewModel.battery.isCharging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.green)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                .frame(width: 116 + grow * 1.7, alignment: .leading)

                Spacer(minLength: 2)

                VStack(alignment: .trailing, spacing: 2) {
                    TimeReadout(style: .short)
                        .font(.system(size: 15 + grow * 0.25, weight: .semibold, design: .default))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)

                    TimeReadout(style: .date)
                        .font(.system(size: 9, weight: .medium, design: .default))
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: 92 + grow, alignment: .trailing)
            }

            if viewModel.calendarDeadlines.authorizationDenied {
                Text("Calendar access denied")
                    .font(.system(size: 9, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.5))
            } else if viewModel.calendarDeadlines.upcoming.isEmpty {
                Text("Nothing due soon")
                    .font(.system(size: 9, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.4))
            } else {
                ForEach(viewModel.calendarDeadlines.upcoming.prefix(rows)) { deadline in
                    HStack(spacing: 6) {
                        Image(systemName: deadline.isReminder ? "checklist" : "calendar")
                            .font(.system(size: 7, weight: .semibold))
                            .foregroundStyle(.purple.opacity(0.55))
                            .frame(width: 8, alignment: .center)
                        Text(deadline.title)
                            .font(.system(size: 10, weight: .semibold, design: .default))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            // `maxWidth`, not a fixed `width` — a short
                            // title now hugs its own content, so the due
                            // text sits right after it instead of being
                            // pushed out to a fixed far-right position with
                            // empty space in between. Still capped so a
                            // genuinely long title can't push the due text
                            // off the page or overflow it.
                            .frame(maxWidth: 140 + spareWidth, alignment: .leading)
                        Text(relativeDue(deadline.dueDate))
                            .font(.system(size: 8, weight: .medium, design: .default))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }
            }

            // Cycle count and battery health — buried four clicks deep in
            // System Settings normally (About This Mac > System Report >
            // Power), which is roughly why nobody checks it. Only shown
            // when both values are actually available — a desktop Mac or a
            // battery that hasn't reported health data yet just omits this
            // line rather than showing a placeholder.
            // Combined system status — battery health, CPU, and memory all
            // on one line rather than three separate rows, deliberately:
            // adding a genuinely new row for CPU/memory specifically would
            // have pushed this page's height past its budget (checked
            // before choosing this, not after), while extending an
            // existing line costs nothing extra. Each piece is
            // independently optional — a desktop Mac has no battery health
            // to report but should still show CPU/memory, so this only
            // hides entirely when literally nothing is available yet.
            // "Now / next" from your calendar takes this same bottom line
            // when there's a timed event on now or in the next 12 hours —
            // replacing the CPU/RAM line rather than adding a row, because
            // this page's height is already fully budgeted. Same font and
            // single line, so the page height can't change.
            if let line = nowNextLine {
                HStack(spacing: 4) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(.purple.opacity(0.7))
                    Text(line)
                        .font(.system(size: 8, weight: .semibold, design: .default))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    // Join: for a call on now, or starting within 10 min.
                    // Same 8pt type as the line, so the row stays one line
                    // tall (the page's height budget is fully used).
                    if let url = joinableMeetingURL {
                        Spacer(minLength: 2)
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Text("Join")
                                .font(.system(size: 8, weight: .bold, design: .default))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .background(Capsule().fill(.green.opacity(0.75)))
                        }
                        .buttonStyle(PressScaleButtonStyle())
                    }
                }
            } else if let line = systemStatusLine {
                Text(line)
                    .font(.system(size: 8, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.35))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        // Battery and time were sitting flush against their own edges (zero
        // margin) — this insets both toward the centre by the same amount,
        // keeping them mirror images of each other rather than shifting one
        // without the other.
        .padding(.horizontal, 8)
    }

    /// Third page: the Pomodoro timer. Same explicit-width discipline as
    /// the other three pages — a fixed-size ring/icon block, a fixed-size
    /// text block, a flexible gap, then fixed-size buttons. The flexible
    /// `Spacer` here is safe (unlike the original ZStack/conditional-content
    /// bug): this HStack receives an unambiguous width from the explicit
    /// `.frame(width: pageWidth, ...)` applied at the call site in
    /// `expanded`, so there's nothing left for the Spacer to have to infer.
    private var timerPage: some View {
        let grow = min(28, spare * 0.3)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                if isAddingCustomTimer {
                    addCustomTimerRow
                } else {
                    ZStack {
                        Circle().stroke(.white.opacity(0.15), lineWidth: 4)
                        Circle()
                            .trim(from: 0, to: viewModel.pomodoro.progress)
                            .stroke(viewModel.pomodoro.isBreakLike ? Color.green : Color.white.opacity(0.85),
                                   style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: viewModel.pomodoro.isBreakLike ? "cup.and.saucer.fill" : "brain.head.profile")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .frame(width: 40 + grow, height: 40 + grow)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(formattedTime(viewModel.pomodoro.remaining))
                            .font(.system(size: 18 + grow * 0.2, weight: .semibold, design: .default))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .lineLimit(1)
                        Text(viewModel.pomodoro.phase.label)
                            .font(.system(size: 9, weight: .medium, design: .default))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                    .frame(width: 80, alignment: .leading)

                    Spacer(minLength: 0)

                    timerPresetButton

                    HStack(spacing: 8) {
                        TransportButton(symbol: "arrow.counterclockwise") {
                            viewModel.pomodoro.reset()
                        }
                        TransportButton(
                            symbol: viewModel.pomodoro.isRunning ? "pause.fill" : "play.fill",
                            size: 13
                        ) {
                            if viewModel.pomodoro.isRunning {
                                viewModel.pomodoro.pause()
                            } else {
                                viewModel.pomodoro.start()
                            }
                        }
                    }
                }
            }

            if !isAddingCustomTimer {
                Text(sessionStatsLine)
                    .font(.system(size: 8, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
                focusHeatmap(spare: spare - grow)
            }
        }
        .padding(.horizontal, 8)
    }

    private var sessionStatsLine: String {
        let sessions = viewModel.pomodoro.focusSessionsToday
        let minutes = viewModel.pomodoro.focusMinutesToday
        if sessions == 0 {
            return "No focus sessions completed today"
        }
        let sessionWord = sessions == 1 ? "session" : "sessions"
        return "\(sessions) \(sessionWord) today · \(minutes) min focused"
    }

    /// 5-week GitHub-contribution-graph-style heatmap of `focusHistory` —
    /// pure visualization of data already being tracked (no new API, no
    /// new permission), 7 columns (day-within-week) × 5 rows (week),
    /// oldest at top-left, today at bottom-right. Sized down to 5pt
    /// squares with 1pt spacing specifically because the timer page's
    /// remaining slack (5.9pt after this) was checked before writing it,
    /// not assumed to have room.
    private func focusHeatmap(spare: CGFloat) -> some View {
        let gap: CGFloat = spare > 20 ? 2 : 1
        let cellHeight = min(18, max(5, (29 + spare - 4 * gap) / 5))
        let cellWidth = min(cellHeight * 3, cellHeight + spareWidth / 7)
        let days = heatmapDays
        // At least 1 so an all-zero history (nothing completed in the
        // whole 35-day window yet) doesn't divide by zero — every square
        // just renders at its dimmest in that case.
        let maxSessions = max(days.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: gap) {
            ForEach(0..<5, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { col in
                        let index = row * 7 + col
                        let count = index < days.count ? days[index] : 0
                        RoundedRectangle(cornerRadius: min(3, cellHeight / 5))
                            .fill(Color.green.opacity(
                                count == 0 ? 0.08 : min(0.25 + Double(count) / Double(maxSessions) * 0.75, 1.0)
                            ))
                            .frame(width: cellWidth, height: cellHeight)
                    }
                }
            }
        }
    }

    /// 35 slots, oldest to newest, each holding that day's completed
    /// session count (0 for a day with no history entry — `focusHistory`
    /// only stores days with at least one completed session, not every
    /// calendar day, so the full contiguous range has to be reconstructed
    /// here rather than iterating `focusHistory` directly). The most
    /// recent slot (today) specifically reads `focusSessionsToday` live
    /// rather than looking today up in `focusHistory` — today's count
    /// hasn't rolled into history yet at all until the day actually
    /// changes, so looking it up there would always show today as empty
    /// even after completing several sessions. Caught and fixed this
    /// before finalizing the view, not after.
    private var heatmapDays: [Int] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let historyByDay = Dictionary(uniqueKeysWithValues: viewModel.pomodoro.focusHistory.map {
            (calendar.startOfDay(for: $0.date), $0.sessions)
        })
        return (0..<35).map { offset in
            let daysAgo = 34 - offset
            if daysAgo == 0 {
                return viewModel.pomodoro.focusSessionsToday
            }
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: today) else { return 0 }
            return historyByDay[calendar.startOfDay(for: day)] ?? 0
        }
    }

    /// Lists every preset by name, current one checked, plus "Add Timer…" —
    /// same `Menu` pattern as `AudioOutputButton` on the media page.
    private var timerPresetButton: some View {
        Menu {
            ForEach(Array(viewModel.pomodoro.presets.enumerated()), id: \.element.id) { index, preset in
                Button {
                    viewModel.pomodoro.selectPreset(index)
                } label: {
                    if index == viewModel.pomodoro.activePresetIndex {
                        Label(preset.name, systemImage: "checkmark")
                    } else {
                        Text(preset.name)
                    }
                }
            }
            Divider()
            Button {
                isAddingCustomTimer = true
            } label: {
                Label("Add Timer…", systemImage: "plus")
            }
            if viewModel.pomodoro.presets.count > 1 {
                Menu("Remove Timer") {
                    ForEach(Array(viewModel.pomodoro.presets.enumerated()).filter { $0.offset > 0 },
                           id: \.element.id) { index, preset in
                        Button(preset.name) {
                            viewModel.pomodoro.removeCustomTimer(at: index)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "list.bullet")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 18, height: 18)
        .fixedSize()
    }

    /// Compact "name + minutes" entry, replacing the ring/countdown/controls
    /// row temporarily rather than growing the page's height — the same
    /// swap-content-not-grow-space approach used everywhere sizing has
    /// mattered in this app.
    @ViewBuilder
    private var addCustomTimerRow: some View {
        TextField("Name", text: $customTimerName)
            .textFieldStyle(.plain)
            .font(.system(size: 10, weight: .medium, design: .default))
            .foregroundStyle(.white)
            .frame(width: 110, alignment: .leading)

        TextField("Min", text: $customTimerMinutes)
            .textFieldStyle(.plain)
            .font(.system(size: 10, weight: .medium, design: .default))
            .foregroundStyle(.white)
            .frame(width: 36, alignment: .leading)
            .onSubmit { saveCustomTimer() }

        Spacer(minLength: 0)

        HStack(spacing: 8) {
            TransportButton(symbol: "xmark") {
                isAddingCustomTimer = false
                customTimerName = ""
                customTimerMinutes = ""
            }
            TransportButton(symbol: "checkmark") {
                saveCustomTimer()
            }
        }
    }

    private func saveCustomTimer() {
        guard let minutes = Double(customTimerMinutes), minutes > 0 else { return }
        viewModel.pomodoro.addCustomTimer(name: customTimerName, minutes: minutes)
        isAddingCustomTimer = false
        customTimerName = ""
        customTimerMinutes = ""
    }

    private func formattedTime(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// Fifth page: recent clipboard text, tap any row to copy it back.
    /// Single flexible Text per row, nothing competing for width the way
    /// the assignments/system pages' split rows did — safe to let it just
    /// truncate naturally within the row rather than needing an explicit
    /// per-element width.
    /// Fourth page: clipboard history and the quick note, merged into one
    /// page rather than two separate ones — same consolidation reasoning as
    /// `statusPage`. Section labels added for both halves here (the
    /// standalone clipboard page never needed one; sharing a page with
    /// something else makes the label worth adding for clarity). Verified
    /// at 18.5pt of slack before writing this, with clipboard trimmed to
    /// the top 2 items rather than 3 to make room.
    // MARK: - Studio page

    /// Tap tempo, delay/reverb times for that tempo, note ↔ frequency, and
    /// the last chord played on a MIDI keyboard. Height budget: the page has
    /// ~80pt below the notch; this uses ~75 (32 + 4 + 21 + 4 + 14).
    private var studioPage: some View {
        let tempo = viewModel.studioTempo
        let times = tempo.delayTimes
        let pad = 32 + min(28, spare * 0.3)
        let rowHeight = 10 + min(12, spare * 0.1)
        return VStack(alignment: .leading, spacing: 4 + min(14, spare * 0.12)) {
            // Row 1 (32pt): TAP pad, BPM, ÷2 / ×2.
            HStack(spacing: 10) {
                Button {
                    tempo.tap()
                } label: {
                    Text("TAP")
                        .font(.system(size: pad * 0.28, weight: .heavy, design: .default))
                        .foregroundStyle(.white)
                        .frame(width: pad, height: pad)
                        .background(Circle().fill(.pink.opacity(tempo.tapCount > 0 ? 0.55 : 0.3)))
                        .overlay(Circle().stroke(.white.opacity(0.2), lineWidth: 0.5))
                }
                .buttonStyle(PressScaleButtonStyle())
                .help("Click in time with the music")

                VStack(alignment: .leading, spacing: 0) {
                    Text(String(format: "%.1f", tempo.bpm))
                        .font(.system(size: 17 + (pad - 32) * 0.35, weight: .semibold, design: .default))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(tempo.tapCount >= 2 ? "BPM · \(tempo.tapCount) taps" : "BPM · tap 4+ times")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .lineLimit(1)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    studioChip("÷2") { tempo.halve() }
                    studioChip("×2") { tempo.double() }
                }
            }
            .frame(height: pad)

            // Row 2 (~21pt): delay times in ms — straight, then dotted/triplet.
            VStack(alignment: .leading, spacing: 1) {
                delayRow(Array(times.prefix(3)), height: rowHeight)
                delayRow(Array(times.suffix(3)), height: rowHeight)
            }
            .background(DotGridBackground())

            // Row 3 (~14pt): note ↔ frequency, and the last chord played.
            HStack(spacing: 6) {
                TextField("A4 or 440", text: $pitchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 9, weight: .semibold, design: .default))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(.white.opacity(0.08)))
                    .frame(width: 62)
                Text(PitchMath.convert(pitchQuery) ?? (pitchQuery.isEmpty ? "note ↔ Hz" : "?"))
                    .font(.system(size: 8, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 2)
                HStack(spacing: 3) {
                    Image(systemName: "pianokeys")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.pink.opacity(0.75))
                    Text(viewModel.midi.lastChord ?? (viewModel.midi.sourceCount == 0 ? "no MIDI" : "—"))
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(1)
                }
                .help(viewModel.midi.sourceCount == 0
                      ? "No MIDI keyboard found — plug one in to see chord names"
                      : "Last chord played on your MIDI keyboard")
            }
            .frame(height: 14)
        }
        .padding(.horizontal, 8)
    }

    private func delayRow(_ items: [(label: String, ms: Double)], height: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                HStack(spacing: 3) {
                    Text(item.label)
                        .foregroundStyle(.white.opacity(0.45))
                    Text(item.ms >= 1000 ? String(format: "%.2f s", item.ms / 1000) : String(format: "%.0f ms", item.ms))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .font(.system(size: 8.5 + (height - 10) * 0.3, weight: .semibold, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(height: height)
    }

    private func studioChip(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Capsule().fill(.white.opacity(0.1)))
        }
        .buttonStyle(PressScaleButtonStyle())
    }

    /// One clipboard row: pin/type icon, then the text (one line) or, for
    /// an image, a small thumbnail and its pixel size. Kept to the same
    /// ~14pt height as a text row, so two rows fit the page either way.
    @ViewBuilder
    private func clipboardRow(_ item: ClipboardHistory.Item) -> some View {
        HStack(spacing: 6) {
            Image(systemName: item.pinned ? "pin.fill" : (item.isImage ? "photo" : "doc.on.clipboard"))
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(item.pinned ? Color.yellow.opacity(0.8) : Color.white.opacity(0.4))
                .frame(width: 8, alignment: .center)
            if let text = item.text {
                Text(text)
                    .font(.system(size: 11, weight: .semibold, design: .default))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
            } else {
                if let image = viewModel.clipboardHistory.image(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 22, height: 13)
                        .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
                }
                Text(item.imageSize.map { "Image \(Int($0.width))×\(Int($0.height))" } ?? "Image")
                    .font(.system(size: 11, weight: .semibold, design: .default))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
            }
        }
    }

    private var utilityPage: some View {
        let count = viewModel.clipboardHistory.items.count
        // Wide: clipboard and note side by side. Otherwise stacked, with
        // spare height shared between more rows and a taller note.
        let sideBySide = pageArea.width > 400
        let rows: Int
        let noteHeight: CGFloat
        if sideBySide {
            rows = max(2, Int((pageArea.height - 14) / 17.5))
            noteHeight = pageArea.height - 18
        } else {
            let wanted = 2 + Int(spare * 0.6 / 17.5)
            rows = max(2, min(wanted, count))
            noteHeight = 16 + spare - CGFloat(rows - 2) * 17.5
        }
        let layout = sideBySide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                                : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        return layout {
            clipboardSection(rows: rows)
                .frame(maxWidth: .infinity, alignment: .leading)
            noteSection(height: noteHeight)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
    }

    private func clipboardSection(rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            // Header: "Clipboard" plus an "All (N)" menu with the whole
            // history (both on one 9pt line, so the page height is
            // unchanged).
            HStack(spacing: 4) {
                Text("Clipboard")
                    .font(.system(size: 9, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer(minLength: 0)
                if viewModel.clipboardHistory.items.count > rows {
                    ClipboardAllMenu(history: viewModel.clipboardHistory) { item in
                        viewModel.clipboardHistory.copyBack(item)
                        showConfirmation(icon: "doc.on.clipboard", label: "Copied")
                    }
                }
            }

            if viewModel.clipboardHistory.items.isEmpty {
                Text("Nothing copied yet")
                    .font(.system(size: 10, weight: .medium, design: .default))
                    .foregroundStyle(.white.opacity(0.5))
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(viewModel.clipboardHistory.items.prefix(rows)) { item in
                        Button {
                            viewModel.clipboardHistory.copyBack(item)
                            showConfirmation(icon: "doc.on.clipboard", label: "Copied")
                        } label: {
                            clipboardRow(item)
                        }
                        .buttonStyle(PressScaleButtonStyle())
                        .contextMenu {
                            Button("Copy") {
                                viewModel.clipboardHistory.copyBack(item)
                                showConfirmation(icon: "doc.on.clipboard", label: "Copied")
                            }
                            Button(item.pinned ? "Unpin" : "Pin") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    viewModel.clipboardHistory.togglePin(item)
                                }
                            }
                            Button("Delete") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    viewModel.clipboardHistory.delete(item)
                                }
                            }
                            Divider()
                            Button("Clear All Unpinned") {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                    viewModel.clipboardHistory.clearUnpinned()
                                }
                            }
                        }
                    }
                }
                .background(DotGridBackground())
            }
        }
    }

    private func noteSection(height: CGFloat) -> some View {
        let text = Binding(get: { viewModel.quickNote.text }, set: { viewModel.quickNote.text = $0 })
        return VStack(alignment: .leading, spacing: 3) {
            Text("Note")
                .font(.system(size: 9, weight: .medium, design: .default))
                .foregroundStyle(.white.opacity(0.5))

            if height < 34 {
                // One line: the plain `TextField` form, like every other
                // field here (the `axis: .vertical` one wasn't clickable).
                TextField("Jot something down…", text: text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold, design: .default))
                    .foregroundStyle(.white)
                    .background(RuledLinesBackground())
            } else {
                TextEditor(text: text)
                    .font(.system(size: 12, weight: .semibold, design: .default))
                    .foregroundColor(.white)
                    .scrollContentBackground(.hidden)
                    .scrollIndicators(.never)
                    // TextEditor insets its text 5pt; line it up again.
                    .padding(.horizontal, -5)
                    .frame(height: height)
                    .background(alignment: .topLeading) {
                        if viewModel.quickNote.text.isEmpty {
                            Text("Jot something down…")
                                .font(.system(size: 12, weight: .semibold, design: .default))
                                .foregroundStyle(.white.opacity(0.3))
                        }
                    }
                    .background(RuledLinesBackground(spacing: 15))
            }
        }
    }
}

/// Brightens the edges of the open panel you can pull, while the pointer is
/// on them.
private struct ResizeHint: View {
    let edges: ResizeEdges
    let radius: CGFloat

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                if edges.contains(.left) { bar(3, h * 0.3).position(x: 3.5, y: h / 2) }
                if edges.contains(.right) { bar(3, h * 0.3).position(x: w - 3.5, y: h / 2) }
                if edges.contains(.top) { bar(w * 0.2, 3).position(x: w / 2, y: 3.5) }
                if edges.contains(.bottom) { bar(w * 0.2, 3).position(x: w / 2, y: h - 3.5) }
            }
        }
        .animation(.easeOut(duration: 0.12), value: edges)
    }

    private func bar(_ width: CGFloat, _ height: CGFloat) -> some View {
        Capsule().fill(.white.opacity(0.75)).frame(width: width, height: height)
    }
}

// MARK: - Pieces

/// Several overlapping blurred colour blobs, each drifting on its own slow
/// elliptical path and slowly shifting hue, merged by a heavy blur into one
/// soft, continuously moving cloud of light. Throttled to 24fps (see the
/// TimelineView inside) rather than full display-refresh-rate redraws —
/// blurring is expensive enough that running it unthrottled, continuously,
/// for as long as the island isn't collapsed, was a real source of lag.
private struct AuroraGlow: View {
    /// nil = the original prism shimmer (three hues, mostly white). A hue
    /// (0–1) = a single-colour glow, a bit more saturated so the colour
    /// actually reads.
    var hue: Double? = nil

    private var hues: (Double, Double, Double) {
        guard let hue else { return (0.55, 0.78, 0.98) }
        return (hue - 0.04, hue, hue + 0.04)
    }

    private var saturation: Double { hue == nil ? 0.28 : 0.5 }

    var body: some View {
        // 24 fps rather than `.animation` (which redraws at the display's
        // full refresh rate, 60Hz+, forever, for as long as the island isn't
        // collapsed). Slow, drifting motion like this reads as perfectly
        // smooth well below display refresh rate, and this is a heavy
        // operation to be running unthrottled: blurring three overlapping
        // circles is genuinely expensive, and doing it 60+ times a second
        // for a purely decorative element was a real, avoidable source of
        // lag while peeking or expanded.
        TimelineView(.periodic(from: .now, by: 1.0 / 24.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                blob(baseHue: hues.0, radius: 40, speedX: 0.21, speedY: 0.17, phase: 0, t: t)
                blob(baseHue: hues.1, radius: 36, speedX: -0.16, speedY: 0.23, phase: 2.1, t: t)
                blob(baseHue: hues.2, radius: 38, speedX: 0.13, speedY: -0.19, phase: 4.2, t: t)
            }
            .blur(radius: 20)
        }
    }

    /// `baseHue` picks the colour family (0.55 = cyan-blue, 0.78 = violet,
    /// 0.98 = warm pink-red — spread wider across the spectrum than the
    /// original 0.62/0.78/0.94 arc, for more of a prismatic, multi-color
    /// quality rather than a narrow aurora-like band); the small sine term
    /// on top makes it drift slowly through nearby hues so the glow never
    /// looks static even holding still, without wandering into a
    /// completely different colour. Saturation dropped from 0.7 to 0.28 and
    /// brightness raised from 0.95 to 0.98 — the reference point given for
    /// this (the faint iridescent glare when two iPhones' Dynamic Islands
    /// touch for NameDrop) reads as mostly white with only a slight tint of
    /// color, not a saturated color blob; this is meant to look the same
    /// way, a bright shimmer with a hint of hue rather than the color
    /// itself being the point.
    private func blob(baseHue: Double, radius: CGFloat, speedX: Double, speedY: Double,
                      phase: Double, t: Double) -> some View {
        let dx = cos(t * speedX + phase) * 16
        let dy = sin(t * speedY + phase) * 10
        let hue = (baseHue + sin(t * 0.05 + phase) * 0.04)
            .truncatingRemainder(dividingBy: 1)
        return Circle()
            .fill(Color(hue: hue < 0 ? hue + 1 : hue, saturation: saturation, brightness: 0.98))
            .frame(width: radius, height: radius)
            .offset(x: dx, y: dy)
    }
}

/// Ticks itself. Relying on the 2-second media poll to redraw the clock left it
/// showing a stale minute for up to two seconds, which is exactly the kind of
/// thing you notice at 11:59.
private struct TimeReadout: View {
    enum Style { case short, date }
    let style: Style

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(format(context.date))
                .monospacedDigit()
        }
    }

    private func format(_ date: Date) -> String {
        let f = DateFormatter()
        switch style {
        case .short: f.setLocalizedDateFormatFromTemplate("j:mm")
        case .date: f.setLocalizedDateFormatFromTemplate("EEE d MMM")
        }
        return f.string(from: date)
    }
}

/// A bolt that gently pulses while charging; a plain, static battery glyph
/// when not. The animation itself is what signals "just plugged in" — not
/// just the icon choice — the closest plain-SwiftUI equivalent of the
/// iPhone's charging pop-up without reaching for anything exotic.
/// Lists available audio output devices and switches on tap — the current
/// device gets a checkmark. Queries CoreAudio directly inside the Menu's
/// content closure rather than caching a device list separately: a Mac
/// typically has two or three output devices at most, so the handful of
/// AudioObjectGetPropertyData calls involved cost microseconds, cheap enough
/// not to bother precomputing.
private struct AudioOutputButton: View {
    var body: some View {
        Menu {
            let current = AudioDevices.currentOutputDevice
            ForEach(AudioDevices.outputDevices()) { device in
                Button {
                    AudioDevices.setDefaultOutput(device)
                } label: {
                    if device.id == current?.id {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Text(device.name)
                    }
                }
            }
        } label: {
            Image(systemName: "hifispeaker.and.homepodmini")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 20, height: 20)
        .fixedSize()
    }
}

/// Used throughout Sill for "no chrome, just scale feedback" buttons — grows
/// slightly on hover if the caller tracks and passes hover state in, shrinks
/// on press. Press takes explicit priority over hover-grow, computed as one
/// single scale value, rather than layering `.scaleEffect()` from the call
/// site on top of a separate one inside a `ButtonStyle` — two scale sources
/// like that would compound (multiply) in a way that's hard to predict
/// without live-testing the exact numbers, so this keeps it to one.
struct PressScaleButtonStyle: ButtonStyle {
    var hovering: Bool = false
    var hoverScale: CGFloat = 1.12
    var pressScale: CGFloat = 0.82

    func makeBody(configuration: Configuration) -> some View {
        let scale: CGFloat = configuration.isPressed ? pressScale : (hovering ? hoverScale : 1.0)
        configuration.label
            .scaleEffect(scale)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: hovering)
    }
}

private struct TransportButton: View {
    let symbol: String
    var size: CGFloat = 11
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white.opacity(hovering ? 1 : 0.72))
                .frame(width: 19, height: 19)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleButtonStyle(hovering: hovering))
        .onHover { hovering = $0 }
    }
}

private struct Artwork: View {
    let image: NSImage?
    let seed: String

    var body: some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
        } else {
            // Deterministic gradient, so a track without a cover still gets a
            // stable identity instead of a grey square.
            let hue = Double(abs(seed.hashValue % 360)) / 360.0
            LinearGradient(
                colors: [
                    Color(hue: hue, saturation: 0.55, brightness: 0.85),
                    Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1),
                          saturation: 0.7, brightness: 0.45)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

private struct Scrubber: View {
    @ObservedObject var viewModel: NotchViewModel
    /// Live position while actively dragging — overrides the computed
    /// playback progress so the bar follows the cursor immediately, rather
    /// than waiting for a seek to complete and the next poll to confirm it.
    /// nil whenever not dragging, which falls back to real playback state.
    @State private var dragFraction: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            GeometryReader { geo in
                let p = dragFraction ?? progress(at: context.date)
                ZStack(alignment: .leading) {
                    // Fills the full (now taller) frame for hit-testing —
                    // this is what the drag actually attaches to. The
                    // visible bar stays a thin 2.5pt line centred inside it;
                    // that sliver alone would be nearly impossible to grab
                    // precisely with a cursor.
                    Color.clear

                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.16))
                            Capsule()
                                .fill(.white.opacity(0.85))
                                .frame(width: max(0, geo.size.width * p))
                        }
                        .frame(height: 2.5)
                        Spacer(minLength: 0)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    // minimumDistance: 0 so a plain click/tap (no movement)
                    // still counts as "seek to this point," not just a drag.
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            dragFraction = min(1, max(0, value.location.x / geo.size.width))
                        }
                        .onEnded { value in
                            let fraction = min(1, max(0, value.location.x / geo.size.width))
                            if let duration = viewModel.media.nowPlaying?.duration, duration > 0 {
                                viewModel.media.seek(to: fraction * duration)
                            }
                            // seek()'s own optimistic update already moves
                            // nowPlaying.position to match, so clearing this
                            // back to nil doesn't cause a visible jump.
                            dragFraction = nil
                        }
                )
            }
        }
    }

    private func progress(at date: Date) -> Double {
        guard let np = viewModel.media.nowPlaying, np.duration > 0 else { return 0 }
        // Interpolate forward from the last sample so the bar moves smoothly
        // between 2-second polls. Clamped, so a bad duration can't overrun.
        let drift = np.isPlaying ? date.timeIntervalSince(viewModel.media.updatedAt) : 0
        return min(1, max(0, (np.position + drift) / np.duration))
    }
}

/// A bigger ring gauge for the system page — BatteryPill (below) is sized for
/// the cramped peek view; this one gets real space to be legible.
private struct BatteryGauge: View {
    let percentage: Int?
    let charging: Bool

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.15), lineWidth: 4)
            if let percentage {
                Circle()
                    .trim(from: 0, to: CGFloat(percentage) / 100)
                    .stroke(batteryStatusColor(percentage: percentage),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Image(systemName: charging ? "bolt.fill" : "battery.100")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
        }
    }
}

/// Shared red/low-battery, yellow/getting-low, plain-white/otherwise colour
/// rule — used by the ring gauge, the percentage text on the battery page,
/// and the status page's background tint, so all three always agree rather
/// than risking drift between separately-maintained copies of the same
/// logic. Simple discrete thresholds rather than the smoothly-interpolated
/// hue gradient this used to be — removed on request in favour of flat,
/// unambiguous color bands: a battery reading is either fine, getting low,
/// or critically low, not a continuous spectrum in between.
private func batteryStatusColor(percentage: Int?) -> Color {
    guard let percentage else { return .white.opacity(0.85) }
    if percentage <= 15 { return .red }
    if percentage <= 30 { return .yellow }
    return .white.opacity(0.85)
}

private struct BatteryPill: View {
    let percentage: Int?
    let charging: Bool

    var body: some View {
        if let percentage {
            HStack(spacing: 4) {
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Color.green)
                }
                Text("\(percentage)%")
                    .font(.system(size: 9, weight: .semibold, design: .default))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(.white.opacity(0.35), lineWidth: 1)
                        .frame(width: 18, height: 9)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(fillColor(percentage))
                        .frame(width: max(2, 16 * CGFloat(percentage) / 100), height: 7)
                        .padding(.leading, 1)
                }
            }
        }
    }

    private func fillColor(_ percentage: Int) -> Color {
        if charging { return .green }
        if percentage <= 15 { return .red }
        if percentage <= 30 { return .yellow }
        return .white.opacity(0.85)
    }
}

/// A faint horizontal-ruled-lines texture, evoking a notepad — the visual
/// cue for the quick-note field. Drawn via `Canvas` rather than a repeating
/// `Image`, since it's simpler to get exact, resolution-independent line
/// spacing this way; no precedent for raw `Canvas` drawing existed anywhere
/// else in this app before this, though it's a standard, well-established
/// SwiftUI API. Applied purely as a `.background()`, so it costs nothing in
/// the layout budget — it decorates whatever space the field already
/// occupies rather than needing more of it. Tight 7pt line spacing
/// specifically because the field itself is only about 12-13pt tall; a
/// wider spacing more typical of real ruled paper wouldn't show more than
/// a single line in a space this small.
private struct RuledLinesBackground: View {
    var spacing: CGFloat = 7
    var color: Color = .white.opacity(0.09)

    var body: some View {
        Canvas { context, size in
            var y: CGFloat = spacing
            while y < size.height {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(path, with: .color(color), lineWidth: 0.5)
                y += spacing
            }
        }
    }
}

/// A faint dot-grid texture — the visual cue for clipboard items,
/// deliberately a different pattern from the note's ruled lines so the two
/// areas read as visually distinct kinds of content at a glance, not just
/// distinguished by their text labels. Same `.background()`-only,
/// zero-layout-cost approach as `RuledLinesBackground`.
private struct DotGridBackground: View {
    var spacing: CGFloat = 5
    var color: Color = .white.opacity(0.07)

    var body: some View {
        Canvas { context, size in
            var y: CGFloat = spacing / 2
            while y < size.height {
                var x: CGFloat = spacing / 2
                while x < size.width {
                    let dot = CGRect(x: x, y: y, width: 1, height: 1)
                    context.fill(Path(ellipseIn: dot), with: .color(color))
                    x += spacing
                }
                y += spacing
            }
        }
    }
}

/// A starting icon that cross-fades and scales into a green checkmark after
/// a brief delay — the Face-ID-style "pending → accepted" language, applied
/// to things Sill genuinely has direct knowledge of (a clipboard copy, a
/// file getting staged) rather than an actual system Touch ID hook, which
/// has no public API for a third-party app to observe at all. Built with
/// plain opacity/scale cross-fade rather than SwiftUI's newer
/// `.symbolEffect(.replace)` symbol-morph API, which only exists from
/// macOS 14, past this app's macOS 13 minimum — the two icons are simply
/// layered in a `ZStack` and faded/scaled in opposite directions.
private struct ConfirmationHUDBody: View {
    let event: NotchViewModel.ConfirmationEvent
    let size: CGSize
    let notchWidth: CGFloat
    @State private var confirmed = false

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                Image(systemName: event.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .opacity(confirmed ? 0 : 1)
                    .scaleEffect(confirmed ? 0.6 : 1)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.green)
                    .symbolRenderingMode(.monochrome)
                    .opacity(confirmed ? 1 : 0)
                    .scaleEffect(confirmed ? 1 : 1.4)
            }
            .padding(.leading, 8)

            // The hardware notch is opaque; nothing may be drawn here.
            Spacer(minLength: notchWidth)

            Text(event.label)
                .font(.system(size: 10, weight: .semibold, design: .default))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.trailing, 8)
        }
        .frame(height: size.height, alignment: .center)
        .onAppear {
            // A brief "pending" beat before morphing to the checkmark —
            // instant would just look like the checkmark was always there,
            // losing the "confirmed" quality the delay is what actually
            // communicates.
            guard event.confirms else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6).delay(0.35)) {
                confirmed = true
            }
        }
    }
}



/// "All (N)" — the whole clipboard history as a menu; choosing an item
/// copies it again. A real AppKit menu (like the audio-output picker), so
/// it's subject to the same page opacity/hit-testing gating as that one.
private struct ClipboardAllMenu: View {
    @ObservedObject var history: ClipboardHistory
    let onCopy: (ClipboardHistory.Item) -> Void

    var body: some View {
        Menu {
            ForEach(history.items) { item in
                Button((item.pinned ? "📌 " : "") + label(for: item)) { onCopy(item) }
            }
            Divider()
            Button("Clear All Unpinned") { history.clearUnpinned() }
        } label: {
            Text("All (\(history.items.count))")
                .font(.system(size: 9, weight: .medium, design: .default))
                .foregroundStyle(.white.opacity(0.6))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func label(for item: ClipboardHistory.Item) -> String {
        if let text = item.text {
            let oneLine = text.replacingOccurrences(of: "\n", with: " ")
            return oneLine.count > 60 ? String(oneLine.prefix(60)) + "…" : oneLine
        }
        if let size = item.imageSize { return "Image \(Int(size.width))×\(Int(size.height))" }
        return "Image"
    }
}
