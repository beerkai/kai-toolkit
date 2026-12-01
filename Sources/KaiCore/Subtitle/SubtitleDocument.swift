import Foundation

public struct SubtitleSegment: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var text: String

    public init(start: Double, end: Double, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

public struct SubtitleDocument: Codable, Equatable, Sendable {
    public var language: String
    public var segments: [SubtitleSegment]

    public init(language: String, segments: [SubtitleSegment]) {
        self.language = language
        self.segments = segments
    }

    /// Satır başına en fazla `maxLineLength` karakter, en fazla 2 satır (Netflix / yayın alışkanlığı 42).
    public func srt(maxLineLength: Int = 42) -> String {
        var out = ""
        for (i, seg) in normalized().enumerated() {
            out += "\(i + 1)\n"
            out += "\(Timecode.srt(seg.start)) --> \(Timecode.srt(seg.end))\n"
            out += SubtitleLayout.wrap(seg.text, maxLineLength: maxLineLength).joined(separator: "\n")
            out += "\n\n"
        }
        return out
    }

    public func vtt(maxLineLength: Int = 42) -> String {
        var out = "WEBVTT\n\n"
        for seg in normalized() {
            out += "\(Timecode.vtt(seg.start)) --> \(Timecode.vtt(seg.end))\n"
            out += SubtitleLayout.wrap(seg.text, maxLineLength: maxLineLength).joined(separator: "\n")
            out += "\n\n"
        }
        return out
    }

    /// Boş metinleri atar, sıralar, çakışan bitişleri bir sonraki başlangıca kırpar.
    public func normalized() -> [SubtitleSegment] {
        var segs = segments
            .map { SubtitleSegment(start: $0.start, end: $0.end,
                                   text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { !$0.text.isEmpty && $0.end > $0.start }
            .sorted { $0.start < $1.start }
        for i in segs.indices.dropLast() where segs[i].end > segs[i + 1].start {
            segs[i].end = segs[i + 1].start
        }
        return segs.filter { $0.end > $0.start }
    }
}

public enum SubtitleLayout {
    /// Kelime sınırından böler; iki satıra sığmazsa dengeli iki satıra (taşmayı kabul ederek) böler.
    public static func wrap(_ text: String, maxLineLength: Int) -> [String] {
        let words = text.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init)
        guard !words.isEmpty else { return [] }
        let single = words.joined(separator: " ")
        if single.count <= maxLineLength { return [single] }

        // En dengeli iki satırlık bölünme.
        var best: (Int, [String])? = nil
        for split in 1..<words.count {
            let a = words[..<split].joined(separator: " ")
            let b = words[split...].joined(separator: " ")
            let overflow = max(0, a.count - maxLineLength) + max(0, b.count - maxLineLength)
            let score = overflow * 1000 + abs(a.count - b.count)
            if best == nil || score < best!.0 { best = (score, [a, b]) }
        }
        return best?.1 ?? [single]
    }
}
