import AVKit
import AppKit
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  let camera = Camera()
  var window: NSWindow!
  var monitor: Any?
  func applicationDidFinishLaunching(_ notification: Notification) {
    let bar = NSMenu()
    func submenu(_ title: String) -> NSMenu {
      let item = NSMenuItem()
      let menu = NSMenu(title: title)
      bar.addItem(item)
      item.submenu = menu
      return menu
    }
    submenu("Reel Desk").addItem(
      withTitle: "Quit Reel Desk", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let edit = submenu("Edit")
    for (name, key) in [("cut", "x"), ("copy", "c"), ("paste", "v"), ("selectAll", "a")] {
      edit.addItem(withTitle: name.capitalized, action: Selector(name + ":"), keyEquivalent: key)
    }
    let view = submenu("View")
    let full = view.addItem(
      withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)),
      keyEquivalent: "f")
    full.keyEquivalentModifierMask = [.control, .command]
    let win = submenu("Window")
    win.addItem(
      withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    win.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    NSApp.mainMenu = bar
    let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1100, height: 700)
    let h = min(1000, visible.height - 48)
    let width = min(visible.width - 40, max(820, h * 1.34))
    let screen = NSHostingView(rootView: Desk(m: camera))
    screen.sizingOptions = []
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: width, height: h),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.appearance = NSAppearance(named: .darkAqua)
    window.backgroundColor = .black
    camera.window = window
    window.contentView = screen
    window.title =
      Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Reel Desk"
    window.delegate = self
    window.collectionBehavior = [.fullScreenPrimary]
    window.contentMinSize = NSSize(width: 680, height: 540)
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
      guard let self, event.window == self.window, !(self.window.firstResponder is NSTextView),
        event.modifierFlags.intersection([.command, .option, .control]).isEmpty
      else { return event }
      if event.keyCode == 49 && self.camera.phase != .review {
        if !event.isARepeat { self.camera.action() }
        return nil
      }
      if event.keyCode == 53 && self.camera.phase == .counting {
        self.camera.cancel()
        return nil
      }
      return event
    }
    registerFont()
    camera.setUp()
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if camera.busy {
      NSSound.beep()
      return false
    }
    camera.off()
    return true
  }
  func windowDidMiniaturize(_ note: Notification) {
    if !camera.busy && camera.phase != .review { camera.off() }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    camera.busy ? .terminateCancel : .terminateNow
  }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
