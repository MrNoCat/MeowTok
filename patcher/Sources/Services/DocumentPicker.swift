// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import UIKit
import UniformTypeIdentifiers

/// Plain UIKit document picker, presented on top of whatever is on screen.
/// SwiftUI's .fileImporter dropped the selection on device (tapping a file did nothing), so the patcher
/// uses UIDocumentPickerViewController directly. `asCopy: true` hands back a private copy inside the
/// app's tmp folder: no security-scoped access to keep alive and the file can simply be moved.
@MainActor
final class DocumentPicker: NSObject, UIDocumentPickerDelegate {
    private var onPick: ((URL) -> Void)?
    private var onCancel: (() -> Void)?
    private weak var activePicker: UIDocumentPickerViewController?

    func present(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
        guard activePicker == nil else {
            onCancel()
            return
        }
        clear()
        self.onPick = onPick
        self.onCancel = onCancel
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.delegate = self
        activePicker = picker
        presentReliably(picker)
    }

    /// "Сохранить в…": the user picks a folder (Files, iCloud Drive, another app's folder) and iOS copies the
    /// file there; `onPick` gets the destination URL.
    func export(_ file: URL, onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
        guard activePicker == nil else {
            onCancel()
            return
        }
        clear()
        self.onPick = onPick
        self.onCancel = onCancel
        let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        picker.delegate = self
        activePicker = picker
        presentReliably(picker)
    }

    private func presentReliably(_ picker: UIViewController, attempt: Int = 0) {
        guard let top = Self.topViewController() else {
            finishCancelled()
            return
        }
        if top.isBeingDismissed || top.isBeingPresented || top.presentedViewController != nil {
            guard attempt < 8 else {
                finishCancelled()
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                Task { @MainActor in self?.presentReliably(picker, attempt: attempt + 1) }
            }
            return
        }
        top.present(picker, animated: true)
    }

    nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let pick = self.onPick
            let cancel = self.onCancel
            self.clear()
            if let url = urls.first { pick?(url) } else { cancel?() }
        }
    }

    nonisolated func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        Task { @MainActor [weak self] in
            self?.finishCancelled()
        }
    }

    private func finishCancelled() {
        let cancel = onCancel
        clear()
        cancel?()
    }

    private func clear() {
        onPick = nil
        onCancel = nil
        activePicker = nil
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
