import Foundation

/// Kullanıcının isteğiyle indirilen harici araç. Uygulamaya gömülmez (FFmpeg GPL; Kai Toolkit MIT).
/// İndirme doğrudan üreticiden yapılır ve SHA-256 sabit değerle doğrulanır.
/// DMG olarak inen harici uygulama. İndirme SHA-256 ile doğrulanır, repoya konmaz.
public struct DiskImageSpec: Equatable, Sendable {
    public var name: String
    public var version: String
    public var url: String
    public var sha256: String
    public var architecture: String
    public var bundleName: String

    public init(name: String, version: String, url: String, sha256: String, architecture: String, bundleName: String) {
        self.name = name
        self.version = version
        self.url = url
        self.sha256 = sha256
        self.architecture = architecture
        self.bundleName = bundleName
    }
}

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
    /// OSXExperts FFmpeg 9.1 Apple Silicon. `ffmpeg9arm.zip` / `ffprobe9arm.zip` 2026-12-01'de 404.
    /// Yeni adresler sitedeki 9.1 indirmeleri. Zip SHA-256 o gün indirilen arşivin özeti;
    /// içindeki ikili dosya sitede yayınlanan sağlama ile eşleşir
    /// (ffmpeg f3cc9de0…fda34f, ffprobe a663dbfa…2caed0). Intel için indirme yok.
    public static let ffmpeg = ToolSpec(
        name: "ffmpeg", version: "9.1",
        url: "https://www.osxexperts.net/ffmpeg91arm.zip",
        sha256: "2d645bb619ba294ae7a4f7a01aa251d549610bfdcd82c7ec03fc963afcb59d5a",
        executableName: "ffmpeg", license: "GPL-2.0-or-later", architecture: "arm64")

    public static let ffprobe = ToolSpec(
        name: "ffprobe", version: "9.1",
        url: "https://www.osxexperts.net/ffprobe91arm.zip",
        sha256: "32e8c86f5373dacdfddb30724342b11ef07dfdbfaa2f8062912e8d719f979c7e",
        executableName: "ffprobe", license: "GPL-2.0-or-later", architecture: "arm64")

    public static let mediaTools: [ToolSpec] = [ffmpeg, ffprobe]

    /// Document Foundation LibreOffice 26.8.3. DMG SHA-256, 2026-12-01'de resmi adresten
    /// indirilen dosyanın özeti. Uygulamaya gömülmez.
    public static let libreOfficeARM = DiskImageSpec(
        name: "LibreOffice", version: "26.8.3",
        url: "https://download.documentfoundation.org/libreoffice/stable/26.8.3/mac/aarch64/LibreOffice_26.8.3_MacOS_aarch64.dmg",
        sha256: "de943203795e5057785f65515063e2db5eb60b0bb6d8e2534fec59e5cc5fb988",
        architecture: "arm64", bundleName: "LibreOffice.app")

    public static let libreOfficeIntel = DiskImageSpec(
        name: "LibreOffice", version: "26.8.3",
        url: "https://download.documentfoundation.org/libreoffice/stable/26.8.3/mac/x86_64/LibreOffice_26.8.3_MacOS_x86-64.dmg",
        sha256: "b9d0061af6f447c2aa3a866a11a77d66e56fe1b7cbd7020442ade7a92a3a6f6b",
        architecture: "x86_64", bundleName: "LibreOffice.app")

    public static func libreOffice(appleSilicon: Bool) -> DiskImageSpec {
        appleSilicon ? libreOfficeARM : libreOfficeIntel
    }

    /// Kullanıcının zaten kurduğu FFmpeg'i de kabul et (Homebrew vb.). Sıra önemlidir.
    public static let systemSearchPaths = ["/opt/homebrew/bin", "/usr/local/bin"]
}
