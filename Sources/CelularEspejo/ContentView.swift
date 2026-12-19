import CoreImage.CIFilterBuiltins
import PhoneKit
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: Model

    var body: some View {
        Form {
            if model.setup != .done { SetupView(model: model) }
            else if model.phone == nil, model.session == .idle { ConnectView(model: model) }
            else { MirrorView(model: model) }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct Problem: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.primary, .orange)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct SetupView: View {
    @ObservedObject var model: Model

    var body: some View {
        Section {
            Text("The app uses scrcpy, a free and open source program. It is downloaded once from its official page (13 MB).")
                .fixedSize(horizontal: false, vertical: true)
            if case .failed(let reason) = model.setup { Problem(reason) }
            HStack {
                Spacer()
                if model.setup == .installing { ProgressView().controlSize(.small); Text("Downloading…") }
                else { Button("Download and continue") { model.install() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) }
            }
        } header: { Text("See and control your Android phone from your Mac").font(.title3) }
    }
}

private struct ConnectView: View {
    @ObservedObject var model: Model

    var body: some View {
        Section {
            Picker("Connection", selection: $model.wireless) {
                Text("Cable").tag(false)
                Text("Wi-Fi").tag(true)
            }
            .pickerStyle(.segmented)

            Step(1, "On the phone, open Settings → About phone and tap “Build number” 7 times.")
            if model.wireless {
                Step(2, "In Settings → System → Developer options, turn on “Wireless debugging”. The phone and the Mac must be on the same Wi-Fi.")
                Step(3, "Open “Wireless debugging”, choose “Pair device with QR code” and scan this code. You only do this once.")
                if let pairing = model.pairing { PairingView(model: model, pairing: pairing) }
            } else {
                Step(2, "In Settings → System → Developer options, turn on “USB debugging”.")
                Step(3, "Connect the phone to the Mac and tap “Allow” on the phone.")
            }
        } header: { Text("Connect your phone").font(.title3) }

        Section {
            if model.phones.contains(where: { $0.state == .unauthorized }) {
                Problem(String(localized: "The phone is asking for permission. Unlock it and tap “Allow”."))
            } else {
                HStack { ProgressView().controlSize(.small); Text("Looking for your phone…").foregroundStyle(.secondary) }
            }
        } footer: {
            Text("The exact names change with the brand. If you already paired this phone, just unlock it and turn on “Wireless debugging”.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct Step: View {
    let number: Int
    let text: LocalizedStringKey
    init(_ number: Int, _ text: LocalizedStringKey) { (self.number, self.text) = (number, text) }
    var body: some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "\(number).circle.fill") }
    }
}

private struct PairingView: View {
    @ObservedObject var model: Model
    let pairing: Model.Pairing

    var body: some View {
        VStack(spacing: 8) {
            switch pairing.step {
            case .waiting:
                if let image = qr {
                    Image(decorative: image, scale: 1).interpolation(.none).resizable().frame(width: 180, height: 180)
                        .padding(10).background(.white, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel("Pairing QR code")
                }
            case .connecting:
                HStack { ProgressView().controlSize(.small); Text("Connecting…") }
            case .failed:
                Problem(String(localized: "The phone could not be paired."))
                Button("Show a new code") { model.pairing = .init() }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var qr: CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(pairing.qr.utf8)
        return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}

private struct MirrorView: View {
    @ObservedObject var model: Model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Section {
            let ready = model.phones.filter { $0.state == .ready }
            if ready.count > 1, model.session == .idle {
                Picker("Phone", selection: Binding(get: { model.phone?.serial ?? "" }, set: { model.select($0) })) {
                    ForEach(ready) { Text(name($0)).tag($0.serial) }
                }
            } else if let phone = model.phone {
                LabeledContent("Phone") { Label(name(phone), systemImage: phone.isUSB ? "cable.connector" : "wifi") }
            }
            if (model.api ?? MirrorOptions.soundAPI) >= MirrorOptions.soundAPI {
                Toggle("Play the phone's sound on the Mac", isOn: $model.sound)
            } else {
                LabeledContent("Sound", value: String(localized: "Needs Android 11 or later"))
            }
            Toggle("Keep the phone's own screen off", isOn: $model.phoneScreenOff)
            Picker("Quality", selection: $model.maxSize) {
                Text("Original").tag(0)
                Text("Medium").tag(1920)
                Text("Light, for slow Wi-Fi").tag(1280)
            }
            Picker("Trackpad scrolling", selection: $model.scroll) {
                Text("Slow").tag(0.6)
                Text("Normal").tag(1.0)
                Text("Fast").tag(1.6)
            }
        } header: { Text("Phone screen").font(.title3) }

        Section {
            if let problem = model.problem { Problem(problem) }
            HStack {
                switch model.session {
                case .idle: EmptyView()
                case .starting: ProgressView().controlSize(.small); Text("Opening the phone screen…")
                case .running: Image(systemName: "circle.fill").foregroundStyle(.green).accessibilityHidden(true); Text("Connected")
                case .reconnecting:
                    ProgressView().controlSize(.small)
                    Text("The connection was cut off. It will come back by itself.").fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Button("Phone files…") { openWindow(id: "files") }.disabled(model.phone == nil)
                if model.session == .idle {
                    Button("Show the phone") { model.start() }
                        .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(!model.canStart)
                } else {
                    Button("Stop") { model.stop() }
                }
            }
        }

        Section {
            Shortcut("Back", "Right click")
            Shortcut("Home", "⌘H")
            Shortcut("Recent apps", "⌘S")
            Shortcut("Copy and paste between both", "⌘C  ⌘V")
            Shortcut("Send a file to the phone", "Drag it to the window")
        } header: { Text("In the phone window") }
    }

    private func name(_ phone: Phone) -> String { phone.model + " (" + (phone.isUSB ? String(localized: "Cable") : String(localized: "Wi-Fi")) + ")" }
}

private struct Shortcut: View {
    let action, keys: LocalizedStringKey
    init(_ action: LocalizedStringKey, _ keys: LocalizedStringKey) { (self.action, self.keys) = (action, keys) }
    var body: some View { LabeledContent { Text(keys) } label: { Text(action) } }
}
