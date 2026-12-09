import ServiceManagement
import SwiftUI

enum Placement: String, CaseIterable, Identifiable {
    case topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight, free
    var id: Self { self }
    var title: String {
        switch self {
        case .topLeft: "Top left"; case .top: "Top center"; case .topRight: "Top right"
        case .left: "Center left"; case .center: "Center"; case .right: "Center right"
        case .bottomLeft: "Bottom left"; case .bottom: "Bottom center"; case .bottomRight: "Bottom right"
        case .free: "Custom position"
        }
    }
    func position(x: Double, y: Double) -> CGPoint {
        switch self {
        case .topLeft: CGPoint(x: 0, y: 1); case .top: CGPoint(x: 0.5, y: 1); case .topRight: CGPoint(x: 1, y: 1)
        case .left: CGPoint(x: 0, y: 0.5); case .center: CGPoint(x: 0.5, y: 0.5); case .right: CGPoint(x: 1, y: 0.5)
        case .bottomLeft: CGPoint(x: 0, y: 0); case .bottom: CGPoint(x: 0.5, y: 0); case .bottomRight: CGPoint(x: 1, y: 0)
        case .free: CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
        }
    }
}

struct SettingsView: View {
    @ObservedObject var overlay: OverlayController
    @AppStorage("placement") private var placement = Placement.top
    @AppStorage("autoReveal") private var autoReveal = true
    @AppStorage("freeX") private var x = 0.5
    @AppStorage("freeY") private var y = 0.85
    @AppStorage("outputPath") private var output = ""
    @AppStorage("surface") private var surface = "system"
    @AppStorage("successAutoClose") private var successAutoClose = false
    @AppStorage("successAutoCloseSeconds") private var successAutoCloseSeconds = 5.0
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?
    @State private var showsNotices = false

    private var version: String {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Alpha \(build)"
    }

    private var thirdPartyNotices: AttributedString {
        let text = licenseText("THIRD_PARTY_NOTICES", extension: "md")
            .replacingOccurrences(of: "# Third-party notices\n\n", with: "")
        return (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }

    private var destinationName: String {
        output.isEmpty ? "Beside originals" : URL(fileURLWithPath: output, isDirectory: true).lastPathComponent
    }

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at login", isOn: Binding(
                    get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                    set: setLaunchAtLogin
                ))
                if loginStatus == .requiresApproval {
                    Text("Allow Cuttle in Login Items to finish setting up launch at login.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Open Login Items…", action: SMAppService.openSystemSettingsLoginItems)
                }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Drop target") {
                Toggle("Show during file drags", isOn: $autoReveal)
                Picker("Position", selection: $placement) {
                    ForEach(Placement.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                if placement == .free {
                    GeometryReader { geo in
                        let width = max(1, geo.size.width - 40)
                        let height = max(1, geo.size.height - 32)
                        ZStack(alignment: .topLeading) {
                            RoundedRectangle(cornerRadius: 9).fill(.quaternary)
                            CuttleMark(size: 22)
                                .frame(width: 32, height: 24).background(.regularMaterial, in: Capsule())
                                .position(x: 20 + width * x, y: 16 + height * (1 - y))
                        }
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged {
                            x = min(1, max(0, ($0.location.x - 20) / width))
                            y = min(1, max(0, 1 - ($0.location.y - 16) / height))
                        })
                        .accessibilityHidden(true)
                    }.frame(height: 120)
                    Slider(value: $x) { Text("Horizontal") }
                    Slider(value: $y) { Text("Vertical") }
                }
            }
            Section("Appearance") {
                Picker("Material", selection: $surface) {
                    Text("System").tag("system")
                    Text("Solid").tag("solid")
                }
            }
            Section("Save results") {
                LabeledContent("Destination") {
                    Menu {
                        Picker("Destination", selection: Binding(
                            get: { !output.isEmpty },
                            set: { if !$0 { output = "" } }
                        )) {
                            Text("Beside originals").tag(false)
                            if !output.isEmpty { Text(destinationName).tag(true) }
                        }
                        .pickerStyle(.inline)
                        Divider()
                        Button("Choose Folder…") { overlay.chooseOutputFolder { output = $0.path } }
                    } label: {
                        Text(destinationName)
                            .lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: 200, alignment: .trailing)
                    }
                    .accessibilityLabel("Destination")
                    .accessibilityValue(destinationName)
                    .help(output.isEmpty ? "Save beside the original files" : output)
                }
                if !output.isEmpty {
                    Text("If this folder is unavailable, Cuttle saves beside the originals and reports the change.")
                        .foregroundStyle(.secondary).font(.caption)
                }
            }
            Section("Success screen") {
                Picker("Auto-close", selection: $successAutoClose) {
                    Text("Never").tag(false)
                    Text("After a delay").tag(true)
                }
                .pickerStyle(.menu)
                if successAutoClose {
                    LabeledContent("Close after") {
                        HStack(spacing: 6) {
                            TextField("Seconds", value: $successAutoCloseSeconds, format: .number)
                                .labelsHidden()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 76)
                                .accessibilityLabel("Auto-close delay in seconds")
                            Text("seconds").foregroundStyle(.secondary)
                        }
                    }
                    if !successAutoCloseSeconds.isFinite || successAutoCloseSeconds <= 0 {
                        Text("Enter a time greater than 0 seconds.")
                            .font(.caption).foregroundStyle(.red)
                    } else {
                        Text("Starts after the success animation. Errors stay open.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("About") {
                LabeledContent("Version", value: version)
                LabeledContent("Developer") {
                    Link(destination: URL(string: "https://t.co/w948AYxyPh")!) {
                        HStack(spacing: 4) {
                            Text("Smokin'SexyDrew")
                            Image(systemName: "arrow.up.right")
                                .font(.caption2.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityHint("Opens the developer’s channel")
                }
                LabeledContent("License", value: "MIT")
                Button("View License & Notices…") { showsNotices = true }
            }
        }
        .formStyle(.grouped)
        .disabled(overlay.isChoosingFiles)
        .onAppear { loginStatus = SMAppService.mainApp.status }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginStatus = SMAppService.mainApp.status
        }
        .sheet(isPresented: $showsNotices) {
            VStack(alignment: .leading, spacing: 16) {
                Text("License & Notices").font(.title2.weight(.semibold))
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(licenseText("LICENSE"))
                        Text("Third-party notices").font(.headline)
                        Text(thirdPartyNotices)
                    }
                    .textSelection(.enabled)
                }
                Button("Done") { showsNotices = false }.keyboardShortcut(.defaultAction)
            }
            .padding(24)
            .frame(width: 440, height: 420)
        }
        .onChange(of: autoReveal) { _, enabled in
            if !enabled { overlay.hideTarget() }
        }
        .onChange(of: placement) { overlay.layout() }
        .onChange(of: x) { overlay.layout() }
        .onChange(of: y) { overlay.layout() }
        .onChange(of: successAutoClose) { overlay.refreshSuccessAutoClose() }
        .onChange(of: successAutoCloseSeconds) { overlay.refreshSuccessAutoClose() }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        loginError = nil
        do {
            if enabled { try service.register() }
            else { try service.unregister() }
        } catch {
            if service.status != .requiresApproval {
                loginError = "Could not update Login Items. \(error.localizedDescription)"
            }
        }
        loginStatus = service.status
    }

    private func licenseText(_ name: String, extension ext: String? = nil) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "This notice is unavailable." }
        return text
    }
}
