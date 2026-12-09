import Foundation

public enum ConversionEngine {
    private enum Kind: String, Sendable {
        case image, imagesPDF, pdfMerge, pdfSplit, pdfText, pdfRender, media, office, archive, copy
    }

    private struct Plan: Sendable {
        let kind: Kind
        let action: ConversionAction
        let format: String
        let grouped: Bool

        init(_ kind: Kind, _ format: String, _ title: String, _ detail: String, grouped: Bool = false) {
            self.kind = kind
            self.format = format
            self.grouped = grouped
            action = ConversionAction(id: "\(kind.rawValue).\(format)", title: title, outputExtension: format, detail: detail)
        }
    }

    public static func actions(for urls: [URL]) -> [ConversionAction] { plans(for: urls).map(\.action) }

    static func inspectSelection(_ urls: [URL], missingDropItems: Int = 0) -> ConversionSelection {
        var files: [URL] = []
        var issues: [ConversionSelection.Issue] = []
        var paths = Set<String>()
        for url in urls {
            if Task.isCancelled { break }
            if let reason = ConversionFiles.inputIssue(for: url) {
                issues.append(.init(name: url.lastPathComponent, reason: reason))
            } else if paths.insert(url.standardizedFileURL.path).inserted {
                files.append(url)
            } else {
                issues.append(.init(name: url.lastPathComponent, reason: "This file is already in the selection."))
            }
        }
        let plans = plans(for: files)
        return ConversionSelection(files: files, actions: plans.map(\.action), issues: issues,
                                   missingDropItems: missingDropItems,
                                   hasFormatConversion: plans.contains { $0.kind != .archive && $0.kind != .copy })
    }

    public static func run(_ action: ConversionAction, urls: [URL], options: ConversionOptions,
                           progress: @escaping @Sendable (Double) -> Void) async -> ConversionReport {
        let cancellation = ConversionCancellation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                // ImageIO, PDFKit and Process are blocking. Stay off the caller's actor and
                // Swift's cooperative executor; keep the objects local to this worker.
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(returning: perform(action, urls: urls, options: options,
                                                            progress: progress, cancellation: cancellation))
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }

    private static func plans(for urls: [URL]) -> [Plan] {
        guard !urls.isEmpty, urls.allSatisfy(ConversionFiles.isLocal) else { return [] }
        let extensions = Set(urls.map(ConversionFiles.extensionOf))
        func formats(_ names: [String], kind: Kind, detail: String, matching: Bool = false) -> [Plan] {
            names.compactMap { name in
                if !matching, extensions.count == 1, extensions.contains(name) { return nil }
                return Plan(kind, name, "Convert to \(name.uppercased())", detail)
            }
        }
        var result: [Plan] = []
        let allNative = extensions.allSatisfy(NativeConversion.canDecode)
        let allImage = extensions.allSatisfy { ext in
            NativeConversion.canDecode(ext) || ExternalConversion.canDecodeImage(ext)
        }
        if allImage {
            let native = NativeConversion.imageOutputs.filter(NativeConversion.canEncode)
            let extra = ExternalConversion.imageOutputs.filter { !native.contains($0) }
            result += formats(native + extra, kind: .image,
                              detail: "One still image per file; animation and additional pages are not retained.", matching: true)
            if allNative {
                result.append(Plan(.imagesPDF, "pdf", urls.count == 1 ? "Create PDF" : "Combine Images into PDF",
                                   "One page per image, in selection order.", grouped: true))
            }
        }
        if extensions == ["pdf"] {
            if urls.count > 1 {
                result.append(Plan(.pdfMerge, "pdf", "Merge PDFs", "Combine all pages in selection order.", grouped: true))
            }
            result += [Plan(.pdfSplit, "pdf", "Split into PDF Pages", "Create one PDF per page."),
                       Plan(.pdfText, "txt", "Extract PDF Text", "Plain UTF-8 text; no OCR."),
                       Plan(.pdfRender, "png", "Render PDF Pages as PNG", "Create one raster image per page."),
                       Plan(.pdfRender, "jpg", "Render PDF Pages as JPEG", "Create one raster image per page.")]
        }
        if ConversionTool.ffmpeg != nil && extensions.allSatisfy({ ExternalConversion.mediaDemuxers[$0] != nil }) {
            if extensions.isSubset(of: ExternalConversion.videoInputs) {
                result += formats(ExternalConversion.videoOutputs, kind: .media,
                                  detail: "Keeps the first video and audio tracks.", matching: true)
            }
            result += formats(ExternalConversion.audioOutputs, kind: .media,
                              detail: "Uses the first audio track.", matching: true)
        }
        if ConversionTool.office != nil, let family = ExternalConversion.officeFamilies.first(where: { extensions.isSubset(of: $0) }) {
            result += formats(["pdf"] + Array(family.prefix(2)), kind: .office,
                              detail: "Formatting may change.")
        }
        if ConversionTool.tar != nil {
            result += [Plan(.archive, "zip", "Create ZIP Archive", "Archive the selected files; does not extract archives.", grouped: true),
                       Plan(.archive, "tar.gz", "Create TAR.GZ Archive", "Archive the selected files; does not extract archives.", grouped: true)]
        }
        if extensions.count == 1, let ext = extensions.first {
            result.append(Plan(.copy, ext, "Copy with Prefix", "Create a renamed copy without changing the original file."))
        } else {
            result.append(Plan(.copy, "", "Copy with Prefix", "Create renamed copies and keep each file’s extension."))
        }
        return result
    }

