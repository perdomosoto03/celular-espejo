import Foundation

public struct Phone: Equatable, Identifiable, Sendable {
    public enum State: Sendable { case ready, unauthorized, offline }
    public let serial: String
    public let state: State
    public let model: String
    public let isUSB: Bool
    public var id: String { serial }
}

public struct Adb: Sendable {
    let tool: URL
    public init(tool: URL) { self.tool = tool }

    public func callAsFunction(_ arguments: String..., timeout: Double = 15) async -> ShellResult {
        await run(tool, arguments, timeout: timeout)
    }

    /// Phones connected now. If none is ready, tries the ones already paired over Wi-Fi.
    public func phones() async -> [Phone] {
        let found = Self.parsePhones(await self("devices", "-l").output)
        if found.contains(where: { $0.state == .ready }) { return found }
        let addresses = Self.parseServices(await self("mdns", "services").output, type: "_adb-tls-connect")
        if addresses.isEmpty { return found }
        for address in addresses { _ = await self("connect", address.address, timeout: 6) }
        return Self.parsePhones(await self("devices", "-l").output)
    }

    /// Phones that are showing a pairing screen right now.
    public func pairingServices() async -> [Service] {
        Self.parseServices(await self("mdns", "services").output, type: "_adb-tls-pairing")
    }

    public func pair(_ address: String, secret: String) async -> Bool {
        await self("pair", address, secret).output.contains("Successfully paired")
    }

    public func androidAPI(_ serial: String) async -> Int? {
        Int(await self("-s", serial, "shell", "getprop", "ro.build.version.sdk").output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Output of `adb devices -l`. Cable first.
    static func parsePhones(_ output: String) -> [Phone] {
        output.split(whereSeparator: \.isNewline).compactMap { line -> Phone? in
            // The serial can contain spaces ("adb-X (2)._adb-tls-connect._tcp"), so look for the state after it.
            guard let match = line.firstMatch(of: /^(.+?)\s+(device|unauthorized|offline)(\s|$)/) else { return nil }
            let serial = String(match.1)
            let state: Phone.State = match.2 == "device" ? .ready : match.2 == "unauthorized" ? .unauthorized : .offline
            let model = line.firstMatch(of: /\bmodel:(\S+)/).map { $0.1.replacingOccurrences(of: "_", with: " ") } ?? "Android"
            let wireless = serial.contains("_adb-tls-connect") || serial.contains(/:\d+$/)
            return Phone(serial: serial, state: state, model: model, isUSB: !wireless)
        }
        .sorted { $0.isUSB && !$1.isUSB }
    }

    public struct Service: Equatable, Sendable {
        public let name: String
        public let address: String
    }

    /// Output of `adb mdns services`: name, type and address, separated by tabs.
    static func parseServices(_ output: String, type: String) -> [Service] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            guard let match = line.firstMatch(of: /^(.+?)\s+(_adb[\w-]+)\._tcp\.?\s+(\S+:\d+)\s*$/), match.2 == type else { return nil }
            return Service(name: String(match.1), address: String(match.3))
        }
    }
}
