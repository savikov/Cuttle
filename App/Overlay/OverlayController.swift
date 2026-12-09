import AppKit
import SwiftUI

private final class DropPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var dismiss: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { dismiss?() }
}

@MainActor final class OverlayController: ObservableObject {
    enum Stage: Equatable {
        case hidden, target, checking(Int), configure(ConversionSelection)
        case running(ConversionSelection), report(ConversionSelection, ConversionReport)

        var selection: ConversionSelection? {
            switch self {
            case .configure(let selection), .running(let selection), .report(let selection, _): selection
            default: nil
            }
        }

        var result: ConversionReport? {
            if case .report(_, let report) = self { return report }
            return nil
        }

        var isRunning: Bool {
            if case .running = self { return true }
            return false
        }

        var isBusy: Bool {
            if case .checking = self { return true }
            return isRunning
        }
    }
    @Published private(set) var stage = Stage.hidden {
        didSet {
            successAutoCloseTimer?.invalidate()
            successAutoCloseTimer = nil
            successIsVisible = false
            if !stage.isRunning {
                progressReveal?.cancel()
                progressReveal = nil
                if stage.result == nil { showsProgress = false }
            }
        }
    }
    @Published private(set) var workspaceVisible = false
    @Published private(set) var hovering = false
    @Published private(set) var progress = 0.0
    @Published private(set) var showsProgress = false
    @Published private(set) var isChoosingFiles = false
    private var panel: DropPanel?
    private var targetPanel: DropPanel?
    private var targetPresentationID = UUID()
    private var filePicker: NSOpenPanel?
    private var display: NSNumber?
    private var manuallyVisible = false
    private var dismissalID = UUID()
    var onDismiss: (() -> Void)?
    @Published private(set) var inputID = UUID()
    private var inspection: Task<ConversionSelection, Never>?
    private var checkingReveal: Task<Void, Never>?
    private var jobID = UUID()
    private var job: Task<Void, Never>?
    private var progressReveal: Task<Void, Never>?
    private var successAutoCloseTimer: Timer?
    private var successIsVisible = false

    func successDidBecomeVisible() {
        guard stage.result?.succeeded == true, !successIsVisible else { return }
        successIsVisible = true
        refreshSuccessAutoClose()
    }

