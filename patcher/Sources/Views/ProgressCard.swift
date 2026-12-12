// MeowTok — © 2026 m3owmeres (@m3owmeres). GNU GPL v3. Использует код SkyTok — © @nebeesny (небесный).
import SwiftUI

struct ProgressCard: View {
    @EnvironmentObject var model: PatcherModel
    @State private var sharing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch model.phase {
            case .failed(let message):
                failure(message)
            case .exported(let url):
                exported(url)
            default:
                if model.tiktokOnly { tiktokDownload } else { steps }
            }
            if !model.warnings.isEmpty, model.phase.step >= 2 {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.warnings, id: \.self) { w in
                        Label(w, systemImage: "exclamationmark.triangle")
                            .font(Font2.rounded(12)).foregroundColor(Palette.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .card()
    }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "xmark.octagon.fill").font(.system(size: 22)).foregroundColor(Palette.danger)
                VStack(alignment: .leading, spacing: 4) {
                    Text(T("Не получилось")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text(message).font(Font2.rounded(14)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            HStack {
                if let r = model.activeRelease {
                    Button(T("Повторить")) { model.dismissResult(); model.retry(r) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Button(T("Закрыть")) { model.dismissResult() }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            }
        }
    }

    // 1.0.17: the jailbreak build — signed per binary like the fakesign script, so no re-signing is needed.
    // 1.3.0 (owner 26.11: «без перехода вообще ни в какие приложения, пусть патчер своим скриптом подписывает»): the
    // patcher installs it itself through iOS's own installer (installd + AppSync Unified) — no hand-off to TrollStore,
    // so TrollStore's whole-bundle `ldid -s` on the ~900 MB binary (error 175) never runs. TrollStore stays as a fallback.
    @State private var showTrollStore = false
    private func jailbreakReady(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Color.clear.frame(height: 0).onAppear { BuildLog.add("result card shown (jailbreak)") }
            HStack(spacing: 12) {
                SparkIcon(systemName: "checkmark.seal.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Готово к установке")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text("\(url.lastPathComponent) · \(Format.bytes(fileSize(url)))")
                        .font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1).truncationMode(.middle)
                }
            }
            Text(T("Патчер уже подписал каждый файл сам. Он поставит мод прямо отсюда, без TrollStore: переподписи не будет, значит и ошибки 175."))
                .font(Font2.rounded(13)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button { model.installJailbreakViaAppSync() } label: {
                Label(T("Установить"), systemImage: "arrow.down.app.fill")
            }
            .buttonStyle(PrimaryButtonStyle(enabled: true))
            Text(T("Нужен джейлбрейк с AppSync Unified (Dopamine). iOS поставит уже подписанное приложение, не переподписывая его."))
                .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                Haptics.selection()
                withAnimation(.spring()) { showTrollStore.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text(T("Поставить через TrollStore"))
                    Image(systemName: showTrollStore ? "chevron.up" : "chevron.down")
                }
                .font(Font2.rounded(13, .semibold)).foregroundColor(Palette.sky)
            }
            .buttonStyle(.plain)
            if showTrollStore {
                Text(T("Если TrollStore всё же выдаёт 175, ставь без него кнопкой «Установить» выше."))
                    .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                // 1.3.3: TrollStore's 175 in the owner's log was a write that ran out of space.
                if let free = model.freeSpace() {
                    let low = free < PatcherModel.trollStoreNeeds
                    Label(low ? T("Свободно %@. TrollStore нужно около 3 ГБ, иначе он падает с 175.", Format.bytes(free))
                              : T("Свободно %@, TrollStore хватит.", Format.bytes(free)),
                          systemImage: low ? "exclamationmark.triangle.fill" : "checkmark.circle")
                        .font(Font2.rounded(12, .medium)).foregroundColor(low ? Palette.warning : Palette.success)
                        .fixedSize(horizontal: false, vertical: true)
                    if low && model.downloadedSize() > 0 {
                        Button { model.clearDownloads() } label: {
                            Label(T("Удалить скачанный TikTok (%@)", Format.bytes(model.downloadedSize())), systemImage: "trash")
                        }
                        .buttonStyle(SecondaryButtonStyle(tint: Palette.warning))
                    }
                }
                Button { sharing = true } label: {
                    Label(T("Открыть в TrollStore"), systemImage: "square.and.arrow.up")
                }
                .buttonStyle(SecondaryButtonStyle())
                .sheet(isPresented: $sharing) { ShareSheet(items: [url]) }
            }
            Button(T("Готово")) { model.dismissResult() }
                .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
        }
    }

