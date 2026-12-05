//
//  App.swift — Zestspin
//  Menu bar app + the turntable widget on your desktop (or floating above windows).
//  Copyright © 2026 Abhiram Upadrashta (Mr Zestaro & Co). MIT License.
//

import AppKit
import SwiftUI

@main @MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static var shared: AppDelegate?
    private var status: NSStatusItem?
    private var prefs: NSWindow?
    static let website = URL(string: "https://zestaro.foo.ng/Zestspin/")!

    static func main() {
        let app = NSApplication.shared
        let d = AppDelegate(); shared = d
        app.delegate = d
        app.run()
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if Installer.moveToApplicationsIfNeeded() { return }
        _ = Settings.shared
        MusicModel.shared.start()
        Spin.shared.start()
        WidgetController.shared = WidgetController()
        updateStatusItem()
        Updater.shared.verifyPendingUpdate()
        Updater.shared.checkInBackgroundIfDue()
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.showPrefs(tab: 0) }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        WidgetController.shared?.show(); showPrefs(tab: 0); return true
    }

    // MARK: menu bar

    func updateStatusItem() {
        if Settings.shared.menuBar { if status == nil { buildStatusItem() } }
        else if let s = status { NSStatusBar.system.removeStatusItem(s); status = nil }
    }

    private func buildStatusItem() {
        let s = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        s.button?.image = NSImage(systemSymbolName: "opticaldisc", accessibilityDescription: "Zestspin")
        let m = NSMenu(); m.delegate = self
        s.menu = m
        status = s
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        let music = MusicModel.shared
        func add(_ t: String, _ k: String = "", _ a: @escaping () -> Void) { m.addItem(BlockItem(t, k, a)) }
        if music.hasMedia {
            let info = NSMenuItem(title: "\(music.title) — \(music.artist)", action: nil, keyEquivalent: ""); info.isEnabled = false
            m.addItem(info)
        }
        add(music.isPlaying ? "Pause" : "Play") { music.isPlaying ? music.togglePlay() : music.playOrStart() }
        add("Next Track") { music.next() }
        add("Previous Track") { music.previous() }
        m.addItem(.separator())
        let visible = WidgetController.shared?.isVisible ?? false
        add(visible ? "Hide Turntable" : "Show Turntable") { visible ? WidgetController.shared?.hide() : WidgetController.shared?.show() }
        add(Settings.shared.level == "float" ? "Put on Desktop" : "Float Above Windows") {
            Settings.shared.level = Settings.shared.level == "float" ? "desktop" : "float"
        }
        m.addItem(.separator())
        add("Open Record Crate…") { CrateWindow.show() }
        add(Settings.shared.locked ? "Unlock Position" : "Lock Position") { Settings.shared.locked.toggle() }
        m.addItem(.separator())
        add("Preferences…", ",") { self.showPrefs(tab: 0) }
        add("Check for Updates…") { Updater.shared.check(userInitiated: true) }
        add("About Zestspin") { self.showPrefs(tab: 3) }
        m.addItem(.separator())
        add("Quit Zestspin", "q") { NSApp.terminate(nil) }
    }

    func showPrefs(tab: Int) {
        PrefsState.shared.tab = tab
        if prefs == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 500), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false; w.title = "Zestspin"
            w.contentView = NSHostingView(rootView: PrefsView())
            w.center()
            prefs = w
        }
        prefs?.isOpaque = Settings.shared.theme != "glass"
        prefs?.backgroundColor = Settings.shared.theme == "glass" ? .clear : .windowBackgroundColor
        NSApp.activate(ignoringOtherApps: true)
        prefs?.makeKeyAndOrderFront(nil)
    }

    func refreshPrefsChrome() {
        prefs?.isOpaque = Settings.shared.theme != "glass"
        prefs?.backgroundColor = Settings.shared.theme == "glass" ? .clear : .windowBackgroundColor
    }
}

final class BlockItem: NSMenuItem {
    private var block: (() -> Void)?
    convenience init(_ title: String, _ key: String, _ action: @escaping () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: key)
        block = action; target = self
    }
    @objc private func fire() { block?() }
}

// MARK: - The desktop widget window

@MainActor
final class WidgetController {
    static var shared: WidgetController?
    let panel: NSPanel
    private let host: NSHostingView<AnyView>
    private var dragStart: (mouse: NSPoint, origin: NSPoint)?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        host = NSHostingView(rootView: AnyView(EmptyView()))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        host.rootView = AnyView(TurntableView().padding(36))
        panel.contentView = host
        applyLevel()
        resize()
        if Settings.shared.position == "free" { _ = panel.setFrameUsingName("ZestspinWidget") } else { place() }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { if Settings.shared.position != "free" { WidgetController.shared?.place() } }
        }
        if !UserDefaults.standard.bool(forKey: "hidden") { panel.orderFrontRegardless() }
    }

    var isVisible: Bool { panel.isVisible }
    func show() { UserDefaults.standard.set(false, forKey: "hidden"); panel.orderFrontRegardless() }
    func hide() { UserDefaults.standard.set(true, forKey: "hidden"); panel.orderOut(nil) }

    func applyLevel() {
        panel.level = Settings.shared.level == "float" ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    func resize() {
        Task { @MainActor in
            let size = host.fittingSize
            let top = panel.frame.maxY
            var f = panel.frame
            f.size = size; f.origin.y = top - size.height
            panel.setFrame(f, display: true, animate: panel.isVisible)
            if Settings.shared.position != "free" { place() }
        }
    }

    /// Snap to one of nine spots on the screen (top/middle/bottom × left/centre/right).
    func place() {
        guard let vf = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let p = Settings.shared.position, m: CGFloat = 12, w = panel.frame.width, h = panel.frame.height
        let x: CGFloat = p.hasSuffix("l") ? vf.minX + m : p.hasSuffix("r") ? vf.maxX - w - m : vf.midX - w / 2
        let y: CGFloat = p.hasPrefix("t") ? vf.maxY - h - m : p.hasPrefix("b") ? vf.minY + m : vf.midY - h / 2
        panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true, animate: panel.isVisible)
    }

    // Drag the turntable around by its deck.
    func drag(_ ended: Bool) {
        if Settings.shared.locked { return }
        if ended {
            if dragStart != nil { panel.saveFrame(usingName: "ZestspinWidget"); if Settings.shared.position != "free" { Settings.shared.position = "free" } }
            dragStart = nil; return
        }
        let m = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (m, panel.frame.origin) }
        guard let s = dragStart else { return }
        panel.setFrameOrigin(NSPoint(x: s.origin.x + m.x - s.mouse.x, y: s.origin.y + m.y - s.mouse.y))
    }
}
