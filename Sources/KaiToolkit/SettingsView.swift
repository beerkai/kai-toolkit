import SwiftUI
import AppKit
import KaiCore
import ToolsKit

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var ffmpegPath = ToolLocator.ffmpeg?.path

    var body: some View {
        Form {
            Section("Görünüm") {
                Picker("Vurgu rengi", selection: $settings.accentRaw) {
                    ForEach(AppAccent.allCases) { accent in
                        Text(accent.title).tag(accent.rawValue)
                    }
                }
                Text("Varsayılan, macOS vurgu rengini izler.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Dönüştürme motoru") {
                Picker("Motor", selection: $settings.enginePreferenceRaw) {
                    Text("Otomatik (önerilen)").tag(EnginePreference.automatic.rawValue)
                    Text("Mümkünse FFmpeg").tag(EnginePreference.preferFFmpeg.rawValue)
                    Text("Yalnızca Apple").tag(EnginePreference.appleOnly.rawValue)
                }
                LabeledContent("FFmpeg") {
                    HStack {
                        Text(ffmpegPath ?? "Kurulu değil").font(.caption).foregroundStyle(.secondary)
                        Button("Klasörü aç") {
                            try? FileManager.default.createDirectory(at: ToolLocator.toolsDirectory, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(ToolLocator.toolsDirectory)
                        }
                    }
                }
            }
            Section("Kart yedekleme") {
                TextField("Klasör deseni", text: $settings.offloadFolderPattern)
                    .font(.system(.body, design: .monospaced))
                Text("Belirteçler: {project} {card} {date:yyyyMMdd}").font(.caption).foregroundStyle(.secondary)
                Toggle("Geri okuyarak doğrula", isOn: $settings.offloadVerify)
                Toggle("ASC MHL yaz", isOn: $settings.offloadMHL)
            }
            Section("Adlandırma") {
                Toggle("Türkçe karakterleri ASCII'ye çevir (ç→c, ş→s)", isOn: $settings.asciiNames)
            }
            Section("Hakkında") {
                LabeledContent("Sürüm", value: AppInfo.version)
                Link("GitHub", destination: URL(string: "https://github.com/\(AppInfo.repository)")!)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onAppear { ffmpegPath = ToolLocator.ffmpeg?.path }
    }
}
