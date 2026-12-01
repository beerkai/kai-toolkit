import SwiftUI

/// Dönüştür ve Belgelendirme aynı hedef klasör satırını kullanır.
struct DestinationFolderBar: View {
    let summary: String
    var revealURL: URL?
    let pick: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Hedef klasör")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
                Text(summary)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(summary)
            }
            Spacer(minLength: 8)
            KaiButton(title: "Klasör seç", systemImage: "folder.badge.plus", role: .secondary, helpText: "Hedef klasörü seç. Kaynağın üzerine yazılmaz.") {
                pick()
            }
            if let revealURL {
                KaiButton(title: "Finder'da göster", systemImage: "folder", role: .secondary, helpText: "Hedef klasörü Finder'da açar.") {
                    revealInFinder(revealURL)
                }
            }
        }
    }
}
