import AppKit
import Combine
import SwiftUI

// SwiftPM top-level entry point. `main.swift` cannot use @main, so NSApplication
// is bootstrapped by hand and the delegate kept alive as a global.

/// Set SILL_DEBUG=1 to get geometry and media diagnostics in Console.app / stderr.
/// Worth doing on first run — most misbehaviour is a wrong notch measurement or a
/// denied Apple Events prompt, and both show up here immediately.
enum Log {
    static let enabled = ProcessInfo.processInfo.environment["SILL_DEBUG"] == "1"
    static func debug(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        FileHandle.standardError.write(Data(("[sill] " + message() + "\n").utf8))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var controller: NotchController?
    private var statusItem: NSStatusItem?
    private(set) var settingsWindow: NSWindow?
    private(set) var customizeWindow: NSWindow?
    private var keepAwakeMenu: NSMenu?
    private var keepAwakeObserver: AnyCancellable?
    private var updateObserver: AnyCancellable?

    private var welcomeWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        if Support.hasRunBefore {
            startSill()
        } else {
            showWelcome()
        }
    }

    private func startSill() {
        guard controller == nil else { return }
        let controller = NotchController()
        controller.start()
        self.controller = controller
        installStatusItem()
        NotificationCenter.default.addObserver(self, selector: #selector(openCustomize), name: .openCustomize, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(openSettings), name: .openSettings, object: nil)
        UpdateChecker.shared.start()
        StartProjects.shared.onStarted = { [weak controller] _ in controller?.showStarted() }
        StartProjects.shared.activate()
        #if SILLTEST
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            let test = SelfTest(controller); test.menu = self.statusItem?.menu; test.app = self
            Thread.detachNewThread { test.run() }
        }
        #endif
    }

