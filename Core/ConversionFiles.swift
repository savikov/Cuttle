import Darwin
import Foundation
import os

struct ConversionFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

final class ConversionCancellation: Sendable {
    private let flag = OSAllocatedUnfairLock(initialState: false)
    var isCancelled: Bool { flag.withLock { $0 } }
    func cancel() { flag.withLock { $0 = true } }
    func check() throws { if isCancelled { throw CancellationError() } }
}

enum ConversionFiles {
    static func workspace(in parent: URL = FileManager.default.temporaryDirectory) throws -> URL {
        guard isLocal(parent) else { throw posixError(EINVAL) }
        guard let resolved = realpath(parent.path, nil) else { throw posixError() }
        defer { free(resolved) }
        let canonicalParent = URL(fileURLWithPath: String(cString: resolved), isDirectory: true)
        let pattern = canonicalParent.appendingPathComponent(".conversion-XXXXXX").path
        var buffer = Array(pattern.utf8CString)
        let path = try buffer.withUnsafeMutableBufferPointer { ptr in
            guard let result = mkdtemp(ptr.baseAddress!) else { throw posixError() }
            return String(cString: UnsafePointer(result))
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func isLocal(_ url: URL) -> Bool {
        url.isFileURL && (url.host == nil || url.host == "" || url.host == "localhost")
    }

    static func regularInput(_ url: URL) throws -> URL {
        guard isLocal(url) else {
            throw ConversionFailure("Only local files are supported.")
        }
        let resolved = url.resolvingSymlinksInPath()
        guard try resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw ConversionFailure("Expected a regular file.")
        }
        return resolved
    }

    static func inputIssue(for url: URL) -> String? {
        guard isLocal(url) else { return "Save a local copy before adding this file." }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = url.resolvingSymlinksInPath()
        do {
            let values = try file.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isReadableKey,
                                                           .ubiquitousItemDownloadingStatusKey])
            if values.ubiquitousItemDownloadingStatus == .notDownloaded {
                return "Download this file from iCloud first."
            }
            if values.isDirectory == true { return "Choose files inside this folder." }
            guard values.isRegularFile == true else { return "This item is not a regular file." }
            if values.isReadable == false { return "You don’t have permission to read this file." }
            return nil
        } catch let error as NSError {
            if error.domain == NSCocoaErrorDomain {
                if error.code == NSFileNoSuchFileError || error.code == NSFileReadNoSuchFileError {
                    return "This file is missing or has moved."
                }
                if error.code == NSFileReadNoPermissionError {
                    return "You don’t have permission to read this file."
                }
            }
            return "Cuttle couldn’t read this file."
        }
    }

    static func stageInput(_ url: URL, named name: String, in workspace: URL) throws -> URL {
        let destination = workspace.appendingPathComponent(name)
        // Clone where available, otherwise copy. Open without following a final symlink and
        // recheck the descriptor so a swapped path cannot turn a copy into a directory walk.
        let source = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard source != -1 else { throw posixError() }
        defer { close(source) }
        var info = stat()
        guard fstat(source, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            throw ConversionFailure("Expected a regular file.")
        }
        if fclonefileat(source, AT_FDCWD, destination.path, UInt32(CLONE_NOOWNERCOPY)) == 0 { return destination }
        let target = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, S_IRUSR | S_IWUSR)
        guard target != -1 else { throw posixError() }
        defer { close(target) }
        if fcopyfile(source, target, nil, copyfile_flags_t(COPYFILE_DATA)) != 0 { throw posixError() }
        return destination
    }

    static func safeStem(_ name: String, maxBytes: Int = 165) -> String {
        let filtered = name.unicodeScalars.map { scalar -> String in
            CharacterSet.controlCharacters.contains(scalar) || "/\\:".unicodeScalars.contains(scalar)
                ? "_" : String(scalar)
        }.joined()
        let trimmed = filtered.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        var prefix = ""
        var byteCount = 0
        for scalar in trimmed.unicodeScalars {
            let bytes = String(scalar).utf8.count
            if byteCount + bytes > maxBytes { break }
            byteCount += bytes
            prefix.unicodeScalars.append(scalar)
        }
        return prefix.isEmpty ? "Converted" : prefix
    }

    static func extensionOf(_ url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        return !ext.isEmpty && ext.count <= 12 && ext.utf8.allSatisfy {
            (97...122).contains($0) || (48...57).contains($0)
        } ? ext : ""
    }

    static func publish(_ converted: URL, stem: String, ext: String, parent: URL, staging: URL,
                        cancellation: ConversionCancellation, allowEmpty: Bool = false) throws -> URL {
        try cancellation.check()
        let item = try converted.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard item.isRegularFile == true, item.isSymbolicLink != true,
              allowEmpty || (item.fileSize ?? 0) > 0 || ext == "txt" else {
            throw ConversionFailure("The converter did not produce a valid output file.")
        }
        let pending = try stageInput(converted, named: UUID().uuidString, in: staging)
        defer { try? FileManager.default.removeItem(at: pending) }
        for index in 1...10_000 {
            try cancellation.check()
            let name = stem + (index == 1 ? "" : " (\(index))") + (ext.isEmpty ? "" : ".\(ext)")
            let destination = parent.appendingPathComponent(name)
            if renamex_np(pending.path, destination.path, UInt32(RENAME_EXCL)) == 0 { return destination }
            let code = errno
            guard code == EEXIST else { throw posixError(code) }
        }
        throw ConversionFailure("Could not find an unused output name.")
    }

    static func posixError(_ code: Int32 = errno) -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(code))
    }
}
