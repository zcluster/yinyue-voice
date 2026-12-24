import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var item: NSStatusItem!
    private let panel = NSPopover()
    private let state = PanelState()

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(pressed(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        state.didChange = { [weak self] in self?.updateButton() }
        state.reload()
        panel.behavior = .transient
        panel.delegate = self
        let content = NSHostingController(rootView: VoicePanel(state: state))
        content.sizingOptions = [.preferredContentSize]
        panel.contentViewController = content
        panel.contentSize = content.view.fittingSize
        panel.animates = false
        if !state.ready || CommandLine.arguments.contains("--show") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.show() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if item != nil { show() }
        return true
    }

    private func updateButton() {
        let icon = !state.ready ? "moon.stars" : (state.enabled ? "moon.stars.fill" : "speaker.slash.fill")
        let title = "银月播报 · " + state.status
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
        image?.isTemplate = true
        item.button?.image = image
        item.button?.toolTip = title + "\n单击选择音色，右键快速开关"
        item.button?.setAccessibilityLabel(title)
    }

    @objc private func pressed(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            state.reload()
            guard state.ready else { show(); return }
            state.save(enabled: !state.enabled)
            if state.warning != nil { show() }
        } else if panel.isShown { panel.performClose(nil) } else { show() }
    }

    private func show() {
        guard let button = item.button else { return }
        state.reload()
        NSApp.activate(ignoringOtherApps: true)
        panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        panel.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { state.stopPreview() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
