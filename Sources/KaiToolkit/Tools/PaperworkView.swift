import SwiftUI
import AppKit
import KaiCore

enum PaperMode: String, CaseIterable, Identifiable {
    case images, pages, merge, exchange
    var id: String { rawValue }
    var title: String {
        switch self {
        case .images: return "Görsellerden PDF"
        case .pages: return "Sayfaları görsele"
        case .merge: return "PDF birleştir"
        case .exchange: return "Belge ↔ PDF"
        }
    }
}

struct PaperItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}

@MainActor
final class PaperworkModel: ObservableObject {
    @Published var mode: PaperMode = .images
    @Published var items: [PaperItem] = []
    @Published var sessionFolder: URL?
    @Published var message: String?
    @Published var messageOK = false
    @Published var isRunning = false
    @Published var exchangeTarget = "doc-pdf"

    func add(_ urls: [URL]) {
        for url in urls where !items.contains(where: { $0.url == url }) {
            items.append(PaperItem(url: url))
        }
    }

    func remove(_ id: UUID) {
        guard !isRunning else { return }
        items.removeAll { $0.id == id }
    }

    func move(from source: IndexSet, to destination: Int) {
        items.move(fromOffsets: source, toOffset: destination)
    }

    func summary(settings: AppSettings) -> String {
        if let sessionFolder { return sessionFolder.path }
        switch settings.outputFolderPolicy {
        case .besideSource: return "Her dosyanın yanında / \(OutputFolder.subfolderName)"
        case .lastChosen: return settings.resolvedOutputFolder()?.path ?? "Henüz seçilmedi — kaynağın yanında \(OutputFolder.subfolderName)"
        case .askEachTime: return sessionFolder?.path ?? "Oluşturmadan önce sorulacak"
        }
    }

    func reveal(settings: AppSettings) -> URL? {
        sessionFolder ?? settings.resolvedOutputFolder() ?? items.first.map { OutputFolder.besideSource(file: $0.url).deletingLastPathComponent() }
    }

    func pick(settings: AppSettings) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Hedef klasör"
        if panel.runModal() == .OK, let url = panel.url {
            sessionFolder = url
            settings.rememberOutputFolder(url)
        }
    }

    func run(settings: AppSettings) {
        if settings.outputFolderPolicy == .askEachTime && sessionFolder == nil {
            pick(settings: settings)
            guard sessionFolder != nil else {
                message = "Hedef klasör seçilmedi."
                messageOK = false
                return
            }
        }
        isRunning = true
        message = nil
        let mode = self.mode
        let files = items.map(\.url)
        let plan = settings.pdfPlan
        Task { @MainActor in
            do {
                let folder = try self.folder(for: files.first, settings: settings)
                switch mode {
                case .images:
                    let name = OutputNaming.uniqueCopy(stem: "belgeler", ext: "pdf", existing: self.names(in: folder))
                    try PDFComposer.imagesToPDF(files: files, output: folder.appendingPathComponent(name), plan: plan)
                    self.message = "PDF yazıldı: \(name)"
                case .merge:
                    let name = OutputNaming.uniqueCopy(stem: "birlesik", ext: "pdf", existing: self.names(in: folder))
                    try PDFComposer.merge(pdfs: files, output: folder.appendingPathComponent(name))
                    self.message = "PDF'ler birleştirildi: \(name)"
                case .pages:
                    var existing = self.names(in: folder)
                    var count = 0
                    for file in files where file.pathExtension.lowercased() == "pdf" {
                        let pages = try PDFComposer.exportPages(pdf: file, folder: folder, format: "png", plan: plan, existing: &existing)
                        count += pages.count
                    }
                    self.message = "\(count) sayfa görsele çevrildi."
                case .exchange:
                    var count = 0
                    for file in files {
                        let target = self.exchangeTarget == "doc-pdf" ? "pdf" : "docx"
                        var existing = self.names(in: folder)
                        existing.insert(file.lastPathComponent)
                        let stem = FileNameParts.split(file.lastPathComponent).stem
                        let name = OutputNaming.uniqueCopy(stem: stem, ext: target, existing: existing)
                        try DocumentFileConverter.convert(input: file, output: folder.appendingPathComponent(name))
                        count += 1
                    }
                    self.message = "\(count) belge dönüştürüldü."
                }
                self.messageOK = true
            } catch {
                self.message = error.localizedDescription
                self.messageOK = false
            }
            self.isRunning = false
        }
    }

    private func folder(for file: URL?, settings: AppSettings) throws -> URL {
        let source = file ?? URL(fileURLWithPath: NSHomeDirectory())
        let chosen = sessionFolder ?? OutputFolder.resolve(policy: settings.outputFolderPolicy, source: source, lastChosen: settings.resolvedOutputFolder(), asked: nil)
        guard let folder = chosen else {
            throw NSError(domain: "Kai", code: 1, userInfo: [NSLocalizedDescriptionKey: "Hedef klasör seçilmedi."])
        }
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        catch { throw NSError(domain: "Kai", code: 2, userInfo: [NSLocalizedDescriptionKey: "Hedef klasöre yazılamıyor: \(folder.path)"]) }
        guard FileManager.default.isWritableFile(atPath: folder.path) else {
            throw NSError(domain: "Kai", code: 2, userInfo: [NSLocalizedDescriptionKey: "Hedef klasöre yazılamıyor: \(folder.path). Kaynak duruyor."])
        }
        return folder
    }

    private func names(in folder: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
    }
}

