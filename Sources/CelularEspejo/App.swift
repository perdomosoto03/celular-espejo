import SwiftUI

@main
struct CelularEspejoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate
    @StateObject private var model = Model()

    var body: some Scene {
        Window("Celular Espejo", id: "main") {
            ContentView(model: model).onAppear { delegate.model = model }
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Celular Espejo") {
                    let credits = NSAttributedString(
                        string: String(localized: "Powered by scrcpy (Genymobile and Romain Vimont), Apache License 2.0."),
                        attributes: [.link: URL(string: "https://github.com/Genymobile/scrcpy")!, .font: NSFont.systemFont(ofSize: 11)])
                    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
                }
            }
        }
        Window("Phone files", id: "files") { FilesView(model: model.files) }
            .defaultSize(width: 760, height: 560)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    weak var model: Model?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ notification: Notification) { MainActor.assumeIsolated { model?.stop(); model?.files.cache.clear() } }
}