    private func exported(_ url: URL) -> some View {
        if model.exportedForJailbreak { return AnyView(jailbreakReady(url)) }
        return AnyView(plainExported(url))
    }

    private func plainExported(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Color.clear.frame(height: 0).onAppear { BuildLog.add("result card shown") }
            HStack(spacing: 12) {
                SparkIcon(systemName: "checkmark.seal.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("IPA собран")).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text("\(url.lastPathComponent) · \(Format.bytes(fileSize(url)))")
                        .font(Font2.rounded(13)).foregroundColor(Palette.muted).lineLimit(1).truncationMode(.middle)
                }
            }
            Label(model.exportedWithExtensions
                  ? T("С виджетами и share-extension.")
                  : T("Без виджетов и share-extension."),
                  systemImage: model.exportedWithExtensions ? "rectangle.stack.badge.plus" : "app")
                .font(Font2.rounded(13, .medium)).foregroundColor(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
            // 1.2.0 (owner): «когда IPA без подписи готов — кнопка "Сохранить" (проводник, выбираешь место)».
            Button { model.saveExport(url) } label: {
                Label(T("Сохранить"), systemImage: "folder.badge.plus")
            }
            .buttonStyle(PrimaryButtonStyle(enabled: true))
            Text(T("Откроется «Файлы»: выбери, куда сохранить IPA."))
                .font(Font2.rounded(12)).foregroundColor(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let folder = model.savedExportTo {
                Label(T("Сохранено в «%@»", folder), systemImage: "checkmark.circle.fill")
                    .font(Font2.rounded(13)).foregroundColor(Palette.success)
                    .transition(.opacity)
            }
            HStack {
                Button { sharing = true } label: { Label(T("Поделиться"), systemImage: "square.and.arrow.up") }
                    .buttonStyle(SecondaryButtonStyle())
                    .sheet(isPresented: $sharing) { ShareSheet(items: [url]) }
                Button(T("Готово")) { model.dismissResult() }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            }
        }
    }

    /// 1.2.0 (owner): an IPA without signature is not installed here — no «Установка» row for it. The jailbreak
    /// build gets the row only once «Через AppSync» actually starts an install.
    private var showsInstallRow: Bool {
        if model.mode == .install { return true }
        switch model.phase {
        case .preparingInstall, .waitingForInstaller, .transferring, .installing: return model.mode == .jailbreak
        default: return false
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 14) {
            StepRow(index: 0, title: T("Загрузка мода и TikTok"), detail: modDetail, progress: modProgress, current: model.phase.step)
            StepRow(index: 1, title: T("Патч и подпись"), detail: patchDetail, progress: patchProgress, current: model.phase.step)
            if showsInstallRow {
                StepRow(index: 2, title: T("Установка"), detail: installDetail, progress: installProgress, current: model.phase.step)
            }
            if model.finishingSlow {
                Label(T("Завершение идёт дольше обычного. Не закрывай патчер. Если не закончится, пришли журнал из «Настроек»."),
                      systemImage: "hourglass")
                    .font(Font2.rounded(12, .medium)).foregroundColor(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.phase.isBusy {
                keepOpenHint
                Button(T("Отменить")) { model.cancel() }
                    .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
            } else if model.phase == .installing {
                Button(T("Готово")) { model.dismissResult() }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    /// iOS stops an app's work about 30 s after it leaves the screen; Low Power Mode slows packing a lot.
    @ViewBuilder private var keepOpenHint: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(T("Не сворачивай патчер и не блокируй экран, пока идёт сборка."),
                  systemImage: "iphone")
            if ProcessInfo.processInfo.isLowPowerModeEnabled {
                Label(T("Включён режим энергосбережения: сборка будет идти дольше."),
                      systemImage: "battery.25")
                    .foregroundColor(Palette.warning)
            }
        }
        .font(Font2.rounded(12)).foregroundColor(Palette.muted)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func fileSize(_ url: URL) -> Int64 {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
    }

    private var modProgress: Double? {
        if case .downloadingMod(let r, let t) = model.phase, t > 0 { return min(1, max(0, Double(r) / Double(t))) }
        if case .downloadingTikTok(let r, let t) = model.phase, t > 0 { return min(1, max(0, Double(r) / Double(t))) }
        return nil
    }

    private var tiktokVersion: String { model.activeRelease?.tiktokVersion ?? model.modTarget }

    /// "Скачать TikTok" on its own, not a build.
    private var tiktokDownload: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SparkIcon(systemName: "arrow.down.circle.fill")
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("Скачивание TikTok %@", tiktokVersion)).font(Font2.rounded(17, .semibold)).foregroundColor(Palette.text)
                    Text(modDetail).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                }
            }
            if let p = modProgress { ProgressView(value: p).tint(Palette.sky).animation(.linear(duration: 0.2), value: p) }
            Text(T("Не закрывай патчер, файл около 0,5 ГБ."))
                .font(Font2.rounded(12)).foregroundColor(Palette.muted)
            Button(T("Отменить")) { model.cancel() }
                .buttonStyle(SecondaryButtonStyle(tint: Palette.muted))
        }
    }