    private static func perform(_ action: ConversionAction, urls: [URL], options: ConversionOptions,
                                progress: @Sendable (Double) -> Void, cancellation: ConversionCancellation) -> ConversionReport {
        var report = ConversionReport()
        progress(0)
        guard !cancellation.isCancelled else { return ConversionReport(wasCancelled: true) }
        // Resolve the action by its canonical ID; never use caller-supplied extensions as paths.
        guard let plan = plans(for: urls).first(where: { $0.action.id == action.id }) else {
            progress(1)
            return ConversionReport(errors: ["This conversion is not available for the selection."])
        }
        var options = options
        if !options.quality.isFinite { options.quality = 1.0 }
        options.quality = min(1, max(0, options.quality))
        if let bound = options.maxDimension, !(1...65_536).contains(bound) {
            progress(1)
            return ConversionReport(errors: ["Maximum dimension must be between 1 and 65,536 pixels."])
        }
        if plan.kind == .media, ExternalConversion.videoOutputs.contains(plan.format), options.maxDimension == 1 {
            progress(1)
            return ConversionReport(errors: ["Video output requires a maximum dimension of at least 2 pixels."])
        }

        if plan.kind == .copy, options.renamePrefix?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
            progress(1)
            return ConversionReport(errors: ["Enter a rename prefix to create a copy."])
        }

