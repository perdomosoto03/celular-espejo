import Foundation
import Testing
@testable import PhoneKit

@Test func readsPhonesAndPutsCableFirst() {
    let phones = Adb.parsePhones("""
    * daemon started successfully
    List of devices attached
    192.168.1.20:5555      device product:x model:Pixel_9_Pro device:caiman transport_id:2
    adb-ABC (2)._adb-tls-connect._tcp device product:x model:Pixel_9_Pro transport_id:3
    R58M123                unauthorized usb:1-1 transport_id:4
    ZY22                   device usb:1-2 product:y model:moto_g transport_id:5
    """)
    #expect(phones.map(\.serial) == ["R58M123", "ZY22", "192.168.1.20:5555", "adb-ABC (2)._adb-tls-connect._tcp"])
    #expect(phones.map(\.isUSB) == [true, true, false, false])
    #expect(phones[0].state == .unauthorized)
    #expect(phones[2].model == "Pixel 9 Pro")
}

@Test func readsWirelessServices() {
    let output = "List of discovered mdns services\nadb-ABC (2)\t_adb-tls-connect._tcp\t192.168.1.20:37099\nstudio-x\t_adb-tls-pairing._tcp.\t192.168.1.20:41000\n"
    #expect(Adb.parseServices(output, type: "_adb-tls-connect") == [.init(name: "adb-ABC (2)", address: "192.168.1.20:37099")])
    #expect(Adb.parseServices(output, type: "_adb-tls-pairing").map(\.name) == ["studio-x"])
}

@Test func buildsArguments() {
    let options = MirrorOptions(sound: true, phoneScreenOff: true, maxSize: 1920)
    let modern = options.arguments(serial: "ABC", isUSB: true, api: 34, title: "T")
    #expect(modern.contains("--turn-screen-off"))
    #expect(!modern.contains("--no-audio"))
    // Android 10 cannot send its sound.
    #expect(options.arguments(serial: "ABC", isUSB: false, api: 29, title: "T").contains("--no-audio"))
}

@Test func rejectsATamperedDownload() async throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let fake = temp.appendingPathComponent("fake.tar.gz")
    try Data("not scrcpy".utf8).write(to: fake)
    let engine = Engine(support: temp)
    await #expect(throws: Engine.InstallError.checksum) { try await engine.install(archive: fake, sha256: Engine.sha256) }
    #expect(!engine.isInstalled)
}

@Test func readsFiles() {
    let files = PhoneFile.parse("1797635000|2048|/sdcard/DCIM/a b|c.jpg\nfind: error\n1797634000|5|/sdcard/Download/nota 10:30.txt\n")
    #expect(files.map(\.name) == ["a b|c.jpg", "nota 10-30.txt"])
    #expect(files[0].size == 2048)
}

@Test func neverReplacesAFile() throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let target = temp.appendingPathComponent("out")
    try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let source = temp.appendingPathComponent("photo.jpg")
    try Data("x".utf8).write(to: source)
    let names = try (1...3).map { _ in try FileCache.copy(source, into: target).lastPathComponent }
    #expect(names == ["photo.jpg", "photo 2.jpg", "photo 3.jpg"])

    let kept = temp.appendingPathComponent("kept")
    #expect(try FileCache.keep(source, in: kept).lastPathComponent == "photo.jpg")
    #expect(try FileCache.keep(source, in: kept).lastPathComponent == "photo.jpg")
    try Data("other".utf8).write(to: source)
    #expect(try FileCache.keep(source, in: kept).lastPathComponent == "photo 2.jpg")
}
