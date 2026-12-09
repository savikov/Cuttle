import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit

struct ConversionProduct {
    let file: URL
    let suffix: String
    init(_ file: URL, suffix: String = "") { self.file = file; self.suffix = suffix }
}

enum NativeConversion {
    static let imageTypes = [
        "jpg": "public.jpeg", "png": "public.png", "heic": "public.heic", "avif": "public.avif",
        "tiff": "public.tiff", "gif": "com.compuserve.gif", "bmp": "com.microsoft.bmp"
    ]
    static let imageOutputs = ["jpg", "png", "heic", "avif", "tiff", "gif", "bmp"]
    static let imageInputs: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "heics", "avif", "gif", "tiff", "tif",
                                          "bmp", "webp", "jp2", "jxl", "ico", "icns", "psd", "tga", "dng"]
    static let encoders = Set(CGImageDestinationCopyTypeIdentifiers() as! [String])
    static let decoders = Set(CGImageSourceCopyTypeIdentifiers() as! [String])

    static func canDecode(_ ext: String) -> Bool {
        let aliases = ["jpeg": "jpg", "tif": "tiff"]
        let extra = ["heif": "public.heif", "heics": "public.heics", "webp": "org.webmproject.webp",
                     "jp2": "public.jpeg-2000", "jxl": "public.jpeg-xl", "ico": "com.microsoft.ico", "icns": "com.apple.icns",
                     "psd": "com.adobe.photoshop-image", "tga": "com.truevision.tga-image", "dng": "com.adobe.raw-image"]
        guard let type = imageTypes[aliases[ext] ?? ext] ?? extra[ext] else { return false }
        return decoders.contains(type)
    }

    static func canEncode(_ ext: String) -> Bool { imageTypes[ext].map { encoders.contains($0) } ?? false }

    private static func imageSource(_ input: URL, maxDimension: Int?) throws -> (CGImage, [String: Any], Int) {
        let noCache = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(input as CFURL, noCache),
              let type = CGImageSourceGetType(source) as String?, type != "com.adobe.pdf",
              CGImageSourceGetCount(source) > 0 else { throw ConversionFailure("Could not read the image.") }
        let count = CGImageSourceGetCount(source)
        let primary = CGImageSourceGetPrimaryImageIndex(source)
        let index = (0..<count).contains(primary) ? primary : 0
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] ?? [:]
        guard let width = (props[kCGImagePropertyPixelWidth as String] as? NSNumber)?.doubleValue,
              let height = (props[kCGImagePropertyPixelHeight as String] as? NSNumber)?.doubleValue,
              width.isFinite, height.isFinite, width >= 1, height >= 1,
              width <= 65_536, height <= 65_536, width * height <= 100_000_000 else {
            throw ConversionFailure("Image dimensions are missing or exceed the 100-megapixel safety limit.")
        }
        let size = min(Int(max(width, height)), maxDimension ?? Int.max)
        let settings: [CFString: Any] = [kCGImageSourceThumbnailMaxPixelSize: size,
                                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, settings as CFDictionary) else {
            throw ConversionFailure("Could not decode image pixels.")
        }
        return (image, props, count)
    }

    private static func rgbContext(width: Int, height: Int, opaque: Bool) throws -> CGContext {
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue) else {
            throw ConversionFailure("Could not allocate an image buffer.")
        }
        if opaque {
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return context
    }

    private static func encode(_ image: CGImage, metadata: [String: Any], to output: URL,
                               options: ConversionOptions) throws {
        let ext = output.pathExtension
        guard let type = imageTypes[ext], let sink = CGImageDestinationCreateWithURL(output as CFURL, type as CFString, 1, nil) else {
            throw ConversionFailure("ImageIO cannot write .\(ext) on this Mac.")
        }
        var props: [CFString: Any] = [kCGImagePropertyOrientation: 1, kCGImageDestinationLossyCompressionQuality: options.quality]
        if !options.stripMetadata {
            for key in [kCGImagePropertyExifDictionary, kCGImagePropertyExifAuxDictionary, kCGImagePropertyGPSDictionary,
                        kCGImagePropertyIPTCDictionary, kCGImagePropertyTIFFDictionary] {
                guard var value = metadata[key as String] as? [String: Any] else { continue }
                if key == kCGImagePropertyTIFFDictionary {
                    for tag in ["Orientation", "ImageWidth", "ImageLength", "PhotometricInterpretation", "Compression"] { value.removeValue(forKey: tag) }
                }
                if key == kCGImagePropertyExifDictionary {
                    for tag in ["PixelXDimension", "PixelYDimension", "MakerNote", "UserComment"] { value.removeValue(forKey: tag) }
                }
                props[key] = value
            }
        }
        var pixels = image
        if ext == "jpg" || ext == "bmp" {
            let context = try rgbContext(width: image.width, height: image.height, opaque: true)
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let rendered = context.makeImage() else { throw ConversionFailure("Could not flatten image transparency.") }
            pixels = rendered
        }
        CGImageDestinationAddImage(sink, pixels, props as CFDictionary)
        guard CGImageDestinationFinalize(sink) else { throw ConversionFailure("ImageIO could not finish writing .\(ext).") }
    }

    static func image(_ input: URL, output: URL, options: ConversionOptions,
                      cancellation: ConversionCancellation) throws -> [String] {
        let (image, props, count) = try imageSource(input, maxDimension: options.maxDimension)
        try cancellation.check()
        try encode(image, metadata: props, to: output, options: options)
        return count > 1 ? ["Only the primary image was converted; animation and additional images were not preserved."] : []
    }

    static func imagesToPDF(_ inputs: [URL], output: URL, options: ConversionOptions,
                            cancellation: ConversionCancellation, tick: (Double) -> Void) throws -> [String] {
        guard let context = CGContext(output as CFURL, mediaBox: nil, nil) else {
            throw ConversionFailure("Could not create a PDF.")
        }
        defer { context.closePDF() }
        var warnings: [String] = []
        for (index, input) in inputs.enumerated() {
            try cancellation.check()
            try autoreleasepool {
                let (image, _, count) = try imageSource(input, maxDimension: options.maxDimension)
                if count > 1 { warnings.append("\(input.lastPathComponent): only the primary image was included.") }
                let scale = min(1, 14_400 / Double(max(image.width, image.height)))
                var box = CGRect(x: 0, y: 0, width: Double(image.width) * scale, height: Double(image.height) * scale)
                let data = withUnsafeBytes(of: &box) { Data($0) }
                context.beginPDFPage([kCGPDFContextMediaBox: data] as CFDictionary)
                context.draw(image, in: box)
                context.endPDFPage()
            }
            tick(Double(index + 1) / Double(inputs.count))
        }
        return warnings
    }

    private static func document(_ input: URL) throws -> PDFDocument {
        guard let pdf = PDFDocument(url: input), !pdf.isLocked, pdf.pageCount > 0 else {
            throw ConversionFailure("Could not open the PDF. It may be empty, damaged, or password-protected.")
        }
        return pdf
    }

    static func pdf(_ input: URL, mode: String, ext: String, workspace: URL, options: ConversionOptions,
                    cancellation: ConversionCancellation, tick: (Double) -> Void) throws -> (products: [ConversionProduct], warnings: [String]) {
        let pdf = try document(input)
        if mode == "text", !pdf.allowsCopying { throw ConversionFailure("This PDF does not allow text extraction.") }
        let file = workspace.appendingPathComponent("result.\(ext)")
        var textPages: [String] = []
        var products: [ConversionProduct] = []
        for i in 0..<pdf.pageCount {
            try cancellation.check()
            try autoreleasepool {
                guard let page = pdf.page(at: i) else { throw ConversionFailure("Cannot read PDF page \(i + 1).") }
                let suffix = " - page \(String(format: "%03d", i + 1))"
                let output = workspace.appendingPathComponent("page-\(i + 1).\(ext)")
                switch mode {
                case "text": textPages.append(page.string ?? "")
                case "split":
                    let result = PDFDocument()
                    result.insert(page, at: 0)
                    guard result.write(to: output) else { throw ConversionFailure("Could not save PDF page \(i + 1).") }
                    products.append(ConversionProduct(output, suffix: suffix))
                case "render":
                    guard let pdfPage = page.pageRef else { throw ConversionFailure("Cannot render PDF page \(i + 1).") }
                    let box = page.bounds(for: .cropBox)
                    let longest = max(box.width, box.height)
                    guard longest.isFinite, box.width > 0, box.height > 0 else { throw ConversionFailure("Invalid PDF page size.") }
                    let scale = min(2, Double(min(options.maxDimension ?? 4096, 8192)) / longest)
                    let width = max(1, Int(ceil(box.width * scale)))
                    let height = max(1, Int(ceil(box.height * scale)))
                    let context = try rgbContext(width: width, height: height, opaque: true)
                    let rect = CGRect(x: 0, y: 0, width: width, height: height)
                    context.concatenate(pdfPage.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
                    context.drawPDFPage(pdfPage)
                    guard let image = context.makeImage() else { throw ConversionFailure("Could not render PDF page \(i + 1).") }
                    try encode(image, metadata: [:], to: output, options: options)
                    products.append(ConversionProduct(output, suffix: suffix))
                default: throw ConversionFailure("Unsupported PDF operation.")
                }
            }
            tick(Double(i + 1) / Double(pdf.pageCount))
        }
        if mode == "text" {
            let hasText = textPages.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            try (hasText ? textPages.joined(separator: "\n\u{000C}\n") : "").write(to: file, atomically: false, encoding: .utf8)
            products.append(ConversionProduct(file))
            return (products, hasText ? [] : ["No selectable text found. Scanned pages require OCR."])
        }
        return (products, [])
    }

    static func mergePDFs(_ inputs: [URL], output: URL, cancellation: ConversionCancellation,
                          tick: (Double) -> Void) throws {
        let merged = PDFDocument()
        let docs = try inputs.map { try cancellation.check(); return try document($0) }
        for (index, pdf) in docs.enumerated() {
            for pageIndex in 0..<pdf.pageCount {
                try cancellation.check()
                guard let page = pdf.page(at: pageIndex) else { throw ConversionFailure("Cannot read PDF page \(pageIndex + 1).") }
                merged.insert(page, at: merged.pageCount)
            }
            tick(Double(index + 1) / Double(inputs.count))
        }
        try cancellation.check()
        guard merged.write(to: output) else { throw ConversionFailure("Could not write merged PDF.") }
    }
}
