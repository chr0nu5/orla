import AppKit
import SwiftUI

@main
@MainActor
struct Orla {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let wallpaper = Wallpaper(lockScreen: .system)
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var outsideClick: Any?
    private var picker: NSOpenPanel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        guard let button = item.button else { return }
        button.image = NSImage(systemSymbolName: "play.rectangle", accessibilityDescription: "Orla")
        button.toolTip = "Orla · Video wallpaper"
        button.target = self
        button.action = #selector(toggle)

        let drop = VideoDropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.clicked = { [weak button] in button?.performClick(nil) }
        drop.received = { [weak self] url in
            self?.show()
            self?.wallpaper.load(url)
        }
        drop.highlight = { [weak button] active in button?.highlight(active) }
        button.addSubview(drop)

        let panel = ControlPanel(
            wallpaper: wallpaper,
            choose: { [weak self] in self?.choose() },
            close: { [weak self] in self?.popover.performClose(nil) }
        )
        popover.contentViewController = NSHostingController(rootView: panel)
        popover.behavior = .applicationDefined
        popover.delegate = self

        if let restoration = wallpaper.restore() {
            Task {
                await restoration.value
                if wallpaper.error != nil { show() }
            }
        } else {
            show()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return true
    }

    @objc private func toggle() {
        if popover.isShown { popover.performClose(nil) } else { show() }
    }

    private func activate() {
        if #available(macOS 14, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
    }

    private func show() {
        guard let button = statusItem?.button, !popover.isShown, picker == nil else { return }
        activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        let window = popover.contentViewController?.view.window
        window?.hidesOnDeactivate = false
        window?.level = .popUpMenu
        window?.makeKey()
        // Dismiss on mouse-up so a drag starting in Finder can reach the panel.
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .rightMouseUp]) {
            [weak self] _ in
            guard let self, let frame = popover.contentViewController?.view.window?.frame,
                  !frame.contains(NSEvent.mouseLocation) else { return }
            popover.performClose(nil)
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideClick {
            NSEvent.removeMonitor(outsideClick)
            self.outsideClick = nil
        }
    }

    private func choose() {
        guard picker == nil else { return }
        popover.performClose(nil)
        let panel = NSOpenPanel()
        picker = panel
        panel.allowedContentTypes = Video.types
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Choose a video"
        panel.prompt = "Set Wallpaper"
        activate()
        panel.begin { [weak self] response in
            guard let self else { return }
            picker = nil
            show()
            if response == .OK, let url = panel.url { wallpaper.load(url) }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        wallpaper.shutdown()
    }
}

/// Read file references directly from Finder, without importing video bytes into memory.
@MainActor
final class VideoDropView: NSView {
    var received: ((URL) -> Void)?
    var clicked: (() -> Void)?
    var highlight: ((Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { clicked?() }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        highlight?(true)
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { highlight?(false) }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        highlight?(false)
        return acceptFiles(from: sender.draggingPasteboard)
    }

    func acceptFiles(from pasteboard: NSPasteboard) -> Bool {
        let files = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        ) as? [URL]
        guard let url = files?.first else { return false }
        received?(url)
        return true
    }
}
