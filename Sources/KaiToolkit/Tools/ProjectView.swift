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
        ToolPage(tool: .project) {
            HStack(alignment: .top, spacing: 20) {
                SectionCard(title: "Ayarlar") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Şablon", selection: $templateID) {
                            ForEach(ProjectTemplate.builtIn) { Text($0.name).tag($0.id) }
                        }
                        TextField("Müşteri", text: $client).textFieldStyle(.roundedBorder)
                        TextField("Proje", text: $project).textFieldStyle(.roundedBorder)
                        DatePicker("Tarih", selection: $date, displayedComponents: .date)
                        HStack {
                            Text(parent?.path ?? "Konum seçilmedi")
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(parent == nil ? .secondary : .primary)
                            Spacer()
                            Button("Seç…") { pickParent() }
                                .keyboardShortcut("o", modifiers: .command)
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
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: 220)
                    case .failure(let error):
                        StatusBadge(text: "\(error)", kind: .fail)
                    }
                }
            }
            HStack {
                if let created { Button("Finder'da göster") { revealInFinder(created) } }
                Spacer()
                Button("Klasörleri oluştur") { create() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(parent == nil || client.isEmpty || project.isEmpty)
            }
            if let message { StatusBadge(text: message, kind: created == nil ? .fail : .ok) }
        }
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
            message = error.localizedDescription
            RecentJobs.shared.record(tool: "Proje Kur", summary: error.localizedDescription, succeeded: false)
        }
    }
}
