import Foundation

/// ASC MHL v2.0 manifest üreticisi (hedef klasörün `ascmhl/` altına yazılır).
/// Şema: https://github.com/ascmitc/mhl-specification
///
/// NOT: `ascmhl_chain.xml` (C4 hash'li zincir dosyası) TASK-O4. O olmadan da `.mhl` dosyası
/// insan ve araçlar tarafından okunur; tam uyumluluk `ascmhl verify` ile doğrulanmalı.
public enum MHLWriter {
    public struct Creator: Sendable {
        public var toolName: String
        public var toolVersion: String
        public var hostName: String

        public init(toolName: String = "Kai Toolkit", toolVersion: String, hostName: String) {
            self.toolName = toolName
            self.toolVersion = toolVersion
            self.hostName = hostName
        }
    }

    public struct Entry: Sendable {
        public var relativePath: String
        public var size: Int64
        public var modificationDate: Date?
        public var xxh64: String

        public init(relativePath: String, size: Int64, modificationDate: Date?, xxh64: String) {
            self.relativePath = relativePath
            self.size = size
            self.modificationDate = modificationDate
            self.xxh64 = xxh64
        }
    }

    /// "0001_A001_2026-12-01_103000Z.mhl"
    public static func fileName(generation: Int, folderName: String, date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd_HHmmss"
        let gen = String(format: "%04d", generation)
        return "\(gen)_\(FileNameSanitizer.sanitize(folderName))_\(f.string(from: date))Z.mhl"
    }

    public static func xml(entries: [Entry], creator: Creator, date: Date, ignorePatterns: [String]) -> String {
        let iso = isoFormatter()
        var x = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        x += "<hashlist version=\"2.0\" xmlns=\"urn:ASC:MHL:v2.0\">\n"
        x += "  <creatorinfo>\n"
        x += "    <creationdate>\(iso.string(from: date))</creationdate>\n"
        x += "    <hostname>\(escape(creator.hostName))</hostname>\n"
        x += "    <tool version=\"\(escape(creator.toolVersion))\">\(escape(creator.toolName))</tool>\n"
        x += "  </creatorinfo>\n"
        x += "  <processinfo>\n"
        x += "    <process>transfer</process>\n"
        x += "    <ignore>\n"
        for p in ignorePatterns { x += "      <pattern>\(escape(p))</pattern>\n" }
        x += "    </ignore>\n"
        x += "  </processinfo>\n"
        x += "  <hashes>\n"
        for e in entries.sorted(by: { $0.relativePath < $1.relativePath }) {
            var attrs = "size=\"\(e.size)\""
            if let m = e.modificationDate { attrs += " lastmodificationdate=\"\(iso.string(from: m))\"" }
            x += "    <hash>\n"
            x += "      <path \(attrs)>\(escape(e.relativePath))</path>\n"
            x += "      <xxh64 action=\"original\" hashdate=\"\(iso.string(from: date))\">\(e.xxh64)</xxh64>\n"
            x += "    </hash>\n"
        }
        x += "  </hashes>\n"
        x += "</hashlist>\n"
        return x
    }

    static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    /// OffloadKit rapor dosya adında da kullanılır; modül dışına açık olmalı.
    public static func isoFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }
}
