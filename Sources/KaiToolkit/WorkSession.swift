import AppKit

/// Uzun iş varken pencere kapanışını onaylatır.
@MainActor
final class WorkSession {
    static let shared = WorkSession()

    private(set) var isBusy = false
    private(set) var message = "İş sürüyor, iptal edilsin mi?"
    private var cancelHandler: (() -> Void)?
    private var depth = 0

    func begin(_ message: String, cancel: @escaping () -> Void) {
        self.message = message
        cancelHandler = cancel
        depth += 1
        isBusy = true
    }

    func end() {
        depth = max(0, depth - 1)
        if depth == 0 {
            isBusy = false
            cancelHandler = nil
        }
    }

    func cancelAndClose() {
        cancelHandler?()
        depth = 0
        isBusy = false
        cancelHandler = nil
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender.title == "Kai Toolkit", WorkSession.shared.isBusy else { return true }
        let alert = NSAlert()
        alert.messageText = WorkSession.shared.message
        alert.informativeText = "Pencere kapanırsa süren iş iptal edilir."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "İptal et ve kapat")
        alert.addButton(withTitle: "Çalışmaya devam")
        let shouldClose = alert.runModal() == .alertFirstButtonReturn
        if shouldClose { WorkSession.shared.cancelAndClose() }
        return shouldClose
    }
}
