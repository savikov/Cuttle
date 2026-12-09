import AppKit

/// Auto-reveal is best effort; the drop destination is the source of truth.
@MainActor final class FileDragMonitor {
    private struct Press {
        let point: NSPoint
        let count: Int
        let time: TimeInterval
    }
    private var press: Press?
    private var revealed = false
    private var monitors: [Any] = []
    private var watchdog: Timer?
    private let show: () -> Bool
    private let hide: () -> Void

    init(show: @escaping () -> Bool, hide: @escaping () -> Void) {
        self.show = show
        self.hide = hide
    }

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) { monitors.append(local) }
    }

    func reset() {
        watchdog?.invalidate()
        watchdog = nil
        press = nil
        let shouldHide = revealed
        revealed = false
        if shouldHide { hide() }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            reset()
            press = Press(point: NSEvent.mouseLocation, count: NSPasteboard(name: .drag).changeCount, time: event.timestamp)
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.sample() }
            }
            watchdog = timer
            RunLoop.main.add(timer, forMode: .common)
        case .leftMouseDragged:
            if let press, event.timestamp >= press.time { sample() }
        case .leftMouseUp:
            // Allow AppKit to deliver performDragOperation before ordering the panel out.
            let time = press?.time
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard self?.press?.time == time else { return }
                self?.reset()
            }
        default: break
        }
    }

    private func sample() {
        guard let press else { return }
        if NSEvent.pressedMouseButtons & 1 == 0 || ProcessInfo.processInfo.systemUptime - press.time > 120 {
            if watchdog?.timeInterval != nil {
                watchdog?.invalidate()
                watchdog = nil
                let time = press.time
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    if self?.press?.time == time { self?.reset() }
                }
            } else { reset() }
            return
        }
        let point = NSEvent.mouseLocation
        guard !revealed, hypot(point.x - press.point.x, point.y - press.point.y) >= 6 else { return }
        let pasteboard = NSPasteboard(name: .drag)
        if pasteboard.changeCount != press.count, pasteboard.types?.contains(.fileURL) == true {
            let didReveal = show()
            revealed = didReveal
            if !didReveal { reset() }
        }
    }
}
