import SwiftUI
import AppKit
import KaiCore
import ToolsKit

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, backup, convert, tools, appearance
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: return "Genel"
        case .backup: return "Yedekleme"
        case .convert: return "Dönüştürme"
        case .tools: return "Araçlar"
        case .appearance: return "Görünüm"
        }
    }
}

struct SettingsView: View {
    @State private var tab: SettingsTab = .general
    var body: some View { SettingsPane(tab: $tab).frame(width: 640, height: 560) }
}

struct SettingsPane: View {
    @EnvironmentObject private var settings: AppSettings
    @Binding var tab: SettingsTab
    @State private var toolNote: String?
    @State private var updateNote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            KaiSegmentPicker(
                label: "Bölüm",
                selection: $tab,
                options: SettingsTab.allCases.map { KaiChoice(value: $0, title: $0.title) }
            )
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
                    switch tab {
                    case .general: general
                    case .backup: backup
                    case .convert: convert
                    case .tools: tools
                    case .appearance: appearance
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(Theme.cardPadding)
        .background(Theme.windowBackground)
        .task(id: settings.checkForUpdates) { await lookForUpdate() }
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 12) {
            KaiMenuPicker(label: "Hedef klasör", helpText: "Dönüştür ve Belgelendirme aynı kuralı kullanır.",
                          selection: $settings.outputFolderPolicyRaw,
                          options: OutputFolderPolicy.allCases.map { KaiChoice(value: $0.rawValue, title: $0.title) })
            KaiField(label: "Dosya adlandırma", helpText: "Yedek klasör deseni. Belirteçler: {project} {card} {date:yyyyMMdd}",
                     text: $settings.offloadFolderPattern, monospaced: true)
            KaiField(label: "Dil", helpText: "Şimdilik yalnızca Türkçe.", text: .constant("Türkçe"))
            KaiCheckbox(title: "Güncellemeleri denetle", helpText: "Kapalıyken ağ isteği yok. Açıkken GitHub'daki son sürüme bakar ve yalnızca haber verir.", isOn: $settings.checkForUpdates)
            if let updateNote {
                Text(updateNote).font(.caption).foregroundStyle(Theme.secondaryLabel)
            }
        }
    }

    private var backup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Doğrulama: xxHash64")
                .font(.body.weight(.semibold))
            Text("Kart kopyası xxHash64 ile doğrulanır. MD5 bu sürümde yok; başka algoritma varmış gibi gösterilmez.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            KaiCheckbox(title: "Geri okuyarak doğrula", helpText: "Kopyayı diskten tekrar okur.", isOn: $settings.offloadVerify)
            KaiCheckbox(title: "ASC MHL yaz", isOn: $settings.offloadMHL)
            KaiCheckbox(title: "Bitince bildir", helpText: "İş bitince macOS bildirimi.", isOn: $settings.notifyOnFinish)
            KaiCheckbox(title: "Bitince ses çal", helpText: "Kısa sistem sesi.", isOn: $settings.soundOnFinish)
        }
    }

    private var convert: some View {
        VStack(alignment: .leading, spacing: 12) {
            KaiMenuPicker(label: "Varsayılan video ayarı", selection: $settings.defaultPresetID,
                          options: TranscodePreset.builtIn.map { KaiChoice(value: $0.id, title: $0.name) })
            KaiMenuPicker(label: "Motor", selection: $settings.enginePreferenceRaw, options: [
                KaiChoice(value: EnginePreference.automatic.rawValue, title: "Otomatik"),
                KaiChoice(value: EnginePreference.preferFFmpeg.rawValue, title: "FFmpeg"),
                KaiChoice(value: EnginePreference.appleOnly.rawValue, title: "Yalnızca Apple")
            ])
            KaiStepper(label: "Eşzamanlı iş", helpText: "1 ile 4 arası.", value: $settings.parallelJobs, range: 1...4)
            KaiMenuPicker(label: "Hedef klasör", selection: $settings.outputFolderPolicyRaw,
                          options: OutputFolderPolicy.allCases.map { KaiChoice(value: $0.rawValue, title: $0.title) })
            KaiStepper(label: "Görsel kalitesi", helpText: "10 ile 100. PNG ve TIFF sıkıştırma kullanmaz.", value: qualityBinding, range: 10...100)
            KaiCheckbox(title: "Görsel metadata'sını koru", isOn: $settings.keepImageMetadata)
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 12) {
            toolRow(title: "FFmpeg", path: ToolLocator.ffmpeg?.path, version: nil)
            HStack {
                KaiButton(title: "FFmpeg'i indir", systemImage: "arrow.down.circle", role: .secondary, helpText: "SHA-256 doğrulanır. Repoya girmez.") {
                    installFFmpeg()
                }
                KaiButton(title: "FFmpeg'i kaldır", role: .destructive, helpText: "Yalnızca Kai Toolkit'in indirdiği kopya silinir.") {
                    try? ToolInstaller.removeInstalled(named: "ffmpeg")
                    try? ToolInstaller.removeInstalled(named: "ffprobe")
                    toolNote = "Kai Toolkit FFmpeg kopyası silindi. Homebrew duruyor."
                }
            }
            toolRow(title: "LibreOffice", path: LibreOfficeLocator.installedApp?.path, version: LibreOfficeLocator.version())
            HStack {
                KaiButton(title: "LibreOffice'i indir", systemImage: "arrow.down.circle", role: .secondary, helpText: "Resmi DMG, SHA-256. Application Support'a kurulur.") {
                    installLibreOffice()
                }
                KaiButton(title: "LibreOffice'i kaldır", role: .destructive, helpText: "Yalnızca buraya kurulan kopya silinir.") {
                    guard LibreOfficeLocator.isOwnCopy else {
                        toolNote = "Sistemdeki LibreOffice'e dokunulmadı."
                        return
                    }
                    try? ToolInstaller.removeInstalled(named: "LibreOffice.app")
                    toolNote = "Kurulan LibreOffice silindi."
                }
            }
            Text("WhisperKit uygulamaya gömülü. Model ilk altyazıda indirilir; bu ekran ağı kendiliğinden açmaz.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            if let toolNote { NoticeBanner(text: toolNote, kind: .neutral) }
        }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 12) {
            KaiSegmentPicker(label: "Görünüm", selection: $settings.appearanceRaw, options: AppearanceChoice.allCases.map { KaiChoice(value: $0.rawValue, title: $0.title) })
            KaiSegmentPicker(label: "Vurgu rengi", helpText: "Kai kırmızısı varsayılan. Sistem, macOS vurgu rengini izler.",
                             selection: $settings.accentRaw,
                             options: [
                                KaiChoice(value: AppAccent.kaiRed.rawValue, title: "Kai kırmızısı"),
                                KaiChoice(value: AppAccent.system.rawValue, title: "Sistem vurgu rengi")
                             ])
        }
    }

    private var qualityBinding: Binding<Int> {
        Binding(get: { Int((settings.imageQuality * 100).rounded()) }, set: { settings.imageQuality = Double($0) / 100 })
    }

    private func toolRow(title: String, path: String?, version: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.body.weight(.semibold))
            Text(version ?? (path == nil ? "Kurulu değil" : "Sürüm okunamadı"))
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            Text(path ?? "—")
                .font(.system(.caption, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    private func installFFmpeg() {
        toolNote = "FFmpeg indiriliyor…"
        Task {
            do {
                for spec in ToolManifest.mediaTools {
                    _ = try await ToolInstaller.install(spec)
                }
                toolNote = "FFmpeg kuruldu ve SHA-256 ile doğrulandı."
            } catch {
                toolNote = error.localizedDescription
            }
        }
    }

    private func installLibreOffice() {
        toolNote = "LibreOffice indiriliyor…"
        Task {
            do {
                let spec = ToolManifest.libreOffice(appleSilicon: ToolLocator.isAppleSilicon)
                _ = try await ToolInstaller.installDiskImage(spec)
                toolNote = "LibreOffice \(spec.version) kuruldu."
            } catch {
                toolNote = error.localizedDescription
            }
        }
    }

    private func lookForUpdate() async {
        guard settings.checkForUpdates else { updateNote = nil; return }
        guard let url = URL(string: "https://api.github.com/repos/\(AppInfo.repository)/releases/latest") else { return }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else {
            updateNote = "Sürüm denetlenemedi. İndirme yapılmadı."
            return
        }
        if VersionCompare.isNewer(tag, than: AppInfo.version) {
            updateNote = "Yeni sürüm var: \(tag). Yalnızca haber; kendiliğinden kurulmaz."
            Notifier.post(title: "Kai Toolkit", body: "Yeni sürüm var: \(tag)")
        } else {
            updateNote = "Güncelsiniz (\(tag))."
        }
    }
}
