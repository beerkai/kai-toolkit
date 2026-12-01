import Foundation

/// Kullanıcının isteğiyle indirilen harici araç. Uygulamaya gömülmez (FFmpeg GPL; Kai Toolkit MIT).
/// İndirme doğrudan üreticiden yapılır ve SHA-256 sabit değerle doğrulanır.
public struct ToolSpec: Codable, Equatable, Sendable {
    public var name: String
    public var version: String
    public var url: String
    /// Zip dosyasının SHA-256'sı (küçük harf hex).
    public var sha256: String
    /// Zip içindeki çalıştırılabilir dosyanın adı.
    public var executableName: String
    public var license: String
    public var architecture: String

    public init(name: String, version: String, url: String, sha256: String, executableName: String,
                license: String, architecture: String) {
        self.name = name; self.version = version; self.url = url; self.sha256 = sha256
        self.executableName = executableName; self.license = license; self.architecture = architecture
    }
}

public enum ToolManifest {
    /// OSXExperts FFmpeg 9.0 Apple Silicon derlemeleri. URL ve hash'ler Nashi'nin (MIT) sabitlediği
    /// değerlerden alındı (orkunisitmak/nashi-app, ExternalToolSetup.swift). TASK-T1: yayından önce
    /// upstream'de yayınlanan SHA-256 ile yeniden doğrula. Intel Mac için FFmpeg sunulmaz; Apple motoru çalışır.
    public static let ffmpeg = ToolSpec(
        name: "ffmpeg", version: "9.0",
        url: "https://www.osxexperts.net/ffmpeg9arm.zip",
        sha256: "591260c945d0eef150e3bf82b0ef988bd36a9cecc18ff05d6679617159f0a95e",
        executableName: "ffmpeg", license: "GPL-2.0-or-later", architecture: "arm64")

    public static let ffprobe = ToolSpec(
        name: "ffprobe", version: "9.0",
        url: "https://www.osxexperts.net/ffprobe9arm.zip",
        sha256: "e11c17e8200b3ee4c4c186d245e2b4053f01d56957336c1817fca0b997469106",
        executableName: "ffprobe", license: "GPL-2.0-or-later", architecture: "arm64")

    public static let mediaTools: [ToolSpec] = [ffmpeg, ffprobe]

    /// Kullanıcının zaten kurduğu FFmpeg'i de kabul et (Homebrew vb.). Sıra önemlidir.
    public static let systemSearchPaths = ["/opt/homebrew/bin", "/usr/local/bin"]
}
