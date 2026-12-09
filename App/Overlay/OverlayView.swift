import SwiftUI
import AppKit
import DistortionWavesKit
import BorderBeamKit

enum PanelChrome {
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let surfacePadding: CGFloat = 24
    static let workspaceShadowAllowance: CGFloat = 22

    static var appear: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeOut(duration: 0.12)
            : .timingCurve(0.20, 0.76, 0.24, 1, duration: 0.32)
    }

    static var disappear: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeOut(duration: 0.12)
            : .timingCurve(0.42, 0, 0.60, 1, duration: 0.26)
    }

    static func transition(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.28)
    }
}

struct OverlayView: View {
    @ObservedObject var overlay: OverlayController
    let isTarget: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("surface") private var surface = "system"
    var body: some View {
        ZStack {
            if isTarget ? overlay.stage == .target : overlay.workspaceVisible {
                surfaceContent.transition(panelTransition)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(overlay.isChoosingFiles)
    }

    private var panelTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let insertion = AnyTransition.modifier(
            active: PanelPose(offset: overlay.entryOffset, blur: isTarget ? 4 : 0, opacity: 0),
            identity: PanelPose(offset: 0, blur: 0, opacity: 1))
        let removal = AnyTransition.modifier(
            active: PanelPose(offset: 0, blur: isTarget ? 8 : 0, opacity: 0),
            identity: PanelPose(offset: 0, blur: 0, opacity: 1))
        return .asymmetric(insertion: insertion, removal: removal)
    }

    private var surfaceContent: some View {
        let shape = RoundedRectangle(cornerRadius: PanelChrome.large, style: .continuous)
        return Group {
            if isTarget { dropTarget }
            else { Workspace(overlay: overlay, stage: overlay.stage) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(Surface(shape: shape, solid: surface == "solid" || reduceTransparency))
        .overlay {
            if !isTarget, overlay.stage.isRunning, overlay.showsProgress {
                if reduceMotion || reduceTransparency {
                    shape.strokeBorder(.primary.opacity(0.35), lineWidth: 1)
                        .allowsHitTesting(false)
                } else {
                    GeometryReader { geometry in
                        // The official showcase scales its card-sized beam up to larger surfaces.
                        let scale: CGFloat = 2.6
                        BorderBeam(size: .md, theme: .auto, staticColors: true,
                                   duration: 2.8, borderRadius: PanelChrome.large / scale,
                                   brightness: 1.5) {
                            Color.clear
                        }
                        .frame(width: geometry.size.width / scale, height: geometry.size.height / scale)
                        .drawingGroup()
                        // Desaturate the original demo colors while keeping its full contrast.
                        .saturation(0)
                        .scaleEffect(scale)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: PanelChrome.large))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
        }
        .overlay {
            shape.strokeBorder(.primary.opacity(overlay.hovering ? 0.28 : 0.09), lineWidth: 1)
                .animation(.easeOut(duration: 0.14), value: overlay.hovering)
                .allowsHitTesting(false)
        }
        .background {
            shape.fill(.black.opacity(0.24))
                .blur(radius: 9)
                .offset(y: 4)
                .overlay { shape.fill(.black).blendMode(.destinationOut) }
                .compositingGroup()
                .allowsHitTesting(false)
        }
        .padding(PanelChrome.surfacePadding)
        .padding(.bottom, isTarget ? 0 : PanelChrome.workspaceShadowAllowance)
    }

    private var dropTarget: some View {
        Button { overlay.openFiles() } label: {
            AddFileGlyph()
                .stroke(.primary, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: 28, height: 28)
                .offset(y: overlay.hovering && !reduceMotion ? -1 : 0)
                .scaleEffect(overlay.hovering && !reduceMotion ? 1.09 : 1)
                .animation(reduceMotion ? nil : .spring(duration: 0.24, bounce: 0.15), value: overlay.hovering)
                .accessibilityHidden(true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelPressStyle(hoverRadius: PanelChrome.large))
        .accessibilityLabel("Drop files here or open files")
        .help("Drop files here or click to open files")
        .onExitCommand { overlay.dismiss() }
    }

}

private struct PanelPose: ViewModifier, Animatable {
    var offset: CGFloat
    var blur: CGFloat
    var opacity: Double

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, Double>> {
        get { .init(offset, .init(blur, opacity)) }
        set { offset = newValue.first; blur = newValue.second.first; opacity = newValue.second.second }
    }

    func body(content: Content) -> some View {
        content.blur(radius: blur).offset(y: offset).opacity(opacity)
    }
}

private struct AddFileGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 15.5, y: 24))
        path.addLine(to: CGPoint(x: 7, y: 24))
        path.addQuadCurve(to: CGPoint(x: 4, y: 21), control: CGPoint(x: 4, y: 24))
        path.addLine(to: CGPoint(x: 4, y: 6))
        path.addQuadCurve(to: CGPoint(x: 7, y: 3), control: CGPoint(x: 4, y: 3))
        path.addLine(to: CGPoint(x: 14.5, y: 3))
        path.addQuadCurve(to: CGPoint(x: 16.3, y: 3.8), control: CGPoint(x: 15.6, y: 3))
        path.addLine(to: CGPoint(x: 20.7, y: 8.2))
        path.addQuadCurve(to: CGPoint(x: 21.5, y: 10), control: CGPoint(x: 21.5, y: 8.9))
        path.addLine(to: CGPoint(x: 21.5, y: 14))

        path.move(to: CGPoint(x: 15, y: 3.5))
        path.addLine(to: CGPoint(x: 15, y: 7.5))
        path.addQuadCurve(to: CGPoint(x: 17, y: 9.5), control: CGPoint(x: 15, y: 9.5))
        path.addLine(to: CGPoint(x: 21, y: 9.5))

        path.move(to: CGPoint(x: 18.5, y: 21))
        path.addLine(to: CGPoint(x: 25.5, y: 21))
        path.move(to: CGPoint(x: 22, y: 17.5))
        path.addLine(to: CGPoint(x: 22, y: 24.5))
        return path.applying(.init(scaleX: rect.width / 28, y: rect.height / 28))
    }
}

struct PanelPressStyle: ButtonStyle {
    var hoverRadius: CGFloat = PanelChrome.small
    var travel: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        Face(label: configuration.label, pressed: configuration.isPressed, hoverRadius: hoverRadius, travel: travel)
    }

