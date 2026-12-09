// Standalone smoke tests (do not add to the app target):
// swiftc -swift-version 6 Core/*.swift Engines/*.swift Tests/ConversionTests.swift -o /tmp/conversion-tests && /tmp/conversion-tests
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import os

@main
struct ConversionTests {
    static func main() async {
        do {
            try await runSmokeTests()
        } catch {
            FileHandle.standardError.write(Data("Conversion smoke tests failed: \(error)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func runSmokeTests() async throws {
        let root = try ConversionFiles.workspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let photo = root.appendingPathComponent("photo.png")
        let context = CGContext(data: nil, width: 80, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let writer = CGImageDestinationCreateWithURL(photo as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(writer))

        let collision = root.appendingPathComponent("photo.jpg")
        let original = Data("original".utf8)
        try original.write(to: collision)
        let jpg = try await run("image.jpg", [photo], .init(maxDimension: 20, stripMetadata: true))
        precondition(jpg.outputs[0].lastPathComponent == "photo (2).jpg")
        let collisionBytes = try Data(contentsOf: collision)
        precondition(collisionBytes == original)
        let resizedSource = CGImageSourceCreateWithURL(jpg.outputs[0] as CFURL, nil)!
        let resized = CGImageSourceCreateImageAtIndex(resizedSource, 0, nil)!
        precondition(resized.width == 20 && resized.height == 10)

        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let missing = root.appendingPathComponent("missing.png")
        let selected = ConversionEngine.inspectSelection([photo, jpg.outputs[0], folder, missing, photo], missingDropItems: 1)
        precondition(selected.files == [photo, jpg.outputs[0]] && selected.omittedCount == 4 && selected.hasFormatConversion)
        let mixedImages = try await run("image.png", selected.files)
        precondition(mixedImages.outputs.count == 2)
        let rejected = ConversionEngine.inspectSelection([folder, missing])
        precondition(rejected.files.isEmpty && rejected.actions.isEmpty && rejected.omittedCount == 2)

        let corrupt = root.appendingPathComponent("corrupt.png")
        try Data("Invalid image data".utf8).write(to: corrupt)
        let candidates = ConversionEngine.inspectSelection([photo, corrupt])
        let imageAction = candidates.actions.first { $0.id == "image.jpg" }!
        let unfinished = await ConversionEngine.run(imageAction, urls: candidates.files, options: .init()) { _ in }
        precondition(unfinished.outputs.count == 1 && unfinished.errors.first?.contains("corrupt.png") == true)

        let pref = root.appendingPathComponent("missing", isDirectory: true)
        let fallback = try await run("image.png", [photo], .init(outputFolder: pref, renamePrefix: "../"))
        let fallbackParent = fallback.outputs[0].deletingLastPathComponent()
        precondition(!fallback.warnings.isEmpty && fallbackParent.path == root.path)
        let copied = try await run("copy.png", [photo], .init(renamePrefix: "Copy "))
        precondition(copied.outputs[0].lastPathComponent == "Copy photo.png")
        let copyBytes = try Data(contentsOf: copied.outputs[0])
        precondition(copyBytes == (try? Data(contentsOf: photo)))

        let blocked = root.appendingPathComponent("blocked", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: blocked, withIntermediateDirectories: false)
        let blockedImage = blocked.appendingPathComponent("input.png")
        try fm.copyItem(at: photo, to: blockedImage)
        try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: blocked.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: blocked.path) }
        if !fm.isWritableFile(atPath: blocked.path) {
            let action = ConversionEngine.actions(for: [blockedImage]).first { $0.id == "image.jpg" }!
            let unsaved = await ConversionEngine.run(action, urls: [blockedImage], options: .init(outputFolder: pref)) { _ in }
            precondition(unsaved.outputs.isEmpty && unsaved.errors.count == 1 && unsaved.warnings.isEmpty)
        }

        async let firstCopy = run("copy.png", [photo], .init(renamePrefix: "Concurrent "))
        async let secondCopy = run("copy.png", [photo], .init(renamePrefix: "Concurrent "))
        let names = try await [firstCopy.outputs[0].lastPathComponent, secondCopy.outputs[0].lastPathComponent]
        precondition(Set(names) == ["Concurrent photo.png", "Concurrent photo (2).png"])

        let combined = try await run("imagesPDF.pdf", [photo, photo])
        precondition(PDFDocument(url: combined.outputs[0])?.pageCount == 2)
        let mixedKinds = ConversionEngine.inspectSelection([photo, combined.outputs[0]])
        precondition(!mixedKinds.hasFormatConversion && mixedKinds.actions.contains { $0.id == "copy." })
        let mixedCopies = try await run("copy.", mixedKinds.files, .init(renamePrefix: "Mixed "))
        precondition(Set(mixedCopies.outputs.map(\.pathExtension)) == ["png", "pdf"])
        let split = try await run("pdfSplit.pdf", combined.outputs)
        precondition(split.outputs.count == 2 && split.outputs.allSatisfy { PDFDocument(url: $0)?.pageCount == 1 })
        let merged = try await run("pdfMerge.pdf", split.outputs)
        precondition(PDFDocument(url: merged.outputs[0])?.pageCount == 2)
        let pages = try await run("pdfRender.png", merged.outputs)
        precondition(pages.outputs.count == 2)
        let text = try await run("pdfText.txt", merged.outputs)
        precondition(text.outputs.count == 1 && !text.warnings.isEmpty)

        let special = root.appendingPathComponent("@test file.txt")
        try original.write(to: special)
        for format in ["zip", "tar.gz"] where ConversionTool.tar != nil {
            let archive = try await run("archive.\(format)", [photo, special, special])
            let listing = Process()
            listing.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            listing.arguments = ["-tf", archive.outputs[0].path]
            let pipe = Pipe()
            listing.standardOutput = pipe
            try listing.run()
            let actual = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            listing.waitUntilExit()
            precondition(listing.terminationStatus == 0 && actual.contains("photo.png") && actual.contains("test file (2).txt"), actual)
        }

        let requireRuntime = ProcessInfo.processInfo.arguments.contains("--require-bundled-runtime")
        if requireRuntime {
            guard ConversionTool.ffmpeg != nil && ConversionTool.office != nil else {
                throw ConversionFailure("The bundled runtime is incomplete.")
            }
        }
        if let tool = ConversionTool.ffmpeg {
            let webp = try await run("image.webp", [photo], .init(maxDimension: 20, stripMetadata: true))
            guard let webpSource = CGImageSourceCreateWithURL(webp.outputs[0] as CFURL, nil),
                  let webpImage = CGImageSourceCreateImageAtIndex(webpSource, 0, nil),
                  webpImage.width == 20, webpImage.height == 10 else {
                throw ConversionFailure("Unexpected WebP output.")
            }
            let jxl = try await run("image.jxl", [photo])
            if NativeConversion.canDecode("jxl") {
                let png = try await run("image.png", jxl.outputs)
                guard let decoded = CGImageSourceCreateWithURL(png.outputs[0] as CFURL, nil),
                      CGImageSourceCreateImageAtIndex(decoded, 0, nil)?.width == 80 else {
                    throw ConversionFailure("Unexpected JPEG XL round-trip output.")
                }
            }
            let wave = root.appendingPathComponent("sample.wav")
            var data = Data([0x52,0x49,0x46,0x46,0x64,0,0,0,0x57,0x41,0x56,0x45,0x66,0x6d,0x74,0x20,16,0,0,0,
                             1,0,1,0,0x40,0x1f,0,0,0x80,0x3e,0,0,2,0,16,0,0x64,0x61,0x74,0x61,64,0,0,0])
            data.append(Data(repeating: 0, count: 64))
            try data.write(to: wave)
            for format in ["mp3", "m4a", "flac", "opus"] { _ = try await run("media.\(format)", [wave]) }
            let video = root.appendingPathComponent("silent.mov")
            try tool.run(["-loglevel", "error", "-f", "lavfi", "-i", "color=size=80x40:rate=10:duration=0.2",
                          "-c:v", "h264_videotoolbox", "-allow_sw", "1", video.path], in: root, cancellation: ConversionCancellation())
            for format in ["mp4", "webm", "mkv"] {
                let resized = try await run("media.\(format)", [video], .init(maxDimension: 20, stripMetadata: true))
                try tool.run(["-loglevel", "error", "-i", resized.outputs[0].path, "-frames:v", "1",
                              "-f", "null", "-"], in: root, cancellation: ConversionCancellation())
                if format == "mp4" {
                    let tracks = try await AVURLAsset(url: resized.outputs[0]).loadTracks(withMediaType: .video)
                    let size = try await tracks.first?.load(.naturalSize)
                    guard size == CGSize(width: 20, height: 10) else {
                        throw ConversionFailure("Unexpected MP4 dimensions.")
                    }
                }
            }
        }
        if ConversionTool.office != nil {
            let note = root.appendingPathComponent("document.rtf")
            try Data(#"{\rtf1\ansi Cuttle office smoke test}"#.utf8).write(to: note)
            let docx = try await run("office.docx", [note])
            let pdf = try await run("office.pdf", docx.outputs)
            guard PDFDocument(url: pdf.outputs[0])?.string?.contains("Cuttle office smoke test") == true else {
                throw ConversionFailure("Office export lost the text.")
            }
        }
        let cancelAction = ConversionEngine.actions(for: [photo]).first { $0.id == "image.jpg" }!
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await ConversionEngine.run(cancelAction, urls: [photo], options: .init()) { _ in }
        }
        let cancelledReport = await cancelled.value
        precondition(cancelledReport.wasCancelled && !cancelledReport.succeeded && cancelledReport.outputs.isEmpty)
        print("Conversion smoke tests passed.")
    }

    static func run(_ id: String, _ inputs: [URL], _ options: ConversionOptions = .init()) async throws -> ConversionReport {
        guard let action = ConversionEngine.actions(for: inputs).first(where: { $0.id == id }) else { throw ConversionFailure("Missing \(id)") }
        let last = OSAllocatedUnfairLock(initialState: -1.0)
        let report = await ConversionEngine.run(action, urls: inputs, options: options) { value in
            last.withLock { previous in
                precondition(value >= previous && (0...1).contains(value))
                previous = value
            }
        }
        guard report.errors.isEmpty, !report.outputs.isEmpty else { throw ConversionFailure("\(id): \(report.errors)") }
        precondition(last.withLock { $0 == 1 })
        return report
    }
}
