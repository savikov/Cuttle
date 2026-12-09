import AppKit
import SwiftUI

@main struct ConverterApp: App {
    @NSApplicationDelegateAdaptor(ConverterDelegate.self) var delegate

    var body: some Scene {
        MenuBarExtra {
            CuttleMenu(overlay: delegate.overlay)
        } label: {
            Label {
                Text("Cuttle")
            } icon: {
                Image(nsImage: Self.statusIcon)
            }
        }
        Settings { SettingsView(overlay: delegate.overlay).frame(width: 450) }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
    }

    // Let the system tint the filled mark for the active menu-bar appearance.
    private static let statusIcon: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            NSColor.black.setFill()
            NSGraphicsContext.current?.cgContext.addPath(CuttleSilhouette().path(in: rect).cgPath)
            NSGraphicsContext.current?.cgContext.fillPath(using: .evenOdd)
            return true
        }
        image.isTemplate = true
        return image
    }()
}

private struct CuttleMenu: View {
    @ObservedObject var overlay: OverlayController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button(overlay.stage == .target ? "Hide Drop Target" : "Show Drop Target") {
            overlay.toggleTarget()
        }
        .disabled(overlay.isChoosingFiles)
        Button("Open Files…", action: overlay.openFiles)
            .keyboardShortcut("o")
            .disabled(overlay.stage.isBusy)
        Divider()
        Button("Settings…") {
            // Activate after the status menu has finished tracking its selection.
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
        }
        .keyboardShortcut(",")
        .disabled(overlay.isChoosingFiles)
        Divider()
        Button("Quit Cuttle") { NSApp.terminate(nil) }.keyboardShortcut("q")
            .disabled(overlay.isChoosingFiles)
    }
}

@MainActor final class ConverterDelegate: NSObject, NSApplicationDelegate {
    let overlay = OverlayController()
    private lazy var monitor = FileDragMonitor(show: { [weak self] in
        self?.overlay.revealForDrag() ?? false
    }, hide: { [weak self] in self?.overlay.endDrag() })

    func applicationDidChangeScreenParameters(_ notification: Notification) { overlay.layout() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        overlay.onDismiss = { [weak self] in self?.monitor.reset() }
        monitor.start()
    }
}
