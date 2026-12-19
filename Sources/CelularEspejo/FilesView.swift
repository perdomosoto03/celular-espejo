import PhoneKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class FilesModel: ObservableObject {
    @Published var folder = PhoneFolder.photos { didSet { if folder != oldValue { load() } } }
    @Published var files: [PhoneFile] = []
    @Published var selection: Set<PhoneFile> = []
    @Published var loading = false
    @Published var status: String?
    @Published var saving = false
    @Published private(set) var thumbnails: [PhoneFile: NSImage] = [:]

    let cache: FileCache
    private let adb: Adb
    private let phone: () -> String?
    private var pending: [PhoneFile: Operation] = [:]
    private let queue = OperationQueue()
    private var request = 0

    init(adb: Adb, tool: URL, phone: @escaping () -> String?) {
        (self.adb, self.phone) = (adb, phone)
        cache = FileCache(adb: tool, folder: URL.cachesDirectory.appendingPathComponent("dev.leodev.celular-espejo/files"))
        queue.maxConcurrentOperationCount = 3
        queue.qualityOfService = .userInitiated
    }

    var serial: String? { phone() }

    func load() {
        queue.cancelAllOperations()
        (files, selection, pending, status) = ([], [], [:], nil)
        request += 1
        guard let serial else { status = String(localized: "Connect the phone to see its files."); return }
        loading = true
        Task { [request, folder] in
            let found = await adb.files(serial, in: folder)
            guard request == self.request else { return }
            loading = false
            files = found ?? []
            if found == nil { status = String(localized: "The phone's files could not be read. Unlock the phone and try again.") }
            else if files.isEmpty { status = String(localized: "There are no files here.") }
        }
    }

    /// Photos on screen are copied ahead of time, so dragging them is immediate.
    func show(_ file: PhoneFile) {
        guard thumbnails[file] == nil, pending[file] == nil, let serial, file.size < 25_000_000,
              let type = UTType(filenameExtension: (file.name as NSString).pathExtension), type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .pdf) else { return }
        let operation = BlockOperation()
        operation.addExecutionBlock { [cache, weak operation] in
            guard operation?.isCancelled == false, let url = cache.fetch(file, from: serial) else { return }
            let wanted = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 110, height: 110), scale: 2, representationTypes: .thumbnail)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: wanted) { image, _ in
                // Quick Look rejects images whose extension is wrong, such as a PNG named .jpeg.
                guard let image = image?.nsImage ?? Self.image(at: url) else { return }
                Task { @MainActor in self.thumbnails[file] = image }
            }
        }
        pending[file] = operation
        queue.addOperation(operation)
    }

    nonisolated private static func image(at url: URL) -> NSImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 220, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
        return CGImageSourceCreateWithURL(url as CFURL, nil)
            .flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }
            .map { NSImage(cgImage: $0, size: .zero) }
    }

    func hide(_ file: PhoneFile) { pending.removeValue(forKey: file)?.cancel() }

    func click(_ file: PhoneFile, adding: Bool) {
        if adding { selection.formSymmetricDifference([file]) } else { selection = [file] }
    }

    /// Dragging a selected file takes the whole selection, in the order shown.
    func dragged(from file: PhoneFile) -> [PhoneFile] {
        if !selection.contains(file) { selection = [file] }
        return files.filter(selection.contains)
    }

    func save() {
        guard let serial, !saving else { return }
        let chosen = files.filter(selection.contains)
        saving = true
        Task {
            var saved: [URL] = []
            for (index, file) in chosen.enumerated() {
                status = String(localized: "Copying \(index + 1) of \(chosen.count)…")
                let copy = await Task.detached { [cache] in
                    cache.fetch(file, from: serial).flatMap { try? FileCache.copy($0, into: .downloadsDirectory) }
                }.value
                if let copy { saved.append(copy) }
            }
            saving = false
            let failed = chosen.count - saved.count
            status = failed == 0 ? String(localized: "Saved in Downloads.") : String(localized: "Files that could not be copied: \(failed)")
            if !saved.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(saved) }
        }
    }
}

