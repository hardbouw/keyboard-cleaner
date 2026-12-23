import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = LockController()
    private var window: NSWindow!
    private var aboutWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        appItem.submenu = NSMenu()
        let about = NSMenuItem(title: "About Keyboard Cleaner", action: #selector(showAbout), keyEquivalent: "")
        about.target = self
        appItem.submenu?.addItem(about)
        appItem.submenu?.addItem(.separator())
        appItem.submenu?.addItem(withTitle: "Quit Keyboard Cleaner",
                                 action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu

        let host = NSHostingController(rootView: StartView(controller: controller, showAbout: { [weak self] in self?.showAbout() }))
        host.sizingOptions = .preferredContentSize
        window = NSWindow(contentViewController: host)
        window.title = "Keyboard Cleaner"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        #if DEBUG
        if CommandLine.arguments.contains("--self-test") { SelfTest.run(controller) }
        #endif
    }

    /// The About page shared by all of Hardus's apps (AboutKit, synced into About/ by aboutkit.py).
    @objc func showAbout() {
        guard !controller.isLocked else { return }
        if aboutWindow == nil {
            let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            let about = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 720),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            about.title = "About Keyboard Cleaner"
            about.contentView = NSHostingView(rootView: AboutView(version: version))
            about.contentMinSize = NSSize(width: 360, height: 400)
            about.isReleasedWhenClosed = false
            about.center()
            aboutWindow = about
        }
        aboutWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !controller.isLocked }
    func applicationWillTerminate(_ notification: Notification) { controller.unlock() }
}

MainActor.assumeIsolated {
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    NSApp.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { NSApp.run() }
}
