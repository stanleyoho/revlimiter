import AppKit
import Observation
import SwiftUI
import UsageCore

/// Never key or main, so clicking the pill leaves keyboard focus in the previous app.
private final class PillPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct PillContent: View {
    let image: NSImage

    var body: some View {
        Image(nsImage: image)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.72)))
    }
}

private final class PillHostingView: NSHostingView<PillContent> {
    var onMouseDown: ((NSEvent) -> Void)?

    override func mouseDown(with event: NSEvent) {
        onMouseDown?(event)
    }
}

@MainActor
final class FloatingPillController: NSObject, NSPopoverDelegate {
    private let model: AppModel
    private let panel: PillPanel
    private let hostingView: PillHostingView
    private var popover: NSPopover?
    private var clickMonitor: Any?

    init(model: AppModel) {
        self.model = model
        hostingView = PillHostingView(rootView: PillContent(image: MenuBarLabel.makeImage([])))
        panel = PillPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        super.init()
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        hostingView.onMouseDown = { [weak self] event in self?.handleMouseDown(event) }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        // AppModel is created inside SwiftUI's App.init; touching the view graph from there crashes,
        // so attach the hosting view and start tracking on the next main-actor turn.
        Task { @MainActor [weak self] in
            guard let self else { return }
            panel.contentView = hostingView
            track()
        }
    }

    /// Re-registers after every change; no timers.
    private func track() {
        withObservationTracking {
            render()
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.track()
            }
        }
    }

    /// Reads every observed input; called inside `withObservationTracking`.
    private func render() {
        let store = model.store
        let settings = model.settings
        _ = store.displayTick
        _ = model.appearanceTick
        _ = settings.showFloatingPill
        _ = settings.pillTopRight
        let items = DisplayModel.menuBarItems(store.states, warn: settings.warnThreshold,
                                              critical: settings.criticalThreshold, now: Date())
        hostingView.rootView = PillContent(image: MenuBarLabel.makeImage(items))
        update()
    }

    private func update() {
        let screens = NSScreen.screens
        guard model.settings.showFloatingPill, let main = screens.first else {
            popover?.performClose(nil)
            panel.orderOut(nil)
            return
        }
        let topRight = PillPlacement.resolvedTopRight(saved: model.settings.pillTopRight,
                                                      mainVisibleFrame: main.visibleFrame,
                                                      screenFrames: screens.map(\.frame))
        panel.setFrame(PillPlacement.frame(topRight: topRight, size: hostingView.fittingSize), display: true)
        panel.orderFrontRegardless()
    }

    private var topRight: CGPoint { CGPoint(x: panel.frame.maxX, y: panel.frame.maxY) }

    private func handleMouseDown(_ event: NSEvent) {
        let before = topRight
        // performDrag(with:) returns immediately, so follow the mouse in-app until release.
        let startMouse = NSEvent.mouseLocation
        let startOrigin = panel.frame.origin
        while let next = panel.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let mouse = NSEvent.mouseLocation
            panel.setFrameOrigin(CGPoint(x: startOrigin.x + mouse.x - startMouse.x,
                                         y: startOrigin.y + mouse.y - startMouse.y))
            if next.type == .leftMouseUp { break }
        }
        let after = topRight
        if PillPlacement.isClick(from: before, to: after) {
            panel.setFrame(PillPlacement.frame(topRight: before, size: panel.frame.size), display: true)
            togglePopover()
        } else {
            model.settings.pillTopRight = after
        }
    }

    private func togglePopover() {
        if let popover, popover.isShown {
            popover.performClose(nil)
            return
        }
        let popover = NSPopover()
        popover.contentViewController = NSHostingController(rootView: PanelView(model: model))
        popover.behavior = .transient
        popover.delegate = self
        self.popover = popover
        popover.show(relativeTo: hostingView.bounds, of: hostingView, preferredEdge: .maxY)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.popover?.performClose(nil) }
        }
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        MainActor.assumeIsolated {
            if let monitor = clickMonitor { NSEvent.removeMonitor(monitor) }
            clickMonitor = nil
            popover = nil
        }
    }
}