        let scoped = (urls + [options.outputFolder].compactMap { $0 }).filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        let jobs = plan.grouped ? [urls] : urls.map { [$0] }
        let total = Double(jobs.count)
        func warn(_ message: String) { if !report.warnings.contains(message) { report.warnings.append(message) } }
        for (index, job) in jobs.enumerated() {
            let first = job[0]
            let label = job.count == 1 ? first.lastPathComponent : plan.action.title
            do {
                try cancellation.check()
                try autoreleasepool {
                    let inputs = try job.map { try ConversionFiles.regularInput($0) }
                    let workspace = try ConversionFiles.workspace()
                    defer { try? FileManager.default.removeItem(at: workspace) }
                    let converted = workspace.appendingPathComponent("result.\(plan.format)")
                    var products = [ConversionProduct(converted)]
                    let ext = ConversionFiles.extensionOf(first)
                    let tick: (Double) -> Void = { progress((Double(index) + $0 * 0.85) / total) }
                    switch plan.kind {
                    case .copy:
                        products = [ConversionProduct(inputs[0])]
                        if options.stripMetadata { warn("Copying does not remove metadata from the file contents.") }
                    case .image:
                        if NativeConversion.canDecode(ext), NativeConversion.canEncode(plan.format) {
                            for warning in try NativeConversion.image(inputs[0], output: converted, options: options, cancellation: cancellation) {
                                warn("\(label): \(warning)")
                            }
                        } else {
                            for warning in try ExternalConversion.image(inputs[0], ext: ext, output: converted, options: options,
                                                                        workspace: workspace, cancellation: cancellation) {
                                warn("\(label): \(warning)")
                            }
                        }
                    case .imagesPDF:
                        for warning in try NativeConversion.imagesToPDF(inputs, output: converted, options: options, cancellation: cancellation, tick: tick) { warn(warning) }
                    case .pdfMerge:
                        try NativeConversion.mergePDFs(inputs, output: converted, cancellation: cancellation, tick: tick)
                    case .pdfSplit, .pdfText, .pdfRender:
                        let modes: [Kind: String] = [.pdfSplit: "split", .pdfText: "text", .pdfRender: "render"]
                        let result = try NativeConversion.pdf(inputs[0], mode: modes[plan.kind]!, ext: plan.format, workspace: workspace,
                                                              options: options, cancellation: cancellation, tick: tick)
                        products = result.products
                        for warning in result.warnings { warn("\(label): \(warning)") }
                    case .media:
                        try ExternalConversion.media(inputs[0], ext: ext, output: converted, options: options, workspace: workspace, cancellation: cancellation)
                    case .office:
                        try ExternalConversion.office(inputs[0], ext: ext, output: converted, workspace: workspace, cancellation: cancellation)
                        if options.stripMetadata { warn("Some document metadata may remain.") }
                    case .archive:
                        try ExternalConversion.archive(Array(zip(inputs, job)).map { (url: $0.0, original: $0.1) }, output: converted,
                                                       format: plan.format, workspace: workspace, cancellation: cancellation)
                        if options.stripMetadata { warn("Archive creation does not strip metadata inside archived files.") }
                    }
                    let copyExtension = first.pathExtension
                    let hasExtension = plan.kind == .copy ? !copyExtension.isEmpty : !ext.isEmpty
                    let defaultStem = job.count > 1 ? (plan.kind == .archive ? "Archive" : plan.kind == .pdfMerge ? "Merged" : "Images")
                        : (hasExtension ? first.deletingPathExtension() : first).lastPathComponent
                    let prefix = options.renamePrefix ?? ""
                    let copyOutputExtension = copyExtension.isEmpty ? "" : ConversionFiles.safeStem(copyExtension, maxBytes: 55)
                    let stem = ConversionFiles.safeStem(prefix + defaultStem)
                    let preferred = options.outputFolder ?? first.deletingLastPathComponent()
                    var target = preferred
                    var staging: URL?
                    defer { if let staging { try? FileManager.default.removeItem(at: staging) } }
                    let sourceFolder = first.deletingLastPathComponent()
                    var didFallBack = false
                    for (productIndex, product) in products.enumerated() {
                        func publish() throws -> URL {
                            if staging == nil { staging = try ConversionFiles.workspace(in: target) }
                            // Use the same resolved parent as the staging directory.
                            return try ConversionFiles.publish(product.file, stem: stem + product.suffix, ext: plan.kind == .copy ? copyOutputExtension : plan.format,
                                                               parent: staging!.deletingLastPathComponent(), staging: staging!, cancellation: cancellation, allowEmpty: plan.kind == .copy)
                        }
                        do {
                            report.outputs.append(try publish())
                        } catch let error as NSError where !didFallBack && options.outputFolder != nil && preferred.standardizedFileURL != sourceFolder.standardizedFileURL && error.domain == NSPOSIXErrorDomain {
                            try cancellation.check()
                            if let staging { try? FileManager.default.removeItem(at: staging) }
                            staging = nil
                            target = sourceFolder
                            didFallBack = true
                            do {
                                report.outputs.append(try publish())
                                warn("Could not save in \(preferred.path). Saved affected outputs beside the source in \(sourceFolder.path).")
                            } catch is CancellationError {
                                throw CancellationError()
                            } catch {
                                throw ConversionFailure("Could not save in \(preferred.path) or beside the source in \(sourceFolder.path): \(error.localizedDescription)")
                            }
                        }
                        progress((Double(index) + 0.85 + 0.15 * Double(productIndex + 1) / Double(products.count)) / total)
                    }
                }
            } catch is CancellationError {
                report.wasCancelled = true
                return report
            } catch {
                if cancellation.isCancelled {
                    report.wasCancelled = true
                    return report
                }
                report.errors.append("\(label): \(error.localizedDescription)")
                progress(Double(index + 1) / total)
            }
        }
        return report
    }
}