    private struct Face: View {
        let label: Configuration.Label
        let pressed: Bool
        let hoverRadius: CGFloat
        let travel: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false

        var body: some View {
            label
                .background(.primary.opacity(!isEnabled ? 0 : pressed ? 0.11 : hovering ? 0.055 : 0),
                            in: .rect(cornerRadius: hoverRadius))
                .animation(.easeOut(duration: 0.13), value: hovering)
                .scaleEffect(pressed && !reduceMotion ? 0.98 : 1)
                .offset(y: pressed && !reduceMotion ? travel : 0)
                .animation(reduceMotion || pressed ? .easeOut(duration: 0.08) : .smooth(duration: 0.22), value: pressed)
                .onHover { hovering = $0 }
        }
    }
}

private struct Workspace: View {
    @ObservedObject var overlay: OverlayController
    let stage: OverlayController.Stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @State private var selected: ConversionAction?
    @State private var quality = 1.0
    @State private var maxDimension = ""
    @State private var prefix = ""
    @State private var stripMetadata = false
    @FocusState private var dimensionFocused: Bool

    @State private var choosingAction = false
    @State private var showsOmittedItems = false
    @State private var convertFrame = CGRect.zero
    @State private var waveCycle = UUID()
    @State private var waveSettled = false
    private var showsProgress: Bool { overlay.showsProgress }