    /// First launch only. Closing the window counts as "start".
    private func showWelcome() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 360),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: WelcomeView { [weak window] in window?.close() })
        window.setContentSize(window.contentView?.fittingSize ?? NSSize(width: 440, height: 360))
        window.center()
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            Support.hasRunBefore = true
            self?.welcomeWindow = nil
            self?.startSill()
        }
        welcomeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func openShop() { Support.openShop() }

    /// This app never shows a visible menu bar (`.accessory` activation
    /// policy — see the bottom of this file), but `NSApp.mainMenu` still
    /// matters for something separate from what's visibly shown: Cmd+C,
    /// Cmd+V, Cmd+X, and Cmd+A only route to a focused text field's
    /// standard editing actions (`copy:`, `paste:`, `cut:`, `selectAll:`)
    /// if a menu item with that key equivalent exists somewhere in
    /// `mainMenu` — a longstanding AppKit behavior, not specific to this
    /// app, but one that specifically bites accessory/menu-bar-only apps
    /// built without Xcode's default App menu template, since those never
    /// get one automatically. Without this, typing itself still worked in
    /// every TextField in Sill (search, custom timer name/minutes, the
    /// quick note) — it's specifically the standard keyboard shortcuts for
    /// copy/paste/select-all that silently do nothing.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        // A standard "app name" first menu — "Sill" with Settings and
        // Quit — matching the convention every native Mac app follows,
        // even though this app has no visible menu bar item of its own to
        // click (it's `.accessory`). This is specifically what makes
        // Cmd+, work globally whenever the app has focus, rather than
        // only when the status-bar dropdown happens to already be open.
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Sill")
        let settingsItem = NSMenuItem(title: L("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        let customizeItem = NSMenuItem(title: L("Customize Sill…"), action: #selector(openCustomize), keyEquivalent: "")
        customizeItem.target = self
        appMenu.addItem(customizeItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: L("Quit Sill"),
                                   action: #selector(NSApplication.terminate(_:)),
                                   keyEquivalent: "q"))
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: L("Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L("Cut"), action: Selector(("cut:")), keyEquivalent: "x")
        editMenu.addItem(withTitle: L("Copy"), action: Selector(("copy:")), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("Paste"), action: Selector(("paste:")), keyEquivalent: "v")
        editMenu.addItem(withTitle: L("Select All"), action: Selector(("selectAll:")), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let icon = NSImage(systemSymbolName: "capsule.fill",
                              accessibilityDescription: "Sill") {
            item.button?.image = icon
        } else {
            // Never leave the status item blank — an invisible quit button is a trap.
            item.button?.title = "Sill"
        }

        let menu = NSMenu()
        // Hidden until there's a newer version.
        let update = NSMenuItem(title: "", action: #selector(openUpdate), keyEquivalent: "")
        update.target = self
        update.isHidden = true
        let updateLine = NSMenuItem.separator()
        updateLine.isHidden = true
        menu.addItem(update)
        menu.addItem(updateLine)

        let toggle = NSMenuItem(title: L("Toggle Sill"), action: #selector(toggleIsland), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let home = NSMenuItem(title: L("Move Back to the Notch"), action: #selector(returnToNotch), keyEquivalent: "")
        home.target = self
        menu.addItem(home)

        // Keep Awake ▸ Off / For 1 Hour / For 3 Hours / Until Turned Off.
        // Rebuilt each time it opens (menuNeedsUpdate) so the tick and the
        // "until 14:30" line are current.
        let keepAwakeItem = NSMenuItem(title: L("Keep Awake"), action: nil, keyEquivalent: "")
        let keepAwakeMenu = NSMenu(title: "Keep Awake")
        keepAwakeMenu.delegate = self
        keepAwakeItem.submenu = keepAwakeMenu
        self.keepAwakeMenu = keepAwakeMenu
        menu.addItem(keepAwakeItem)

        let diagnose = NSMenuItem(title: L("Copy Diagnostics"), action: #selector(copyDiagnostics), keyEquivalent: "")
        diagnose.target = self
        menu.addItem(diagnose)

        let customize = NSMenuItem(title: L("Customize Sill…"), action: #selector(openCustomize), keyEquivalent: "")
        customize.target = self
        menu.addItem(customize)

        let settings = NSMenuItem(title: L("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let support = NSMenuItem(title: L("Pay What You Want…"), action: #selector(openShop), keyEquivalent: "")
        support.target = self
        menu.addItem(support)

        let help = NSMenuItem(title: L("Help and Contact…"), action: #selector(openHelp), keyEquivalent: "")
        help.target = self
        menu.addItem(help)

        let suggest = NSMenuItem(title: L("Suggest a Feature…"), action: #selector(openSuggest), keyEquivalent: "")
        suggest.target = self
        menu.addItem(suggest)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit Sill"),
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        statusItem = item

        // A coffee cup in the menu bar while Keep Awake is on.
        keepAwakeObserver = KeepAwake.shared.$mode.sink { [weak self] mode in
            self?.updateStatusIcon(awake: mode != .off)
        }
        updateObserver = UpdateChecker.shared.$available.sink { [weak self, weak update, weak updateLine] version in
            update?.title = L("Get Sill %@…", version ?? "")
            update?.isHidden = version == nil
            updateLine?.isHidden = version == nil
            // A small dot next to the icon, so it can be noticed.
            self?.statusItem?.button?.title = version == nil ? "" : "•"
            self?.statusItem?.button?.imagePosition = .imageLeading
        }
    }

    private func updateStatusIcon(awake: Bool) {
        let symbol = awake ? "cup.and.saucer.fill" : "capsule.fill"
        if let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: awake ? L("Sill (keeping awake)") : "Sill") {
            statusItem?.button?.image = icon
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === keepAwakeMenu else { return }
        menu.removeAllItems()
        let keepAwake = KeepAwake.shared
        if let status = keepAwake.statusText {
            let line = NSMenuItem(title: status, action: nil, keyEquivalent: "")
            line.isEnabled = false
            menu.addItem(line)
            menu.addItem(.separator())
        }
        let options: [(String, Int)] = [(L("Off"), 0), (L("For 1 Hour"), 1), (L("For 3 Hours"), 3), (L("Until Turned Off"), -1)]
        for (title, tag) in options {
            let option = NSMenuItem(title: title, action: #selector(chooseKeepAwake(_:)), keyEquivalent: "")
            option.target = self
            option.tag = tag
            switch (keepAwake.mode, tag) {
            case (.off, 0), (.indefinitely, -1): option.state = .on
            case (.until, let hours) where hours == keepAwake.chosenHours: option.state = .on
            default: option.state = .off
            }
            menu.addItem(option)
        }
    }

    @objc private func chooseKeepAwake(_ sender: NSMenuItem) {
        switch sender.tag {
        case 0: KeepAwake.shared.set(.off)
        case -1: KeepAwake.shared.set(.indefinitely)
        default: KeepAwake.shared.turnOn(forHours: Double(sender.tag))
        }
    }

    @objc private func openUpdate() { NSWorkspace.shared.open(UpdateChecker.updateURL) }
    @objc private func openSuggest() { NSWorkspace.shared.open(Support.suggestURL) }
    @objc private func openHelp() { NSWorkspace.shared.open(Support.helpURL) }

    @objc private func returnToNotch() { controller?.returnToNotch() }

    @objc private func toggleIsland() {
        controller?.toggle()
    }

    /// Dumps everything I would ask you for if something looks wrong.
    @objc private func copyDiagnostics() {
        guard let text = controller?.diagnostics() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// `.accessory` apps don't automatically come to the front, so this
    /// activates explicitly first — without it, the window can appear
    /// behind whatever's currently focused rather than in front of it.
    /// Reuses the same window on repeat opens rather than creating a new
    /// one each time — `isReleasedWhenClosed = false` is what makes this
    /// safe: without it, AppKit deallocates the window when closed, which
    /// would turn `settingsWindow` into a dangling reference the next
    /// time this is called.
    @objc func openSettings() {
        settingsWindow = show(settingsWindow, title: L("Sill Settings"), SettingsView(controller: controller))
    }

    @objc func openCustomize() {
        customizeWindow = show(customizeWindow, title: L("Customize Sill"), CustomizeView(controller: controller))
    }

    private func show<Content: View>(_ existing: NSWindow?, title: String, _ view: Content) -> NSWindow? {
        // Not before the welcome window is done.
        guard controller != nil else { return existing }
        NSApp.activate(ignoringOtherApps: true)
        if let existing {
            existing.makeKeyAndOrderFront(nil)
            return existing
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 560),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = title
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        return window
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// .accessory = no Dock icon, no menu bar takeover, but windows still show.
app.setActivationPolicy(.accessory)
app.run()
