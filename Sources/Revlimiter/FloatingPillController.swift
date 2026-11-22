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
    /// Closes the panel on a click in another app.
    private var clickMonitor: Any?
    /// Closes the panel on a click elsewhere in this app (status item, MenuBarExtra window).
    private var localClickMonitor: Any?
    private var isTracking = false

    init(model: AppModel) {
        self.model = model
        hostingView = PillHostingView(rootView: PillContent(image: MenuBarLabel.makePillImage([])))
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
        let hidden = settings.hiddenProviders
        if Set(ProviderID.allCases).isSubset(of: hidden) {
            hostingView.rootView = PillContent(image: MenuBarGlyph.image(template: false))
        } else {
            let items = DisplayModel.pillItems(store.states, warn: settings.warnThreshold,
                                               critical: settings.criticalThreshold, now: Date(), hidden: hidden)
            hostingView.rootView = PillContent(image: MenuBarLabel.makePillImage(items))
        }
        update()
    }

    private func update() {
        let screens = NSScreen.screens
        guard model.settings.showFloatingPill, let main = screens.first else {
            closePopover()
            panel.orderOut(nil)
            return
        }
        let topRight = PillPlacement.resolvedTopRight(saved: model.settings.pillTopRight,
                                                      mainVisibleFrame: main.visibleFrame,
                                                      screenFrames: screens.map(\.frame))
        if !isTracking {
            panel.setFrame(PillPlacement.frame(topRight: topRight, size: hostingView.fittingSize), display: true)
            // The popover is a child window of the pill; re-anchor so it follows without leaving the screen.
            if let popover, popover.isShown { popover.positioningRect = hostingView.bounds }
        }
        panel.orderFrontRegardless()
    }

    private var topRight: CGPoint { CGPoint(x: panel.frame.maxX, y: panel.frame.maxY) }

    private func handleMouseDown(_ event: NSEvent) {
        let startTopRight = topRight
        let size = panel.frame.size
        let startMouse = NSEvent.mouseLocation
        // Sampled before the event loop. The popover is .applicationDefined, so it never closes itself
        // and this click alone decides whether the panel opens or closes.
        let wasShown = popover?.isShown ?? false
        // performDrag(with:) returns immediately, so follow the mouse in-app until release.
        // isTracking stops update() from moving the panel underneath the gesture.
        isTracking = true
        var dropped = startTopRight
        while let next = panel.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let mouse = NSEvent.mouseLocation
            dropped = clamped(CGPoint(x: startTopRight.x + mouse.x - startMouse.x,
                                      y: startTopRight.y + mouse.y - startMouse.y),
                              size: size, mouse: mouse)
            panel.setFrame(PillPlacement.frame(topRight: dropped, size: size), display: true)
            if next.type == .leftMouseUp || NSEvent.pressedMouseButtons & 1 == 0 { break }
        }
        isTracking = false
        if PillPlacement.isClick(from: startMouse, to: NSEvent.mouseLocation) {
            panel.setFrame(PillPlacement.frame(topRight: startTopRight, size: size), display: true)
            if wasShown {
                closePopover()
            } else {
                openPopover()
            }
        } else {
            model.settings.pillTopRight = dropped
        }
        update()
    }

    /// Clamps to the full frame of the screen under the cursor (fallback: the panel's, then main).
    private func clamped(_ p: CGPoint, size: CGSize, mouse: CGPoint) -> CGPoint {
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? panel.screen ?? NSScreen.screens.first
        guard let frame = screen?.frame else { return p }
        return PillPlacement.clampedTopRight(p, size: size, screen: frame)
    }

    private func closePopover() {
        popover?.performClose(nil)
    }

    private func removeMonitors() {
        if let monitor = clickMonitor { NSEvent.removeMonitor(monitor) }
        if let monitor = localClickMonitor { NSEvent.removeMonitor(monitor) }
        clickMonitor = nil
        localClickMonitor = nil
    }

    private func openPopover() {
        // A stale monitor from a previous popover must not outlive it or stack with the new one.
        removeMonitors()
        let popover = NSPopover()
        let controller = NSHostingController(rootView: PanelView(model: model))
        controller.sizingOptions = [.preferredContentSize]
        // NSPopover shows at a default 320x320 until the hosting controller reports its preferred size,
        // which flashes a resize; size it from the laid-out content before showing.
        popover.contentViewController = controller
        controller.view.layoutSubtreeIfNeeded()
        let fitting = controller.view.fittingSize
        if fitting.width > 0, fitting.height > 0 { popover.contentSize = fitting }
        // Not .transient: NSPopover's transient handling consumes or re-delivers outside clicks
        // unpredictably, which left the pill unable to toggle the panel. With .applicationDefined every
        // pill click reaches handleMouseDown, and the monitors below close the panel for other clicks.
        popover.behavior = .applicationDefined
        popover.delegate = self
        self.popover = popover
        popover.show(relativeTo: hostingView.bounds, of: hostingView, preferredEdge: .maxY)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePopover() }
        }
        // Global monitors miss this app's own windows. Close for those too, except the pill (it toggles
        // itself) and the popover. The event is returned untouched so it is never swallowed.
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel,
                   event.window !== self.popover?.contentViewController?.view.window {
                    self.closePopover()
                }
            }
            return event
        }
    }

    nonisolated func popoverDidClose(_ notification: Notification) {
        let closed = (notification.object as AnyObject?).map(ObjectIdentifier.init)
        MainActor.assumeIsolated {
            // A late close of an old popover must not clear the current one's state.
            guard let current = self.popover, closed == ObjectIdentifier(current) else { return }
            removeMonitors()
            popover = nil
        }
    }
}
