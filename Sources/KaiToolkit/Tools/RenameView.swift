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
    @State private var messageOK = false
    @State private var confirmApply = false
    @State private var confirmClear = false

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
        let items = plan
        ToolPage(tool: .rename, steps: steps(items)) {
            DropZone(title: "Dosyaları bırak", detail: "Önizleme hemen güncellenir. Disk henüz değişmez.",
                     allowsDirectories: false, allowsMultiple: true, shortcut: "o") { urls in
                for url in urls where !rows.contains(where: { $0.url == url }) {
                    let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
                    rows.append(RenameRow(url: url, date: created))
                }
            }
            .frame(maxHeight: 110)

            SectionCard(title: "Ayarlar") {
                VStack(alignment: .leading, spacing: 8) {
                    KaiField(label: "Desen", helpText: "Belirteçler: {project} {scene} {take} {cam} {original} {date:yyyyMMdd} {counter:3}",
                             prompt: "{project}_{counter:3}", text: $pattern, monospaced: true)
                    HStack(alignment: .top, spacing: 8) {
                        KaiField(label: "Proje", prompt: "Proje", text: $project)
                        KaiField(label: "Sahne", prompt: "01", text: $scene)
                        KaiField(label: "Çekim", prompt: "01", text: $take)
                        KaiField(label: "Kamera", prompt: "A", text: $cam)
                        KaiStepper(label: "Sayaç", helpText: "İlk numara", value: $counterStart, range: 0...9999)
                    }
                }
            }

            SectionCard(title: "Önizleme") {
                if rows.isEmpty {
                    EmptyState(symbol: "character.cursor.ibeam", title: "Dosya yok", detail: "1. Dosya bırakın. 2. Deseni kontrol edin. 3. Yeniden adlandırın. Önce önizleme, sonra onay.")
                } else {
                    Table(items.enumerated().map { RenamePlanRow(id: $0.offset, item: $0.element) }) {
                        TableColumn("Şimdiki ad") { (row: RenamePlanRow) in Text(row.item.originalName).help(row.item.originalName) }
                        TableColumn("Yeni ad") { (row: RenamePlanRow) in
                            HStack {
                                Text(row.item.newName.isEmpty ? "—" : row.item.newName)
                                    .font(.system(.body, design: .monospaced))
                                if let conflict = row.item.conflict {
                                    StatusBadge(text: conflictText(conflict), kind: .fail)
                                        .help(conflictText(conflict))
                                }
                            }
                        }
                    }
                    .frame(minHeight: 160)
                }
            }

            if let message {
                NoticeBanner(text: message, kind: messageOK ? .ok : .fail)
            }

            HStack(alignment: .center, spacing: 12) {
                if let hint = blockedReason(items) {
                    DisabledHint(text: hint)
                }
                Spacer(minLength: 12)
                KaiButton(title: "Listeyi temizle", systemImage: "trash", role: .destructive, helpText: "Yalnızca listeyi boşaltır. Diskteki adlar değişmez.") {
                    confirmClear = true
                }
                .disabled(rows.isEmpty)
                KaiButton(title: "Yeniden adlandır", systemImage: "character.cursor.ibeam", role: .primary,
                          helpText: "Dosya adlarını değiştirir. Geri alma kaydı klasöre yazılır.", shortcut: .defaultAction) {
                    confirmApply = true
                }
                .disabled(blockedReason(items) != nil)
            }
        }
        .alert("Dosyalar yeniden adlandırılsın mı?", isPresented: $confirmApply) {
            Button("Yeniden adlandır") { apply(items) }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(rows.count) dosyanın adı değişir. Geri alma kaydı .kai-rename-undo.csv olarak klasöre yazılır.")
        }
        .alert("Liste temizlensin mi?", isPresented: $confirmClear) {
            Button("Temizle", role: .destructive) { rows.removeAll(); message = nil }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Listedeki dosyalar kalkar. Diskteki adlara dokunulmaz.")
        }
    }

    private func steps(_ items: [RenameItem]) -> [StepHint] {
        let hasFiles = !rows.isEmpty
        let ready = hasFiles && !RenamePlanner.hasConflicts(items)
        return [
            StepHint(id: 1, title: "Dosyalar", phase: hasFiles ? .done : .current),
            StepHint(id: 2, title: "Desen", phase: hasFiles ? (RenamePlanner.hasConflicts(items) ? .current : .done) : .waiting),
            StepHint(id: 3, title: "Adlandır", phase: ready ? .current : .waiting)
        ]
    }

    private func blockedReason(_ items: [RenameItem]) -> String? {
        if rows.isEmpty { return "1. Dosyalar: adlandırılacak klipleri bırakın. Disk, onaydan önce değişmez." }
        if RenamePlanner.hasConflicts(items) { return "Aynı ada çıkan dosya var. Deseni veya sayacı değiştirin; kırmızı rozet kalkınca adlandırma açılır." }
        return nil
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
            messageOK = true
            RecentJobs.shared.record(tool: "Yeniden Adlandır", summary: "\(done) dosya", succeeded: true)
            rows.removeAll()
        } catch {
            message = "Yeniden adlandırma yarım kaldı. \(error.localizedDescription) Yarım kalan adlar «.kai-rename-» ile başlar; .kai-rename-undo.csv dosyasına bakın."
            messageOK = false
            RecentJobs.shared.record(tool: "Yeniden Adlandır", summary: error.localizedDescription, succeeded: false)
        }
    }
}
