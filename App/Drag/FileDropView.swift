import AppKit

final class FileDropView: NSView {
    let canDrop: () -> Bool
    let onHover: (Bool) -> Void
    let onDrop: ([URL], Int) -> Bool
    private var activeSequence: Int?
    private var invalidSequence: Int?

    init(canDrop: @escaping () -> Bool, onHover: @escaping (Bool) -> Void, onDrop: @escaping ([URL], Int) -> Bool) {
        self.canDrop = canDrop
        self.onHover = onHover
        self.onDrop = onDrop
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { nil }

    func invalidateDrag() {
        if let activeSequence { invalidSequence = activeSequence }
        activeSequence = nil
    }

    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        canDrop() && sender.draggingSequenceNumber != invalidSequence &&
            sender.draggingSourceOperationMask.contains(.copy) && sender.draggingPasteboard.types?.contains(.fileURL) == true
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard accepts(sender) else { return [] }
        activeSequence = sender.draggingSequenceNumber
        onHover(true)
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSequenceNumber == activeSequence else { return [] }
        let valid = accepts(sender)
        onHover(valid)
        return valid ? .copy : []
    }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        if let sender { end(sender) }
    }
    override func draggingEnded(_ sender: NSDraggingInfo) { end(sender) }
    private func end(_ sender: NSDraggingInfo) {
        guard sender.draggingSequenceNumber == activeSequence else { return }
        activeSequence = nil
        onHover(false)
    }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard sender.draggingSequenceNumber == activeSequence, accepts(sender) else { return false }
        end(sender)
        let pasteboard = sender.draggingPasteboard
        let objects = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        let urls = objects.compactMap { $0 as? URL }.filter(\.isFileURL)
        let itemCount = pasteboard.pasteboardItems?.filter { $0.types.contains(.fileURL) }.count ?? 0
        return onDrop(urls, max(urls.isEmpty ? 1 : 0, itemCount - urls.count))
    }
}
