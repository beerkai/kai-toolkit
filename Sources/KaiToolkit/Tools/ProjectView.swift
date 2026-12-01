import SwiftUI
import AppKit
import KaiCore

struct ProjectView: View {
    @State private var templateID = ProjectTemplate.builtIn[0].id
    @State private var client = ""
    @State private var project = ""
    @State private var date = Date()
    @State private var parent: URL?
    @State private var message: String?
    @State private var created: URL?
    @State private var confirmCreate = false

    private var template: ProjectTemplate {
        ProjectTemplate.builtIn.first { $0.id == templateID } ?? ProjectTemplate.builtIn[0]
    }

    private var plan: Result<ProjectPlan, Error> {
        Result { try ProjectPlanner.plan(template: template,
                                         values: ["client": client.isEmpty ? "Musteri" : client,
                                                  "project": project.isEmpty ? "Proje" : project],
                                         date: date) }
    }

    var body: some View {
        ToolPage(tool: .project, steps: steps) {
            HStack(alignment: .top, spacing: 20) {
                SectionCard(title: "Ayarlar") {
                    VStack(alignment: .leading, spacing: 10) {
                        KaiMenuPicker(
                            label: "Şablon",
                            helpText: "Klasör ağacı şablondan gelir. Var olan klasörün üzerine yazılmaz.",
                            selection: $templateID,
                            options: ProjectTemplate.builtIn.map { KaiChoice(value: $0.id, title: $0.name) }
                        )
                        KaiField(label: "Müşteri", helpText: "Kök klasörün adında görünür.", prompt: "Müşteri", text: $client)
                        KaiField(label: "Proje", helpText: "Boş bırakılırsa oluşturma açılmaz.", prompt: "Proje", text: $project)
                        KaiDateField(label: "Tarih", helpText: "Klasör adındaki tarih.", date: $date)
                        HStack(alignment: .center, spacing: 8) {
                            Text(parent?.path ?? "Konum seçilmedi")
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(parent == nil ? Theme.secondaryLabel : Theme.label)
                                .help(parent?.path ?? "Klasörlerin oluşturulacağı üst dizin")
                            Spacer()
                            KaiButton(title: "Konum seç", systemImage: "folder", role: .secondary, helpText: "Üst klasörü seçin. ⌘O", shortcut: KeyboardShortcut("o", modifiers: .command)) {
                                pickParent()
                            }
                        }
                    }
                }
                SectionCard(title: "Önizleme") {
                    switch plan {
                    case .success(let planned):
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(planned.rootName).fontWeight(.semibold)
                                ForEach(planned.folders, id: \.self) { folder in
                                    let depth = folder.split(separator: "/").count
                                    Text(String(repeating: "    ", count: depth) + (folder.split(separator: "/").last.map(String.init) ?? folder))
                                }
                            }
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(Theme.label)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 180)
                    case .failure(let error):
                        NoticeBanner(text: UserCopy.failed("Önizleme", error), kind: .fail)
                    }
                }
            }
            if let message {
                NoticeBanner(text: message, kind: created == nil ? .fail : .ok)
            }
            HStack(alignment: .center, spacing: 12) {
                if let hint = blockedReason {
                    DisabledHint(text: hint)
                }
                Spacer(minLength: 12)
                if let created {
                    KaiButton(title: "Klasörü Finder'da göster", systemImage: "folder", role: .secondary, helpText: "Oluşan kök klasörü Finder'da seçer.") {
                        revealInFinder(created)
                    }
                }
                KaiButton(title: "Klasörleri oluştur", systemImage: "folder.badge.plus", role: .primary,
                          helpText: "Önizlemedeki klasörleri seçilen konuma yazar. Üzerine yazmaz.", shortcut: .defaultAction) {
                    confirmCreate = true
                }
                .disabled(blockedReason != nil)
            }
        }
        .alert("Klasörler oluşturulsun mu?", isPresented: $confirmCreate) {
            Button("Oluştur") { create() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text(confirmMessage)
        }
    }

    private var steps: [StepHint] {
        let named = !client.isEmpty && !project.isEmpty
        let placed = parent != nil
        return [
            StepHint(id: 1, title: "Bilgiler", phase: named ? .done : .current),
            StepHint(id: 2, title: "Konum", phase: placed ? .done : (named ? .current : .waiting)),
            StepHint(id: 3, title: "Oluştur", phase: created != nil ? .done : (named && placed ? .current : .waiting))
        ]
    }

    private var blockedReason: String? {
        if client.isEmpty { return "1. Müşteri adını yazın. Önizleme yer tutucu kullanır; oluşturma gerçek adı ister." }
        if project.isEmpty { return "1. Proje adını yazın." }
        if parent == nil { return "2. Konum: klasörlerin yazılacağı üst dizini seçin." }
        if case .failure = plan { return "Şablon önizlemesi hatalı. Alanları kontrol edin." }
        return nil
    }

    private var confirmMessage: String {
        if case .success(let planned) = plan {
            return "«\(planned.rootName)» ve \(planned.folders.count) alt klasör yazılır. Aynı ad varsa üzerine yazılmaz."
        }
        return "Önizlemedeki klasörler seçilen konuma yazılır. Var olan klasörün üzerine yazılmaz."
    }

    private func pickParent() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        if panel.runModal() == .OK { parent = panel.url }
    }

    private func create() {
        guard let parent, case .success(let p) = plan else { return }
        let fm = FileManager.default
        let root = parent.appendingPathComponent(p.rootName, isDirectory: true)
        if fm.fileExists(atPath: root.path) {
            created = nil
            message = "\(p.rootName) zaten var; üzerine yazılmadı."
            RecentJobs.shared.record(tool: "Proje Kur", summary: "\(p.rootName) zaten var", succeeded: false)
            return
        }
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            for f in p.folders {
                try fm.createDirectory(at: root.appendingPathComponent(f, isDirectory: true), withIntermediateDirectories: true)
            }
            created = root
            message = "\(p.folders.count + 1) klasör oluşturuldu."
            RecentJobs.shared.record(tool: "Proje Kur", summary: p.rootName, succeeded: true)
        } catch {
            created = nil
            message = UserCopy.failed("Klasör oluşturma", error)
            RecentJobs.shared.record(tool: "Proje Kur", summary: message ?? "", succeeded: false)
        }
    }
}
