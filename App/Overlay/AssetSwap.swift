import SwiftUI
import AppKit

/// Native adaptation of the two-slab interaction in Bencho's Asset Swap.
/// The source can be replaced, but the direction of conversion is fixed.
struct AssetSwap: View {
    let sourceFormat: String
    let sourceName: String
    let isReplacingSource: Bool
    let availableHeight: CGFloat
    let replaceSource: () -> Void
    let actions: [ConversionAction]
    @Binding var selection: ConversionAction?
    @Binding var isChoosing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @FocusState private var focus: Focus?
    @State private var keyboardPicker = false

    private enum Focus: Hashable { case trigger, choice(String) }
    private let slabHeight: CGFloat = 56
    private let gap: CGFloat = 8
    private static let rowHeight: CGFloat = 24
    private static let pickerHeaderHeight: CGFloat = 32
    private static let pickerSpacing: CGFloat = 4
    // The close glyph is centered on the closed destination row: 12 + 32/2 = 56/2.
    private static let pickerInsets = EdgeInsets(top: 12, leading: 8, bottom: 8, trailing: 8)
    private var destinationTop: CGFloat { slabHeight + gap }
    private var expandedHeight: CGFloat {
        max(Self.pickerHeight(actionCount: 1), min(Self.pickerHeight(actionCount: actions.count), availableHeight - destinationTop))
    }
    private var motion: Animation { PanelChrome.transition(reduceMotion: reduceMotion) }

    static func pickerHeight(actionCount: Int) -> CGFloat {
        pickerInsets.top + pickerHeaderHeight + pickerSpacing + CGFloat(actionCount) * rowHeight + pickerInsets.bottom
    }

    var body: some View {
        VStack(spacing: gap) {
            Button(action: replaceSource) {
                slabFace(isReplacingSource ? "Release to replace source" : "Source",
                         title: sourceName, badge: sourceFormat, symbol: "folder")
                    .frame(height: slabHeight)
                    .contentShape(.rect(cornerRadius: PanelChrome.medium))
            }
            .buttonStyle(PanelPressStyle(hoverRadius: PanelChrome.medium, travel: 1))
            .accessibilityLabel("Replace source files")
            .accessibilityValue(sourceName)
            .help("Choose different files or drop them on the panel")
            .background(slabFill, in: .rect(cornerRadius: PanelChrome.medium))

            ZStack(alignment: .top) {
                if isChoosing {
                    picker.transition(.opacity)
                } else {
                    Button { setChoosing(true) } label: {
                        slabFace("Destination", title: selection?.title ?? "Choose an action", badge: selection?.outputExtension.uppercased(), symbol: "chevron.up.chevron.down")
                            .frame(height: slabHeight)
                            .contentShape(.rect(cornerRadius: PanelChrome.medium))
                    }
                    .buttonStyle(PanelPressStyle(hoverRadius: PanelChrome.medium, travel: 1))
                    .focused($focus, equals: .trigger)
                    .accessibilityLabel("Choose an action")
                    .accessibilityValue(selection?.title ?? "None selected")
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: isChoosing ? expandedHeight : slabHeight, alignment: .top)
            .background(slabFill)
            .clipShape(.rect(cornerRadius: PanelChrome.medium))
            .overlay { RoundedRectangle(cornerRadius: PanelChrome.medium).strokeBorder(.primary.opacity(0.08)).allowsHitTesting(false) }
        }
        .animation(motion, value: isChoosing)
        .onChange(of: isChoosing) { _, open in
            if !open, keyboardPicker { focus = .trigger }
        }
    }

    private var slabFill: Color {
        reduceTransparency ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.075)
    }

    private func slabFace(_ label: String, title: String, badge: String?, symbol: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.caption).foregroundStyle(.secondary)
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                    if let badge, !badge.isEmpty { Text(badge).lineLimit(1) }
                    Image(systemName: symbol).font(.system(size: 9, weight: .semibold))
                        .frame(width: 8)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(.primary.opacity(0.10), in: Capsule())
        }
        .padding(.horizontal, 13)
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: Self.pickerSpacing) {
            HStack {
                Text("Choose destination").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button { setChoosing(false) } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .frame(width: 16)
                        .padding(.trailing, 10)
                        .frame(width: 44, height: Self.pickerHeaderHeight, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PanelPressStyle()).accessibilityLabel("Close action picker")
            }.padding(.leading, 7)
            if expandedHeight >= Self.pickerHeight(actionCount: actions.count) {
                actionRows
            } else {
                ScrollView { actionRows }
            }
        }
        .padding(Self.pickerInsets)
        .font(.callout)
        .task {
            if keyboardPicker, let selection { focus = .choice(selection.id) }
        }
    }

    private var actionRows: some View {
        VStack(spacing: 0) {
            ForEach(actions) { action in
                Button {
                    if NSApp.currentEvent?.type == .leftMouseUp { keyboardPicker = false }
                    selection = action
                    setChoosing(false)
                } label: {
                    HStack(spacing: 8) {
                        Text(action.title).lineLimit(1)
                        Spacer()
                        if selection == action { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                    }
                    .padding(.horizontal, 8).frame(minHeight: Self.rowHeight)
                    .background(selection == action ? Color.accentColor.opacity(0.14) : .clear, in: .rect(cornerRadius: PanelChrome.small))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PanelPressStyle())
                .focused($focus, equals: .choice(action.id))
                .accessibilityAddTraits(selection == action ? .isSelected : [])
            }
        }
    }

    private func setChoosing(_ open: Bool) {
        if open {
            keyboardPicker = NSApp.currentEvent?.type == .keyDown
            focus = nil
        }
        withAnimation(motion) { isChoosing = open }
    }
}