    private static let waveSpace = "conversion-panel"
    private var waveStyle: DistortionWaveStyle {
        var style = DistortionWaveStyle.vertical
        style.cornerRadius = PanelChrome.large
        style.orientation = 0
        style.palette = .mono
        style.aberration = 0
        style.anticipation = 0.22
        if colorScheme == .light {
            // Clear the rim and particles as the main swell settles.
            style.rimFade = 1.65
            style.hairlineFade = 1.23
            style.particleLife = 1.37
        }
        return style
    }

    private var startsConversion: Bool { stage.isRunning && !showsProgress }
    private var success: Bool { stage.result?.succeeded == true }
    private var waveActive: Bool { success && !waveSettled && !reduceMotion && !reduceTransparency }
    private var visibleFace: OverlayController.Stage {
        if success { return stage }
        return beforeWave
    }

    var body: some View {
        workspace
            .onExitCommand {
                if choosingAction {
                    withAnimation(PanelChrome.transition(reduceMotion: reduceMotion)) { choosingAction = false }
                }
                else { overlay.dismiss() }
            }
            .onChange(of: overlay.inputID, initial: true) {
                selected = overlay.stage.selection?.actions.first
                quality = 1.0
                maxDimension = ""
                prefix = ""
                stripMetadata = false
                choosingAction = false
                showsOmittedItems = false
                dimensionFocused = false
                resetWave()
            }
            .onChange(of: stage.isRunning) { _, running in
                if running { resetWave() }
            }
            .task(id: success && (reduceMotion || reduceTransparency)) {
                if success && (reduceMotion || reduceTransparency) { overlay.successDidBecomeVisible() }
            }
    }

