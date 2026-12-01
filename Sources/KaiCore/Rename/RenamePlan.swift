import Foundation

/// Toplu yeniden adlandırma. Önce plan çıkarılır ve önizlenir; diske dokunmaz.
/// Belirteçler: {project} {scene} {shot} {take} {cam} {original} {date:yyyyMMdd} {counter:3}
/// Uzantı her zaman korunur.
public struct RenameInput: Equatable, Sendable {
    public var originalName: String
    public var date: Date?

    public init(originalName: String, date: Date? = nil) {
        self.originalName = originalName
        self.date = date
    }
}

public struct RenameItem: Equatable, Sendable {
    public var originalName: String
    public var newName: String
    public var conflict: RenameConflict?

    public var isUnchanged: Bool { originalName == newName }
}

public enum RenameConflict: Equatable, Sendable {
    /// Bu planda başka bir dosya da aynı adı alıyor.
    case duplicateInPlan
    /// Klasörde plana dahil olmayan bir dosya bu adı zaten kullanıyor.
    case existsOnDisk
    case emptyName
}

public struct RenameOptions: Equatable, Sendable {
    public var pattern: String
    public var values: [String: String]
    public var counterStart: Int
    public var asciiNames: Bool
    /// Uzantıyı küçük harfe çevir (MOV → mov).
    public var lowercaseExtension: Bool

    public init(pattern: String, values: [String: String] = [:], counterStart: Int = 1,
                asciiNames: Bool = true, lowercaseExtension: Bool = false) {
        self.pattern = pattern; self.values = values; self.counterStart = counterStart
        self.asciiNames = asciiNames; self.lowercaseExtension = lowercaseExtension
    }
}

public enum RenamePlanner {
    /// - otherNamesInFolder: klasörde bulunup plana dahil OLMAYAN dosya adları.
    public static func plan(_ inputs: [RenameInput], options: RenameOptions,
                            otherNamesInFolder: Set<String> = [], fallbackDate: Date = Date()) -> [RenameItem] {
        var items: [RenameItem] = []
        for (i, input) in inputs.enumerated() {
            let parts = FileNameParts.split(input.originalName)
            var values = options.values
            values["original"] = parts.stem
            let rendered = TokenRenderer.render(options.pattern, values: values,
                                                date: input.date ?? fallbackDate,
                                                counter: options.counterStart + i)
            let stem = FileNameSanitizer.sanitize(rendered, ascii: options.asciiNames)
            let ext = options.lowercaseExtension ? parts.ext.lowercased() : parts.ext
            let newName = stem.isEmpty ? "" : (ext.isEmpty ? stem : "\(stem).\(ext)")
            items.append(RenameItem(originalName: input.originalName, newName: newName,
                                    conflict: stem.isEmpty ? .emptyName : nil))
        }

        // macOS dosya sistemi varsayılan olarak büyük/küçük harf duyarsız.
        var counts: [String: Int] = [:]
        for item in items where !item.newName.isEmpty { counts[item.newName.lowercased(), default: 0] += 1 }
        let others = Set(otherNamesInFolder.map { $0.lowercased() })
        for i in items.indices where items[i].conflict == nil {
            let key = items[i].newName.lowercased()
            if counts[key, default: 0] > 1 {
                items[i].conflict = .duplicateInPlan
            } else if others.contains(key) {
                items[i].conflict = .existsOnDisk
            }
        }
        return items
    }

    public static func hasConflicts(_ items: [RenameItem]) -> Bool { items.contains { $0.conflict != nil } }

    /// A→B, B→A gibi döngüleri güvenle uygulamak için iki aşamalı sıra:
    /// önce herkes geçici ada, sonra hedef ada. (OffloadKit/uygulama bu sırayı uygular.)
    public static func twoPhaseSteps(_ items: [RenameItem], tempPrefix: String = ".kai-rename-") -> [(from: String, to: String)] {
        let changing = items.filter { !$0.isUnchanged && $0.conflict == nil }
        var steps: [(String, String)] = []
        for (i, item) in changing.enumerated() { steps.append((item.originalName, "\(tempPrefix)\(i)")) }
        for (i, item) in changing.enumerated() { steps.append(("\(tempPrefix)\(i)", item.newName)) }
        return steps
    }
}

public enum RenameUndoLog {
    /// Geri alma için CSV: "yeni_ad,eski_ad"
    public static func csv(_ items: [RenameItem]) -> String {
        let rows = items.filter { !$0.isUnchanged && $0.conflict == nil }
            .map { "\(quote($0.newName)),\(quote($0.originalName))" }
        return (["new,original"] + rows).joined(separator: "\n") + "\n"
    }

    private static func quote(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
}