    func refreshSuccessAutoClose() {
        successAutoCloseTimer?.invalidate()
        successAutoCloseTimer = nil
        let defaults = UserDefaults.standard
        let seconds = defaults.object(forKey: "successAutoCloseSeconds") as? Double ?? 5
        guard successIsVisible, stage.result?.succeeded == true,
              defaults.bool(forKey: "successAutoClose"), seconds.isFinite, seconds > 0,
              !isChoosingFiles, !hovering else { return }
        let input = inputID
        let job = jobID
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.inputID == input, self.jobID == job,
                      self.stage.result?.succeeded == true, !self.isChoosingFiles, !self.hovering else { return }
                self.dismiss()
            }
        }
        successAutoCloseTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    private func canDropFiles(inTarget: Bool) -> Bool {
        guard !isChoosingFiles else { return false }
        if inTarget { return stage == .target }
        switch stage {
        case .configure, .report: return workspaceVisible
        default: return false
        }
    }

    private func ensurePanel(isTarget: Bool) -> DropPanel {
        if let existing = isTarget ? targetPanel : panel { return existing }
        let panel = DropPanel(contentRect: NSRect(x: 0, y: 0, width: 100, height: 70), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.worksWhenModal = false
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.dismiss = { [weak self] in self?.dismiss() }
        let receiver = FileDropView(canDrop: { [weak self] in self?.canDropFiles(inTarget: isTarget) == true }, onHover: { [weak self] hovered in
            guard let self, self.canDropFiles(inTarget: isTarget), self.hovering != hovered else { return }
            self.hovering = hovered
            self.refreshSuccessAutoClose()
        }, onDrop: { [weak self] urls, missingItems in
            guard let self, self.canDropFiles(inTarget: isTarget) else { return false }
            self.accept(urls, missingDropItems: missingItems)
            return true
        })
        let host = NSHostingView(rootView: OverlayView(overlay: self, isTarget: isTarget))
        host.sizingOptions = []
        host.translatesAutoresizingMaskIntoConstraints = false
        receiver.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: receiver.leadingAnchor), host.topAnchor.constraint(equalTo: receiver.topAnchor),
            host.trailingAnchor.constraint(equalTo: receiver.trailingAnchor), host.bottomAnchor.constraint(equalTo: receiver.bottomAnchor)
        ])
        panel.contentView = receiver
        if isTarget { targetPanel = panel }
        else { self.panel = panel }
        return panel
    }

    func revealForDrag() -> Bool {
        guard filePicker == nil, stage == .hidden, UserDefaults.standard.object(forKey: "autoReveal") as? Bool ?? true else { return false }
        showTarget(manual: false)
        return true
    }

    func toggleTarget() {
        if let filePicker { bringForward(filePicker); return }
        switch stage {
        case .hidden: showTarget(manual: true)
        case .target: hideTarget()
        default: panel?.makeKeyAndOrderFront(nil)
        }
    }

    private func showTarget(manual: Bool) {
        manuallyVisible = manual
        display = screenUnderPointer()?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let panel = ensurePanel(isTarget: true)
        targetPresentationID = UUID()
        panel.ignoresMouseEvents = false
        hovering = false
        layout(panel, isTarget: true)
        panel.contentView?.layoutSubtreeIfNeeded()
        if manual { NSApp.activate(ignoringOtherApps: true) }
        panel.orderFrontRegardless()
        if manual { panel.makeKey() }
        withAnimation(PanelChrome.appear) { stage = .target }
    }

    func endDrag() {
        if !manuallyVisible { hideTarget() }
    }

    func hideTarget() {
        if stage == .target { dismiss() }
    }

    func openFiles() {
        guard !stage.isBusy else { return }
        chooseFiles(folders: false) { [weak self] urls in self?.accept(urls) }
    }

    func chooseOutputFolder(_ completion: @escaping (URL) -> Void) {
        chooseFiles(folders: true) { urls in
            if let folder = urls.first { completion(folder) }
        }
    }

    private func chooseFiles(folders: Bool, completion: @escaping ([URL]) -> Void) {
        if let filePicker { bringForward(filePicker); return }

        let previousWindow = NSApp.keyWindow
        let picker = NSOpenPanel()
        picker.canChooseFiles = !folders
        picker.canChooseDirectories = folders
        picker.allowsMultipleSelection = !folders
        if folders { picker.prompt = "Choose" }
        picker.level = .modalPanel
        filePicker = picker
        isChoosingFiles = true
        refreshSuccessAutoClose()
        panel?.level = .normal
        targetPanel?.level = .normal
        NSApp.activate()
        // Start after the menu or button action has returned to AppKit.
        DispatchQueue.main.async { [weak self, weak previousWindow] in
            guard let self else { return }
            self.activateForPicker()
            let result = picker.runModal()
            self.filePicker = nil
            self.isChoosingFiles = false
            self.panel?.level = .floating
            self.targetPanel?.level = .floating
            if let previousWindow, previousWindow.isVisible { previousWindow.makeKey() }
            if result == .OK { completion(picker.urls) }
            self.refreshSuccessAutoClose()
        }
    }

    private func bringForward(_ picker: NSOpenPanel) {
        activateForPicker()
        picker.makeKeyAndOrderFront(nil)
    }

    private func activateForPicker() {
        if !NSApp.isActive {
            // A click in the nonactivating conversion panel can leave another app active.
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func accept(_ urls: [URL], missingDropItems: Int = 0) {
        guard !stage.isBusy else { return }
        if stage == .hidden {
            display = screenUnderPointer()?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        }
        let checking = {
            self.progress = 0
            self.hovering = false
            self.stage = .checking(urls.count + missingDropItems)
        }
        if stage == .target { retireTarget(checking) }
        else { checking() }

        if workspaceVisible {
            panel?.makeKeyAndOrderFront(nil)
        } else {
            // Fast checks go straight to the ready panel. Slower checks still get visible feedback.
            checkingReveal = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(130))
                guard !Task.isCancelled else { return }
                self?.presentWorkspace()
            }
        }
        let inspection = Task.detached(priority: .userInitiated) {
            ConversionEngine.inspectSelection(urls, missingDropItems: missingDropItems)
        }
        self.inspection = inspection
        Task { [weak self] in
            let selection = await inspection.value
            guard let self, !inspection.isCancelled else { return }
            self.inspection = nil
            self.checkingReveal?.cancel()
            self.checkingReveal = nil
            self.inputID = UUID()
            self.stage = .configure(selection)
            self.presentWorkspace()
        }
    }

    private func presentWorkspace() {
        let panel = ensurePanel(isTarget: false)
        layout(panel, isTarget: false)
        guard !workspaceVisible else { return }
        panel.ignoresMouseEvents = false
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.makeKeyAndOrderFront(nil)
        if let targetPanel, targetPanel.isVisible { panel.order(.above, relativeTo: targetPanel.windowNumber) }
        withAnimation(PanelChrome.appear) { workspaceVisible = true }
    }

    private func retireTarget(_ updates: () -> Void) {
        targetPanel?.ignoresMouseEvents = true
        let presentation = targetPresentationID
        withAnimation(PanelChrome.disappear, updates) { [weak self] in
            guard let self, self.targetPresentationID == presentation, self.stage != .target else { return }
            self.targetPanel?.orderOut(nil)
        }
    }

    func run(_ action: ConversionAction, quality: Double, maxDimension: Int?, stripMetadata: Bool, prefix: String?) {
        guard !isChoosingFiles, case .configure(let selection) = stage, selection.actions.contains(action) else { return }
        let folder = UserDefaults.standard.string(forKey: "outputPath").flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }
        let options = ConversionOptions(quality: quality, maxDimension: maxDimension, stripMetadata: stripMetadata, outputFolder: folder, renamePrefix: prefix)
        progress = 0
        showsProgress = false
        let id = UUID()
        jobID = id
        stage = .running(selection)
        progressReveal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.jobID == id, self.stage.isRunning else { return }
            self.showsProgress = true
        }
        job = Task { [weak self] in
            let result = await ConversionEngine.run(action, urls: selection.files, options: options) { [weak self] amount in
                Task { @MainActor in
                    if let self, self.stage.isRunning, self.jobID == id { self.progress = max(self.progress, amount) }
                }
            }
            guard let self, self.jobID == id else { return }
            self.stage = .report(selection, result)
            self.job = nil
        }
    }

    func cancel() { if !isChoosingFiles { job?.cancel() } }
    func back() {
        guard case .report(let selection, _) = stage else { return }
        hovering = false
        progress = 0
        stage = .configure(selection)
    }

    func openResults() {
        guard let outputs = stage.result?.outputs, !outputs.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(outputs)
    }
    func dismiss() {
        if let filePicker { bringForward(filePicker); return }
        if stage.isRunning { cancel(); return }
        guard stage != .hidden else { return }
        inspection?.cancel()
        inspection = nil
        checkingReveal?.cancel()
        checkingReveal = nil
        let isTarget = stage == .target
        let visiblePanel = isTarget ? targetPanel : panel
        visiblePanel?.ignoresMouseEvents = true
        (visiblePanel?.contentView as? FileDropView)?.invalidateDrag()
        let hide = {
            self.stage = .hidden
            self.workspaceVisible = false
            self.hovering = false
            self.manuallyVisible = false
        }
        if isTarget { retireTarget(hide) }
        else {
            let id = UUID()
            dismissalID = id
            withAnimation(PanelChrome.disappear, hide) { [weak self, weak visiblePanel] in
                guard let self, !self.workspaceVisible, self.dismissalID == id else { return }
                visiblePanel?.orderOut(nil)
            }
        }
        onDismiss?()
    }

    private func screenUnderPointer() -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
    }

    private var placementPosition: CGPoint {
        let defaults = UserDefaults.standard
        let placement = Placement(rawValue: defaults.string(forKey: "placement") ?? "") ?? .top
        return placement.position(x: defaults.object(forKey: "freeX") == nil ? 0.5 : defaults.double(forKey: "freeX"),
                                  y: defaults.object(forKey: "freeY") == nil ? 0.85 : defaults.double(forKey: "freeY"))
    }

    var entryOffset: CGFloat { placementPosition.y < 0.5 ? 10 : -10 }

    func layout() {
        if stage == .target, let targetPanel { layout(targetPanel, isTarget: true) }
        else if workspaceVisible, let panel { layout(panel, isTarget: false) }
    }

    private func layout(_ panel: DropPanel, isTarget: Bool) {
        guard let screen = NSScreen.screens.first(where: { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber) == display }) ?? screenUnderPointer() else { return }
        let visible = safeFrame(on: screen)
        let selection = stage.selection
        let noticeSpace: CGFloat = selection.map { !$0.files.isEmpty && $0.omittedCount > 0 } == true ? 32 : 0
        let height = max(442, AssetSwap.pickerHeight(actionCount: selection?.actions.count ?? 0) + 164) + noticeSpace
        let size = isTarget ? NSSize(width: 104, height: 70) : NSSize(width: min(410, visible.width - 16), height: min(height, visible.height - 16))
        let position = placementPosition
        let inset: CGFloat = 8
        let x = visible.minX + inset + max(0, visible.width - size.width - inset * 2) * position.x
        let y = visible.minY + inset + max(0, visible.height - size.height - inset * 2) * position.y
        // The extra transparent margin gives the shadow room without moving the card.
        let overhang = PanelChrome.surfacePadding - PanelChrome.small
        var frame = NSRect(origin: NSPoint(x: x, y: y), size: size).insetBy(dx: -overhang, dy: -overhang)
        if !isTarget {
            frame.origin.y -= PanelChrome.workspaceShadowAllowance
            frame.size.height += PanelChrome.workspaceShadowAllowance
        }
        let resized = panel.frame.size != frame.size
        panel.setFrame(frame, display: true)
        if resized {
            panel.contentView?.layoutSubtreeIfNeeded()
        }
    }

    private func safeFrame(on screen: NSScreen) -> NSRect {
        var visible = screen.visibleFrame
        let dock = UserDefaults(suiteName: "com.apple.dock")
        guard (dock?.string(forKey: "orientation") ?? "bottom") == "bottom" else { return visible }
        let hidden = dock?.bool(forKey: "autohide") == true
        let magnified = dock?.bool(forKey: "magnification") == true
        guard hidden || magnified else { return visible }
        // The visible frame can omit the Dock when it is hidden. Reserve room for its reveal and magnification.
        let tileSize = dock?.object(forKey: "tilesize") as? Double ?? 64
        let largeSize = dock?.object(forKey: "largesize") as? Double ?? 96
        let clearance = CGFloat(min(128, max(tileSize, magnified ? largeSize : tileSize))) + 16
        let bottom = max(visible.minY, screen.frame.minY + clearance)
        visible.size.height -= bottom - visible.minY
        visible.origin.y = bottom
        return visible
    }
}
