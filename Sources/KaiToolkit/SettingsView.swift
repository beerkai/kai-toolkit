import SwiftUI
import AppKit
import KaiCore
import ToolsKit

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var ffmpegPath = ToolLocator.ffmpeg?.path

    private var accentBinding: Binding<AppAccent> {
        Binding(get: { settings.accent }, set: { settings.accent = $0 })
    }

    private var engineBinding: Binding<EnginePreference> {
        Binding(get: { settings.enginePreference }, set: { settings.enginePreference = $0 })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
                SectionCard(title: "Görünüm") {
                    KaiSegmentPicker(
                        label: "Vurgu rengi",
                        helpText: "Varsayılan, macOS vurgu rengini izler. Altın ve grafit henüz kesin değil.",
                        selection: accentBinding,
                        options: AppAccent.allCases.map { KaiChoice(value: $0, title: $0.title) }
                    )
                }
                SectionCard(title: "Dönüştürme motoru") {
                    KaiSegmentPicker(
                        label: "Motor",
                        helpText: "Otomatik: mümkünse Apple, değilse FFmpeg.",
                        selection: engineBinding,
                        options: [
                            KaiChoice(value: EnginePreference.automatic, title: "Otomatik"),
                            KaiChoice(value: EnginePreference.preferFFmpeg, title: "FFmpeg"),
                            KaiChoice(value: EnginePreference.appleOnly, title: "Yalnızca Apple")
                        ]
                    )
                    HStack {
                        Text(ffmpegPath ?? "FFmpeg kurulu değil")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        KaiButton(title: "Klasörü aç", systemImage: "folder", role: .secondary, helpText: "İndirilen FFmpeg klasörünü Finder'da açar.") {
                            try? FileManager.default.createDirectory(at: ToolLocator.toolsDirectory, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(ToolLocator.toolsDirectory)
                        }
                    }
                }
                SectionCard(title: "Kart yedekleme") {
                    KaiField(
                        label: "Klasör deseni",
                        helpText: "Belirteçler: {project} {card} {date:yyyyMMdd}",
                        text: $settings.offloadFolderPattern,
                        monospaced: true
                    )
                    KaiCheckbox(title: "Geri okuyarak doğrula", helpText: "Kopyayı diskten tekrar okur. Yavaşlar, hash'i kesinleştirir.", isOn: $settings.offloadVerify)
                    KaiCheckbox(title: "ASC MHL yaz", helpText: "Hedefe doğrulama listesi bırakır.", isOn: $settings.offloadMHL)
                }
                SectionCard(title: "Adlandırma") {
                    KaiCheckbox(title: "Türkçe karakterleri ASCII'ye çevir (ç→c, ş→s)", helpText: "NLE, sunucu ve Windows adlarıyla uyum için.", isOn: $settings.asciiNames)
                }
                SectionCard(title: "Hakkında") {
                    HStack {
                        Text("Sürüm")
                            .foregroundStyle(Theme.secondaryLabel)
                        Spacer()
                        Text(AppInfo.version)
                            .font(.system(.body, design: .monospaced))
                    }
                    Link("GitHub", destination: URL(string: "https://github.com/\(AppInfo.repository)")!)
                }
            }
            .padding(Theme.cardPadding)
        }
        .frame(width: 560, height: 640)
        .background(Theme.windowBackground)
        .onAppear { ffmpegPath = ToolLocator.ffmpeg?.path }
    }
}
