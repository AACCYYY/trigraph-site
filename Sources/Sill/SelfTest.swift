#if SILLTEST
import AppKit

/// Test builds only (-DSILLTEST): drives the real island with real mouse
/// positions and events, checks where it ends up and takes screenshots.
final class SelfTest {
    let c: NotchController
    var failures = 0
    var menu: NSMenu?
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
    func run() {
        let s = SillSettings.shared
        ui { c.returnToNotch() }; pause(1)
        clickTest("docked"); clickTest("docked2")
        dragMouse(NSPoint(x: rect.midX + 10, y: rect.midY), NSPoint(x: 400, y: 620))
        clickTest("free"); clickTest("free2")
        dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 800, y: 200)); clickTest("free-low")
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

        // Swipes: away from the edge opens, towards it closes.
        func swipe(_ x: Int32, _ y: Int32) {
            for _ in 0..<5 { CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)?.post(tap: .cghidEventTap); pause(0.03) }
            pause(0.9)
        }
        func swipeTest(_ name: String, _ x: Int32, _ y: Int32, pageX: Int32, pageY: Int32) {
            close(); warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.4)
            if name == "right" { check(screen.frame.maxX - ui { vm.screenRect(for: vm.compact(vm.collapsedSize)) }.maxX < 6, "pill sits flush at the side") }
            swipe(-x, -y); check(ui { vm.state } != .expanded, "\(name): the wrong way doesn't open it")
            swipe(x, y); check(ui { vm.state } == .expanded, "\(name): opens away from the edge")
            swipe(pageX, pageY); check(ui { vm.expandedPage } == 1 && ui { vm.state } == .expanded, "\(name): pages the other way")
            if name == "right" { shot("side-page") }
            warp(NSPoint(x: rect.midX, y: rect.midY)); swipe(-x, -y); check(ui { vm.state } != .expanded, "\(name): closes towards the edge")
        }
        ui { s.setPanelSize(CGSize(width: 296, height: 150)) }
        swipeTest("notch", 0, 14, pageX: -14, pageY: 0)
        close(); dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: screen.frame.maxX - 6, y: 420)); swipeTest("right", -14, 0, pageX: 0, pageY: -14)
        close(); dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 6, y: 420)); swipeTest("left", 14, 0, pageX: 0, pageY: -14)
        close(); dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: 512, y: 40)); swipeTest("bottom", 0, -14, pageX: -14, pageY: 0)

        // Stretch it large at the right side: it clicks in and covers it.
        close(); dragMouse(NSPoint(x: rect.midX, y: rect.midY), NSPoint(x: screen.frame.maxX - 6, y: 600)); open(0)
        let small = rect
        func half(_ side: FreePlacement.Side) -> NSRect { ui { vm.geometry.tile(side, fraction: 0.5) } }
        // slowly, stopping before letting go, to see the drop area
        func pull(_ a: NSPoint, _ b: NSPoint, _ name: String?) {
            warp(a); pause(0.25); send(.leftMouseDown)
            for i in 1...20 { let f = CGFloat(i) / 20
                CGEvent(mouseEventSource: nil, mouseType: .leftMouseDragged, mouseCursorPosition: CGPoint(x: a.x + (b.x - a.x) * f, y: screen.frame.maxY - (a.y + (b.y - a.y) * f)), mouseButton: .left)?.post(tap: .cghidEventTap); pause(0.04) }
            pause(0.5); if let name { whole(name) }; send(.leftMouseUp); pause(0.9)
        }
        func whole(_ name: String) { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "shots/\(name).png"]; try? p.run(); p.waitUntilExit() }
        pull(NSPoint(x: small.minX + 3, y: small.minY + 3), NSPoint(x: small.minX - 120, y: small.minY - 80), nil)
        check(ui { vm.side } == nil && abs(rect.width - small.width - 123) < 5 && abs(rect.maxX - small.maxX) < 2, "stretches at the edge without snapping \(rect)")
        let mid = rect
        pull(NSPoint(x: mid.minX + 3, y: mid.minY + 3), NSPoint(x: mid.minX - 60, y: 60), "snap-offer")
        check(ui { vm.side } == .right && rect == half(.right), "large at the right edge: covers that side \(rect)"); check(inside(), "side panel is all on screen"); whole("snap-right")
        warp(NSPoint(x: 100, y: 300)); pause(1.5); check(ui { vm.state } == .expanded, "a side panel stays open like a window")
        let wide = rect
        pull(NSPoint(x: wide.minX + 2, y: wide.midY), NSPoint(x: wide.minX + 122, y: wide.midY), nil)
        check(abs(rect.width - wide.width + 120) < 5 && rect.maxX == wide.maxX && ui { vm.side } == .right, "its inner edge resizes it \(rect.size)"); whole("snap-narrow")
        ui { c.testReload() }; pause(0.8); check(ui { vm.side } == .right, "the side is remembered")
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.4); check(rect.width < 300, "closes to a pill \(rect)"); swipe(-14, 0); check(ui { vm.state } == .expanded && rect.height > 500, "swipe left opens it from the right")
        swipe(14, 0); check(ui { vm.state } != .expanded, "swipe right closes it")
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.4); swipe(-14, 0)
        // Off the side, and over to the other one.
        pull(NSPoint(x: rect.midX, y: rect.maxY - 9), NSPoint(x: 420, y: 500), nil)
        check(ui { vm.side } == nil && abs(rect.width - mid.width) < 5, "pulled off, it's its own size again \(rect.size)")
        pull(NSPoint(x: rect.midX, y: rect.maxY - 9), NSPoint(x: 2, y: 420), "snap-offer-left")
        check(ui { vm.side } == .left && rect == half(.left), "dragged to the left edge: covers that side"); whole("snap-left")
        ui { s.hiddenPages = [4, 2] }; pause(0.6); whole("snap-three-pages"); ui { s.hiddenPages = [] }; pause(0.4)
        warp(NSPoint(x: rect.midX, y: rect.midY)); swipe(-14, 0); check(ui { vm.state } != .expanded, "swipe left closes the left side")
        ui { c.returnToNotch(); s.setPanelSize(CGSize(width: 296, height: 150)) }; pause(0.6); close(); check(ui { !vm.geometry.isFree && vm.side == nil }, "back to the notch")

        // Drag off the notch.
        dragMouse(NSPoint(x: rect.midX + 10, y: rect.midY), NSPoint(x: 400, y: 620))
        check(vm.geometry.isFree, "dragging off the notch frees it")
        check(abs(rect.midX - 390) < 15 && abs(rect.midY - 620) < 25, "lands under the pointer \(rect)")
        check(vm.state != .expanded, "a drag doesn't open it"); shot("free-peek"); close(); shot("free-idle")
        let kept = rect
        ui { c.testReload() }; check(abs(rect.midX - kept.midX) < 1 && abs(rect.midY - kept.midY) < 1, "position is remembered")
        // A plain click still opens it.
        warp(NSPoint(x: rect.midX, y: rect.midY)); pause(0.4); send(.leftMouseDown); pause(0.05); send(.leftMouseUp); pause(0.7)
        check(vm.state == .expanded, "a click still opens it")
        shot("free-open")
        // Resize by corner and by side; the opposite edges hold still.
        var before = rect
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
        ui { s.setPanelSize(CGSize(width: 480, height: 270)) }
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
