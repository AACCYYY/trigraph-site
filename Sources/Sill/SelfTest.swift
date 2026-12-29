#if SILLTEST
import AppKit

/// Test builds only (-DSILLTEST): drives the real island with real mouse
/// positions and events, checks where it ends up and takes screenshots.
final class SelfTest {
    let c: NotchController
    var failures = 0
    var menu: NSMenu?
    weak var app: AppDelegate?
    init(_ c: NotchController) { self.c = c }

    func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }
    func ui<T>(_ f: () -> T) -> T { DispatchQueue.main.sync(execute: f) }
    func check(_ ok: Bool, _ what: String) { print(ok ? "PASS" : "FAIL", what); if !ok { failures += 1 }; fflush(stdout) }
    var vm: NotchViewModel { c.testModel }
    var rect: NSRect { ui { c.testModel.islandScreenRect } }
    /// Only from inside `ui`.
    func rect0() -> NSRect { c.testModel.islandScreenRect }
    var screen: NSScreen { NSScreen.screens[0] }

    func warp(_ p: NSPoint) {
        CGWarpMouseCursorPosition(CGPoint(x: p.x, y: screen.frame.maxY - p.y)); pause(0.03)
    }
    /// Real system events, delivered the way a trackpad's are.
    func send(_ t: CGEventType) {
        let m = NSEvent.mouseLocation
        CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: CGPoint(x: m.x, y: screen.frame.maxY - m.y), mouseButton: .left)?.post(tap: .cghidEventTap)
        pause(0.03)
    }
    func dragMouse(_ a: NSPoint, _ b: NSPoint) {
        warp(a); pause(0.25); send(.leftMouseDown)
        for i in 1...12 { let f = CGFloat(i) / 12
            let q = CGPoint(x: a.x + (b.x - a.x) * f, y: screen.frame.maxY - (a.y + (b.y - a.y) * f))
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: q, mouseButton: .left)?.post(tap: .cghidEventTap); pause(0.04) }
        send(.leftMouseUp); pause(0.5)
    }
    func shot(_ name: String) {
        pause(0.5)
        let r = rect.insetBy(dx: -45, dy: -45).intersection(screen.frame)
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        p.arguments = ["-x", "-R\(Int(r.minX)),\(Int(screen.frame.maxY - r.maxY)),\(Int(r.width)),\(Int(r.height))", "shots/\(name).png"]
        try? p.run(); p.waitUntilExit()
    }
    func open(_ page: Int) {
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.3)
        if ui({ vm.state != .expanded }) { ui { c.toggle() }; pause(0.6) }
        ui { vm.expandedPage = page }; pause(0.7)
    }
    func close() { warp(NSPoint(x: screen.frame.midX, y: screen.frame.midY)); pause(1.2)
        if vm.state != .collapsed { warp(NSPoint(x: 30, y: 300)); pause(1.2) } }
    func inside() -> Bool { screen.frame.contains(rect) && ui({ c.testPanel.frame }).contains(rect) }

    func clickTest(_ n: String) {
        close()
        // Another app takes over, as in real use.
        ui { NSWorkspace.shared.runningApplications.first { $0.bundleIdentifier == "com.apple.finder" }?.activate(options: []); c.testPanel.resignKey(); c.testPanel.orderOut(nil); c.testPanel.orderFrontRegardless() }; pause(0.6)
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.5)
        for hold in [0.05] {
            let k = ui { c.testPanel.isKeyWindow }, st = ui { vm.state }
            send(.leftMouseDown); pause(hold); send(.leftMouseUp); pause(0.8)
            print("CLICK", n, "hold", hold, "from", st, "key", k, "->", ui { vm.state }, "ignores", ui { c.testPanel.ignoresMouseEvents }, "page", ui { vm.expandedPage })
        }
        check(ui { vm.state } == .expanded, "first click opens it: \(n)")
        fflush(stdout)
    }
    /// A picture of one window, even if something lies over it.
    func shot(window: NSWindow?, _ name: String) {
        pause(0.6)
        guard let n = ui({ window?.windowNumber }) else { check(false, "window for \(name)"); return }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-o", "-l\(n)", "shots/\(name).png"]
        try? p.run(); p.waitUntilExit()
    }
    func windows(_ prefix: String) {
        ui { app?.openCustomize() }; pause(1)
        for tab in 0..<4 { ui { CustomizeView.Selection.shared.tab = tab }; shot(window: ui { app?.customizeWindow }, "\(prefix)-custom-\(tab)") }
        ui { app?.customizeWindow?.orderOut(nil); app?.openSettings() }; pause(1)
        for tab in 0..<4 { ui { SettingsView.Selection.shared.tab = tab }; shot(window: ui { app?.settingsWindow }, "\(prefix)-settings-\(tab)") }
        ui { app?.settingsWindow?.orderOut(nil); SettingsView.Selection.shared.tab = 0; CustomizeView.Selection.shared.tab = 0 }; pause(0.4)
    }
    func table(in view: NSView?) -> NSTableView? {
        guard let view else { return nil }
        if let t = view as? NSTableView { return t }
        for v in view.subviews { if let t = table(in: v) { return t } }
        return nil
    }
    func customizeTest() {
        let s = SillSettings.shared
        // Order and hiding.
        check(SillSettings.repaired([]) == [0, 1, 2, 3, 4] && SillSettings.repaired([3, 3, 9, -1, 1]) == [3, 1, 0, 2, 4], "a damaged order is repaired")
        ui { s.pageOrder = [2, 0, 4, 1, 3] }
        close(); warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.3); ui { c.toggle() }; pause(0.7)
        check(ui { vm.expandedPage } == 2, "opens on the page you put first"); shot("order-timer-first")
        ui { s.movePage(2, by: 1) }; pause(0.6)
        check(ui { s.pageOrder } == [0, 2, 4, 1, 3] && ui { vm.expandedPage } == 2, "moving a page while open stays on it"); shot("order-moved-open")
        ui { s.hiddenPages = [2] }; pause(0.6)
        check(ui { vm.expandedPage } == 0, "hiding the open page goes to the first")
        close(); ui { s.hiddenPages = [0, 2] }; warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.3); ui { c.toggle() }; pause(0.7)
        check(ui { vm.expandedPage } == 4, "hidden pages aren't opened on")
        // Opening on the last page.
        close(); ui { s.hiddenPages = []; s.openOnLastPage = true; s.lastPage = 3 }; warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.3); ui { c.toggle() }; pause(0.7)
        check(ui { vm.expandedPage } == 3, "opens on the last page used")
        close(); ui { s.hiddenPages = [3] }; check(ui { s.openingPage } == 0, "unless it's hidden now")
        ui { s.hiddenPages = []; s.openOnLastPage = false; s.pageOrder = SillSettings.allPages }
        // The closed island.
        let home = rect.width
        func peek(_ l: SillSettings.PeekItem, _ r: SillSettings.PeekItem, _ n: String) {
            ui { s.peekLeft = l.rawValue; s.peekRight = r.rawValue }; close(); warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.7); shot("peek-\(n)") }
        peek(.date, .time, "date-time"); peek(.battery, .nothing, "battery-nothing"); peek(.time, .date, "time-date"); close()
        ui { vm.pomodoro.start() }; pause(0.8); check(rect.width > home + 40, "a running timer widens the island")
        ui { s.timerOnIsland = false }; pause(0.8); check(abs(rect.width - home) < 1, "and doesn't when that's off")
        ui { vm.pomodoro.pause(); s.timerOnIsland = true }; pause(0.5)
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 500, y: 420))
        for i in SillSettings.PeekItem.allCases { ui { s.idleItem = i.rawValue }; close(); shot("pill-\(i)") }
        // Your own colour.
        ui { s.colorScheme = 1; s.glowColor = SillSettings.customColor; s.customHue = 0.16 }; open(1); shot("own-yellow"); ui { s.customHue = 0.48 }; pause(0.4); shot("own-teal"); close()
        // Dragging a row in the real window.
        ui { s.resetCustomization(); c.returnToNotch(); app?.openCustomize() }; pause(1.2)
        check(ui { s.glowColor == 0 && s.colorScheme == 0 && s.idleItem == 0 && s.pageOrder == SillSettings.allPages && s.panelPreset == 1 }, "reset puts everything back")
        let rows = ui { () -> [NSRect] in
            guard let w = app?.customizeWindow, let t = table(in: w.contentView) else { return [] }
            return (0..<t.numberOfRows).map { w.convertToScreen(t.convert(t.rect(ofRow: $0), to: nil)) } }
        print("rows", rows); check(rows.count >= 5, "the list has its pages")
        if rows.count >= 5 {
            let k = rows.count - 5
            dragMouse(NSPoint(x: rows[k + 2].minX + 150, y: rows[k + 2].midY), NSPoint(x: rows[k].minX + 150, y: rows[k].maxY - 3)); pause(0.8)
            check(ui { s.pageOrder } == [2, 0, 1, 3, 4], "dragging a row reorders the pages: \(ui { s.pageOrder })")
            shot(window: ui { app?.customizeWindow }, "custom-dragged")
        }
        ui { c.preview() }; pause(1); check(ui { vm.state } == .expanded && ui { vm.expandedPage } == ui { s.visiblePages[0] }, "Show Sill opens it")
        ui { app?.customizeWindow?.orderOut(nil); s.resetCustomization() }; pause(6); close()
    }
    func run() {
        let s = SillSettings.shared
        ui { c.returnToNotch() }; pause(1)
        check(BatteryMonitor.health(design: 4382, nominal: 3900, rawMax: 3850, max: 100) == 89, "battery health on Apple chips")
        check(BatteryMonitor.health(design: 5000, nominal: nil, rawMax: nil, max: 4500) == 90, "battery health on Intel")
        check(BatteryMonitor.health(design: 4382, nominal: nil, rawMax: nil, max: 100) == nil, "no made-up battery health")
        check(BatteryMonitor.health(design: nil, nominal: 4000, rawMax: nil, max: nil) == nil && BatteryMonitor.health(design: 4000, nominal: 4100, rawMax: nil, max: nil) == 100, "battery health limits")
        ui { vm.systemMonitor.start() }; pause(1); let memory = ui { vm.systemMonitor.memoryUsagePercent } ?? -1
        check((5...97).contains(memory), "memory is believable: \(memory)%")
        let quick = ProcessInfo.processInfo.environment["SILL_QUICK"] == "1"
        if ProcessInfo.processInfo.environment["SILL_PAGES"] != nil {
            ui { vm.testFill(); s.setPanelSize(CGSize(width: 296, height: 150)) }
            for t in ["Buy oat milk", "IA draft, paragraph three"] { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string); pause(1.3) }
            for page in 0..<5 where !quick { open(page); shot("tr-\(page)") }
            ui { s.setPanelSize(CGSize(width: 560, height: 360)) }; if !quick { open(1); shot("tr-big") }
            ui { s.setPanelSize(CGSize(width: 296, height: 150)) }; close()
            // Every colour scheme, on a page with a lot on it.
            ui { s.colorScheme = 1 }
            for color in SillSettings.glowColors.indices {
                ui { s.glowColor = color }
                open(color % 2 == 0 ? 1 : 4); shot("theme-\(color)")
            }
            ui { s.glowColor = 1 }; open(2); shot("theme-timer"); open(3); shot("theme-notes"); open(0); shot("theme-media")
            close(); dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 500, y: 420)); pause(0.5); shot("theme-pill")
            ui { c.returnToNotch() }; pause(0.8); close(); shot("theme-notch")
            ui { s.colorScheme = 0; s.glowColor = 0 }
            ui { vm.confirmationHUD = .init(icon: "tray", label: "Saved") }; pause(0.8); shot("tr-hud")
            windows("tr")
            print(L("Clipboard") == "Pano" && Language.isTurkish ? "TURKISH OK" : "NOT TURKISH: \(L("Clipboard")) \(Bundle.main.preferredLocalizations)")
            print("menu:", ui { menu?.items.map(\.title).joined(separator: " | ") ?? "" }); fflush(stdout); exit(0)
        }
        clickTest("docked"); clickTest("docked2")
        dragMouse(NSPoint(x: rect.midX + 10, y: rect.midY), NSPoint(x: 400, y: 620))
        clickTest("free"); clickTest("free2")
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 800, y: 200)); clickTest("free-low")
        if quick { print(failures == 0 ? "ALL PASSED (short run)" : "\(failures) FAILED"); fflush(stdout); exit(failures == 0 ? 0 : 1) }
        windows("en"); customizeTest()
