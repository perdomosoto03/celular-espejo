import AppKit
import PhoneKit

@MainActor
final class Model: ObservableObject {
    enum Setup: Equatable { case needed, installing, failed(String), done }
    enum Session { case idle, starting, running, reconnecting }

    @Published var setup: Setup
    @Published var session = Session.idle
    @Published var phones: [Phone] = []
    @Published var phone: Phone?
    /// Android API level of the chosen phone, once it has been read.
    @Published var api: Int?
    @Published var problem: String?
    @Published var pairing: Pairing?
    // Kept here because @State is a macro that the Command Line Tools cannot expand without Xcode.
    @Published var wireless = false { didSet { pairing = wireless ? Pairing() : nil } }
    @Published var sound = UserDefaults.standard.object(forKey: "sound") as? Bool ?? true { didSet { optionChanged("sound", sound, oldValue) } }
    @Published var phoneScreenOff = UserDefaults.standard.bool(forKey: "phoneScreenOff") { didSet { optionChanged("phoneScreenOff", phoneScreenOff, oldValue) } }
    @Published var maxSize = UserDefaults.standard.integer(forKey: "maxSize") { didSet { optionChanged("maxSize", maxSize, oldValue) } }

    /// How far the phone's finger moves for what the fingers move on the trackpad; 1 is the same distance.
    @Published var scroll = UserDefaults.standard.object(forKey: "swipe") as? Double ?? 1 { didSet { optionChanged("swipe", scroll, oldValue) } }

    /// One-time secret shown as a QR code for Android's wireless debugging.
    struct Pairing: Equatable {
        enum Step { case waiting, connecting, failed }
        let name = "studio-" + UUID().uuidString.prefix(8)
        let secret = String(UUID().uuidString.prefix(12))
        var step = Step.waiting
        var qr: String { "WIFI:T:ADB;S:\(name);P:\(secret);;" }
    }

    static let windowTitle = String(localized: "Phone screen")
    private let engine: Engine
    private let adb: Adb
    private(set) lazy var files = FilesModel(adb: adb, tool: engine.adb) { [weak self] in self?.phone?.serial }
    private var process: Process?
    private var output: FileHandle? // Kept alive: nothing else holds it while scrcpy runs.
    private var log = ""
    private var restart = false
    private var checkedSerial: String?

    var canStart: Bool { (api ?? 0) >= MirrorOptions.minimumAPI }

