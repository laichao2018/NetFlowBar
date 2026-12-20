import AppKit
import SwiftUI
import OSLog

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = NSPopover()
    private let layoutLog = Logger(subsystem: "com.laichao.netflowbar", category: "Layout")
    private let model = PanelModel()
    private let reader = LinkReader()
    private var meter = Meter<Link>()
    private var timer: Timer?
    private var detailTimer: Timer?
    private var sampler: AppSampler?
    private var sampling = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let button = item.button else { NSApp.terminate(nil); return }
        button.imageScaling = .scaleNone
        button.target = self
        button.action = #selector(togglePanel)
        button.setAccessibilityLabel("实时网速")
        panel.behavior = .transient
        panel.delegate = self
        panel.animates = false
        panel.hasFullSizeContent = false
        let host = NSHostingController(rootView: Panel(model: model).fixedSize())
        panel.contentViewController = host
        model.onLayout = { [weak self] in
            self?.displaySpeed()
            DispatchQueue.main.async { self?.repositionPanel() }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(repositionPanel),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        start()
    }

    private func start() {
        timer?.invalidate()
        timer = repeating(#selector(tick))
        tick()
    }

    private func repeating(_ selector: Selector) -> Timer {
        let timer = Timer(timeInterval: 1, target: self, selector: selector, userInfo: nil, repeats: true)
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    @objc private func wake() {
        meter = Meter<Link>()
        model.history = []
        start()
        if panel.isShown { startDetails() }
    }

    @objc private func tick() {
        let counts = reader.read()
        let now = TimeSource.seconds
        let rates = meter.record(counts, at: now)
        model.links = counts.map { $0.keys.sorted { $0.name < $1.name } }
        model.rate = rates.flatMap { $0.isEmpty ? nil : $0.values.reduce(Rate(), +) }
        model.history.removeAll { $0.time < now - 61 }
        model.history.append(PointSample(time: now, speed: model.rate))
        displaySpeed()
    }

    private func displaySpeed() {
        guard let button = item.button else { return }
        let image = StatusArtwork.image(model.rate, single: model.singleLine, height: NSStatusBar.system.thickness)
        let width = image.size.width + 10
        if item.length != width { item.length = width }
        button.image = image
        if !panel.isShown { button.toolTip = model.description }
        button.setAccessibilityValue(model.description)
    }

    private func placement(for button: NSStatusBarButton) -> (anchor: NSRect, top: CGFloat?) {
        guard let window = button.window, let screen = window.screen else {
            return (PopoverLayout.anchor(bounds: button.bounds, flipped: button.isFlipped,
                                         clearance: PopoverLayout.gap), nil)
        }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        let top = PopoverLayout.top(button: frame, screen: screen.frame, visible: screen.visibleFrame,
                                    safeTop: screen.safeAreaInsets.top, menuHeight: NSStatusBar.system.thickness)
        return (PopoverLayout.anchor(bounds: button.bounds, flipped: button.isFlipped,
                                     clearance: frame.minY - top), top)
    }

    @objc private func repositionPanel() {
        guard panel.isShown, let button = item.button,
              let window = panel.contentViewController?.view.window else { return }
        let position = placement(for: button)
        if panel.positioningRect != position.anchor { panel.positioningRect = position.anchor }
        // AppKit can clamp a status-item anchor to the button's original bounds.
        if let top = position.top, window.frame.maxY > top {
            window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: top))
        }
        if let screen = window.screen {
            let gap = screen.visibleFrame.maxY - window.frame.maxY
            layoutLog.info("Top clearance \(gap, privacy: .public) pt, body \(self.panel.contentSize.height, privacy: .public) pt")
        }
    }

    @objc private func togglePanel() {
        if panel.isShown { panel.performClose(nil); return }
        guard let button = item.button, button.window != nil,
              let body = panel.contentViewController?.view else { return }
        button.toolTip = nil
        body.layoutSubtreeIfNeeded()
        panel.contentSize = body.fittingSize
        NSApp.activate()
        panel.show(relativeTo: placement(for: button).anchor, of: button,
                   preferredEdge: button.isFlipped ? .maxY : .minY)
        guard panel.isShown else { button.toolTip = model.description; return }
        startDetails()
        panel.contentViewController?.view.window?.makeKey()
        repositionPanel()
        DispatchQueue.main.async { [weak self] in self?.repositionPanel() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isShown { togglePanel() }
        return true
    }

    private func startDetails() {
        stopDetails()
        sampler = AppSampler()
        detailTimer = repeating(#selector(updateDetails))
        updateDetails()
    }

    @objc private func updateDetails() {
        guard let sampler, !sampling else { return }
        sampling = true
        sampler.sample { [weak self, weak sampler] rows, available in
            guard let self, let sampler, self.sampler === sampler else { return }
            self.sampling = false
            self.model.apps = rows ?? []
            self.model.appMessage = !available ? "暂时无法读取应用流量" : (rows == nil ? "正在采样…" : "暂无活跃应用")
        }
    }

    private func stopDetails() {
        detailTimer?.invalidate()
        detailTimer = nil
        sampler = nil
        sampling = false
        model.apps = []
        model.appMessage = "正在采样…"
    }

    func popoverDidClose(_ notification: Notification) {
        item.button?.toolTip = model.description
        stopDetails()
    }
}

@main
enum NetFlowBar {
    @MainActor static func main() {
        let app = NSApplication.shared
        if let identifier = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .contains(where: { $0.processIdentifier != getpid() && !$0.isTerminated }) { return }
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