close(); ui { c.returnToNotch() }; pause(0.5)
        fflush(stdout)
        print("may post events:", CGPreflightPostEventAccess())
        ui { vm.testFill() }
        for t in ["Meeting notes for Thursday", "https://getsill.pages.dev", "lorem ipsum dolor sit amet", "x² + y² = 1", "Buy oat milk", "IA draft, paragraph three"] {
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string); pause(1.3) }
        ui { c.returnToNotch() }; pause(0.4)
        print("screen", screen.frame, "area", FreePlacement.area(of: screen), "home", rect)

        for (n, p) in [("std", CGSize(width: 296, height: 150)), ("min", CGSize(width: 252, height: 120)), ("wide", CGSize(width: 600, height: 170)),
                       ("tall", CGSize(width: 270, height: 380)), ("big", CGSize(width: 560, height: 360))] {
            ui { s.setPanelSize(p) }
            for page in 0..<5 { open(page); shot("\(n)-\(page)"); check(inside(), "\(n) page \(page) inside \(rect.size)") }
            close()
        }
        ui { s.setPanelSize(CGSize(width: 296, height: 150)) }
        close(); check(vm.state == .collapsed, "closes when the pointer leaves")

        // Updates.
        typealias U = UpdateChecker
        func feed(_ s: String) -> String? { U.version(in: Data(s.utf8)) }
        check(U.isNewer("1.10", than: "1.9") && U.isNewer("1.3.1", than: "1.3") && U.isNewer("2", than: "1.99"), "newer versions are newer")
        check(!U.isNewer("1.3", than: "1.3") && !U.isNewer("1.3.0", than: "1.3") && !U.isNewer("1.2", than: "1.3") && !U.isNewer("x", than: "1.3"), "same, older and odd versions aren't")
        check(feed("{\"version\":\"1.4\"}") == "1.4", "reads the version file")
        check(["", "<html>", "{}", "{\"version\":\"\"}", "{\"version\":\"1.4 beta\"}", "{\"version\":\"1..4\"}", "{\"version\":4}", "{\"version\":\"99999\"}"].allSatisfy { feed($0) == nil }, "ignores anything else")
        ui { U.shared.pretend("9.9") }; pause(0.2)
        check(ui { self.menu?.items.first.map { !$0.isHidden && $0.title == "Get Sill 9.9…" } } == true, "the menu offers an update")
        ui { U.shared.pretend(nil) }; pause(0.2)
        check(ui { self.menu?.items.first?.isHidden } == true, "and is quiet without one")

        // The shelf: every file has an icon, names on hover.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("shelf")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let kinds = ["pdf", "png", "docx", "txt", "mp3", "zip", "swift", "html"]
        let files = (1...34).map { i -> URL in
            let u = dir.appendingPathComponent(i == 3 ? "History essay with a really quite unreasonably long name, final final version two.docx" : "File \(i).\(kinds[i % 8])")
            try? Data([1]).write(to: u); return u }
        func shelfTest(_ place: String) {
            for n in [1, 2, 5, 12, 20, 34] {
                close(); ui { vm.stagedFiles = []; vm.stage(Array(files.prefix(n))) }; pause(0.7)
                if [1, 5, 12, 34].contains(n) { shot("shelf-\(place)-\(n)") }
                let count = min(n, 30), l = ui { vm.shelf }
                check(ui { vm.stagedFiles.count } == count && l.left + l.right == count && inside(), "shelf \(place) \(n): icon \(l.icon) in \(rect.width)")
                let idle = rect.width; var ok = true
                for i in Set([0, l.left - 1, count - 1]) {
                    let x = rect.minX + ui { vm.shelf.centerX(i, width: rect0() .width / vm.compactScale) * vm.compactScale }
                    warp(NSPoint(x: x, y: rect.midY)); pause(0.35)
                    if ui({ vm.hoveredFile }) != i { ok = false; print("hover", i, "gave", ui { vm.hoveredFile } as Any) }
                }
                check(ok && abs(rect.width - idle) < 1, "names on hover, bar keeps its width")
                let gap = ui { l.centerX(l.left, width: rect0().width / vm.compactScale) - l.centerX(l.left - 1, width: rect0().width / vm.compactScale) } - l.icon
                if l.right > 0 { check(gap >= ui { vm.geometry.isFree ? 20 : vm.geometry.notchSize.width }, "icons stay clear of the middle (\(gap))") }
                if n == 5 { warp(NSPoint(x: rect.minX + ui { l.centerX(2, width: rect0().width / vm.compactScale) * vm.compactScale }, y: rect.midY)); pause(0.4)
                    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); let r = rect.insetBy(dx: -110, dy: -45)
                    p.arguments = ["-x", "-R\(Int(r.minX)),\(Int(screen.frame.maxY - r.maxY)),\(Int(r.width)),\(Int(r.height))", "shots/shelf-\(place)-name.png"]; try? p.run(); p.waitUntilExit() }
            }
        }
        shelfTest("notch")
        ui { vm.stagedFiles = [] }; close()
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 500, y: 500)); close()
        shelfTest("free")
        ui { vm.stagedFiles = []; vm.stage(Array(files.prefix(6))) }; pause(0.5); close()
        let still = rect
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: rect.midX - 150, y: 180)); close()
        check(abs(rect.midX - still.midX + 150) < 3, "a full bar moves by its grip"); shot("shelf-low")
        warp(NSPoint(x: rect.minX + 16, y: rect.midY)); pause(0.4); shot("shelf-low-name")
        ui { vm.stagedFiles = [] ; c.returnToNotch() }; pause(0.5); close()

        func whole(_ name: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-C", "shots/\(name).png"]; try? p.run(); p.waitUntilExit() }
        // Drag off the notch.
        dragMouse(NSPoint(x: rect.midX + 10, y: rect.midY), NSPoint(x: 400, y: 620))
        check(vm.geometry.isFree, "dragging off the notch frees it")
        check(abs(rect.midX - 390) < 15 && abs(rect.midY - 620) < 25, "lands under the pointer \(rect)")
        check(vm.state != .expanded, "a drag doesn't open it"); shot("free-peek"); close(); shot("free-idle")
        let kept = rect
        ui { c.testReload() }; check(abs(rect.midX - kept.midX) < 1 && abs(rect.midY - kept.midY) < 1, "position is remembered")
        // The closed pill scales by its edges, and still moves by its middle.
        func cursorIs(_ c: NSCursor) -> Bool { ui { NSCursor.currentSystem?.image.tiffRepresentation == c.image.tiffRepresentation } }
        ui { s.setPanelSize(CGSize(width: 296, height: 150)) }; close()
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.6); var pill = rect
        check(ui { vm.resizeEdges.isEmpty }, "no resize in the middle of the pill")
        warp(NSPoint(x: pill.maxX - 1, y: pill.midY)); pause(0.4)
        check(ui { vm.resizeEdges } == .right && cursorIs(.resizeLeftRight), "resize arrows on the pill's edge"); whole("pill-edge")
        dragMouse(NSPoint(x: pill.maxX - 1, y: pill.midY), NSPoint(x: pill.maxX + 19, y: pill.midY))
        check(rect.width > pill.width + 20 && rect.height > pill.height + 3 && abs(rect.midX - pill.midX) < 1.5 && ui { vm.state } != .expanded, "pill scales up \(pill.size) -> \(rect.size)"); whole("pill-scaled")
        let grown = rect
        dragMouse(NSPoint(x: grown.minX + 1, y: grown.midY), NSPoint(x: grown.minX + 41, y: grown.midY))
        check(rect.width < grown.width - 20, "pill scales down \(rect.size)"); pill = rect
        dragMouse(NSPoint(x: pill.midX, y: pill.midY), NSPoint(x: pill.midX + 50, y: pill.midY)); check(abs(rect.midX - pill.midX - 50) < 2 && abs(rect.width - pill.width) < 1, "the middle still moves it")
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: pill.midX, y: rect.midY)); ui { s.setPanelSize(CGSize(width: 296, height: 150)) }; close()
        // A plain click still opens it.
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.4); send(.leftMouseDown); pause(0.05); send(.leftMouseUp); pause(0.7)
        check(vm.state == .expanded, "a click still opens it")
        shot("free-open")
        // Resize by corner and by side; the opposite edges hold still.
        var before = rect
        warp(NSPoint(x: before.maxX + 6, y: before.midY)); pause(0.4)
        check(cursorIs(.resizeLeftRight), "resize arrows on the side"); whole("side-cursor")
        warp(NSPoint(x: before.midX, y: before.minY - 5)); pause(0.4); check(cursorIs(.resizeUpDown), "resize arrows below")
        warp(NSPoint(x: before.midX, y: before.midY)); pause(0.5); check(!cursorIs(.resizeUpDown), "normal pointer inside")
        warp(NSPoint(x: before.maxX + 2, y: before.minY - 2)); pause(0.4); whole("corner-cursor")
        dragMouse(NSPoint(x: before.maxX + 7, y: before.midY), NSPoint(x: before.maxX + 47, y: before.midY)); check(abs(rect.width - before.width - 40) < 3, "grabbing just outside the edge works")
        dragMouse(NSPoint(x: rect.maxX + 7, y: before.midY), NSPoint(x: rect.maxX - 33, y: before.midY)); before = rect
        dragMouse(NSPoint(x: before.maxX - 2, y: before.minY + 2), NSPoint(x: before.maxX + 198, y: before.minY - 118))
        check(abs(rect.width - before.width - 200) < 3 && abs(rect.height - before.height - 120) < 3, "corner resize \(before.size) -> \(rect.size)")
        check(abs(rect.minX - before.minX) < 1.5 && abs(rect.maxY - before.maxY) < 1.5, "opposite corner stays")
        shot("free-resized")
        before = rect
        dragMouse(NSPoint(x: before.minX + 2, y: before.midY), NSPoint(x: before.minX + 102, y: before.midY))
        check(abs(rect.width - before.width + 100) < 3 && abs(rect.maxX - before.maxX) < 1.5, "left side resize")
        check(vm.state == .expanded, "stays open after resizing")
        before = rect
        dragMouse(NSPoint(x: before.midX + 60, y: before.maxY - 9), NSPoint(x: before.midX + 160, y: before.maxY - 49))
        check(abs(rect.midX - before.midX - 100) < 2 && abs(rect.midY - before.midY + 40) < 2, "open panel moves by its top bar")
        ui { s.setPanelSize(CGSize(width: 420, height: 300)); vm.quickNote.text = "" }; open(3)
        warp(NSPoint(x: rect.midX, y: rect.minY + 60)); pause(0.2); send(.leftMouseDown); send(.leftMouseUp); pause(0.3)
        for k in [4, 34] as [CGKeyCode] { CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: true)?.post(tap: .cghidEventTap); CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: false)?.post(tap: .cghidEventTap); pause(0.1) }
        check(ui { vm.quickNote.text } == "hi", "the tall note takes typing: '\(ui { vm.quickNote.text })'")
        shot("note"); ui { vm.quickNote.text = ""; s.setPanelSize(CGSize(width: 480, height: 270)) }
        close()
        // Every corner: opens fully on screen.
        for (i, p) in [NSPoint(x: 3, y: 5), NSPoint(x: screen.frame.maxX - 3, y: 5), NSPoint(x: 3, y: screen.frame.maxY - 60), NSPoint(x: screen.frame.maxX - 3, y: screen.frame.maxY - 60)].enumerated() {
            dragMouse(NSPoint(x: rect.midX, y: rect.midY), p); let pill = rect; let okPill = inside()
            open(1); check(okPill && inside() && rect.insetBy(dx: -8, dy: -8).contains(NSPoint(x: pill.midX, y: pill.midY)), "corner \(i) \(pill) opens to \(rect)")
            if i == 1 { shot("corner") }
            close(); check(vm.state == .collapsed, "corner \(i) closes")
        }
        ui { vm.volumeHUD = .init(value: 0.6, muted: false) }; shot("free-volume"); ui { vm.volumeHUD = nil }
        ui { vm.confirmationHUD = .init(icon: "tray", label: "Staged") }; pause(0.8); shot("free-staged"); ui { vm.confirmationHUD = nil }; pause(0.4)
        // Back home.
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: screen.frame.midX + 15, y: screen.frame.maxY - 8))
        check(!vm.geometry.isFree && FreePlacement.saved == nil, "dropping it on the notch puts it back")
        close(); check(abs(rect.midX - screen.frame.midX) < 1 && rect.maxY == screen.frame.maxY, "home rect \(rect)")
        // Docked resize is symmetrical.
        ui { s.setPanelSize(CGSize(width: 296, height: 150)) }; open(1); before = rect
        dragMouse(NSPoint(x: before.maxX - 2, y: before.midY - 20), NSPoint(x: before.maxX + 58, y: before.midY - 20))
        check(abs(rect.width - before.width - 120) < 3 && abs(rect.midX - before.midX) < 1, "docked resize keeps it centred")
        shot("docked-resized")
        print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED"); fflush(stdout)
        exit(failures == 0 ? 0 : 1)
    }
}
#endif