struct FilesView: View {
    @ObservedObject var model: FilesModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Folder", selection: $model.folder) {
                    Text("Photos and videos").tag(PhoneFolder.photos)
                    Text("Downloads").tag(PhoneFolder.downloads)
                    Text(verbatim: "WhatsApp").tag(PhoneFolder.whatsapp)
                    Text("Documents and audio").tag(PhoneFolder.documents)
                }
                .pickerStyle(.segmented).labelsHidden()
                Button { model.load() } label: { Image(systemName: "arrow.clockwise") }.help("Refresh").accessibilityLabel("Refresh")
            }
            .padding(12)
            Divider()
            ZStack {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                        ForEach(model.files) { FileCell(model: model, file: $0) }
                    }
                    .padding(12)
                }
                if model.loading { ProgressView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Text(model.status ?? String(localized: "Drag the files to the Finder or to another app."))
                    .foregroundStyle(.secondary).lineLimit(2)
                Spacer()
                if model.saving { ProgressView().controlSize(.small) }
                Button("Save in Downloads") { model.save() }.disabled(model.selection.isEmpty || model.saving)
            }
            .padding(12)
        }
        .frame(minWidth: 620, minHeight: 440)
        .onAppear { model.load() }
    }
}

private struct FileCell: View {
    @ObservedObject var model: FilesModel
    let file: PhoneFile

    var body: some View {
        let selected = model.selection.contains(file)
        VStack(spacing: 4) {
            Image(nsImage: model.thumbnails[file] ?? NSWorkspace.shared.icon(for: UTType(filenameExtension: (file.name as NSString).pathExtension) ?? .data))
                .resizable().scaledToFit().frame(height: 90)
            Text(file.name).font(.caption).lineLimit(1).truncationMode(.middle)
            Text(file.size.formatted(.byteCount(style: .file))).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(selected ? Color.accentColor.opacity(0.3) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .overlay(DragArea(model: model, file: file))
        .help(file.name)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.click(file, adding: false) }
        .onAppear { model.show(file) }
        .onDisappear { model.hide(file) }
    }
}

/// AppKit drag: it hands over real files, so it works with every app and with several files at once.
private struct DragArea: NSViewRepresentable {
    let model: FilesModel
    let file: PhoneFile

    func makeNSView(context: Context) -> Source { Source() }
    func updateNSView(_ view: Source, context: Context) { (view.model, view.file) = (model, file) }

    final class Source: NSView, NSDraggingSource {
        var model: FilesModel?
        var file: PhoneFile?
        private var start: NSEvent?
        private var providers: [Provider] = []

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { start = event }

        override func mouseUp(with event: NSEvent) {
            guard start != nil, let model, let file else { return }
            start = nil
            model.click(file, adding: event.modifierFlags.contains(.command))
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start, let model, let file, let serial = model.serial,
                  hypot(event.locationInWindow.x - start.locationInWindow.x, event.locationInWindow.y - start.locationInWindow.y) > 4 else { return }
            self.start = nil
            let files = model.dragged(from: file)
            providers = files.map { Provider(file: $0, serial: serial, cache: model.cache) }
            let items = zip(files, providers).enumerated().map { index, pair in
                let item = NSPasteboardItem()
                item.setDataProvider(pair.1, forTypes: [.fileURL])
                let drag = NSDraggingItem(pasteboardWriter: item)
                let image = model.thumbnails[pair.0] ?? NSWorkspace.shared.icon(for: .data)
                let scale = min(80 / image.size.width, 80 / image.size.height)
                let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
                let offset = CGFloat(min(index, 5)) * 6
                drag.setDraggingFrame(NSRect(origin: NSPoint(x: bounds.midX - size.width / 2 + offset, y: bounds.midY - size.height / 2 - offset), size: size), contents: image)
                return drag
            }
            beginDraggingSession(with: items, event: start, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            // With "move" allowed, the Finder takes the file out of the folder below instead of duplicating it.
            context == .outsideApplication ? [.copy, .move] : []
        }
    }

    /// Copies the file from the phone when the other app asks for it. It goes to a folder that is never
    /// cleared, because video editors keep using the file from where it is.
    final class Provider: NSObject, NSPasteboardItemDataProvider {
        let file: PhoneFile, serial: String, cache: FileCache
        init(file: PhoneFile, serial: String, cache: FileCache) { (self.file, self.serial, self.cache) = (file, serial, cache) }

        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            let folder = URL.downloadsDirectory.appendingPathComponent("Celular Espejo")
            if let url = cache.fetch(file, from: serial).flatMap({ try? FileCache.keep($0, in: folder) }) { item.setString(url.absoluteString, forType: type) }
        }
    }
}
