import Foundation

/// Proje klasörü şablonu. JSON olarak saklanır, ekip içinde paylaşılabilir (`.kaitemplate`).
public struct ProjectTemplate: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    /// Kök klasör adı deseni. Belirteçler: {client} {project} {date:yyyyMMdd} ve özel alanlar.
    public var rootPattern: String
    public var folders: [FolderNode]
    /// Türkçe karakterleri ASCII'ye çevir (NLE ve sunucu uyumu).
    public var asciiNames: Bool

    public init(id: String, name: String, rootPattern: String, folders: [FolderNode], asciiNames: Bool = true) {
        self.id = id; self.name = name; self.rootPattern = rootPattern; self.folders = folders; self.asciiNames = asciiNames
    }
}

public struct FolderNode: Codable, Equatable, Sendable {
    public var name: String
    public var children: [FolderNode]

    public init(_ name: String, _ children: [FolderNode] = []) {
        self.name = name
        self.children = children
    }
}

public struct ProjectPlan: Equatable, Sendable {
    /// Kök klasör adı.
    public var rootName: String
    /// Köke göre göreli klasör yolları, ebeveyn çocuktan önce gelir.
    public var folders: [String]
}

public enum ProjectPlanner {
    public enum PlanError: Error, Equatable {
        case emptyRootName
        case duplicateFolder(String)
    }

    public static func plan(template: ProjectTemplate, values: [String: String], date: Date) throws -> ProjectPlan {
        let root = FileNameSanitizer.sanitize(TokenRenderer.render(template.rootPattern, values: values, date: date),
                                              ascii: template.asciiNames)
        guard !root.isEmpty else { throw PlanError.emptyRootName }
        var out: [String] = []
        var seen = Set<String>()
        func walk(_ nodes: [FolderNode], prefix: String) throws {
            for node in nodes {
                let name = FileNameSanitizer.sanitize(TokenRenderer.render(node.name, values: values, date: date),
                                                      ascii: template.asciiNames)
                guard !name.isEmpty else { continue }
                let path = prefix.isEmpty ? name : prefix + "/" + name
                guard seen.insert(path.lowercased()).inserted else { throw PlanError.duplicateFolder(path) }
                out.append(path)
                try walk(node.children, prefix: path)
            }
        }
        try walk(template.folders, prefix: "")
        return ProjectPlan(rootName: root, folders: out)
    }
}

public extension ProjectTemplate {
    static let kaiStandard = ProjectTemplate(
        id: "kai-standard",
        name: "Kai Dept. — Standart prodüksiyon",
        rootPattern: "{date:yyyyMMdd}_{client}_{project}",
        folders: [
            FolderNode("01_FOOTAGE", [FolderNode("A_CAM"), FolderNode("B_CAM"), FolderNode("DRONE"), FolderNode("PHONE")]),
            FolderNode("02_AUDIO", [FolderNode("SOUND"), FolderNode("MUSIC"), FolderNode("SFX"), FolderNode("VO")]),
            FolderNode("03_PROJECT", [FolderNode("PREMIERE"), FolderNode("DAVINCI"), FolderNode("AUTOSAVE")]),
            FolderNode("04_GFX", [FolderNode("LOGO"), FolderNode("FONTS"), FolderNode("AE"), FolderNode("STILLS")]),
            FolderNode("05_EXPORT", [FolderNode("DRAFT"), FolderNode("REVIEW"), FolderNode("FINAL")]),
            FolderNode("06_DOCS", [FolderNode("SCRIPT"), FolderNode("CALLSHEET"), FolderNode("CONTRACT")]),
            FolderNode("07_REFERENCE")
        ])

    static let socialShort = ProjectTemplate(
        id: "social-short",
        name: "Sosyal medya içerik",
        rootPattern: "{date:yyyyMMdd}_{client}_{project}",
        folders: [
            FolderNode("01_RAW"),
            FolderNode("02_EDIT"),
            FolderNode("03_GFX"),
            FolderNode("04_EXPORT", [FolderNode("9x16"), FolderNode("1x1"), FolderNode("16x9")]),
            FolderNode("05_COPY")
        ])

    static let builtIn: [ProjectTemplate] = [kaiStandard, socialShort]
}
