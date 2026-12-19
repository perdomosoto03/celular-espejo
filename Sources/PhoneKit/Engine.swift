import CryptoKit
import Foundation

/// scrcpy (which ships with adb), downloaded once from its official release and checked before use.
public struct Engine: Sendable {
    public static let version = "5.1"
    #if arch(arm64)
    static let arch = "aarch64"
    static let sha256 = "7b7a3323ab4936bcfee60b4312c58406a8367339f528f5d3a0b871798a8eaa26"
    #else
    static let arch = "x86_64"
    static let sha256 = "54a6b3184c72d6fb1a0dda7cb1f38cc6c83ea76f1d8d5ff221fe1a6870a2af93"
    #endif
    static let name = "scrcpy-macos-\(arch)-v\(version)"
    static let url = URL(string: "https://github.com/Genymobile/scrcpy/releases/download/v\(version)/\(name).tar.gz")!

    public enum InstallError: Error { case download, checksum, unpack }

    let support: URL
    public init(support: URL) { self.support = support }

    public var folder: URL { support.appendingPathComponent(Self.name) }
    public var scrcpy: URL { folder.appendingPathComponent("scrcpy") }
    public var adb: URL { folder.appendingPathComponent("adb") }
    public var isInstalled: Bool {
        [scrcpy, adb].allSatisfy { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public func environment(icons: URL?) -> [String: String] {
        var env = ["ADB": adb.path, "SCRCPY_SERVER_PATH": folder.appendingPathComponent("scrcpy-server").path]
        env["SCRCPY_ICON_DIR"] = (icons ?? folder).path
        return env
    }

    /// Writes a library of the app next to scrcpy. macOS holds back libraries that came in a download, even
    /// inside an app that the person has allowed, and scrcpy would wait forever.
    public func library(from source: URL) -> URL? {
        let target = support.appendingPathComponent(source.lastPathComponent)
        guard let data = try? Data(contentsOf: source), (try? data.write(to: target, options: .atomic)) != nil else { return nil }
        return target
    }

    public func install() async throws {
        guard let (file, response) = try? await URLSession.shared.download(from: Self.url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { throw InstallError.download }
        defer { try? FileManager.default.removeItem(at: file) }
        try await install(archive: file, sha256: Self.sha256)
    }

    func install(archive: URL, sha256: String) async throws {
        guard try Self.digest(of: archive) == sha256 else { throw InstallError.checksum }
        let files = FileManager.default
        // Unpacked aside and moved at the end, so an interrupted install never looks complete.
        let temp = support.appendingPathComponent("installing-\(UUID().uuidString)")
        try files.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: temp) }
        let tar = await run(URL(fileURLWithPath: "/usr/bin/tar"), ["xzf", archive.path, "-C", temp.path], timeout: 60)
        guard tar.status == 0 else { throw InstallError.unpack }
        try? files.removeItem(at: folder)
        try files.moveItem(at: temp.appendingPathComponent(Self.name), to: folder)
        guard isInstalled else { throw InstallError.unpack }
    }

    static func digest(of file: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
    }
}