struct PaperworkView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model: PaperworkModel

    @MainActor
    init(model: PaperworkModel? = nil) {
        _model = StateObject(wrappedValue: model ?? PaperworkModel())
    }

    var body: some View {
        ToolPage(tool: .paperwork, steps: steps) {
            KaiSegmentPicker(label: "İş", selection: $model.mode, options: PaperMode.allCases.map { KaiChoice(value: $0, title: $0.title) })
            DestinationFolderBar(summary: model.summary(settings: settings), revealURL: model.reveal(settings: settings)) {
                model.pick(settings: settings)
            }
            DropZone(title: dropTitle, detail: dropDetail, allowsDirectories: false, allowsMultiple: true, shortcut: "o") {
                model.add($0)
            }
            .disabled(model.isRunning)
            if model.mode == .images {
                HStack {
                    KaiMenuPicker(label: "Sayfa", selection: $settings.pdfPageRaw, options: PDFPageBox.allCases.map { KaiChoice(value: $0.rawValue, title: $0.title) })
                    KaiStepper(label: "Kenar boşluğu", value: marginBinding, range: 0...144)
                }
                Text("Sırayı sürükleyerek değiştirin. Kaynak görseller silinmez.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
            if model.mode == .pages {
                KaiStepper(label: "DPI", value: $settings.pdfDPI, range: 72...600)
            }
            if model.mode == .exchange {
                KaiSegmentPicker(label: "Yön", selection: $model.exchangeTarget, options: [
                    KaiChoice(value: "doc-pdf", title: "Belge → PDF"),
                    KaiChoice(value: "pdf-doc", title: "PDF → belge")
                ])
                Text(ConvertCatalog.documentLimitNote)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
            if model.items.isEmpty {
                EmptyState(symbol: "doc.richtext", title: "Dosya yok", detail: "1. Dosya bırakın. 2. Sayfa ayarını seçin. 3. Oluşturun.")
            } else {
                List {
                    ForEach(model.items) { item in
                        HStack {
                            Text(item.url.lastPathComponent).lineLimit(1)
                            Spacer()
                            KaiIconButton(systemImage: "xmark", label: "Kuyruktan kaldır") {
                                model.remove(item.id)
                            }
                            .accessibilityLabel("Kuyruktan kaldır")
                        }
                    }
                    .onMove { model.move(from: $0, to: $1) }
                }
                .frame(height: 160)
            }
            if let message = model.message {
                NoticeBanner(text: message, kind: model.messageOK ? .ok : .fail)
            }
            HStack {
                if model.items.isEmpty {
                    DisabledHint(text: "Önce dosya bırakın. Kaynakların üzerine yazılmaz.")
                }
                Spacer()
                KaiButton(title: "Oluştur", systemImage: "doc.badge.plus", role: .primary, helpText: "Hedef klasöre yazar. Kaynak silinmez.", shortcut: .defaultAction) {
                    model.run(settings: settings)
                }
                .disabled(model.items.isEmpty || model.isRunning || !modeReady)
            }
        }
    }

    private var marginBinding: Binding<Int> {
        Binding(get: { Int(settings.pdfMargin.rounded()) }, set: { settings.pdfMargin = Double($0) })
    }

    private var modeReady: Bool {
        switch model.mode {
        case .merge: return model.items.count >= 2
        default: return !model.items.isEmpty
        }
    }

    private var steps: [StepHint] {
        let has = !model.items.isEmpty
        return [
            StepHint(id: 1, title: "Dosya", phase: has ? .done : .current),
            StepHint(id: 2, title: "Ayar", phase: has ? .done : .waiting),
            StepHint(id: 3, title: "Oluştur", phase: has ? .current : .waiting)
        ]
    }

    private var dropTitle: String {
        switch model.mode {
        case .images: return "Görselleri bırak"
        case .pages, .merge: return "PDF bırak"
        case .exchange: return "Belge ya da PDF bırak"
        }
    }

    private var dropDetail: String {
        switch model.mode {
        case .images: return "Sıra, listedeki sürükleme ile değişir."
        case .pages: return "Her sayfa PNG olur. DPI ayarı sağdaki değerdir."
        case .merge: return "En az iki PDF. Sırayı sürükleyin."
        case .exchange: return "docx, odt, rtf, html, txt veya PDF. Kaynak silinmez."
        }
    }
}
