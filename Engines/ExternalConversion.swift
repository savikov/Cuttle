import Darwin
import Foundation

struct ConversionTool: Sendable {
    let url: URL
    let installation: URL?

    static let ffmpeg = bundledTool("ffmpeg")
    static let office: Self? = {
        #if arch(arm64)
        let name = "OfficeEngine-arm64.app"
        #else
        let name = "OfficeEngine-x86_64.app"
        #endif
        return bundledTool("\(name)/Contents/MacOS/soffice", installation: name)
    }()
    static let tar = executable(URL(fileURLWithPath: "/usr/bin/tar"), installation: nil)

    private static let helpers = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers", isDirectory: true)

    private static func bundledTool(_ relativePath: String, installation: String? = nil) -> Self? {
        let directory = helpers.resolvingSymlinksInPath()
        let url = directory.appendingPathComponent(relativePath).resolvingSymlinksInPath()
        guard url.path.hasPrefix(directory.path + "/") else { return nil }
        let install = installation.map { directory.appendingPathComponent($0).resolvingSymlinksInPath() }
        if let install, !url.path.hasPrefix(install.path + "/") { return nil }
        return executable(url, installation: install)
    }

    private static func executable(_ url: URL, installation: URL?) -> Self? {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: "/usr/bin/sandbox-exec"), fm.isExecutableFile(atPath: url.path),
              (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return Self(url: url, installation: installation)
    }

