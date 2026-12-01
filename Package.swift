// swift-tools-version:5.9
import PackageDescription

// Kai Toolkit — prodüksiyon için yerel macOS araç kutusu.
// Swift 5 dil modu (tools-version 5.9 varsayılanı). Xcode projesi yok; GitHub Actions derler.

// Saf Swift + Foundation. AppKit / AVFoundation / CryptoKit KULLANMAZ → Linux'ta da test edilir.
// xxHash64, BS.1770 loudness, teslim kuralları, ffmpeg argümanları, şablonlar, SRT.
var targets: [Target] = [
    .target(name: "KaiCore"),
    .testTarget(name: "KaiCoreTests", dependencies: ["KaiCore"])
]
var products: [Product] = []
var dependencies: [Package.Dependency] = []

#if os(macOS)
dependencies += [
    .package(url: "https://github.com/argmaxinc/argmax-oss-swift", from: "1.0.0")
]
targets += [
    // AVFoundation: medya analizi (probe), ses okuma → loudness, Apple motoruyla dönüştürme.
    .target(name: "MediaKit", dependencies: ["KaiCore"]),

    // Kart yedekleme: tek okumada çok hedefe kopya + xxHash64 + geri okuyarak doğrulama.
    .target(name: "OffloadKit", dependencies: ["KaiCore"]),

    // Harici araçlar: FFmpeg indirme (SHA-256 sabitlenmiş), bulma ve çalıştırma.
    .target(name: "ToolsKit", dependencies: ["KaiCore"]),

    // Altyazı. WhisperKit yalnızca bu macOS hedefinde; Linux KaiCore'a dokunmaz.
    .target(name: "SubtitleKit", dependencies: [
        "KaiCore",
        .product(name: "WhisperKit", package: "argmax-oss-swift")
    ]),

    // SwiftUI uygulaması.
    .executableTarget(
        name: "KaiToolkit",
        dependencies: ["KaiCore", "MediaKit", "OffloadKit", "ToolsKit", "SubtitleKit"]
    ),

    // Kart, disk ve medya olmadan CI'da çalışan uçtan uca testler.
    .testTarget(
        name: "IntegrationTests",
        dependencies: ["KaiCore", "MediaKit", "OffloadKit"]
    )
]
products += [.executable(name: "KaiToolkit", targets: ["KaiToolkit"])]
#endif

let package = Package(
    name: "KaiToolkit",
    defaultLocalization: "tr",
    platforms: [.macOS(.v14)],
    products: products,
    dependencies: dependencies,
    targets: targets
)