    private var modDetail: String {
        switch model.phase {
        case .downloadingMod(let r, let t): return T("Скачиваю %@ из %@", Format.bytes(r), Format.bytes(t))
        case .downloadingTikTok(let r, let t): return T("Скачиваю TikTok: %@ из %@", Format.bytes(r), Format.bytes(t))
        case .verifying: return T("Проверяю SHA-256…")
        default: return model.phase.step > 0 ? (model.activeRelease?.title ?? T("Готово")) : ""
        }
    }

    /// The four zsign stages as a 0…1 bar (no byte-level progress inside a stage).
    private var patchProgress: Double? {
        if case .patching(let s) = model.phase {
            return min(1, max(0, (Double(s.rawValue) + (s == .zip ? max(0.05, model.packProgress) : 0.5)) / 4))
        }
        return nil
    }

    private var patchDetail: String {
        if case .patching(let s) = model.phase {
            if s == .zip && model.packProgress >= 0.999 { return T("IPA упакован, завершаю…") }
            return s == .zip ? T("Упаковка IPA… %@%%", String(Int(model.packProgress * 100))) : s.title + "…"
        }
        return model.phase.step > 1 ? T("Готово") : ""
    }

    private var installProgress: Double? {
        if case .transferring(let s, let t) = model.phase, t > 0 { return min(1, max(0, Double(s) / Double(t))) }
        return nil
    }

    private var installDetail: String {
        switch model.phase {
        case .preparingInstall: return T("Проверяю сервер установки…")
        case .waitingForInstaller: return T("Подтверди установку в окне iOS")
        case .transferring(let s, let t):
            return t > 0 ? T("iOS забирает файл: %@ из %@", Format.bytes(s), Format.bytes(t)) : T("iOS забирает файл…")
        case .installing: return T("Файл передан. Прогресс видно на иконке на домашнем экране.")
        default: return ""
        }
    }
}

struct StepRow: View {
    let index: Int
    let title: String
    let detail: String
    let progress: Double?
    let current: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle().fill(state == .pending ? Palette.surface2 : Palette.sky.opacity(state == .done ? 1 : 0.18))
                switch state {
                case .done:
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundColor(Palette.onSky)
                case .active:
                    ProgressView().scaleEffect(0.7).tint(Palette.sky)
                case .pending:
                    Text("\(index + 1)").font(Font2.rounded(13, .semibold)).foregroundColor(Palette.muted)
                }
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(Font2.rounded(16, .semibold))
                    .foregroundColor(state == .pending ? Palette.muted : Palette.text)
                if !detail.isEmpty {
                    Text(detail).font(Font2.rounded(13)).foregroundColor(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let progress, state == .active {
                    ProgressView(value: progress).tint(Palette.sky)
                        .animation(.linear(duration: 0.2), value: progress)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private enum State { case pending, active, done }

    private var state: State {
        if current > index { return .done }
        if current == index { return .active }
        return .pending
    }
}