    /// External decoders only see the staged input, the tool install and system dependencies.
    /// Fail closed if the OS cannot start the sandbox; never rerun unsandboxed.
    func run(_ arguments: [String], in workspace: URL, cancellation: ConversionCancellation) throws {
        try cancellation.check()
        let fm = FileManager.default
        let home = workspace.appendingPathComponent("home", isDirectory: true)
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        let profile = """
        (version 1)
        (allow default)
        (deny network*)
        (deny file-write*)
        (deny file-read-data)
        (allow file-read-data (require-all (literal "/") (vnode-type DIRECTORY))
            (subpath "/System") (subpath "/usr/lib")
            (subpath "/usr/share") (subpath "/Library/Fonts") (subpath "/Library/Apple")
            (literal "/dev/null") (literal "/dev/urandom") (literal "/dev/random")
            (literal (param "TOOL")) (subpath (param "INSTALL")))
        (allow file-read-data file-write* (subpath (param "WORK")))
        """
        // LibreOffice uses a Unix socket to manage its profile even in headless mode.
        let localOfficeIPC = """
        (allow network-bind network-inbound (local unix-socket (subpath (param "WORK"))))
        (allow network-outbound (remote unix-socket (subpath (param "WORK"))))
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        process.arguments = ["-D", "WORK=\(workspace.path)", "-D", "TOOL=\(url.path)",
                             "-D", "INSTALL=\(installation?.path ?? workspace.path)", "-p",
                             installation == nil ? profile : profile + "\n" + localOfficeIPC, url.path] + arguments
        process.currentDirectoryURL = workspace
        process.environment = ["PATH": "/usr/bin:/bin", "HOME": home.path, "TMPDIR": workspace.path,
                               "LC_ALL": "C", "XDG_CONFIG_HOME": home.path, "XDG_CACHE_HOME": home.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardError = pipe
        let reader = pipe.fileHandleForReading
        guard fcntl(reader.fileDescriptor, F_SETFL, O_NONBLOCK) != -1 else { throw ConversionFiles.posixError() }
        try process.run()
        try? pipe.fileHandleForWriting.close()
        defer { try? reader.close() }
        var diagnostics = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        func drain() {
            for _ in 0..<16 {
                let count = buffer.withUnsafeMutableBytes { Darwin.read(reader.fileDescriptor, $0.baseAddress, $0.count) }
                guard count > 0 else { return }
                if diagnostics.count + count > 16_384 {
                    diagnostics.removeFirst(diagnostics.count + count - 16_384)
                }
                diagnostics.append(contentsOf: buffer.prefix(count))
            }
        }
        var terminateAt: ContinuousClock.Instant?
        let timeout = ContinuousClock.now + .seconds(30 * 60)
        while process.isRunning {
            drain()
            let now = ContinuousClock.now
            if let terminateAt, now >= terminateAt {
                if process.isRunning { _ = kill(process.processIdentifier, SIGKILL) }
            } else if terminateAt == nil, cancellation.isCancelled || now >= timeout {
                if process.isRunning { process.terminate() }
                terminateAt = now + .seconds(1)
            }
            Thread.sleep(forTimeInterval: 0.025)
        }
        process.waitUntilExit()
        drain()
        try cancellation.check()
        if terminateAt != nil { throw ConversionFailure("\(url.lastPathComponent) timed out.") }
        guard process.terminationStatus == 0 else {
            let text = String(decoding: diagnostics, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            let message = text.isEmpty ? "exit status \(process.terminationStatus)" : String(text.suffix(1000))
            throw ConversionFailure("\(url.lastPathComponent): \(message)")
        }
    }
}

enum ExternalConversion {
    static let mediaDemuxers = [
        "mp4": "mov", "mov": "mov", "m4v": "mov", "m4a": "mov", "3gp": "mov",
        "mkv": "matroska", "webm": "matroska", "avi": "avi", "wmv": "asf", "wma": "asf",
        "flv": "flv", "mpg": "mpeg", "mpeg": "mpeg", "mts": "mpegts", "m2ts": "mpegts", "ts": "mpegts",
        "mp3": "mp3", "mp2": "mp3", "wav": "wav", "flac": "flac", "aac": "aac",
        "ogg": "ogg", "oga": "ogg", "opus": "ogg", "aiff": "aiff", "aif": "aiff", "caf": "caf",
        "ac3": "ac3", "amr": "amr"
    ]
    static let videoInputs: Set<String> = ["mp4", "mov", "m4v", "3gp", "mkv", "webm", "avi", "wmv", "flv", "mpg", "mpeg", "mts", "m2ts", "ts"]
    static let videoOutputs = ["mp4", "mov", "webm", "mkv"]
    static let audioOutputs = ["mp3", "m4a", "wav", "flac", "opus"]
    static let officeFamilies = [
        ["docx", "odt", "doc", "rtf"], ["xlsx", "ods", "xls"], ["pptx", "odp", "ppt"]
    ]
    private static let stillDemuxers = [
        "webp": "webp_pipe", "qoi": "qoi_pipe", "tga": "image2", "ico": "ico", "psd": "psd_pipe"
    ]

    static func canDecodeImage(_ ext: String) -> Bool {
        ConversionTool.ffmpeg != nil && stillDemuxers[ext] != nil
    }

    static var imageOutputs: [String] {
        ConversionTool.ffmpeg == nil ? [] : ["webp", "jxl"]
    }

    static func media(_ input: URL, ext: String, output: URL, options: ConversionOptions,
                      workspace: URL, cancellation: ConversionCancellation) throws {
        guard let tool = ConversionTool.ffmpeg, let demuxer = mediaDemuxers[ext] else { throw ConversionFailure("FFmpeg is unavailable.") }
        let staged = try ConversionFiles.stageInput(input, named: "input.\(ext)", in: workspace)
        let format = output.pathExtension
        var args = ["-hide_banner", "-loglevel", "error", "-nostdin", "-n", "-protocol_whitelist", "file,pipe", "-f", demuxer]
        if demuxer == "mov" { args += ["-enable_drefs", "0"] }
        args += ["-i", staged.path, "-sn", "-dn"]
        if options.stripMetadata { args += ["-map_metadata", "-1", "-map_metadata:s", "-1", "-map_chapters", "-1"] }
        let quality = options.quality
        let bitrate = "\(Int(64 + quality * 192))k"
        if videoOutputs.contains(format) {
            args += ["-map", "0:V:0", "-map", "0:a:0?"]
            func even(_ variable: String) -> String {
                guard let bound = options.maxDimension else { return "max(2,trunc(\(variable)/2)*2)" }
                return "max(2,trunc(\(variable)*min(1,\(bound)/max(iw,ih))/2)*2)"
            }
            args += ["-vf", "scale=w='\(even("iw"))':h='\(even("ih"))'", "-pix_fmt", "yuv420p"]
            if format == "webm" {
                args += ["-c:v", "libvpx-vp9", "-crf", "\(Int(54 - quality * 38))", "-b:v", "0", "-c:a", "libopus", "-b:a", bitrate]
            } else {
                args += ["-c:v", "h264_videotoolbox", "-allow_sw", "1",
                         "-b:v", "\(Int(1000 + quality * 9000))k", "-c:a", "aac", "-b:a", bitrate]
                if format != "mkv" { args += ["-movflags", "+faststart"] }
            }
        } else {
            let codecs = ["mp3": "libmp3lame", "m4a": "aac", "wav": "pcm_s16le", "flac": "flac", "opus": "libopus"]
            guard let codec = codecs[format] else { throw ConversionFailure("Unknown audio output.") }
            args += ["-vn", "-map", "0:a:0", "-c:a", codec]
            if ["mp3", "m4a", "opus"].contains(format) { args += ["-b:a", bitrate, "-ac", "2"] }
        }
        try tool.run(args + [output.path], in: workspace, cancellation: cancellation)
    }

    static func office(_ input: URL, ext: String, output: URL, workspace: URL,
                       cancellation: ConversionCancellation) throws {
        guard let tool = ConversionTool.office else { throw ConversionFailure("LibreOffice is unavailable.") }
        let staged = try ConversionFiles.stageInput(input, named: "input.\(ext)", in: workspace)
        let profile = workspace.appendingPathComponent("office", isDirectory: true)
        let user = profile.appendingPathComponent("user", isDirectory: true)
        try FileManager.default.createDirectory(at: user, withIntermediateDirectories: true)
        let settings = """
        <?xml version="1.0" encoding="UTF-8"?>
        <oor:items xmlns:oor="http://openoffice.org/2001/registry">
        <item oor:path="/org.openoffice.Office.Common/Security/Scripting"><prop oor:name="MacroSecurityLevel" oor:op="fuse"><value>3</value></prop><prop oor:name="DisableMacrosExecution" oor:op="fuse"><value>true</value></prop></item>
        <item oor:path="/org.openoffice.Office.Writer/Content/Update"><prop oor:name="Link" oor:op="fuse"><value>0</value></prop></item>
        </oor:items>
        """
        try settings.write(to: user.appendingPathComponent("registrymodifications.xcu"), atomically: true, encoding: .utf8)
        try tool.run(["-env:UserInstallation=\(profile.absoluteString)", "-env:OSL_SOCKET_PATH=.", "--headless", "--nologo", "--nodefault",
                      "--norestore", "--convert-to", output.pathExtension, "--outdir", workspace.path, staged.path],
                     in: workspace, cancellation: cancellation)
        try FileManager.default.moveItem(at: workspace.appendingPathComponent("input.\(output.pathExtension)"), to: output)
    }

    static func image(_ input: URL, ext: String, output: URL, options: ConversionOptions,
                      workspace: URL, cancellation: ConversionCancellation) throws -> [String] {
        guard let tool = ConversionTool.ffmpeg else { throw ConversionFailure("The bundled image encoder is unavailable.") }
        let decoded: URL
        var warnings: [String] = []
        if NativeConversion.canDecode(ext) {
            decoded = input
        } else {
            guard canDecodeImage(ext), let demuxer = stillDemuxers[ext] else {
                throw ConversionFailure("This image type is unavailable.")
            }
            let staged = try ConversionFiles.stageInput(input, named: "input.\(ext)", in: workspace)
            decoded = workspace.appendingPathComponent("decoded.png")
            try tool.run(["-hide_banner", "-loglevel", "error", "-nostdin", "-n", "-protocol_whitelist", "file,pipe",
                          "-max_pixels", "100000000", "-f", demuxer, "-i", staged.path, "-map", "0:v:0",
                          "-frames:v", "1", "-c:v", "png", "-update", "1", decoded.path],
                         in: workspace, cancellation: cancellation)
            warnings.append("The embedded decoder uses one frame.")
        }
        let format = output.pathExtension
        if NativeConversion.canEncode(format) {
            return warnings + (try NativeConversion.image(decoded, output: output, options: options, cancellation: cancellation))
        }
        let still = workspace.appendingPathComponent("still.png")
        warnings += try NativeConversion.image(decoded, output: still, options: options, cancellation: cancellation)
        var args = ["-hide_banner", "-loglevel", "error", "-nostdin", "-n", "-protocol_whitelist", "file,pipe",
                    "-f", "png_pipe", "-i", still.path, "-map", "0:v:0", "-frames:v", "1"]
        if options.stripMetadata { args += ["-map_metadata", "-1"] }
        switch format {
        case "webp": args += ["-c:v", "libwebp", "-quality", String(Int(options.quality * 100)), "-f", "webp"]
        case "jxl":
            args += ["-c:v", "libjxl", "-distance", String(Int((1 - options.quality) * 100) / 10), "-update", "1"]
        default: throw ConversionFailure("This image format is unavailable.")
        }
        try tool.run(args + [output.path], in: workspace, cancellation: cancellation)
        return warnings
    }

    static func archive(_ inputs: [(url: URL, original: URL)], output: URL, format: String,
                        workspace: URL, cancellation: ConversionCancellation) throws {
        guard let tool = ConversionTool.tar else { throw ConversionFailure("Archive creation is unavailable.") }
        let folder = workspace.appendingPathComponent("files", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        var entries: [String] = []
        for input in inputs {
            try cancellation.check()
            let ext = ConversionFiles.extensionOf(input.original)
            let stem = ConversionFiles.safeStem(ext.isEmpty ? input.original.lastPathComponent : input.original.deletingPathExtension().lastPathComponent)
            var index = 1
            var name: String
            repeat {
                name = stem + (index == 1 ? "" : " (\(index))") + (ext.isEmpty ? "" : ".\(ext)")
                index += 1
            } while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
            _ = try ConversionFiles.stageInput(input.url, named: name, in: folder)
            entries.append("./" + name)
        }
        let formatArgs = format == "zip" ? ["--format", "zip"] : ["-z", "--format", "pax"]
        try tool.run(["-c", "-f", output.path, "--no-mac-metadata", "--no-xattrs", "--no-acls", "--no-fflags"] +
                     formatArgs + ["-C", folder.path, "--"] + entries, in: workspace, cancellation: cancellation)
    }
}
