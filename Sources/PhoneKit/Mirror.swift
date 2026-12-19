public struct MirrorOptions: Equatable, Sendable {
    public var sound: Bool
    public var phoneScreenOff: Bool
    /// Longest side in pixels; 0 keeps the size of the phone's screen.
    public var maxSize: Int

    public init(sound: Bool, phoneScreenOff: Bool, maxSize: Int) {
        (self.sound, self.phoneScreenOff, self.maxSize) = (sound, phoneScreenOff, maxSize)
    }

    public func arguments(serial: String, isUSB: Bool, api: Int, title: String) -> [String] {
        // Cmd only: by default scrcpy also takes Option, which Mac keyboards need to type characters like @ or €.
        // scrcpy restores the screen timeout by itself when it closes.
        ["-s", serial, "--max-size=\(maxSize)", "--max-fps=60", "--video-bit-rate=\(isUSB ? 16 : 8)M", "--shortcut-mod=lsuper",
         "--stay-awake", "--screen-off-timeout=1800", "--window-title=\(title)"]
            + (sound && api >= Self.soundAPI ? [] : ["--no-audio"])
            + (phoneScreenOff ? ["--turn-screen-off"] : [])
    }

    /// Android 5 for the screen, Android 11 for the sound.
    public static let minimumAPI = 21
    public static let soundAPI = 30
}