    private var stageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .offset(y: 4).combined(with: .opacity).animation(.easeOut(duration: 0.22).delay(0.055)),
            removal: .opacity.animation(.easeOut(duration: 0.095)))
    }

    private var workspace: some View {
        face(visibleFace)
            .disabled(startsConversion)
            .allowsHitTesting(!startsConversion)
            .overlay {
                if !reduceMotion, !reduceTransparency {
                    // The shader receives drawable controls. The interactive face keeps its AppKit views and glass.
                    DistortionWave(isRevealed: success, source: convertFrame, style: waveStyle, onFinish: {
                        guard success else { return }
                        let fade = colorScheme == .dark ? Animation.easeInOut(duration: 0.42) : .easeOut(duration: 0.18)
                        withAnimation(fade) { waveSettled = true }
                        overlay.successDidBecomeVisible()
                    }) {
                        face(beforeWave, forWave: true).background(waveBacking(revealed: false))
                    } revealed: {
                        if success { face(stage, forWave: true).background(waveBacking(revealed: true)) }
                    }
                    .id(waveCycle)
                    .clipShape(.rect(cornerRadius: PanelChrome.large))
                    .opacity(waveActive ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .coordinateSpace(.named(Self.waveSpace))
            .overlay(alignment: .topTrailing) {
                Button(action: overlay.dismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17)).foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PanelPressStyle())
                .accessibilityLabel(stage.isBusy ? "Cancel" : "Close")
                .padding(8)
            }
    }

    private var beforeWave: OverlayController.Stage {
        if case .running(let selection) = stage, !showsProgress { return .configure(selection) }
        if case .report(let selection, let report) = stage, report.succeeded {
            return showsProgress ? .running(selection) : .configure(selection)
        }
        return stage
    }

    private func waveBacking(revealed: Bool) -> Color {
        guard colorScheme == .dark else { return Color(white: 0.97) }
        return Color(white: revealed ? 0.13 : 0.19)
    }

    private func resetWave() {
        waveCycle = UUID()
        waveSettled = false
    }

    private func face(_ shown: OverlayController.Stage, forWave: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if shown.result == nil {
                VStack(alignment: .leading, spacing: 2) {
                    Text(heading(for: shown)).font(.system(size: 17, weight: .semibold))
                    if case .running(let selection) = shown {
                        Text(sourceName(selection.files))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }
                }
                .padding(.trailing, 32)
            } else {
                Color.clear.frame(height: 17).accessibilityHidden(true)
            }
            ZStack {
                switch shown {
                case .checking:
                    Group {
                        if forWave {
                            Circle().trim(from: 0.1, to: 0.8)
                                .stroke(.secondary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .frame(width: 16, height: 16)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                    .transition(.opacity)
                case .configure(let selection): configuration(selection, forWave: forWave).transition(stageTransition)
                case .running: running.transition(stageTransition)
                case .report(let selection, let report):
                    ConversionResultView(report: report, omittedCount: selection.omittedCount, hovering: overlay.hovering,
                                         useGlass: !forWave, back: {
                        resetWave()
                        overlay.back()
                    }, openResults: overlay.openResults)
                        .transition(stageTransition)
                default: Spacer()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(PanelChrome.transition(reduceMotion: reduceMotion), value: shown)
        }
        .padding(PanelChrome.medium)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            if shown.result?.succeeded == true, !reduceTransparency {
                RadialGradient(colors: [.white.opacity(colorScheme == .dark ? 0.12 : 0.46), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 270)
                    .clipShape(.rect(cornerRadius: PanelChrome.large))
            }
        }
    }

    private func heading(for shown: OverlayController.Stage) -> String {
        switch shown {
        case .checking(let count): count == 1 ? "Checking 1 item…" : "Checking \(count) items…"
        case .configure(let selection) where selection.files.isEmpty: "Add files"
        case .running: "Working on your files"
        default: "Ready to convert"
        }
    }

    private var hasImageControls: Bool { selected?.id.hasPrefix("image.") == true }

    private var invalidMaximumEdge: Bool {
        guard hasImageControls, !maxDimension.isEmpty else { return false }
        return !(Int(maxDimension).map { (1...30_000).contains($0) } ?? false)
    }

    @ViewBuilder private func configuration(_ selection: ConversionSelection, forWave: Bool) -> some View {
        if selection.files.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "doc.badge.ellipsis").font(.system(size: 30)).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("No files to convert").font(.title2.weight(.semibold))
                Text("Drop files here or choose a new selection.").font(.callout).foregroundStyle(.secondary)
                if selection.omittedCount > 0 { omittedItems(selection) }
                Button("Choose Files…", action: overlay.openFiles).buttonStyle(.borderedProminent)
            }
            .multilineTextAlignment(.center)
        } else {
            VStack(spacing: 8) {
                GeometryReader { geometry in
                    if selection.omittedCount > 0 || !selection.hasFormatConversion || invalidMaximumEdge || geometry.size.height < 270 {
                        ScrollView { configurationBody(selection, availableHeight: geometry.size.height, forWave: forWave) }
                            .scrollBounceBehavior(.basedOnSize)
                    } else {
                        configurationBody(selection, availableHeight: geometry.size.height, forWave: forWave)
                    }
                }
                if !choosingAction {
                    if startsConversion, !forWave {
                        Text("Converting…")
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(.primary.opacity(0.15), in: .rect(cornerRadius: PanelChrome.medium))
                    } else {
                        convertButton(forWave: forWave)
                    }
                }
            }
        }
    }

    private func convertButton(forWave: Bool) -> some View {
        Button {
            guard let selected else { return }
            overlay.run(selected, quality: quality, maxDimension: hasImageControls ? Int(maxDimension) : nil, stripMetadata: hasImageControls && stripMetadata, prefix: selected.id.hasPrefix("copy.") ? prefix : nil)
        } label: {
            Text(selected?.title ?? "Run Action")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: PanelChrome.medium))
        .clipShape(.rect(cornerRadius: PanelChrome.medium))
        .keyboardShortcut(forWave ? nil : .defaultAction)
        .disabled(selected == nil || (selected?.id.hasPrefix("copy.") == true && prefix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) || invalidMaximumEdge)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.waveSpace)) } action: { frame in
            if !forWave, case .configure = stage { convertFrame = frame }
        }
        .transition(.opacity)
    }

    private func configurationBody(_ selection: ConversionSelection, availableHeight: CGFloat, forWave: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AssetSwap(sourceFormat: sourceFormat(selection.files), sourceName: sourceName(selection.files),
                      isReplacingSource: overlay.hovering,
                      availableHeight: availableHeight, replaceSource: overlay.openFiles,
                      actions: selection.actions, selection: $selected, isChoosing: $choosingAction)
            if !choosingAction {
                if !selection.hasFormatConversion {
                    VStack(alignment: .leading, spacing: 4) {
                        let mixed = sourceFormat(selection.files) == "Mixed"
                        Text(mixed ? "No shared conversion format" : "No conversion format available")
                            .font(.callout.weight(.semibold))
                        Text(mixed ? "Choose one type of file to see more conversion formats."
                                   : "Try another file type.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(.primary.opacity(0.07), in: .rect(cornerRadius: PanelChrome.small))
                }
                if selection.omittedCount > 0 { omittedItems(selection) }
                if let selected, !selected.id.hasPrefix("archive.") { options(for: selected, forWave: forWave) }
            }
        }
    }

    private func omittedItems(_ selection: ConversionSelection) -> some View {
        let count = selection.omittedCount
        return DisclosureGroup(count == 1 ? "1 item wasn’t added" : "\(count) items weren’t added",
                               isExpanded: $showsOmittedItems) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(selection.issues.indices, id: \.self) { index in
                        let issue = selection.issues[index]
                        VStack(alignment: .leading, spacing: 2) {
                            Text(issue.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                            Text(issue.reason)
                        }
                    }
                    if selection.missingDropItems > 0 {
                        Text(selection.missingDropItems == 1
                             ? "One dropped item couldn’t be read. Save it as a file and try again."
                             : "\(selection.missingDropItems) dropped items couldn’t be read. Save them as files and try again.")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
                .padding(.vertical, 4)
            }
            .frame(maxHeight: 88)
            .scrollBounceBehavior(.basedOnSize)
        }
        .font(.caption)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.07), in: .rect(cornerRadius: PanelChrome.small))
    }

    private func sourceName(_ files: [URL]) -> String {
        files.count == 1 ? files[0].lastPathComponent : "\(files.count) files"
    }

    private func sourceFormat(_ files: [URL]) -> String {
        let formats = Set(files.map { $0.pathExtension.uppercased() })
        if formats.count > 1 { return "Mixed" }
        return formats.first.flatMap { $0.isEmpty ? nil : $0 } ?? "File"
    }

    private func options(for action: ConversionAction, forWave: Bool) -> some View {
        let isCopy = action.id.hasPrefix("copy.")
        let showsQuality = ["jpg", "jpeg", "heic", "webp", "avif"].contains(action.outputExtension.lowercased())
        return VStack(alignment: .leading, spacing: 8) {
            if hasImageControls {
                Text("Output settings").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                VStack(spacing: 4) {
                    if showsQuality {
                        settingRow("Quality") {
                            HStack(spacing: 8) {
                                Slider(value: $quality, in: 0.1...1) { Text("Quality") }
                                    .controlSize(.small)
                                    .labelsHidden()
                                Text(quality.formatted(.percent.precision(.fractionLength(0))))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .frame(width: 38, alignment: .trailing)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    settingRow("Maximum edge") {
                        HStack(spacing: 8) {
                            if forWave {
                                Text(maxDimension.isEmpty ? "Original size" : maxDimension)
                                    .foregroundStyle(maxDimension.isEmpty ? .secondary : .primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                TextField("Original size", text: $maxDimension)
                                    .textFieldStyle(.plain)
                                    .accessibilityLabel("Maximum edge in pixels")
                                    .focused($dimensionFocused)
                            }
                            Text("px").foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 24)
                        .background(.primary.opacity(0.055), in: .rect(cornerRadius: PanelChrome.small))
                        .overlay {
                            if dimensionFocused {
                                RoundedRectangle(cornerRadius: PanelChrome.small)
                                    .strokeBorder(Color.accentColor, lineWidth: 1)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                    if invalidMaximumEdge {
                        Text("Enter a value from 1 to 30,000 px.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.horizontal, 12)
                    }
                    settingRow("Remove metadata") {
                        if forWave {
                            Capsule().fill(stripMetadata ? Color.accentColor : Color.primary.opacity(0.18))
                                .overlay(alignment: stripMetadata ? .trailing : .leading) {
                                    Circle().fill(.white).padding(2)
                                }
                                .frame(width: 40, height: 18)
                        } else {
                            Toggle("Remove metadata", isOn: $stripMetadata)
                                .toggleStyle(.switch).controlSize(.small).labelsHidden()
                        }
                    }
                }
            }
            if isCopy {
                if forWave {
                    Text(prefix).frame(maxWidth: .infinity, alignment: .leading).padding(4)
                        .background(.primary.opacity(0.08), in: .rect(cornerRadius: 4))
                } else {
                    TextField("Name prefix", text: $prefix).textFieldStyle(.roundedBorder)
                }
            }
            if !isCopy {
                Text(action.detail).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, hasImageControls ? 12 : 0)
            }
        }
        .font(.callout)
        .padding(hasImageControls ? 0 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(hasImageControls ? 0 : 0.045), in: .rect(cornerRadius: PanelChrome.medium))
        .allowsHitTesting(!choosingAction)
        .accessibilityHidden(choosingAction)
    }

    private func settingRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 8) {
            Text(title).accessibilityHidden(true).layoutPriority(1)
            Spacer(minLength: 0)
            control().frame(width: 168, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(.primary.opacity(0.07), in: .rect(cornerRadius: PanelChrome.small))
    }

    private var running: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer()
            ProgressPercentage(value: success ? 100 : min(99, max(0, Int(overlay.progress * 100))))
                .frame(maxWidth: .infinity)
            Spacer()
            Button("Cancel", action: overlay.cancel)
                .buttonStyle(PanelPressStyle())
                .foregroundStyle(.primary.opacity(0.75))
                .frame(maxWidth: .infinity, minHeight: 32)
        }
    }

}

private struct ProgressPercentage: View {
    let value: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 5) {
            RollingProgressDigits(value: Double(value), places: value >= 100 ? [2, 1, 0] : value >= 10 ? [1, 0] : [0])
                .animation(reduceMotion ? nil : .linear(duration: 0.6), value: value)
            Text("%").font(.system(size: 24, weight: .medium)).foregroundStyle(.primary.opacity(0.65))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Conversion progress")
        .accessibilityValue("\(value)%")
    }
}

private struct RollingProgressDigits: View, Animatable {
    var value: Double
    let places: [Int]
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(places, id: \.self) { place in
                let divisor = pow(10.0, Double(place))
                // Higher places move only while the lower places carry over.
                let wheel = floor(value / divisor) + max(0, value.truncatingRemainder(dividingBy: divisor) - divisor + 1)
                let digit = Int(floor(wheel)) % 10
                let fraction = wheel - floor(wheel)
                ZStack {
                    Text(String(digit))
                        .opacity(place > 0 && value < divisor ? 0 : 1)
                        .offset(y: fraction * 80)
                    Text(String((digit + 1) % 10)).offset(y: (fraction - 1) * 80)
                }
                .frame(width: 40, height: 80)
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                        .init(color: .black, location: 0.82), .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
        }
        .font(.system(size: 64, weight: .medium).monospacedDigit())
    }
}

private struct ConversionResultView: View {
    let report: ConversionReport
    let omittedCount: Int
    let hovering: Bool
    let useGlass: Bool
    let back: () -> Void
    let openResults: () -> Void
    @State private var showsDetails = false

    private var title: String {
        if report.wasCancelled { return "Conversion canceled" }
        if report.succeeded { return "Conversion complete" }
        if !report.outputs.isEmpty { return "Completed with errors" }
        return "Conversion failed"
    }

    private var caption: String {
        switch report.outputs.count {
        case 0: return "No files were saved."
        case 1: return "Saved as \(report.outputs[0].lastPathComponent)"
        default: return "Saved \(report.outputs.count) files."
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                resultArtwork
                    .padding(.bottom, 8)
                Text(title)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(caption)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(caption)
                if omittedCount > 0 {
                    Text(omittedCount == 1 ? "1 item wasn’t added to this batch."
                         : "\(omittedCount) items weren’t added to this batch.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)

            if !report.errors.isEmpty || !report.warnings.isEmpty {
                DisclosureGroup("Details", isExpanded: $showsDetails) {
                    let messages = report.errors + report.warnings
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(messages.indices, id: \.self) { index in
                                Text(messages[index]).frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .frame(maxHeight: 68)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Label(hovering ? "Release to add these files." : "Drop new files here to start another conversion.",
                  systemImage: "arrow.down.to.line")
                .font(.callout)
                .foregroundStyle(hovering ? .primary : .secondary)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(.primary.opacity(hovering ? 0.12 : 0.055), in: .rect(cornerRadius: PanelChrome.small))

            VStack(spacing: 8) {
                if !report.outputs.isEmpty {
                    Button(action: openResults) {
                        Text("Show in Finder")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .clipShape(.rect(cornerRadius: PanelChrome.medium))
                    .keyboardShortcut(useGlass ? .defaultAction : nil)
                }
                Button(action: back) {
                    Text("Back")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Return to the settings for these files")
            }
            .controlSize(.large)
            .buttonBorderShape(.roundedRectangle(radius: PanelChrome.medium))
        }
    }

    @ViewBuilder private var resultArtwork: some View {
        if report.succeeded {
            SuccessMedallion(useGlass: useGlass)
        } else {
            CuttleMark(size: 64)
                .foregroundStyle(.primary)
                .frame(width: 88, height: 88)
                .background(.primary.opacity(0.075), in: .rect(cornerRadius: PanelChrome.large))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: report.wasCancelled ? "stop.fill" : "exclamationmark")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .background(Color(nsColor: .windowBackgroundColor), in: Circle())
                        .offset(x: 4, y: 4)
                        .accessibilityHidden(true)
                }
        }
    }

}

private struct SuccessMedallion: View {
    let useGlass: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var drawCheck = false

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 4, y: 21))
            path.addLine(to: CGPoint(x: 15, y: 32))
            path.addLine(to: CGPoint(x: 36, y: 10))
        }
            .trim(from: 0, to: drawCheck || reduceMotion ? 1 : 0)
            .stroke(Color(white: colorScheme == .dark ? 0.94 : 0.16),
                    style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            .frame(width: 40, height: 40)
            .frame(width: 88, height: 88)
            .background {
                if useGlass {
                    Color.clear.modifier(Surface(shape: Circle(), solid: reduceTransparency))
                } else {
                    Circle().fill(.primary.opacity(0.085))
                }
            }
            .overlay {
                if reduceTransparency {
                    Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 1)
                }
            }
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.timingCurve(0.20, 0.72, 0.28, 1, duration: 0.28)) { drawCheck = true }
            }
    }
}

private struct Surface<Outline: Shape>: ViewModifier {
    let shape: Outline
    let solid: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if solid { content.background(Color(nsColor: .windowBackgroundColor), in: shape) }
        else if #available(macOS 26.0, *) { content.glassEffect(.regular, in: shape) }
        else { content.background(.regularMaterial, in: shape) }
    }
}
