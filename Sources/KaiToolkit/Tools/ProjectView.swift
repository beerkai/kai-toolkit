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
            HStack(alignment: .top, spacing: 24) {
                Form {
                    Picker("Şablon", selection: $templateID) {
                        ForEach(ProjectTemplate.builtIn) { Text($0.name).tag($0.id) }
                    }
                    TextField("Müşteri", text: $client)
                    TextField("Proje", text: $project)
                    DatePicker("Tarih", selection: $date, displayedComponents: .date)
                    LabeledContent("Konum") {
                        HStack {
                            Text(parent?.path ?? "Seçilmedi").lineLimit(1).truncationMode(.middle)
                            Button("Seç…") { pickParent() }
                        }
                    }
                }
                .formStyle(.grouped)
                .frame(maxWidth: 420)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Önizleme").font(.headline)
                    switch plan {
                    case .success(let p):
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("📁 " + p.rootName).bold()
                                ForEach(p.folders, id: \.self) { f in
                                    let depth = f.split(separator: "/").count
                                    Text(String(repeating: "    ", count: depth) + "📁 " + (f.split(separator: "/").last.map(String.init) ?? f))
                                }
                            }
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    case .failure(let e):
                        StatusBadge(text: "\(e)", kind: .fail)
                    }
                }
            }

            HStack {
                Button("Klasörleri oluştur") { create() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(parent == nil || client.isEmpty || project.isEmpty)
                if let created { Button("Finder'da göster") { revealInFinder(created) } }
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
            return
        }
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            for f in p.folders {
                try fm.createDirectory(at: root.appendingPathComponent(f, isDirectory: true), withIntermediateDirectories: true)
            }
            created = root
            message = "\(p.folders.count + 1) klasör oluşturuldu."
        } catch {
            created = nil
            message = error.localizedDescription
        }
    }
}