    init() {
        var support = URL.applicationSupportDirectory.appendingPathComponent("dev.leodev.celular-espejo")
        #if DEBUG
        if let fake = UserDefaults.standard.string(forKey: "support") { support = URL(fileURLWithPath: fake) }
        #endif
        engine = Engine(support: support)
        adb = Adb(tool: engine.adb)
        setup = engine.isInstalled ? .done : .needed
        Task { [weak self] in
            while let self {
                if self.setup == .done, self.session == .idle || self.session == .reconnecting { await self.refresh() }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func install() {
        setup = .installing
        Task {
            do {
                try await engine.install()
                setup = .done
            } catch Engine.InstallError.checksum {
                setup = .failed(String(localized: "The download does not match the official file, so it was discarded. Try again."))
            } catch {
                setup = .failed(String(localized: "The download did not finish. Check your Internet connection and try again."))
            }
        }
    }

    // MARK: Connection

    private func refresh() async {
        if pairing?.step == .waiting { await tryPairing() }
        let found = await adb.phones()
        guard session == .idle || session == .reconnecting else { return }
        phones = found
        let ready = found.filter { $0.state == .ready }
        if session == .reconnecting {
            // The same phone can come back over Wi-Fi with another serial, so it is matched by model.
            guard let back = ready.first(where: { $0.serial == phone?.serial }) ?? ready.first(where: { $0.model == phone?.model }) else { return }
            phone = back
            launch()
            return
        }
        phone = ready.first { $0.serial == phone?.serial } ?? ready.first
        if phone != nil { pairing = nil } else if wireless, pairing == nil { pairing = Pairing() }
        await checkPhone()
    }

    private func checkPhone() async {
        guard let serial = phone?.serial else { (api, checkedSerial) = (nil, nil); return }
        guard serial != checkedSerial else { return }
        api = nil
        guard let found = await adb.androidAPI(serial), phone?.serial == serial else { return }
        (api, checkedSerial) = (found, serial)
        problem = canStart ? nil : String(localized: "This phone cannot be mirrored: it needs Android 5 or later.")
    }

    func select(_ serial: String) {
        phone = phones.first { $0.serial == serial }
        problem = nil
        Task { await checkPhone() }
    }

    private func tryPairing() async {
        guard let current = pairing, let service = await adb.pairingServices().first(where: { $0.name == current.name }) else { return }
        guard pairing == current else { return }
        pairing?.step = .connecting
        if !(await adb.pair(service.address, secret: current.secret)) { pairing?.step = .failed }
    }

    // MARK: Mirror

    func start() {
        guard canStart, session == .idle else { return }
        session = .starting
        problem = nil
        launch()
    }

    func stop() {
        restart = false
        session = .idle
        process?.terminate()
    }

    private func optionChanged<T: Equatable>(_ key: String, _ value: T, _ old: T) {
        guard value != old else { return }
        UserDefaults.standard.set(value, forKey: key)
        guard session == .running || session == .starting, let process else { return }
        restart = true
        process.terminate()
    }

    private func launch() {
        guard let phone, let api else { session = .idle; return }
        let options = MirrorOptions(sound: sound, phoneScreenOff: phoneScreenOff, maxSize: maxSize)
        let process = Process()
        // Through a pipe scrcpy holds its messages back; a pseudo-terminal delivers them at once.
        var (parent, child): (Int32, Int32) = (-1, -1)
        guard openpty(&parent, &child, nil, nil, nil) == 0 else { session = .idle; return }
        let output = FileHandle(fileDescriptor: parent, closeOnDealloc: true)
        let input = FileHandle(fileDescriptor: child, closeOnDealloc: true)
        process.executableURL = engine.scrcpy
        process.arguments = options.arguments(serial: phone.serial, isUSB: phone.isUSB, api: api, title: Self.windowTitle)
        var environment = engine.environment(icons: Bundle.main.resourceURL?.appendingPathComponent("scrcpy-icons"))
        environment["SCROLL_FACTOR"] = String(scroll)
        environment["DYLD_INSERT_LIBRARIES"] = Bundle.main.url(forResource: "ScrollFix", withExtension: "dylib").flatMap(engine.library)?.path
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = input
        process.standardError = input
        log = ""
        output.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            Task { @MainActor in self.read(String(decoding: data, as: UTF8.self), from: process) }
        }
        process.terminationHandler = { ended in Task { @MainActor in self.ended(ended) } }
        do {
            try process.run()
            try? input.close()
            self.process = process
            self.output = output
            if session != .reconnecting { session = .starting }
        } catch {
            session = .idle
            problem = error.localizedDescription
        }
    }

    private func read(_ text: String, from source: Process) {
        guard source === process else { return }
        log = String((log + text).suffix(8000))
        if log.contains("INFO: Texture"), session == .starting || session == .reconnecting { session = .running }
    }

    private func ended(_ ended: Process) {
        guard ended === process else { return }
        process = nil
        if restart { restart = false; session = .starting; launch(); return }
        guard session != .idle else { return }
        // 0: the person closed the window. 2: the phone was disconnected. 1: anything else.
        if ended.terminationStatus == 0 { session = .idle; return }
        if ended.terminationStatus == 2 || session == .reconnecting { session = .reconnecting; return }
        session = .idle
        let detail = log.split(whereSeparator: \.isNewline).filter { $0.contains("ERROR") }.prefix(2).joined(separator: "\n")
        problem = String(localized: "The phone screen could not be opened. Unlock the phone and try again.") + (detail.isEmpty ? "" : "\n" + detail)
    }
}
