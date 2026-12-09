import Foundation

struct ConversionSelection: Equatable, Sendable {
    struct Issue: Equatable, Sendable {
        let name: String
        let reason: String
    }

    let files: [URL]
    let actions: [ConversionAction]
    let issues: [Issue]
    let missingDropItems: Int
    let hasFormatConversion: Bool

    var omittedCount: Int { issues.count + missingDropItems }
}

public struct ConversionAction: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let outputExtension: String
    public let detail: String

    public init(id: String, title: String, outputExtension: String, detail: String) {
        self.id = id
        self.title = title
        self.outputExtension = outputExtension
        self.detail = detail
    }
}

public struct ConversionOptions: Sendable {
    public var quality: Double
    public var maxDimension: Int?
    public var stripMetadata: Bool
    public var outputFolder: URL?
    public var renamePrefix: String?

    public init(quality: Double = 1.0, maxDimension: Int? = nil, stripMetadata: Bool = false,
                outputFolder: URL? = nil, renamePrefix: String? = nil) {
        self.quality = quality
        self.maxDimension = maxDimension
        self.stripMetadata = stripMetadata
        self.outputFolder = outputFolder
        self.renamePrefix = renamePrefix
    }
}

public struct ConversionReport: Equatable, Sendable {
    public var outputs: [URL]
    public var warnings: [String]
    public var errors: [String]
    public var wasCancelled: Bool
    public var succeeded: Bool { !wasCancelled && errors.isEmpty && !outputs.isEmpty }

    public init(outputs: [URL] = [], warnings: [String] = [], errors: [String] = [], wasCancelled: Bool = false) {
        self.outputs = outputs
        self.warnings = warnings
        self.errors = errors
        self.wasCancelled = wasCancelled
    }
}
