import SwiftUI
import AppKit
import KaiCore

struct RenamePlanRow: Identifiable {
    let id: Int
    let item: RenameItem
}

struct RenameRow: Identifiable {
    let id = UUID()
    let url: URL
    let date: Date?
}

struct RenameView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var rows: [RenameRow] = []
    @State private var pattern = "{project}_S{scene}_T{take}_{cam}_{counter:3}"
    @State private var project = ""
    @State private var scene = "01"
    @State private var take = "01"
    @State private var cam = "A"
    @State private var counterStart = 1
    @State private var message: String?

    private var plan: [RenameItem] {
        let inputs = rows.map { RenameInput(originalName: $0.url.lastPathComponent, date: $0.date) }
        let folderNames = Set(rows.map { $0.url.deletingLastPathComponent() }.flatMap {
            (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) ?? []
        })
        let others = folderNames.subtracting(rows.map { $0.url.lastPathComponent })
        return RenamePlanner.plan(inputs,
                                  options: RenameOptions(pattern: pattern,
                                                         values: ["project": project, "scene": scene, "take": take, "cam": cam],
                                                         counterStart: counterStart, asciiNames: settings.asciiNames),
                                  otherNamesInFolder: others)
    }

    var body: some View {
        ToolPage(tool: .rename) {
            DropZone(title: "Dosyaları bırak", allowsDirectories: false, allowsMultiple: true, shortcut: "o") { urls in
                for url in urls where !rows.contains(where: { $0.url == url }) {
                    let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
                    rows.append(RenameRow(url: url, date: created))
                }
            }
            .frame(maxHeight: 110)

            SectionCard(title: "Ayarlar") {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Desen", text: $pattern)
                        .font(.system(.body, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                    Text("Belirteçler: {project} {scene} {take} {cam} {original} {date:yyyyMMdd} {counter:3}")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        TextField("Proje", text: $project).textFieldStyle(.roundedBorder)
                        TextField("Sahne", text: $scene).textFieldStyle(.roundedBorder)
                        TextField("Çekim", text: $take).textFieldStyle(.roundedBorder)
                        TextField("Kamera", text: $cam).textFieldStyle(.roundedBorder)
                        Stepper("Sayaç: \(counterStart)", value: $counterStart, in: 0...9999)
                    }
                }
            }

            let items = plan
            SectionCard(title: "Önizleme") {
                if rows.isEmpty {
                    EmptyState(symbol: "character.cursor.ibeam", title: "Dosya yok", detail: "Yeniden adlandırılacak dosyaları bırak.")
                } else {
                    Table(items.enumerated().map { RenamePlanRow(id: $0.offset, item: $0.element) }) {
                        TableColumn("Şimdiki ad") { (row: RenamePlanRow) in Text(row.item.originalName) }
                        TableColumn("Yeni ad") { (row: RenamePlanRow) in
                            HStack {
                                Text(row.item.newName.isEmpty ? "—" : row.item.newName)
                                    .font(.system(.body, design: .monospaced))
                                if let conflict = row.item.conflict {
                                    StatusBadge(text: conflictText(conflict), kind: .fail)
                                }
                            }
                        }
                    }
                    .frame(minHeight: 200)
                }
            }

            HStack {
                Button("Listeyi temizle") { rows.removeAll(); message = nil }
                    .disabled(rows.isEmpty)
                Spacer()
                Button("Yeniden adlandır") { apply(items) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(rows.isEmpty || RenamePlanner.hasConflicts(items))
            }
            if let message { StatusBadge(text: message, kind: .neutral) }
        }
    }

    private func conflictText(_ c: RenameConflict) -> String {
        switch c {
        case .duplicateInPlan: return "Aynı ad iki kez"
        case .existsOnDisk: return "Klasörde var"
        case .emptyName: return "Boş ad"
        }
    }

    /// Dosyalar farklı klasörlerde olabilir: her klasör için iki aşamalı güvenli sıra.
    private func apply(_ items: [RenameItem]) {
        let fm = FileManager.default
        var done = 0
        var undoLines: [String] = []
        let byFolder = Dictionary(grouping: zip(rows, items), by: { $0.0.url.deletingLastPathComponent() })
        do {
            for (folder, pairs) in byFolder {
                let steps = RenamePlanner.twoPhaseSteps(pairs.map { $0.1 })
                for (from, to) in steps {
                    try fm.moveItem(at: folder.appendingPathComponent(from), to: folder.appendingPathComponent(to))
                }
                done += steps.count / 2
                let log = RenameUndoLog.csv(pairs.map { $0.1 })
                undoLines.append(log)
                try? log.write(to: folder.appendingPathComponent(".kai-rename-undo.csv"), atomically: true, encoding: .utf8)
            }
            message = "\(done) dosya yeniden adlandırıldı. Geri alma kaydı klasöre yazıldı."
            RecentJobs.shared.record(tool: "Yeniden Adlandır", summary: "\(done) dosya", succeeded: true)
            rows.removeAll()
        } catch {
            message = "Hata: \(error.localizedDescription). Yarım kalan adlar \".kai-rename-\" ile başlar; geri alma kaydına bak."
            RecentJobs.shared.record(tool: "Yeniden Adlandır", summary: error.localizedDescription, succeeded: false)
        }
    }
}
