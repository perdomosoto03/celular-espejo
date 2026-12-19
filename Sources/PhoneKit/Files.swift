import CryptoKit
import Foundation

public struct PhoneFile: Hashable, Identifiable, Sendable {
    public let path: String
    public let size: Int64
    public let modified: Date
    public var id: String { path }
    /// Android allows ":" in names; the Finder does not.
    public var name: String { (path as NSString).lastPathComponent.replacingOccurrences(of: ":", with: "-") }

    /// Lines of "seconds|bytes|path", as asked for in `Adb.files`.
    static func parse(_ output: String) -> [PhoneFile] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "|", maxSplits: 2)
            guard parts.count == 3, let time = Double(parts[0]), let size = Int64(parts[1]), parts[2].hasPrefix("/") else { return nil }
            return PhoneFile(path: String(parts[2]), size: size, modified: Date(timeIntervalSince1970: time))
        }
    }
}

public enum PhoneFolder: String, CaseIterable, Identifiable, Sendable {
    case photos, downloads, whatsapp, documents
    public var id: String { rawValue }
    var paths: String {
        switch self {
        case .photos: "/sdcard/DCIM /sdcard/Pictures /sdcard/Movies"
        case .downloads: "/sdcard/Download"
        // Voice notes and stickers are left out: there can be tens of thousands and listing them takes too long.
        case .whatsapp: ["Images", "Video", "Documents", "Audio"].map { "'/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp \($0)'" }.joined(separator: " ")
        case .documents: "/sdcard/Documents /sdcard/Recordings /sdcard/Music"
        }
    }
}

extension Adb {
    /// The newest files of a folder, or nil if the phone did not answer.
    public func files(_ serial: String, in folder: PhoneFolder, limit: Int = 300) async -> [PhoneFile]? {
        let command = "find \(folder.paths) -type f ! -path '*/.*' -exec stat -c '%Y|%s|%n' {} + 2>/dev/null | sort -rn | head -n \(limit)"
        let result = await self("-s", serial, "shell", command, timeout: 40)
        return result.status == 0 ? PhoneFile.parse(result.output) : nil
    }
}

/// Copies of the phone's files, kept while the app is open so that they can be shown and dragged.
public final class FileCache: @unchecked Sendable {
    private let adb: URL
    private let folder: URL
    private let lock = NSLock()
    private var busy: [URL: NSLock] = [:]

    public init(adb: URL, folder: URL) {
        (self.adb, self.folder) = (adb, folder)
        clear()
    }

    public func clear() { try? FileManager.default.removeItem(at: folder) }

    private func destination(_ file: PhoneFile, _ serial: String) -> URL {
        let key = SHA256.hash(data: Data("\(serial)|\(file.path)|\(file.size)|\(file.modified)".utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
        return folder.appendingPathComponent(key).appendingPathComponent(file.name)
    }

    /// Waits until the file is on the Mac. Several callers can ask for the same one: it is copied once.
    public func fetch(_ file: PhoneFile, from serial: String) -> URL? {
        let target = destination(file, serial)
        let turn = lock.withLock { () -> NSLock in
            let turn = busy[target] ?? NSLock()
            busy[target] = turn
            return turn
        }
        return turn.withLock {
            let files = FileManager.default
            if files.fileExists(atPath: target.path) { return target }
            try? files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let partial = target.deletingLastPathComponent().appendingPathComponent(".partial")
            defer { try? files.removeItem(at: partial) }
            guard runAndWait(adb, ["-s", serial, "pull", "-a", file.path, partial.path], timeout: 3600).status == 0,
                  (try? files.moveItem(at: partial, to: target)) != nil else { return nil }
            return target
        }
    }

    /// Like `copy`, but a file that is already there is used again.
    public static func keep(_ source: URL, in folder: URL) throws -> URL {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let existing = folder.appendingPathComponent(source.lastPathComponent)
        if let old = try? files.attributesOfItem(atPath: existing.path), let new = try? files.attributesOfItem(atPath: source.path),
           old[.size] as? Int == new[.size] as? Int, old[.modificationDate] as? Date == new[.modificationDate] as? Date { return existing }
        return try copy(source, into: folder)
    }

    /// Copies without replacing: "photo.jpg", "photo 2.jpg"…
    public static func copy(_ source: URL, into folder: URL) throws -> URL {
        let name = source.deletingPathExtension().lastPathComponent
        let suffix = source.pathExtension.isEmpty ? "" : "." + source.pathExtension
        var (target, number) = (folder.appendingPathComponent(name + suffix), 2)
        while FileManager.default.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(name) \(number)\(suffix)")
            number += 1
        }
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }
}
